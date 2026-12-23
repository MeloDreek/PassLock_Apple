import Foundation

/// Device-local app preferences, separate from every portable vault.
/// Only the pre-existing salted verification record is ever persisted here.
struct KakaAppLockDefaults: KakaAppLockStorage {
    static let recordKey = "PassLock.v3.appLock.record"
    private let defaults: UserDefaults
    private let marker: URL?
    private let readLegacy: () throws -> Data

    init(defaults: UserDefaults = .standard, support: URL? = nil,
         readLegacy: @escaping () throws -> Data = KakaLegacyLockKeychain.read) {
        self.defaults = defaults
        let root = support ?? (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
        marker = root?.appendingPathComponent("PassLock.AppLock.Enabled")
        self.readLegacy = readLegacy
    }

    // An empty marker belongs to the previous Keychain store. A versioned
    // marker prevents lost preferences from silently disabling an existing lock.
    private static let version = Data([1])

    private func markerData() throws -> Data? {
        guard let marker else { throw KakaAppLockError.unavailable }
        do { return try Data(contentsOf: marker) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        catch { throw KakaAppLockError.unavailable }
    }

    func read() throws -> Data? {
        if let stored = defaults.object(forKey: Self.recordKey) {
            guard let data = stored as? Data else { throw KakaAppLockError.unavailable }
            return data
        }
        guard let flag = try markerData() else { return nil }
        if flag.isEmpty { throw KakaAppLockError.migrationRequired }
        throw KakaAppLockError.unavailable
    }

    // This is the sole path to the old item. Never call it during launch.
    func migrate(validate: (Data) throws -> Void) throws {
        guard defaults.object(forKey: Self.recordKey) == nil,
              try markerData()?.isEmpty == true else { throw KakaAppLockError.unavailable }
        let data = try readLegacy()
        try validate(data)
        try install(data, migrating: true)
    }

    func write(_ data: Data, creating: Bool) throws {
        guard (try read() == nil) == creating else { throw KakaAppLockError.unavailable }
        if creating { try install(data, migrating: false) }
        else { defaults.set(data, forKey: Self.recordKey) }
    }

    private func install(_ data: Data, migrating: Bool) throws {
        guard let marker else { throw KakaAppLockError.unavailable }
        var staging = marker.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        let files = FileManager.default
        do {
            try Self.version.write(to: staging, options: .withoutOverwriting)
            defer { try? files.removeItem(at: staging) }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try staging.setResourceValues(values)
            if migrating {
                _ = try files.replaceItemAt(marker, withItemAt: staging, options: .usingNewMetadataOnly)
            } else {
                try files.moveItem(at: staging, to: marker)
            }
            defaults.set(data, forKey: Self.recordKey)
        } catch { throw KakaAppLockError.unavailable }
    }

    func remove() throws {
        guard let marker else { throw KakaAppLockError.unavailable }
        do { try FileManager.default.removeItem(at: marker) }
        catch CocoaError.fileNoSuchFile { /* The verifier still required authorization. */ }
        catch { throw KakaAppLockError.unavailable }
        defaults.removeObject(forKey: Self.recordKey)
    }
}
