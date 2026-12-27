import SwiftUI
import PassLockKit
#if os(iOS)
import LocalAuthentication
#endif

/// The protection boundary is the application. All windows share one session.
/// Storage is device-local. Only the authorized session lives in memory.
@MainActor
final class KakaLockSession: ObservableObject {
    static let shared = KakaLockSession()

    enum Operation: Hashable { case unlock, change, disable, biometrics(Bool), delay(KakaLockDelay) }
    enum Screen: Hashable {
        case checking, unavailable, open, setup, verify(Operation), reset, offerBiometrics
        case migrate
    }

    @Published private(set) var screen: Screen = .checking
    @Published private(set) var enabled = false
    @Published private(set) var biometrics = false
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    @Published private(set) var length = 6
    @Published private(set) var delay: KakaLockDelay
    @Published private(set) var hidden = false
    @Published private(set) var biometricType = KakaAppLock.Biometry.none
    private static let preference = "PassLock.v3.lockDelay"
    private let service = KakaAppLock.shared
    private var leftAt: (uptime: TimeInterval, wall: Date)?
    private var expiry: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    private var generation = 0

    private init() {
        delay = KakaLockDelay(storedSeconds: UserDefaults.standard.object(forKey: Self.preference) as? Int)
    }

    #if os(iOS)
    // Sensor identity is only a presentation hint. It never grants access.
    private static let unlockIconType: KakaAppLock.Biometry = {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType == .touchID ? .touchID : .faceID
    }()
    #endif

    private var displayType: KakaAppLock.Biometry {
        #if os(iOS)
        if biometricType == .none { return Self.unlockIconType }
        #endif
        return biometricType
    }

    var method: String {
        switch displayType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .none: return KakaL("生物识别", "Biometrics")
        }
    }
    var symbol: String { displayType == .faceID ? "faceid" : "touchid" }

    func start() {
        guard screen == .checking || screen == .unavailable else { return }
        perform {
            let state = try await self.service.status()
            self.update(state)
            self.show(state.isEnabled ? .verify(.unlock) : .open)
        }
    }

    func migrate() {
        guard screen == .migrate else { return }
        perform {
            self.update(try await self.service.migrateLegacyLock())
            self.show(.verify(.unlock))
        }
    }

    func beginSetup() {
        guard !enabled, screen == .open else { return }
        show(.setup)
    }

    func request(_ action: Operation) {
        guard screen == .open else { return }
        guard enabled else { beginSetup(); return }
        if action == .unlock { lock(manual: true) }
        else { show(.verify(action)) }
    }

    func cancel() {
        guard !busy else { return }
        switch screen {
        case .setup, .offerBiometrics: show(.open)
        case .verify(.unlock), .checking, .unavailable, .open: break
        case .migrate: break
        case .verify: show(.open)
        case .reset: lock()
        }
    }

    func savePIN(_ value: String) {
        guard screen == .setup || screen == .reset else { return }
        let settingUp = screen == .setup
        perform {
            let state = settingUp ? try await self.service.setup(pin: value)
                                  : try await self.service.changePIN(value)
            self.update(state)
            self.show(!state.biometricsEnabled && self.biometricType != .none ? .offerBiometrics : .open)
        }
    }

    func verify(_ pin: String) {
        guard case .verify(let purpose) = screen else { return }
        perform {
            let state = try await self.service.unlock(pin: pin)
            try Task.checkCancellation()
            self.update(state)
            switch purpose {
            case .unlock: self.show(.open)
            case .change: self.show(.reset)
            case .disable:
                self.update(try await self.service.disable())
                self.show(.open)
            case .biometrics(let value): try await self.enroll(value)
            case .delay(let choice):
                self.delay = choice
                UserDefaults.standard.set(choice.rawValue, forKey: Self.preference)
                self.show(.open)
            }
        }
    }

    func useBiometrics(reset: Bool) {
        guard screen == .verify(.unlock), !busy, !hidden else { return }
        guard biometrics else {
            biometricType = KakaAppLock.biometry
            if biometricType == .none {
                handle(KakaAppLockError.biometricsUnavailable)
            } else {
                error = String(format: KakaL("请先用密码解锁，再到「安全与隐私」启用 %@。",
                                              "Enter your passcode, then turn on %@ in Security & Privacy."), method)
            }
            return
        }
        let reason = reset ? KakaL("验证身份后重设应用密码。", "Verify your identity to reset your passcode.")
                           : KakaL("验证身份以解锁应用。", "Verify your identity to unlock the app.")
        perform {
            let state = try await self.service.unlockWithBiometrics(reason: reason)
            try Task.checkCancellation()
            self.update(state)
            self.show(reset ? .reset : .open)
        }
    }

    func acceptBiometrics() {
        guard screen == .offerBiometrics else { return }
        perform { try await self.enroll(true) }
    }

    private func enroll(_ value: Bool) async throws {
        let reason = KakaL("验证身份以启用生物识别解锁。", "Verify your identity to enable biometric unlock.")
        update(try await service.setBiometrics(value, reason: reason))
        try Task.checkCancellation()
        show(.open)
    }

    private func update(_ state: KakaAppLock.State) {
        enabled = state.isEnabled
        biometrics = state.biometricsEnabled
        length = state.pinLength
        biometricType = KakaAppLock.biometry
    }

    private func show(_ next: Screen) {
        guard !Task.isCancelled else { return }
        error = nil
        screen = next
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        error = nil
        busy = true
        let token = generation
        operation = Task {
            defer {
                if self.generation == token {
                    self.busy = false
                    self.operation = nil
                    // A PIN may have been committed while the app was leaving.
                    // A biometric prompt itself can temporarily yield focus on Mac.
                    if self.hidden, self.enabled {
                        #if os(macOS)
                        Task {
                            try? await Task.sleep(nanoseconds: 350_000_000)
                            if self.hidden && self.enabled { self.lock() }
                        }
                        #else
                        self.lock()
                        #endif
                    }
                }
            }
            do { try await action() }
            catch {
                guard !Task.isCancelled, self.generation == token else { return }
                self.handle(error)
            }
        }
    }

    private func handle(_ failure: Error) {
        switch failure as? KakaAppLockError {
        case .migrationRequired:
            show(.migrate)
        case .wrongPIN, .invalidPIN:
            error = KakaL("密码不正确，请重试。", "Incorrect passcode. Try again.")
        case .throttled(let seconds):
            error = String(format: KakaL("尝试次数过多，请在 %lld 秒后重试。", "Too many attempts. Try again in %lld seconds."), Int64(seconds))
        case .biometricsChanged:
            error = KakaL("生物识别信息已变更。请用密码解锁，然后重新设置生物识别。", "Biometrics have changed. Enter your passcode and set up biometrics again.")
        case .biometricsUnavailable, .authenticationFailed:
            error = KakaL("无法使用生物识别，请输入密码。", "Biometrics unavailable. Use your passcode.")
        case .cancelled: break
        default:
            screen = .unavailable
            error = KakaL("暂时无法使用应用锁，请重试。", "App Lock is unavailable. Try again.")
        }
    }

    private func lock(manual: Bool = false) {
        KakaFillPublisher.shared.lock(manual: manual)
        generation += 1
        operation?.cancel()
        operation = nil
        busy = false
        screen = .verify(.unlock)
        error = nil
        Task { await service.lock() }
    }

    func leave() {
        guard leftAt == nil else { return }
        hidden = true
        leftAt = (ProcessInfo.processInfo.systemUptime, Date())
        guard enabled else { return }
        #if os(macOS)
        if busy { return } // Rechecked when the system prompt finishes.
        #endif
        // Never carry a partially authorized PIN change into another session.
        guard screen == .open, delay != .immediately else { lock(); return }
        guard delay != .never else { return }
        expiry = Task { [weak self, delay] in
            do { try await Task.sleep(nanoseconds: UInt64(delay.rawValue) * 1_000_000_000) }
            catch { return }
            if self?.leftAt != nil { self?.lock() }
        }
    }

    func resume() {
        expiry?.cancel()
        expiry = nil
        if let time = leftAt, enabled, !busy {
            let elapsed = Date().timeIntervalSince(time.wall)
            let uptime = ProcessInfo.processInfo.systemUptime - time.uptime
            if delay.hasExpired(elapsed: elapsed, uptime: uptime) { lock() }
        }
        leftAt = nil
        hidden = false
        biometricType = KakaAppLock.biometry
    }
}
