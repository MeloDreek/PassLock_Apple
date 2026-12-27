import CryptoKit
import Foundation

public struct KakaFillEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let username: String
    public let password: String
    public let hosts: [String]

    public init(id: UUID, title: String, username: String, password: String, hosts: [String]) {
        self.id = id
        self.title = title
        self.username = username
        self.password = password
        self.hosts = hosts
    }

    // A change in Unicode representation can change a credential's bytes.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.hosts == rhs.hosts &&
            lhs.username.utf8.elementsEqual(rhs.username.utf8) && lhs.password.utf8.elementsEqual(rhs.password.utf8)
    }
}

public struct KakaFillSnapshot: Codable, Equatable, Sendable {
    public let generation: UUID
    public let vaultID: UUID
    public let entries: [KakaFillEntry]

    public init(generation: UUID = UUID(), vaultID: UUID, entries: [KakaFillEntry]) {
        self.generation = generation
        self.vaultID = vaultID
        self.entries = entries
    }

    /// Opaque and scoped to one published version of one login at one host.
    public func recordIdentifier(for entry: KakaFillEntry, host: String) -> String {
        let record = "\(generation.uuidString)/\(vaultID.uuidString)/\(entry.id.uuidString)/\(host)"
        return Data(SHA256.hash(data: Data(record.utf8))).base64EncodedString()
    }

    public func resolve(recordIdentifier: String, username: String, host: String) -> KakaFillEntry? {
        guard let domain = KakaFillHost.normalize(host) else { return nil }
        return entries.first { entry in
            entry.username.utf8.elementsEqual(username.utf8) && entry.hosts.contains(domain) &&
                self.recordIdentifier(for: entry, host: domain) == recordIdentifier
        }
    }
}
