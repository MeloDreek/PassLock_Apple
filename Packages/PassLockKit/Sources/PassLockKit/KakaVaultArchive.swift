import CryptoKit
import Foundation

/// Each snapshot retains the bytes that were opened for conflict detection.
/// The shared application key is never serialized into the document.
public struct KakaVaultArchive: Sendable {
    public static let maxBytes = 64 * 1024 * 1024
    private static let magic = Data("PassLock.Vault/1\n".utf8)
    static let headerSize = magic.count + 16 + 4
    public let document: KakaVaultDocument
    public let bytes: Data
    private let key: SymmetricKey

    public static func emptyID(in data: Data) -> UUID? {
        let marker = KakaVaultStore.marker
        guard data.count == marker.count + 36, data.starts(with: marker),
              let raw = String(data: data.dropFirst(marker.count), encoding: .utf8),
              let id = UUID(uuidString: raw), id.uuidString == raw else { return nil }
        return id
    }

    /// Structural validation for listing files. Trust no content until GCM has verified it.
    static func validateHeader(_ data: Data, size: Int) throws {
        guard data.count >= headerSize, size > headerSize + 28, size <= maxBytes, data.starts(with: magic) else {
            throw KakaVaultError.invalidFile
        }
        let length = data.prefix(headerSize).suffix(4).reduce(0) { ($0 << 8) | Int($1) }
        guard length == size - headerSize else { throw KakaVaultError.invalidFile }
    }

    func matchesIdentity(of data: Data) -> Bool {
        if let id = Self.emptyID(in: data) { return id == document.id }
        let length = Self.headerSize - 4
        return data.prefix(length) == bytes.prefix(length)
    }

    public static func create(id: UUID = UUID(), keyData: Data) throws -> Self {
        let header = magic + withUnsafeBytes(of: id.uuid) { Data($0) }
        return try seal(KakaVaultDocument(id: id), header: header, key: key(for: keyData))
    }

    public static func open(_ data: Data, keyData: Data) throws -> Self {
        try validateHeader(data, size: data.count)
        let header = Data(data.prefix(headerSize))
        let key = try key(for: keyData)
        let clear: Data
        do {
            let box = try AES.GCM.SealedBox(combined: data.dropFirst(headerSize))
            clear = try AES.GCM.open(box, using: key, authenticating: header)
        } catch { throw KakaVaultError.authentication }
        do {
            let vault = try PropertyListDecoder().decode(KakaVaultDocument.self, from: clear)
            guard withUnsafeBytes(of: vault.id.uuid, { Data($0) }) == header.dropLast(4).suffix(16) else {
                throw KakaVaultError.invalidFile
            }
            try vault.validate()
            return Self(document: vault, bytes: data, key: key)
        } catch { throw KakaVaultError.invalidFile }
    }

    public func updating(_ next: KakaVaultDocument) throws -> Self {
        guard next.id == document.id else { throw KakaVaultError.conflict }
        return try Self.seal(next, header: Data(bytes.prefix(Self.headerSize - 4)), key: key)
    }

    private static func seal(_ document: KakaVaultDocument, header prefix: Data, key: SymmetricKey) throws -> Self {
        try document.validate()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let clear = try encoder.encode(document)
        guard clear.count <= maxBytes - headerSize - 28 else { throw KakaVaultError.tooLarge }
        var size = UInt32(clear.count + 28).bigEndian
        let header = prefix + withUnsafeBytes(of: &size) { Data($0) }
        // CryptoKit generates a new 96-bit nonce for every seal.
        guard let combined = try AES.GCM.seal(clear, using: key, authenticating: header).combined else {
            throw KakaVaultError.unavailable
        }
        return Self(document: document, bytes: header + combined, key: key)
    }

    private static func key(for keyData: Data) throws -> SymmetricKey {
        guard keyData.count == 32 else { throw KakaVaultError.authentication }
        return SymmetricKey(data: keyData)
    }
}
