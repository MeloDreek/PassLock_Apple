import CommonCrypto
import CryptoKit
import Foundation
import Security

public enum KakaAppLockError: Error, Equatable, Sendable {
    case invalidPIN, wrongPIN, throttled(Int), locked
    case biometricsUnavailable, biometricsChanged, authenticationFailed, cancelled
    case unavailable
    case migrationRequired
}

/// Background timeout only. Cold starts and manual locks always require authentication.
public enum KakaLockDelay: Int, CaseIterable, Sendable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case tenMinutes = 600
    case fifteenMinutes = 900
    case thirtyMinutes = 1800
    case oneHour = 3600
    case never = -1

    public init(storedSeconds: Int?) {
        guard let seconds = storedSeconds else { self = .fiveMinutes; return }
        self = Self(rawValue: seconds) ?? .immediately
    }

    // Keep a previously chosen 1 or 15 minutes until the user picks a new value.
    public var options: [Self] {
        Self.allCases.filter { $0 == self || ($0 != .oneMinute && $0 != .fifteenMinutes) }
    }

    public func hasExpired(elapsed: TimeInterval, uptime: TimeInterval) -> Bool {
        // Uptime pauses during sleep. A clock rollback must not extend a grace period.
        self != .never && (elapsed < 0 || max(elapsed, uptime) >= Double(rawValue))
    }
}

/// One local application lock for all windows. Vault files never contain this PIN.
public actor KakaAppLock {
    public static let shared = KakaAppLock(storage: KakaAppLockDefaults())

    public func migrateLegacyLock() throws -> State {
        guard let local = storage as? KakaAppLockDefaults else { throw KakaAppLockError.unavailable }
        try local.migrate { _ = try Self.decode($0) }
        lock()
        return try status()
    }

    public enum Biometry: Equatable, Sendable { case faceID, touchID, none }
    public static var biometry: Biometry { KakaAppLockPrompt.biometry }

    public struct State: Equatable, Sendable {
        public let isEnabled: Bool
        public let pinLength: Int
        public let biometricsEnabled: Bool
        public let retryAfter: Int
    }

    private struct Record: Codable, Equatable {
        let version: Int
        let salt: Data
        let verifier: Data
        let pinLength: Int
        var enrollment: Data?
        var failures = 0
        var retryAt: Date?
    }

    private let storage: KakaAppLockStorage
    private let now: () -> Date
    private let makePrompt: () -> KakaAppLockAuthenticating
    private var prompt: KakaAppLockAuthenticating?
    private var authorizedSalt: Data?

    init(storage: KakaAppLockStorage, now: @escaping () -> Date = Date.init,
         makePrompt: @escaping () -> KakaAppLockAuthenticating = { KakaAppLockPrompt() }) {
        self.storage = storage
        self.now = now
        self.makePrompt = makePrompt
    }

    public func status() throws -> State {
        try state(read())
    }

    public func lock() {
        authorizedSalt = nil
        prompt?.cancel()
        prompt = nil
    }

    @discardableResult
    public func setup(pin: String) throws -> State {
        guard try read() == nil else { throw KakaAppLockError.locked }
        return try authorize(newRecord(pin), creating: true)
    }

    @discardableResult
    public func unlock(pin: String) throws -> State {
        var record = try current()
        let wait = state(record).retryAfter
        guard wait == 0 else { throw KakaAppLockError.throttled(wait) }
        guard pin.utf8.count == record.pinLength else { throw KakaAppLockError.invalidPIN }
        let key = try Self.derive(pin, salt: record.salt)
        guard HMAC<SHA256>.isValidAuthenticationCode(record.verifier, authenticating: Self.label, using: key) else {
            authorizedSalt = nil
            record.failures = min(record.failures + 1, 10)
            if record.failures >= 5 {
                let seconds = min(30 << (record.failures - 5), 900)
                record.retryAt = now().addingTimeInterval(Double(seconds))
                try write(record)
                throw KakaAppLockError.throttled(seconds)
            }
            try write(record)
            throw KakaAppLockError.wrongPIN
        }
        return try authorize(record)
    }

    /// A previously enrolled biometric can recover access even during PIN cooldown.
    @discardableResult
    public func unlockWithBiometrics(reason: String) async throws -> State {
        let record = try current()
        guard let enrolled = record.enrollment else { throw KakaAppLockError.biometricsUnavailable }
        let verified = try await authenticate(reason, for: record)
        guard enrolled == verified else { throw KakaAppLockError.biometricsChanged }
        return try authorize(record)
    }

    @discardableResult
    public func setBiometrics(_ enabled: Bool, reason: String) async throws -> State {
        var record = try current(authorized: true)
        record.enrollment = enabled ? try await authenticate(reason, for: record) : nil
        try write(record)
        return state(record)
    }

    @discardableResult
    public func changePIN(_ pin: String) throws -> State {
        let old = try current(authorized: true)
        var updated = try newRecord(pin)
        updated.enrollment = old.enrollment
        return try authorize(updated, replacing: true)
    }

    @discardableResult
    public func disable() throws -> State {
        _ = try current(authorized: true)
        try storage.remove()
        lock()
        return state(nil)
    }

    private func authenticate(_ reason: String, for record: Record) async throws -> Data {
        let pending = makePrompt()
        prompt = pending
        defer { if prompt === pending { prompt = nil } }
        let enrollment = try await pending.authenticate(reason: reason)
        // Account for a background lock, a cancelled view or a changed lock
        // record while the system dialog suspended this actor.
        guard prompt === pending, !Task.isCancelled, try read() == record else {
            throw KakaAppLockError.cancelled
        }
        guard !enrollment.isEmpty else { throw KakaAppLockError.biometricsUnavailable }
        return enrollment
    }

    private func authorize(_ record: Record, creating: Bool = false, replacing: Bool = false) throws -> State {
        var updated = record
        updated.failures = 0
        updated.retryAt = nil
        if creating || replacing || record.failures > 0 { try write(updated, creating: creating) }
        authorizedSalt = updated.salt
        return state(updated)
    }

    private func current(authorized: Bool = false) throws -> Record {
        guard prompt == nil, let record = try read(), !authorized || authorizedSalt == record.salt else {
            throw KakaAppLockError.locked
        }
        return record
    }

    private func read() throws -> Record? {
        guard let data = try storage.read() else { return nil }
        return try Self.decode(data)
    }

    private static func decode(_ data: Data) throws -> Record {
        guard let r = try? JSONDecoder().decode(Record.self, from: data),
              r.version == 1, r.salt.count == 16, r.verifier.count == 32,
              r.pinLength == 4 || r.pinLength == 6, r.enrollment?.isEmpty != true,
              (0...10).contains(r.failures), (r.failures >= 5) == (r.retryAt != nil)
        else { throw KakaAppLockError.unavailable }
        return r
    }

    private func write(_ record: Record, creating: Bool = false) throws {
        guard let data = try? JSONEncoder().encode(record) else { throw KakaAppLockError.unavailable }
        try storage.write(data, creating: creating)
    }

    private func state(_ record: Record?) -> State {
        let remaining = record?.retryAt?.timeIntervalSince(now()) ?? 0
        return State(isEnabled: record != nil, pinLength: record?.pinLength ?? 6,
                     biometricsEnabled: record?.enrollment != nil, retryAfter: Int(ceil(min(max(remaining, 0), 900))))
    }

    private static let label = Data("PassLock.AppLock.v1".utf8)

    private func newRecord(_ pin: String) throws -> Record {
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) == errSecSuccess else {
            throw KakaAppLockError.unavailable
        }
        let key = try Self.derive(pin, salt: Data(salt))
        let verifier = HMAC<SHA256>.authenticationCode(for: Self.label, using: key)
        return Record(version: 1, salt: Data(salt), verifier: Data(verifier), pinLength: pin.utf8.count)
    }

    // The v1 format fixes the PBKDF parameters and stores only a keyed verifier.
    private static func derive(_ pin: String, salt: Data) throws -> SymmetricKey {
        guard (pin.utf8.count == 4 || pin.utf8.count == 6), pin.utf8.allSatisfy({ (48...57).contains($0) })
        else { throw KakaAppLockError.invalidPIN }
        var key = [UInt8](repeating: 0, count: 32)
        defer { _ = key.withUnsafeMutableBytes { $0.initializeMemory(as: UInt8.self, repeating: 0) } }
        let result = pin.withCString { password in
            salt.withUnsafeBytes { bytes in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, pin.utf8.count,
                                     bytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &key, 32)
            }
        }
        guard result == kCCSuccess else { throw KakaAppLockError.unavailable }
        return SymmetricKey(data: key)
    }
}
