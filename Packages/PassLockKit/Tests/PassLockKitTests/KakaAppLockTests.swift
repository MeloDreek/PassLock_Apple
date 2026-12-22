import Foundation
import XCTest
@testable import PassLockKit

final class KakaAppLockTests: XCTestCase {
    func testLockDelayDefaultsAndPersistedChoices() {
        let initial = KakaLockDelay(storedSeconds: nil)
        XCTAssertEqual(initial, .fiveMinutes)
        XCTAssertEqual(initial.options.map(\.rawValue), [0, 300, 600, 1800, 3600, -1])
        for delay in KakaLockDelay.allCases {
            let restored = KakaLockDelay(storedSeconds: delay.rawValue)
            XCTAssertEqual(restored, delay)
            XCTAssertTrue(restored.options.contains(delay))
        }
        XCTAssertEqual(KakaLockDelay(storedSeconds: -2), .immediately)
    }

    func testLockDelayAfterBackgroundAndSleep() {
        XCTAssertTrue(KakaLockDelay.immediately.hasExpired(elapsed: 0, uptime: 0))
        for delay in KakaLockDelay.allCases where delay.rawValue > 0 {
            let limit = Double(delay.rawValue)
            XCTAssertFalse(delay.hasExpired(elapsed: limit - 0.1, uptime: limit - 0.1))
            XCTAssertTrue(delay.hasExpired(elapsed: limit, uptime: 1))
            XCTAssertTrue(delay.hasExpired(elapsed: 1, uptime: limit))
            XCTAssertTrue(delay.hasExpired(elapsed: -1, uptime: 1))
        }
        XCTAssertFalse(KakaLockDelay.never.hasExpired(elapsed: 86400, uptime: 86400))
        XCTAssertFalse(KakaLockDelay.never.hasExpired(elapsed: -1, uptime: 1))
    }

    private final class KakaMemory: KakaAppLockStorage {
        var data: Data?
        var unavailable = false

        func read() throws -> Data? {
            guard !unavailable else { throw KakaAppLockError.unavailable }
            return data
        }

        func write(_ data: Data, creating: Bool) throws {
            guard !unavailable, (self.data == nil) == creating else { throw KakaAppLockError.unavailable }
            self.data = data
        }

        func remove() throws { data = nil }
    }

    private final class KakaMockPrompt: KakaAppLockAuthenticating {
        var enrollment = Data([1])
        var onPrompt: (() async -> Void)?
        var cancelled = false
        func authenticate(reason: String) async throws -> Data {
            await onPrompt?()
            return enrollment
        }
        func cancel() { cancelled = true }
    }

    private func expect<T>(_ expected: KakaAppLockError, _ run: () async throws -> T) async {
        do { _ = try await run(); XCTFail("Operation unexpectedly succeeded") }
        catch { XCTAssertEqual(error as? KakaAppLockError, expected) }
    }

    func testPINSetupChangeAndDisableRequireAuthorization() async throws {
        let memory = KakaMemory()
        let sut = KakaAppLock(storage: memory)
        let status = try await sut.status()
        XCTAssertFalse(status.isEnabled)
        for pin in ["", "123", "12345", "abcdef", "１２３４５６"] {
            await expect(.invalidPIN) { try await sut.setup(pin: pin) }
        }
        let initial = try await sut.setup(pin: "012345")
        XCTAssertTrue(initial.isEnabled)
        XCTAssertEqual(initial.pinLength, 6)
        let original = try XCTUnwrap(memory.data)
        XCTAssertNil(original.range(of: Data("012345".utf8)))
        await expect(.locked) { try await sut.setup(pin: "482917") }
        await sut.lock()
        await expect(.locked) { try await sut.changePIN("4422") }
        await expect(.locked) { try await sut.disable() }
        await expect(.locked) { try await sut.setBiometrics(true, reason: "Test") }
        try await sut.unlock(pin: "012345")
        try await sut.changePIN("012345")
        XCTAssertNotEqual(original, memory.data)
        try await sut.changePIN("7755")
        let nextLaunch = KakaAppLock(storage: memory)
        await expect(.locked) { try await nextLaunch.disable() }
        await expect(.invalidPIN) { try await nextLaunch.unlock(pin: "012345") }
        try await nextLaunch.unlock(pin: "7755")
        let disabled = try await nextLaunch.disable()
        XCTAssertFalse(disabled.isEnabled)
        XCTAssertNil(memory.data)
    }

    func testCooldownPersistsAcrossLaunchesAndResetsAfterSuccess() async throws {
        let memory = KakaMemory()
        var time = Date(timeIntervalSince1970: 1_000_000)
        let sut = KakaAppLock(storage: memory, now: { time })
        try await sut.setup(pin: "123456")
        for _ in 0..<4 { await expect(.wrongPIN) { try await sut.unlock(pin: "654321") } }
        await expect(.throttled(30)) { try await sut.unlock(pin: "654321") }
        let relaunched = KakaAppLock(storage: memory, now: { time })
        time.addTimeInterval(10)
        await expect(.throttled(20)) { try await relaunched.unlock(pin: "123456") }
        time.addTimeInterval(20)
        await expect(.throttled(60)) { try await relaunched.unlock(pin: "654321") }
        time.addTimeInterval(60)
        let unlocked = try await relaunched.unlock(pin: "123456")
        XCTAssertEqual(unlocked.retryAfter, 0)
        await expect(.wrongPIN) { try await relaunched.unlock(pin: "654321") }
    }

    func testOnlyEnrolledBiometricsCanResetForgottenPIN() async throws {
        let prompt = KakaMockPrompt()
        let sut = KakaAppLock(storage: KakaMemory(), makePrompt: { prompt })
        try await sut.setup(pin: "025801")
        await expect(.biometricsUnavailable) { try await sut.unlockWithBiometrics(reason: "Test") }
        try await sut.setBiometrics(true, reason: "Test")
        await sut.lock()
        prompt.enrollment = Data([2])
        await expect(.biometricsChanged) { try await sut.unlockWithBiometrics(reason: "Test") }
        await expect(.locked) { try await sut.changePIN("614345") }
        prompt.enrollment = Data([1])
        try await sut.unlockWithBiometrics(reason: "Test")
        try await sut.changePIN("614345")
        await sut.lock()
        await expect(.wrongPIN) { try await sut.unlock(pin: "025801") }
        try await sut.unlock(pin: "614345")
        try await sut.setBiometrics(false, reason: "Test")
        await sut.lock()
        await expect(.biometricsUnavailable) { try await sut.unlockWithBiometrics(reason: "Test") }
    }

    func testLateBiometricResultCannotUnlockAfterBackgroundLock() async throws {
        let prompt = KakaMockPrompt()
        let sut = KakaAppLock(storage: KakaMemory(), makePrompt: { prompt })
        try await sut.setup(pin: "823104")
        try await sut.setBiometrics(true, reason: "Test")
        prompt.onPrompt = { await sut.lock() }
        await expect(.cancelled) { try await sut.unlockWithBiometrics(reason: "Test") }
        XCTAssertTrue(prompt.cancelled)
        await expect(.locked) { try await sut.disable() }
        prompt.onPrompt = nil
    }

    func testUnavailableOrCorruptKeychainCannotDisableLock() async throws {
        let memory = KakaMemory()
        let sut = KakaAppLock(storage: memory)
        memory.unavailable = true
        await expect(.unavailable) { try await sut.status() }
        memory.unavailable = false
        memory.data = Data("{}".utf8)
        await expect(.unavailable) { try await sut.status() }
        await expect(.unavailable) { try await sut.setup(pin: "430125") }
    }
}
