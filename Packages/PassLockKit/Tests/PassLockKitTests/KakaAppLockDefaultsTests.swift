import Foundation
import XCTest
@testable import PassLockKit

final class KakaAppLockDefaultsTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!
    private var marker: URL { root.appendingPathComponent("PassLock.AppLock.Enabled") }

    override func setUpWithError() throws {
        suite = "PassLock.tests." + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        defaults?.removePersistentDomain(forName: suite)
        if let root { try FileManager.default.removeItem(at: root) }
    }

    private func makeLock(legacy: @escaping () throws -> Data = {
        XCTFail("Unexpected keychain read")
        throw KakaAppLockError.unavailable
    }) -> KakaAppLock {
        KakaAppLock(storage: KakaAppLockDefaults(defaults: defaults, support: root, readLegacy: legacy))
    }

    private func expect<T>(_ error: KakaAppLockError, _ run: () async throws -> T) async {
        do { _ = try await run(); XCTFail("Operation unexpectedly succeeded") }
        catch let failure { XCTAssertEqual(failure as? KakaAppLockError, error) }
    }

    func testPreferencesSurviveRestartAndRequireAuthorization() async throws {
        let initial = makeLock()
        let fresh = try await initial.status()
        XCTAssertFalse(fresh.isEnabled)
        try await initial.setup(pin: "081357")
        let data = try XCTUnwrap(defaults.data(forKey: KakaAppLockDefaults.recordKey))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json["verifier"])
        XCTAssertNil(json["pin"])
        XCTAssertNil(data.range(of: Data("081357".utf8)))
        let restart = makeLock()
        await expect(.locked) { try await restart.disable() }
        await expect(.wrongPIN) { try await restart.unlock(pin: "000000") }
        try await restart.unlock(pin: "081357")
        try await restart.changePIN("657891")
        let changed = makeLock()
        await expect(.wrongPIN) { try await changed.unlock(pin: "081357") }
        try await changed.unlock(pin: "657891")
        try await changed.disable()
        XCTAssertNil(defaults.object(forKey: KakaAppLockDefaults.recordKey))
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
        let disabled = try await makeLock().status()
        XCTAssertFalse(disabled.isEnabled)
    }

    func testMigrationIsExplicitAndDoesNotUnlock() async throws {
        try await makeLock().setup(pin: "0315")
        let previous = try XCTUnwrap(defaults.data(forKey: KakaAppLockDefaults.recordKey))
        defaults.removeObject(forKey: KakaAppLockDefaults.recordKey)
        try Data().write(to: marker)
        var reads = 0
        let migration = makeLock { reads += 1; return previous }
        await expect(.migrationRequired) { try await migration.status() }
        await expect(.migrationRequired) { try await migration.setup(pin: "123456") }
        XCTAssertEqual(reads, 0)
        let state = try await migration.migrateLegacyLock()
        XCTAssertEqual(state.pinLength, 4)
        XCTAssertEqual(defaults.data(forKey: KakaAppLockDefaults.recordKey), previous)
        await expect(.locked) { try await migration.disable() }
        await expect(.unavailable) { try await migration.migrateLegacyLock() }
        XCTAssertEqual(reads, 1)
        let restart = makeLock()
        try await restart.unlock(pin: "0315")
        try await restart.disable()
        let disabled = try await makeLock().status()
        XCTAssertFalse(disabled.isEnabled)
    }

    func testDeniedOrMalformedMigrationStaysLocked() async throws {
        try Data().write(to: marker)
        let denied = makeLock { throw KakaAppLockError.unavailable }
        await expect(.unavailable) { try await denied.migrateLegacyLock() }
        let invalid = makeLock { Data("{}".utf8) }
        await expect(.unavailable) { try await invalid.migrateLegacyLock() }
        await expect(.migrationRequired) { try await makeLock().status() }
        XCTAssertNil(defaults.object(forKey: KakaAppLockDefaults.recordKey))
        XCTAssertTrue(try Data(contentsOf: marker).isEmpty)
    }

    func testLostOrCorruptPreferencesDoNotUnlock() async throws {
        try await makeLock().setup(pin: "054316")
        defaults.set("invalid", forKey: KakaAppLockDefaults.recordKey)
        await expect(.unavailable) { try await makeLock().status() }
        defaults.removeObject(forKey: KakaAppLockDefaults.recordKey)
        await expect(.unavailable) { try await makeLock().status() }
        await expect(.unavailable) { try await makeLock().migrateLegacyLock() }
    }
}
