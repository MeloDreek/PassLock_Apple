import Foundation
import LocalAuthentication
import Security

/// One history for this installation, independent of vaults and AutoFill.
/// Only successful copies and explicit insertions into an editor reach this store.
public actor KakaGeneratorHistory {
    public static let shared = KakaGeneratorHistory(storage: Keychain())
    public static let changed = Notification.Name("PassLock.generatorHistory.changed")

    public enum Kind: Int, Codable, CaseIterable, Sendable {
        case random = 0, memorable = 1, pin = 2
    }

    public struct Entry: Identifiable, Codable, Sendable {
        public let id: UUID
        public let usedAt: Date
        public let kind: Kind
        public let value: String

        public var expiresAt: Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            return calendar.date(byAdding: .month, value: 1, to: usedAt) ?? usedAt
        }
    }

    protocol Storage: Sendable {
        func entry(id: UUID) throws -> Entry
        func deadlines() throws -> [(id: UUID, date: Date)]
        func save(_ entry: Entry, replacing: Bool) throws
        func delete(id: UUID?) throws
    }

    private let storage: any Storage
    private var expiryTask: Task<Void, Never>?

    init(storage: any Storage) {
        self.storage = storage
    }

    public func recent(at now: Date = Date()) throws -> [Entry] {
        try storage.deadlines()
            .filter { $0.date > now }
            .map { try storage.entry(id: $0.id) }
            .filter { $0.expiresAt > now }
            .sorted { $0.usedAt > $1.usedAt }
    }

    public func record(_ value: String, kind: Kind, at now: Date = Date()) throws {
        guard !value.isEmpty else { return }
        let live = try recent(at: now)
        let previous = live.first { $0.value.utf8.elementsEqual(value.utf8) }
        let entry = Entry(id: previous?.id ?? UUID(), usedAt: now, kind: kind, value: value)
        try storage.save(entry, replacing: previous != nil)
        notify()
        try purgeExpired(at: now)
    }

    public func clear() throws {
        try storage.delete(id: nil)
        expiryTask?.cancel()
        expiryTask = nil
        notify()
    }

    private func notify() {
        Task { @MainActor in NotificationCenter.default.post(name: Self.changed, object: nil) }
    }

    /// On launch or resume, read only expiry metadata, even when App Lock is on.
    public func purgeExpired(at now: Date = Date()) throws {
        let deadlines = try storage.deadlines()
        let expired = deadlines.filter { $0.date <= now }
        for item in expired { try storage.delete(id: item.id) }
        if !expired.isEmpty { notify() }
        expiryTask?.cancel()
        guard let next = deadlines.map(\.date).filter({ $0 > now }).min() else { expiryTask = nil; return }
        // The task retains a deadline, never passwords or decrypted snapshots.
        expiryTask = Task { [weak self] in
            let interval = min(next.timeIntervalSince(now), 32 * 86400)
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            guard !Task.isCancelled else { return }
            try? await self?.purgeExpired()
        }
    }

    private struct Keychain: Storage {
        enum Failure: Error { case unavailable }

        private func query(id: UUID? = nil) throws -> [String: Any] {
            // Use the host's application identifier explicitly. The default
            // keychain group is also accessible from the credential provider.
            guard let group = Bundle.main.object(forInfoDictionaryKey: "KakaAuthenticatorAccessGroup") as? String,
                  let bundle = Bundle.main.bundleIdentifier, group.hasSuffix("." + bundle),
                  group.count > bundle.count + 1 else { throw Failure.unavailable }
            let context = LAContext()
            context.interactionNotAllowed = true
            var request: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: bundle + ".generator.history.v1",
                kSecAttrAccessGroup as String: group,
                kSecAttrSynchronizable as String: false,
                kSecUseDataProtectionKeychain as String: true,
                kSecUseAuthenticationContext as String: context
            ]
            if let id { request[kSecAttrAccount as String] = id.uuidString }
            return request
        }

        func deadlines() throws -> [(id: UUID, date: Date)] {
            var request = try query()
            request[kSecMatchLimit as String] = kSecMatchLimitAll
            request[kSecReturnAttributes as String] = true
            var result: CFTypeRef?
            let status = SecItemCopyMatching(request as CFDictionary, &result)
            if status == errSecItemNotFound { return [] }
            guard status == errSecSuccess, let rows = result as? [[String: Any]] else { throw Failure.unavailable }
            return try rows.map { row in
                guard let account = row[kSecAttrAccount as String] as? String,
                      let id = UUID(uuidString: account),
                      let data = row[kSecAttrGeneric as String] as? Data,
                      let seconds = Double(String(decoding: data, as: UTF8.self)), seconds.isFinite
                else { throw Failure.unavailable }
                return (id, Date(timeIntervalSinceReferenceDate: seconds))
            }
        }

        func entry(id: UUID) throws -> Entry {
            var request = try query(id: id)
            request[kSecReturnData as String] = true
            var result: CFTypeRef?
            let status = SecItemCopyMatching(request as CFDictionary, &result)
            guard status == errSecSuccess, let data = result as? Data,
                  let entry = try? PropertyListDecoder().decode(Entry.self, from: data),
                  entry.id == id else { throw Failure.unavailable }
            return entry
        }

        func save(_ entry: Entry, replacing: Bool) throws {
            var request = try query(id: entry.id)
            let attributes = [
                kSecValueData as String: try PropertyListEncoder().encode(entry),
                kSecAttrGeneric as String: Data(String(entry.expiresAt.timeIntervalSinceReferenceDate).utf8)
            ]
            let status: OSStatus
            if replacing {
                status = SecItemUpdate(request as CFDictionary, attributes as CFDictionary)
            } else {
                request.merge(attributes) { _, new in new }
                request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                status = SecItemAdd(request as CFDictionary, nil)
            }
            guard status == errSecSuccess else { throw Failure.unavailable }
        }

        func delete(id: UUID?) throws {
            let request = try query(id: id)
            let status = SecItemDelete(request as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.unavailable }
        }
    }
}
