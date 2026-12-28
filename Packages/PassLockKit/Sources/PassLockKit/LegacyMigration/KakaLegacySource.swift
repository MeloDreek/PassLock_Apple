import Foundation
import Darwin

/// Only the host knows how to reach the old containers. Adapters return encrypted
/// payloads and never run the UIKit sync, cleanup or default-creation code.
public struct KakaLegacyRecord: Sendable {
    public let vault: String
    public let id: String
    public let data: Data

    let createdAt: Date?
    let modifiedAt: Date?

    public init(vault: String, id: String, data: Data, createdAt: Date? = nil, modifiedAt: Date? = nil) {
        self.vault = vault
        self.id = id
        self.data = data
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }
}

public struct KakaLegacySource: Sendable {
    public static let books = ["recordType_password", "recordType_family", "recordType_company", "recordType_other"]
    public static let auxiliary = ["website", "CopiedPasswords"]
    public let owner: String
    public let books: Data?
    public let records: [KakaLegacyRecord]
    let images: KakaLegacyImageBuffer
    public let imageIDs: Set<String>
    public let failures: Int

    public init(owner: String, books: Data? = nil, records: [KakaLegacyRecord],
                images: KakaLegacyImageBuffer = KakaLegacyImageBuffer(),
                excluding: Set<String> = [], failures: Int = 0) {
        self.owner = owner
        self.books = books
        self.records = records
        self.images = images
        self.imageIDs = images.ids.subtracting(excluding)
        self.failures = failures
    }
}

public enum KakaLegacyError: Error, Equatable {
    case incorrectPasscode, invalidLock, invalidIdentity, unavailable, stale, partial
}

public extension KakaLegacyReader {
    /// Check *every* existing copy of the lock. A malformed flag must never
    /// behave like a disabled lock. No PIN or reversible PIN leaves this check.
    func verify(locks: [Data], passcode: String?) throws -> Bool {
        var required = false
        for data in locks {
            guard let json = try? decryptJSON(data),
                  let lock = try? JSONDecoder().decode(Lock.self, from: json) else {
                throw KakaLegacyError.invalidLock
            }
            guard lock.isPasswordEnble else { continue }
            guard let code = lock.password, [4, 6].contains(code.utf8.count),
                  code.utf8.allSatisfy({ (48...57).contains($0) }) else { throw KakaLegacyError.invalidLock }
            required = true
            if let passcode, !passcode.utf8.elementsEqual(code.utf8) { throw KakaLegacyError.incorrectPasscode }
        }
        return required
    }

    func profileID(_ profile: Data?) throws -> String {
        guard let profile else { return "" }
        guard let json = try? decryptJSON(profile),
              let value = try? JSONDecoder().decode(Profile.self, from: json) else {
            throw KakaLegacyError.invalidIdentity
        }
        return value.userID
    }

    private struct Lock: Decodable { let isPasswordEnble: Bool; let password: String? }
    private struct Profile: Decodable { let userID: String }
}

public enum KakaLegacyLocal {
    /// Read one sandbox at a time. Do not resolve identifiers from decrypted
    /// JSON into paths or follow links planted in shared Documents.
    public static func load(root: URL, owner: String, books: Data? = nil) throws -> KakaLegacySource {
        let base = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard base >= 0 else { throw KakaLegacyError.unavailable }
        defer { close(base) }
        var records: [KakaLegacyRecord] = []
        var failures = 0
        let images = KakaLegacyImageBuffer()
        var known = Set<String>()
        var imageBudget = 2 * 1024 * 1024 * 1024
        var ambiguous = Set<String>()
        var remaining = 128 * 1024 * 1024
        func scan(_ fd: Int32, path: URL, vault: String, photos: Bool) throws {
            for name in try FileManager.default.contentsOfDirectory(atPath: path.path).sorted() {
                try Task.checkCancellation()
                guard !name.hasPrefix("."), name != "password_file" else { continue }
                guard photos || vault == "website" || name.hasSuffix(".json") else { failures += 1; continue }
                do {
                    let limit = photos ? KakaAttachment.maxBytes + 28 : 4 * 1024 * 1024
                    let data = try read(fd, name, limit: limit)
                    if photos {
                        if known.insert(name).inserted {
                            guard data.count <= imageBudget else { throw KakaVaultError.tooLarge }
                            try images.insert(data, for: name)
                            imageBudget -= data.count
                        } else if try images.read(name) != data {
                            ambiguous.insert(name)
                            failures += 1
                        }
                    } else {
                        guard data.count <= remaining else { throw KakaVaultError.tooLarge }
                        remaining -= data.count
                        let id = vault == "website" ? name : String(name.dropLast(5))
                        records.append(.init(vault: vault, id: id, data: data))
                    }
                } catch KakaVaultError.tooLarge { throw KakaVaultError.tooLarge }
                catch { failures += 1 }
            }
        }
        for vault in KakaLegacySource.books + KakaLegacySource.auxiliary {
            let dir = openat(base, vault, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            guard dir >= 0 else {
                if errno != ENOENT { failures += 1 }
                continue
            }
            defer { close(dir) }
            let path = root.appendingPathComponent(vault)
            try scan(dir, path: path, vault: vault, photos: false)
            let photos = openat(dir, "password_file", O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            guard photos >= 0 else {
                if errno != ENOENT { failures += 1 }
                continue
            }
            defer { close(photos) }
            try scan(photos, path: path.appendingPathComponent("password_file"), vault: vault, photos: true)
        }
        return KakaLegacySource(owner: owner, books: books, records: records, images: images,
                                excluding: ambiguous, failures: failures)
    }

    private static func read(_ dir: Int32, _ name: String, limit: Int) throws -> Data {
        let fd = openat(dir, name, O_RDONLY | O_NONBLOCK | O_NOFOLLOW)
        guard fd >= 0 else { throw KakaLegacyError.unavailable }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_size <= limit else { throw KakaVaultError.invalidFile }
        let length = Int(info.st_size)
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        guard let data = try handle.read(upToCount: length + 1), data.count == length else {
            throw KakaVaultError.invalidFile
        }
        return data
    }
}
