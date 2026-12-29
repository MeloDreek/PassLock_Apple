import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Only the host publishes. The extension checks the authorization epoch and reads after authentication.
public struct KakaFillStore: Sendable {
    private static let context = Data("PassLock.AutoFill/1".utf8)
    private static let fileName = "credentials.bin"
    private static let epochName = "authorization"
    private static let iconFile = "thumbnails.bin"
    private static let iconLimit = 1024 * 1024
    // Bound allocations when reading shared files in a memory-constrained extension.
    private static let maxBytes = 8 * 1024 * 1024
    private let directory: URL?
    private let keys: any KakaFillKeys

    public init() {
        directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.sharepassword.PassLock")?
            .appendingPathComponent("PassLock-AutoFill-v1", isDirectory: true)
        keys = KakaFillKeychain()
    }

    init(directory: URL, keys: any KakaFillKeys) {
        self.directory = directory
        self.keys = keys
    }

    public func read() throws -> KakaFillSnapshot? {
        guard let data = try readFile(Self.fileName, maxBytes: Self.maxBytes) else { return nil }
        // A concurrent revocation or replacement makes the old bytes unreadable.
        guard let key = try keys.read() else { return nil }
        _ = try authorizationID()
        let box = try AES.GCM.SealedBox(combined: data)
        let plaintext = try AES.GCM.open(box, using: key, authenticating: Self.context)
        return try PropertyListDecoder().decode(KakaFillSnapshot.self, from: plaintext)
    }

    /// Capture before starting authentication and compare again just before returning a credential.
    public func authorizationID() throws -> UUID {
        guard let data = try readFile(Self.epochName, maxBytes: 36), data.count == 36,
              let value = String(data: data, encoding: .ascii),
              let epoch = UUID(uuidString: value) else { throw KakaFillError.unavailable }
        return epoch
    }

    /// The epoch contains no secrets. It can change when the device locks, expiring an open picker
    /// while allowing a new, independently authenticated request after the device is unlocked.
    public func resetAuthorization() throws {
        let url = try prepareDirectory().appendingPathComponent(Self.epochName)
        let data = Data(UUID().uuidString.utf8)
        do {
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: url, options: .atomic)
            #endif
        } catch {
            unlink(url.path)
            throw error
        }
    }

    private func openDirectory() throws -> Int32? {
        guard let directory else { throw KakaFillError.unavailable }
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else {
            if errno == ENOENT { return nil }
            throw KakaFillError.unavailable
        }
        return fd
    }

    private func readFile(_ name: String, maxBytes: Int) throws -> Data? {
        guard let parent = try openDirectory() else { return nil }
        defer { close(parent) }
        let fd = openat(parent, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else {
            if errno == ENOENT { return nil }
            throw KakaFillError.unavailable
        }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var status = stat()
        guard fstat(fd, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              status.st_size > 0, status.st_size <= maxBytes,
              let data = try file.read(upToCount: Int(status.st_size) + 1),
              data.count == status.st_size else { throw KakaFillError.unavailable }

        return data
    }

    private func prepareDirectory() throws -> URL {
        guard var directory else { throw KakaFillError.unavailable }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let info = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink == false else { throw KakaFillError.unavailable }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    public func replace(_ snapshot: KakaFillSnapshot) throws {
        do {
            guard let directory else { throw KakaFillError.unavailable }
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let payload = try encoder.encode(snapshot)
            let key = SymmetricKey(size: .bits256)
            guard payload.count <= Self.maxBytes - 28,
                  let data = try AES.GCM.seal(payload, using: key, authenticating: Self.context).combined else {
                throw KakaFillError.unavailable
            }
            // Rotate first. A crash or interrupted write can never resurrect the previous publication.
            try keys.replace(key)
            try resetAuthorization()
            let url = directory.appendingPathComponent(Self.fileName)
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            #endif
        } catch {
            try? invalidate()
            throw error
        }
    }

    /// Optional, bounded thumbnails share the publication's key and lifetime. A
    /// cache miss or a corrupt image must never prevent a credential request.
    public func thumbnails(for generation: UUID) -> [String: Data] {
        guard let data = try? readFile(Self.iconFile, maxBytes: Self.iconLimit),
              let key = try? keys.read(), let box = try? AES.GCM.SealedBox(combined: data),
              let payload = try? AES.GCM.open(box, using: key, authenticating: Data(generation.uuidString.utf8)),
              let cache = try? PropertyListDecoder().decode(ThumbnailCache.self, from: payload),
              cache.expiry > Date() else { return [:] }
        return cache.images
    }

    private struct ThumbnailCache: Codable {
        let expiry: Date
        let images: [String: Data]
    }

    public func publishThumbnails(_ images: [String: Data], for generation: UUID) throws {
        guard !images.isEmpty, let key = try keys.read() else { return }
        let cache = ThumbnailCache(expiry: Date().addingTimeInterval(7 * 86400), images: images)
        let payload = try PropertyListEncoder().encode(cache)
        guard payload.count <= Self.iconLimit - 28,
              let data = try AES.GCM.seal(payload, using: key, authenticating: Data(generation.uuidString.utf8)).combined
        else { return }
        let url = try prepareDirectory().appendingPathComponent(Self.iconFile)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    public func clearThumbnails() {
        guard let parent = try? openDirectory() else { return }
        defer { close(parent) }
        unlinkat(parent, Self.iconFile, 0)
    }

    public func invalidate() throws {
        // Always attempt all three, even if one storage layer is temporarily unavailable.
        let revocation = Result { try keys.remove() }
        guard let parent = try openDirectory() else { return try revocation.get() }
        defer { close(parent) }
        let epochRemoved = unlinkat(parent, Self.epochName, 0) == 0 || errno == ENOENT
        let fileRemoved = unlinkat(parent, Self.fileName, 0) == 0 || errno == ENOENT
        unlinkat(parent, Self.iconFile, 0)
        guard fileRemoved, epochRemoved else { throw KakaFillError.unavailable }
        try revocation.get()
    }
}

private enum KakaFillError: Error { case unavailable }

protocol KakaFillKeys: Sendable {
    func read() throws -> SymmetricKey?
    func replace(_ key: SymmetricKey) throws
    func remove() throws
}

private struct KakaFillKeychain: KakaFillKeys {
    private func query() throws -> [String: Any] {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "KakaAutoFillAccessGroup") as? String,
              !group.isEmpty else { throw KakaFillError.unavailable }
        // The provider owns interactive authentication. The store must never prompt on its own.
        let context = LAContext()
        context.interactionNotAllowed = true
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecUseDataProtectionKeychain as String: true,
            kSecUseAuthenticationContext as String: context,
            kSecAttrService as String: "com.SecretVault.www.autofill.snapshot.v1",
            kSecAttrAccount as String: "local",
            kSecAttrAccessGroup as String: group,
            kSecAttrSynchronizable as String: false
        ]
    }

    func read() throws -> SymmetricKey? {
        var request = try query()
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data, data.count == 32 else {
            throw KakaFillError.unavailable
        }
        return SymmetricKey(data: data)
    }

    func replace(_ key: SymmetricKey) throws {
        let request = try query()
        let attributes: [String: Any] = [
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: key.withUnsafeBytes { Data($0) }
        ]
        let status = SecItemUpdate(request as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = request.merging(attributes) { _, new in new }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw KakaFillError.unavailable }
        } else if status != errSecSuccess {
            throw KakaFillError.unavailable
        }
    }

    func remove() throws {
        let status = SecItemDelete(try query() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KakaFillError.unavailable }
    }
}
