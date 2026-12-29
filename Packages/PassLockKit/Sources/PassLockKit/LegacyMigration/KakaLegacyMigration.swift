import CryptoKit
import Foundation

/// Import is snapshot-based. Input adapters have no destination URL, and preview
/// never writes a receipt or creates a vault. Only commit can publish a snapshot.
public struct KakaLegacyMigration: Sendable {
    public struct Row: Identifiable, Sendable {
        // The UI only receives display metadata. Rehydrate the selected
        // attachments from the encrypted snapshot one output batch at a time.
        public var title: String { metadata.title }
        public var kind: KakaKind { metadata.kind }
        public var historyCount: Int { metadata.history.count }
        public var attachmentCount: Int { files.count }
        public var updatedAt: Date { metadata.updatedAt }
        public let fromCloud: Bool
        fileprivate let metadata: KakaItem
        fileprivate let files: [Image]
        fileprivate let images: KakaLegacyImageBuffer
        fileprivate let byteCount: Int
        public let id: Data
        public fileprivate(set) var conflict: Bool

        func restored(using reader: KakaLegacyReader) throws -> KakaItem {
            var result = metadata
            result.attachments = try files.map { file in
                try Task.checkCancellation()
                let bytes = try reader.decryptAttachment(images.read(file.sourceID))
                guard Data(SHA256.hash(data: bytes)) == file.digest else { throw KakaLegacyError.stale }
                return KakaAttachment(id: file.id, name: file.name, data: bytes)
            }
            return result
        }
    }

    fileprivate struct Image: Encodable, Sendable {
        let sourceID: String
        let id: UUID
        let name: String
        let digest: Data
    }

    /// UIKit replaced item timestamps with server timestamps after sync.
    /// Preserve those dates in the output but compare the actual content,
    /// including ordered attachment digests and real password version times.
    private struct Content: Encodable {
        let id: UUID
        let kind: KakaKind
        let title: String?
        let favorite: Bool
        let account, note: String
        let websites: [String]
        let passwords: [String]
        let dates: [Date?]
        let files: [Image]

        init(_ item: KakaItem, files: [Image], fallback: Bool) {
            id = item.id
            kind = item.kind
            title = fallback ? nil : item.title
            favorite = item.favorite
            account = item.account
            note = item.note
            websites = item.websites.map(\.url)
            passwords = item.passwords.map(\.password)
            dates = item.passwords.map { $0.createdAtIsEstimated ? nil : $0.createdAt }
            self.files = files
        }
    }

    public struct Group: Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let rows: [Row]
        public let auxiliary: Bool
    }

    public struct Preview: Sendable {
        public let groups: [Group]
        public let imported: Int
        public let duplicates: Int
        public var skipped: Int { imported + duplicates }
        public let failures: Int
        fileprivate let revision: UUID?
    }

    private struct Candidate {
        let row: Row
        let section: UUID
        let name: String
        let auxiliary: Bool
    }

    // Journal only opaque identifiers. Each receipt is bound to a particular
    // output file, not its path. A rename or edit must not bring old items back.
    private struct Receipt: Codable, Hashable {
        let vault: UUID
        let item: UUID
        let fingerprint: Data
    }

    private struct Journal: Codable {
        var revision: UUID?
        var receipts = Set<Receipt>()
    }

    private static let lock = NSLock()
    private let key: Data
    private let directory: URL
    private let journalURL: URL

    public init(directory: URL, journalURL: URL, key: Data) throws {
        guard key.count == 32, directory.isFileURL, journalURL.isFileURL else { throw KakaLegacyError.unavailable }
        self.directory = directory
        self.journalURL = journalURL
        self.key = key
    }

    /// When both an App Group and Documents contain an item, check all
    /// versions before offering any of them. A conflict is always opt-in.
    public func preview(local: [KakaLegacySource], cloud: KakaLegacySource? = nil,
                        names: [String: String], recoverMatchingAccountOnly: Bool = false) throws -> Preview {
        let reader = try KakaLegacyReader(keyData: key)
        // A second Mac window must never observe the interval between
        // persisting a receipt and installing its corresponding archive.
        let journal: Journal = try {
            Self.lock.lock()
            defer { Self.lock.unlock() }
            return try currentJournal()
        }()
        let saved = Set(journal.receipts.map(\.fingerprint))
        let previous = Set(journal.receipts.map(\.item))
        var failures = 0, imported = 0, duplicates = 0
        var seen = Set<Data>()
        var candidates: [Candidate] = []
        var counts: [UUID: Int] = [:]
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        func collect(_ source: KakaLegacySource, remote: Bool) throws {
            failures += source.failures
            var titles = names
            if let data = source.books {
                if let json = try? reader.decryptJSON(data),
                   let books = try? JSONSerialization.jsonObject(with: json) as? [[String: Any]] {
                    for book in books {
                        if let vault = book["recordType"] as? String, KakaLegacySource.books.contains(vault),
                           let name = book["customName"] as? String, let valid = try? KakaVaultStore.displayName(name) {
                            titles[vault] = valid
                        }
                    }
                } else { failures += 1 }
            }
            var claimed = Set<String>()
            // Preflight references before opening attachments. Never borrow a
            // file referenced by two unrelated owners, even with identical IDs.
            var refs: [String: String] = [:]
            var ambiguous = Set<String>()
            for record in source.records where KakaLegacySource.books.contains(record.vault) {
                try Task.checkCancellation()
                guard let data = try? reader.decryptJSON(record.data),
                      let fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                for id in fields["assetIdArray"] as? [String] ?? [] {
                    let identity = record.vault + "/" + record.id
                    if let prior = refs[id], prior != identity { ambiguous.insert(id) }
                    refs[id] = identity
                }
            }
            for record in source.records {
                try Task.checkCancellation()
                do {
                    let clear = try reader.decryptJSON(record.data)
                    guard var fields = try JSONSerialization.jsonObject(with: clear) as? [String: Any],
                          let name = titles[record.vault], !record.id.isEmpty,
                          fields["userID"] == nil || fields["userID"] is String else {
                        throw KakaVaultError.invalidFile
                    }
                    let auxiliary = KakaLegacySource.auxiliary.contains(record.vault)
                    var owner = fields["userID"] as? String ?? ""
                    if !remote && recoverMatchingAccountOnly {
                        guard !auxiliary, !owner.isEmpty, owner == cloud?.owner else { continue }
                    }
                    if owner.isEmpty && (remote || auxiliary) { owner = source.owner }
                    guard owner.isEmpty || owner == source.owner || (!remote && owner == cloud?.owner) else {
                        throw KakaLegacyError.invalidIdentity
                    }
                    var item: KakaItem
                    var fallback = false
                    var fileIDs: [String] = []
                    if auxiliary {
                        // Only verified private CloudKit bookmarks have an
                        // authoritative server ID when the old payload lacks one.
                        if remote, record.vault == "website",
                           fields["recordWebId"] == nil || (fields["recordWebId"] as? String).map({ $0.count <= 8 }) == true {
                            fields["recordWebId"] = record.id
                        }
                        fallback = record.vault == "CopiedPasswords" || !["customTitle", "webName", "host"].contains {
                            (fields[$0] as? String)?.isEmpty == false
                        }
                        item = try Self.auxiliary(record, fields: fields, owner: owner, label: name)
                    } else {
                        guard fields["recordType"] as? String == record.vault,
                              fields["recordId"] as? String == record.id else { throw KakaVaultError.invalidItem }
                        fields["userID"] = owner
                        if let date = record.createdAt { fields["createDate"] = date.timeIntervalSince1970 }
                        if let date = record.modifiedAt { fields["modifyDate"] = date.timeIntervalSince1970 }
                        let storage = fields["storageType"] as? String ?? ""
                        if (fields["customTitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           let label = names[storage] {
                            let account = (fields["passwordModel"] as? [String: Any])?["accountName"] as? String
                            fallback = account?.isEmpty != false
                            fields["customTitle"] = fallback ? label : account
                        }
                        item = try KakaLegacyConversion.convert(fields) { id in
                            guard !ambiguous.contains(id), source.imageIDs.contains(id) else {
                                throw KakaVaultError.invalidItem
                            }
                            claimed.insert(id)
                            fileIDs.append(id)
                            return try reader.decryptAttachment(source.images.read(id))
                        }
                    }
                    let byteCount = item.attachments.reduce(0) { $0 + $1.data.count }
                    guard byteCount < KakaVaultArchive.maxBytes else { throw KakaVaultError.tooLarge }
                    let files = zip(fileIDs, item.attachments).map { sourceID, image in
                        Image(sourceID: sourceID, id: image.id, name: image.name,
                              digest: Data(SHA256.hash(data: image.data)))
                    }
                    item.attachments = []
                    let content = Content(item, files: files, fallback: fallback)
                    let fingerprint = Data(SHA256.hash(data: try encoder.encode(content)))
                    guard seen.insert(fingerprint).inserted else {
                        duplicates += 1
                        continue
                    }
                    guard !saved.contains(fingerprint) else {
                        imported += 1
                        continue
                    }
                    counts[item.id, default: 0] += 1
                    let recovered = !remote && recoverMatchingAccountOnly
                    let section = KakaLegacyConversion.stableID([owner, record.vault, recovered ? "recovery" : "section"])
                    let row = Row(fromCloud: remote, metadata: item, files: files, images: source.images,
                                  byteCount: byteCount, id: fingerprint, conflict: previous.contains(item.id))
                    candidates.append(Candidate(row: row, section: section, name: name, auxiliary: auxiliary || recovered))
                } catch is CancellationError { throw CancellationError() }
                catch { failures += 1 }
            }
            failures += source.imageIDs.subtracting(claimed).subtracting(refs.keys).count
        }

        if !recoverMatchingAccountOnly {
            for source in local { try collect(source, remote: false) }
        }
        if let cloud {
            guard !cloud.owner.isEmpty else { throw KakaLegacyError.invalidIdentity }
            try collect(cloud, remote: true)
            if recoverMatchingAccountOnly {
                for source in local { try collect(source, remote: false) }
            }
        }
        var groups: [Group] = []
        var sections = Set<UUID>()
        let grouped = Dictionary(grouping: candidates, by: \.section)
        for first in candidates where sections.insert(first.section).inserted {
            let rows = (grouped[first.section] ?? []).map { candidate in
                var row = candidate.row
                if counts[row.metadata.id, default: 0] > 1 { row.conflict = true }
                return row
            }
            groups.append(.init(id: first.section, name: first.name, rows: rows, auxiliary: first.auxiliary))
        }
        return Preview(groups: groups, imported: imported, duplicates: duplicates,
                       failures: failures, revision: journal.revision)
    }

    /// UIKit maintained bookmarks and copied generator values independently of
    /// vault logins. Offer separate, opt-in vaults, never suggested credentials.
    private static func auxiliary(_ record: KakaLegacyRecord, fields: [String: Any],
                                  owner: String, label: String) throws -> KakaItem {
        let website = record.vault == "website"
        guard fields[website ? "recordWebId" : "passwordID"] as? String == record.id else {
            throw KakaVaultError.invalidItem
        }
        let id = KakaLegacyConversion.stableID([owner, record.vault, record.id])
        let time = (fields[website ? "modifyTime" : "createTime"] as? NSNumber)?.doubleValue ?? 0
        let date = Date(timeIntervalSince1970: time)
        var versions: [KakaPassword] = []
        var urls: [KakaWebsite] = []
        var title = label
        if website {
            guard let url = [fields["websiteUrl"], fields["host"]].compactMap({ $0 as? String })
                .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }).first(where: { !$0.isEmpty }) else {
                throw KakaVaultError.invalidItem
            }
            var site = KakaWebsite(url: url)
            site.id = id
            site.createdAt = date
            site.updatedAt = date
            site.createdAtIsEstimated = true
            urls = [site]
            title = [fields["customTitle"], fields["webName"], fields["host"]]
                .compactMap { $0 as? String }.first { !$0.isEmpty } ?? label
        } else {
            guard let secret = fields["password"] as? String, !secret.isEmpty else {
                throw KakaVaultError.invalidItem
            }
            versions = [KakaPassword(id: id, password: secret, createdAt: date, createdAtIsEstimated: time == 0,
                                     sourceDevice: fields["deviceType"] as? String)]
        }
        return try KakaItem(importedID: id, kind: website ? .login : .password, title: title, note: "",
                            favorite: fields["isFavorite"] as? Bool ?? false, createdAt: date, updatedAt: date,
                            username: "", websites: urls, passwords: versions, attachments: [])
    }

    /// Publish each file atomically and read it back. A failure midway leaves
    /// earlier verified files intact. Retry reconciles the journal by vault ID.
    public func commit(_ preview: Preview, selecting selected: Set<Data>, excluding: [String] = []) throws -> [String] {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        var journal = try currentJournal()
        guard preview.revision == journal.revision, !selected.isEmpty,
              selected.isDisjoint(with: journal.receipts.map(\.fingerprint)),
              selected.isSubset(of: preview.groups.flatMap(\.rows).map(\.id)) else {
            throw KakaLegacyError.stale
        }
        let store = KakaVaultStore(directory: directory)
        var occupied = Set((try store.list() + excluding).map { $0.lowercased() })
        let reader = try KakaLegacyReader(keyData: key)
        var output: [String] = []
        func publish(_ rows: [Row], name: String) throws {
            guard !rows.isEmpty else { return }
            try Task.checkCancellation()
            let id = UUID()
            let document = try KakaVaultDocument(id: id, importedItems: rows.map { try $0.restored(using: reader) })
            let archive: KakaVaultArchive
            do { archive = try KakaVaultArchive.create(id: id, keyData: key).updating(document) }
            catch KakaVaultError.tooLarge where rows.count > 1 {
                let split = rows.count / 2
                try publish(Array(rows[..<split]), name: name)
                try publish(Array(rows[split...]), name: name)
                return
            }
            guard try KakaVaultArchive.open(archive.bytes, keyData: key).document == document else {
                throw KakaVaultError.invalidFile
            }
            var stem = name
            while stem.utf8.count > 230 { stem.removeLast() }
            if (try? KakaVaultStore.displayName(stem)) == nil { stem = String(id.uuidString.prefix(8)) }
            var target = stem
            var number = 1
            while occupied.contains(target.lowercased()) {
                number += 1
                target = stem + " \(number)"
            }
            // Write ahead so even a kill after installation cannot duplicate
            // items. Only receipts with an authenticated output count on retry.
            journal.revision = UUID()
            for row in rows {
                journal.receipts.insert(.init(vault: id, item: row.metadata.id, fingerprint: row.id))
            }
            try Task.checkCancellation()
            try save(journal)
            try Task.checkCancellation()
            let installed = try store.create(target, archive: archive)
            guard try store.exportData(for: installed) == archive.bytes else { throw KakaLegacyError.partial }
            occupied.insert(installed.lowercased())
            output.append(installed)
        }
        for group in preview.groups {
            var batch: [Row] = []
            var size = 0
            var ids = Set<UUID>()
            for row in group.rows where selected.contains(row.id) {
                let count = row.byteCount
                if ids.contains(row.metadata.id) || size + count > KakaVaultArchive.maxBytes / 2 {
                    try publish(batch, name: group.name)
                    batch = []
                    ids = []
                    size = 0
                }
                size += count
                ids.insert(row.metadata.id)
                batch.append(row)
            }
            try publish(batch, name: group.name)
        }
        return output
    }

    private func currentJournal() throws -> Journal {
        let sealed: Data
        do { sealed = try Data(contentsOf: journalURL) }
        catch CocoaError.fileReadNoSuchFile { return Journal() }
        let box = try AES.GCM.SealedBox(combined: sealed)
        let plain = try AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: Self.context)
        var journal = try PropertyListDecoder().decode(Journal.self, from: plain)
        let store = KakaVaultStore(directory: directory)
        var found = Set<UUID>()
        let wanted = Set(journal.receipts.map(\.vault))
        if FileManager.default.fileExists(atPath: directory.path) {
            for name in try store.list() where !found.isSuperset(of: wanted) {
                try Task.checkCancellation()
                if let data = try? store.exportData(for: name),
                   let archive = try? KakaVaultArchive.open(data, keyData: key), wanted.contains(archive.document.id) {
                    found.insert(archive.document.id)
                }
            }
        }
        journal.receipts = journal.receipts.filter { found.contains($0.vault) }
        return journal
    }

    private static let context = Data("PassLock.legacy-import-receipts/1".utf8)

    private func save(_ journal: Journal) throws {
        let plain = try PropertyListEncoder().encode(journal)
        guard let data = try AES.GCM.seal(plain, using: SymmetricKey(data: key), authenticating: Self.context).combined else {
            throw KakaLegacyError.unavailable
        }
        var parent = journalURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try parent.setResourceValues(flags)
        #if os(iOS)
        try data.write(to: journalURL, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: journalURL, options: .atomic)
        #endif
    }
}
