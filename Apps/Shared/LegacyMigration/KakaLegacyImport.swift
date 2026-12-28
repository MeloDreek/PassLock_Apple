import Foundation
import PassLockKit

/// The only bridge between the old containers and the new library. Never open
/// the old singleton managers: their initializers can mutate local and cloud data.
struct KakaLegacyImport: Sendable {
    enum Failure: Error { case retry(Int), oldLock }
    private static let group = "group.sharepassword.PassLock"
    private static let lockKey = "PassLock_Screen_LockKey"
    private static let failuresKey = "PassLock.v3.legacy.failures"
    private static let retryKey = "PassLock.v3.legacy.retry"
    private let locks: [Data]
    private let key: Data
    private let reader: KakaLegacyReader
    let requiresPIN: Bool

    struct Review: Sendable {
        let migration: KakaLegacyMigration
        let preview: KakaLegacyMigration.Preview
        let account: String?
        fileprivate let preferences: Preferences
    }

    fileprivate struct Preferences: Equatable, Sendable {
        let locks: [Data]
        let profile: Data?
        let books: Data?
    }

    /// Only look for the presence of old directories or preferences on
    /// first launch. Never load a vault, initialize KVS or contact CloudKit.
    static var hasLocalHistory: Bool {
        let files = FileManager.default
        let groupURL = files.containerURL(forSecurityApplicationGroupIdentifier: group)
        let documents = files.urls(for: .documentDirectory, in: .userDomainMask).first
        for root in [groupURL, documents].compactMap({ $0 }) {
            for folder in KakaLegacySource.books + KakaLegacySource.auxiliary {
                if files.fileExists(atPath: root.appendingPathComponent(folder).path) { return true }
            }
        }
        return [UserDefaults(suiteName: group), .standard].contains {
            $0?.object(forKey: lockKey) != nil || $0?.object(forKey: "PassLockUserInfo_Key") != nil
        }
    }

    private static func preferences() throws -> Preferences {
        guard let shared = UserDefaults(suiteName: group) else { throw Failure.oldLock }
        let stores = [shared, .standard]
        func values(_ name: String) throws -> [Data] {
            try stores.compactMap { store in
                guard let value = store.object(forKey: name) else { return nil }
                guard let string = value as? String, !string.isEmpty else {
                    if name == lockKey { throw Failure.oldLock }
                    return nil
                }
                return Data(string.utf8)
            }
        }
        return try Preferences(locks: values(lockKey), profile: values("PassLockUserInfo_Key").first,
                               books: values("kICloud_PassBooksKey").first)
    }

    init() throws {
        key = try KakaVaultKey.load()
        reader = try KakaLegacyReader(keyData: key)
        locks = try Self.preferences().locks
        requiresPIN = try reader.verify(locks: locks, passcode: nil)
    }

    struct Authorization: Sendable {
        fileprivate let source: KakaLegacyImport

        func review(cloud: Bool) async throws -> Review {
            try await source.review(cloud: cloud)
        }
    }

    /// Serialize attempts across all windows and keep the delay across launches.
    @MainActor func authorize(_ pin: String) throws -> Authorization {
        guard try Self.preferences().locks == locks else { throw Failure.oldLock }
        guard requiresPIN else { return Authorization(source: self) }
        guard KakaLockSession.shared.enabled else { throw Failure.oldLock }
        let prefs = UserDefaults.standard
        let remaining = prefs.double(forKey: Self.retryKey) - Date().timeIntervalSince1970
        if remaining > 0 { throw Failure.retry(Int(min(remaining, 300).rounded(.up))) }
        do {
            _ = try reader.verify(locks: locks, passcode: pin)
        } catch KakaLegacyError.incorrectPasscode {
            let count = min(prefs.integer(forKey: Self.failuresKey), 12) + 1
            prefs.set(count, forKey: Self.failuresKey)
            if count >= 5 {
                let delay = min(300, 30 * (count - 4))
                prefs.set(Date().timeIntervalSince1970 + Double(delay), forKey: Self.retryKey)
                throw Failure.retry(delay)
            }
            throw KakaLegacyError.incorrectPasscode
        }
        prefs.removeObject(forKey: Self.failuresKey)
        prefs.removeObject(forKey: Self.retryKey)
        return Authorization(source: self)
    }

    private func review(cloud: Bool) async throws -> Review {
        let files = FileManager.default
        let prefs = try Self.preferences()
        guard prefs.locks == locks,
              let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let documents = files.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw KakaLegacyError.stale
        }
        #if os(iOS)
        let destination = documents
        #else
        let destination = support.appendingPathComponent("Vaults", isDirectory: true)
        #endif
        let migration = try KakaLegacyMigration(directory: destination,
            journalURL: support.appendingPathComponent("PassLockMigration/v1.receipts"), key: key)
        var sources: [KakaLegacySource] = []
        var remote: KakaLegacySource?
        if cloud { remote = try await KakaLegacyCloud().load(reader: reader) }
        let localOwner = try? reader.profileID(prefs.profile)
        // Sign-out can leave encrypted files behind after removing the
        // cached profile. Recover only files belonging to the verified account.
        let supplement = remote != nil && remote?.owner != localOwner
        if !cloud || supplement {
            let shared = files.containerURL(forSecurityApplicationGroupIdentifier: Self.group)
            guard shared != nil else { throw KakaLegacyError.unavailable }
            for root in [shared, documents].compactMap({ $0 }) where files.fileExists(atPath: root.path) {
                do {
                    sources.append(try KakaLegacyLocal.load(root: root, owner: localOwner ?? "",
                                                            books: supplement ? remote?.books : prefs.books))
                } catch is CancellationError { throw CancellationError() }
                catch {
                    sources.append(.init(owner: "", records: [], failures: 1))
                }
            }
            if !cloud && localOwner == nil {
                sources.append(.init(owner: "", records: [], failures: 1))
            }
        }
        let names = [
            "recordType_password": KakaL("我的", "My Vault"),
            "recordType_family": KakaL("家庭", "Family"),
            "recordType_company": KakaL("工作", "Work"),
            "recordType_other": KakaL("其他", "Other"),
            "password": KakaKind.login.title,
            "secretNotes": KakaKind.note.title,
            "photoVault": KakaKind.photos.title,
            "website": KakaL("网址", "Websites"),
            "CopiedPasswords": KakaL("复制过的密码", "Copied passwords")
        ]
        let preview = try migration.preview(local: sources, cloud: remote, names: names,
                                            recoverMatchingAccountOnly: supplement)
        try Task.checkCancellation()
        guard try Self.preferences() == prefs else { throw KakaLegacyError.stale }
        return Review(migration: migration, preview: preview, account: remote?.owner, preferences: prefs)
    }

    func commit(_ review: Review, selected: Set<Data>, excluding: [String]) async throws -> [String] {
        if let owner = review.account { try await KakaLegacyCloud().verify(owner: owner) }
        try Task.checkCancellation()
        guard try Self.preferences() == review.preferences else { throw KakaLegacyError.stale }
        return try review.migration.commit(review.preview, selecting: selected, excluding: excluding)
    }
}
