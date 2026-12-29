import CryptoKit
import Foundation
import KakaAutoFillKit

/// A website keeps its identity when the user edits its URL or reorders rows.
public struct KakaWebsite: Identifiable, Codable, Equatable, Sendable {
    public internal(set) var id: UUID
    public var url: String
    public internal(set) var createdAt: Date
    public internal(set) var updatedAt: Date
    public internal(set) var createdAtIsEstimated: Bool

    public init(url: String) {
        id = UUID()
        self.url = url
        createdAt = Date()
        updatedAt = createdAt
        createdAtIsEstimated = false
    }

    /// Open only web addresses accepted by AutoFill, keeping the saved path and query.
    public var browserURL: URL? {
        let value = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = KakaFillHost.normalize(value) else { return nil }
        if host.contains(":"), !value.contains("[") {
            return URL(string: "https://[\(host)]")
        }
        let lower = value.lowercased()
        let absolute = lower.hasPrefix("https://") || lower.hasPrefix("http://") ? value : "https://" + value
        return URLComponents(string: absolute)?.url
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.url.utf8.elementsEqual(rhs.url.utf8) &&
            lhs.createdAt == rhs.createdAt && lhs.updatedAt == rhs.updatedAt &&
            lhs.createdAtIsEstimated == rhs.createdAtIsEstimated
    }

    /// Commit timestamps only on save. Typing, trimming and reordering must not reset them.
    func committed(previous: Self?, at now: Date) -> Self {
        var copy = self
        copy.createdAt = previous?.createdAt ?? now
        copy.createdAtIsEstimated = previous?.createdAtIsEstimated ?? false
        if let previous, previous.url.utf8.elementsEqual(url.utf8) {
            copy.updatedAt = previous.updatedAt
        } else {
            copy.updatedAt = now
        }
        return copy
    }
}

/// A password version is current until it is superseded or explicitly cleared.
/// Reusing an old password starts a new version with its own lifetime.
public struct KakaPassword: Identifiable, Codable, Equatable, Sendable {
    public internal(set) var id: UUID
    public let password: String
    public let createdAt: Date
    public let createdAtIsEstimated: Bool
    public internal(set) var replacedAt: Date?
    /// Optional device family recorded by the original password writer.
    public let sourceDevice: String?

    init(id: UUID = UUID(), password: String, createdAt: Date,
         createdAtIsEstimated: Bool = false, replacedAt: Date? = nil, sourceDevice: String? = nil) {
        self.id = id
        self.password = password
        self.createdAt = createdAt
        self.createdAtIsEstimated = createdAtIsEstimated
        self.replacedAt = replacedAt
        self.sourceDevice = sourceDevice
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.password.utf8.elementsEqual(rhs.password.utf8) &&
            lhs.createdAt == rhs.createdAt && lhs.replacedAt == rhs.replacedAt && lhs.sourceDevice == rhs.sourceDevice &&
            lhs.createdAtIsEstimated == rhs.createdAtIsEstimated
    }
}

/// Read-only migration from the original scalar fields and schema 2 URL array.
struct KakaLegacyCredentials: Decodable {
    private struct KakaLegacyRevision: Decodable {
        let id: UUID
        let password: String
        let replacedAt: Date
    }

    private let history: [KakaLegacyRevision]
    private let websites: [String]?

    func migrate(itemID: UUID, createdAt: Date, schema: Int,
                 values: inout [String: String]) throws -> ([KakaWebsite], [KakaPassword]) {
        let site = values.removeValue(forKey: KakaField.website.rawValue)
        let password = values.removeValue(forKey: KakaField.password.rawValue)
        if let websites {
            guard schema == 2, site == nil, websites.count > 1 else { throw KakaVaultError.invalidFile }
        }
        let single = site?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let urls = websites ?? (single.isEmpty ? [] : [single])
        let sites = urls.enumerated().map { index, url -> KakaWebsite in
            var record = KakaWebsite(url: url)
            record.id = Self.stableID(itemID, "website-\(index)")
            record.createdAt = createdAt
            record.updatedAt = createdAt
            record.createdAtIsEstimated = true
            return record
        }

        // The legacy history is newest first. There could have been a gap between
        // clearing a password and setting another one. Preserve only known end dates as exact.
        var versions: [KakaPassword] = []
        if let password, !password.isEmpty {
            let slot = history.first?.id.uuidString ?? "initial"
            versions.append(KakaPassword(id: Self.stableID(itemID, "password-\(slot)"),
                                         password: password, createdAt: history.first?.replacedAt ?? createdAt,
                                         createdAtIsEstimated: true))
        }
        for (index, old) in history.enumerated() {
            let start = index + 1 < history.count ? history[index + 1].replacedAt : createdAt
            versions.append(KakaPassword(id: old.id, password: old.password, createdAt: start,
                                         createdAtIsEstimated: true, replacedAt: old.replacedAt))
        }
        return (sites, versions)
    }

    // Both apps derive the same UUIDv8 on every read, without hashing any credential.
    private static func stableID(_ itemID: UUID, _ slot: String) -> UUID {
        let namespace = "PassLock/3/\(itemID.uuidString)/\(slot)"
        var bytes = Array(SHA256.hash(data: Data(namespace.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
