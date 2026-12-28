import CloudKit
import CryptoKit
import Foundation
import PassLockKit

/// Read the old private database only after the user requests an import.
/// Creating this value must not open a container or initialize iCloud KVS.
struct KakaLegacyCloud: Sendable {
    private static let containerID = "iCloud.com.SecretVault.www"

    func load(reader: KakaLegacyReader) async throws -> KakaLegacySource {
        try Task.checkCancellation()
        let account = AccountWatch()
        let container = CKContainer(identifier: Self.containerID)
        let owner = try await account.identity(in: container)
        let database = container.privateCloudDatabase
        var inventory = Inventory(owner: owner, reader: reader)
        for type in KakaLegacySource.books + KakaLegacySource.auxiliary {
            try account.check()
            let query = CKQuery(recordType: type, predicate: NSPredicate(value: true))
            let keys = ["jsonDataKey", "userID", "storageType"]
            var cursor: CKQueryOperation.Cursor?
            repeat {
                try account.check()
                let page: (matchResults: [(CKRecord.ID, Result<CKRecord, Error>)], queryCursor: CKQueryOperation.Cursor?)
                do {
                    if let cursor {
                        page = try await database.records(continuingMatchFrom: cursor, desiredKeys: keys, resultsLimit: 24)
                    } else {
                        page = try await database.records(matching: query, inZoneWith: CKRecordZone.default().zoneID,
                                                          desiredKeys: keys, resultsLimit: 24)
                    }
                } catch let error as CKError where cursor == nil && [.unknownItem, .invalidArguments].contains(error.code) {
                    // A type or index may be missing in this deployment. Never
                    // treat it as empty, or continue after a broken cursor.
                    inventory.failures += 1
                    break
                }
                try account.check()
                for (id, result) in page.matchResults {
                    try account.check()
                    try inventory.add(result, id: id, type: type)
                }
                if let cursor, page.queryCursor == cursor { throw KakaLegacyError.stale }
                cursor = page.queryCursor
            } while cursor != nil
        }

        // Only request files referenced by authenticated parents. Copy each
        // short-lived CKAsset before awaiting another CloudKit operation.
        let files = inventory.fileIDs
        for start in stride(from: 0, to: files.count, by: 8) {
            try account.check()
            let ids = files[start...].prefix(8).map { CKRecord.ID(recordName: $0) }
            let batch = try await database.records(for: ids, desiredKeys: ["jsonData", "assetModel", "userID"])
            for id in ids {
                try account.check()
                try inventory.addFile(batch[id], id: id)
            }
        }

        try account.check()
        let books = NSUbiquitousKeyValueStore.default.object(forKey: "kICloud_PassBooksKey")
        guard try await account.identity(in: container) == owner else { throw CKError(.notAuthenticated) }
        return try inventory.source(books: books)
    }

    /// Recheck the account immediately before committing a confirmed preview.
    func verify(owner: String) async throws {
        try Task.checkCancellation()
        let account = AccountWatch()
        guard !owner.isEmpty, try await account.identity(in: CKContainer(identifier: Self.containerID)) == owner else {
            throw CKError(.notAuthenticated)
        }
    }

    /// Also catch a switch away and back between two user record ID checks.
    private final class AccountWatch: @unchecked Sendable {
        private let lock = NSLock()
        private var changed = false
        private var observers: [NSObjectProtocol] = []

        init() {
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: .CKAccountChanged, object: nil, queue: nil) { [weak self] _ in
                self?.invalidate()
            })
            observers.append(center.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                                object: nil, queue: nil) { [weak self] event in
                if event.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int == NSUbiquitousKeyValueStoreAccountChange {
                    self?.invalidate()
                }
            })
        }

        deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }

        private func invalidate() {
            lock.lock()
            changed = true
            lock.unlock()
        }

        func check() throws {
            try Task.checkCancellation()
            lock.lock()
            defer { lock.unlock() }
            if changed { throw CKError(.notAuthenticated) }
        }

        func identity(in container: CKContainer) async throws -> String {
            try check()
            switch try await container.accountStatus() {
            case .available: break
            case .temporarilyUnavailable, .couldNotDetermine: throw CKError(.accountTemporarilyUnavailable)
            default: throw CKError(.notAuthenticated)
            }
            try check()
            let name = try await container.userRecordID().recordName
            try check()
            guard !name.isEmpty, name != CKCurrentUserDefaultName else { throw CKError(.notAuthenticated) }
            return SHA256.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined()
        }
    }

    private struct Header: Decodable {
        let userID, recordType, recordId, storageType, recordWebId, passwordID: String?
        let assetIdArray: [String]?
    }

    private struct FileHeader: Decodable {
        let recordId, recordType, storageType: String
        let fileType: Int
        let userID: String?
    }

    private struct Inventory {
        let owner: String
        let reader: KakaLegacyReader
        var failures = 0
        var remainingTextBytes = 128 * 1024 * 1024
        var remainingImageBytes = 2 * 1024 * 1024 * 1024
        var records: [KakaLegacyRecord] = []
        let images = KakaLegacyImageBuffer()
        var parents: [String: (vault: String, type: String)] = [:]
        var ambiguous = Set<String>()
        var seen = Set<String>()

        var fileIDs: [String] { parents.keys.filter { !ambiguous.contains($0) }.sorted() }

        mutating func source(books: Any?) throws -> KakaLegacySource {
            var names: Data?
            if let books {
                if let text = books as? String, !text.isEmpty {
                    guard text.utf8.count <= remainingTextBytes else { throw KakaVaultError.tooLarge }
                    names = Data(text.utf8)
                } else {
                    failures += 1
                }
            }
            return KakaLegacySource(owner: owner, books: names, records: records, images: images, failures: failures)
        }

        // Per-record damage can be isolated. Propagate network and account
        // errors even when they are embedded in an otherwise successful page.
        func checked(_ result: Result<CKRecord, Error>?, id: CKRecord.ID, type: String) throws -> CKRecord? {
            guard let result else { return nil }
            let record: CKRecord
            do { record = try result.get() }
            catch let error as CKError where [.unknownItem, .assetFileNotFound, .assetFileModified, .assetNotAvailable].contains(error.code) {
                return nil
            }
            guard id.zoneID == CKRecordZone.default().zoneID, record.recordID == id, record.recordType == type else { return nil }
            if let field = record["userID"] {
                guard let name = field as? String, name.isEmpty || name == owner else { return nil }
            }
            return record
        }

        mutating func add(_ result: Result<CKRecord, Error>, id: CKRecord.ID, type: String) throws {
            let name = id.recordName
            guard seen.count < 100_000 else { throw KakaVaultError.tooLarge }
            guard seen.insert(name).inserted else { throw KakaLegacyError.stale }
            guard let record = try checked(result, id: id, type: type),
                  let text = record["jsonDataKey"] as? String, !text.isEmpty else { failures += 1; return }
            guard text.utf8.count <= remainingTextBytes else { throw KakaVaultError.tooLarge }
            let data = Data(text.utf8)
            guard let json = try? reader.decryptJSON(data),
                  let header = try? JSONDecoder().decode(Header.self, from: json),
                  header.userID?.isEmpty != false || header.userID == owner else { failures += 1; return }
            switch type {
            // UIKit wrote no owner fields for auxiliary records. Their
            // authenticated IDs must agree with the verified private zone.
            case "website":
                // UIKit serialized the bookmark before assigning a new CKRecord
                // name to a short placeholder ID.
                guard let original = header.recordWebId,
                      original == name || original.count <= 8 else { failures += 1; return }
            case "CopiedPasswords":
                guard header.passwordID == name else { failures += 1; return }
            default:
                guard header.userID == owner || record["userID"] as? String == owner,
                      header.recordId == name, header.recordType == type,
                      let storage = header.storageType, ["password", "photoVault", "secretNotes"].contains(storage),
                      record["storageType"] == nil || record["storageType"] as? String == storage else {
                    failures += 1
                    return
                }
                let ids = header.assetIdArray ?? []
                guard ids.count <= KakaAttachment.maxCount, ids.allSatisfy(Self.validFileID) else { failures += 1; return }
                for file in ids {
                    if parents[file] != nil {
                        ambiguous.insert(file)
                    } else {
                        guard parents.count < 100_000 else { throw KakaVaultError.tooLarge }
                        parents[file] = (type, storage)
                    }
                }
            }
            remainingTextBytes -= data.count
            // UIKit copied these dates into the local file after a successful
            // save. They can differ from the dates in the encrypted payload.
            records.append(.init(vault: type, id: name, data: data,
                                 createdAt: record.creationDate, modifiedAt: record.modificationDate))
        }

        // CKRecord.ID raises an Objective-C exception for invalid names.
        static func validFileID(_ id: String) -> Bool {
            !id.isEmpty && !id.hasPrefix("_") && id.utf8.count <= 255 && id.utf8.allSatisfy { (33...126).contains($0) }
        }

        // Leave rejected files absent. Conversion then rejects and counts
        // each incomplete parent once, even if multiple files are missing.
        mutating func addFile(_ result: Result<CKRecord, Error>?, id: CKRecord.ID) throws {
            let name = id.recordName
            guard let parent = parents[name], !ambiguous.contains(name), !images.contains(name),
                  let record = try checked(result, id: id, type: "password_file"),
                  let text = record["jsonData"] as? String,
                  let json = try? reader.decryptJSON(Data(text.utf8)),
                  let file = try? JSONDecoder().decode(FileHeader.self, from: json),
                  file.userID?.isEmpty != false || file.userID == owner,
                  file.recordId == name, file.fileType == 0,
                  // UIKit's readPassFileAsset reconstructed some files with
                  // only an ID and CKAsset, leaving both default enum values.
                  (file.recordType == parent.vault && file.storageType == parent.type) ||
                    (file.recordType == "recordType_password" && file.storageType == "password"),
                  let asset = record["assetModel"] as? CKAsset, let url = asset.fileURL, url.isFileURL,
                  let handle = try? FileHandle(forReadingFrom: url) else { return }
            defer { try? handle.close() }
            let limit = KakaAttachment.maxBytes + 28
            guard let bytes = try? handle.read(upToCount: limit + 1), bytes.count > 28, bytes.count <= limit,
                  (try? reader.decryptAttachment(bytes)) != nil else { return }
            guard bytes.count <= remainingImageBytes else { throw KakaVaultError.tooLarge }
            try images.insert(bytes, for: name)
            remainingImageBytes -= bytes.count
        }
    }
}
