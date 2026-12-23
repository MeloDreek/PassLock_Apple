import Foundation
import LocalAuthentication
import Security

protocol KakaAppLockStorage {
    func read() throws -> Data?
    func write(_ data: Data, creating: Bool) throws
    func remove() throws
}

/// Read-only compatibility with the previous v3 builds. The user initiates
/// migration explicitly. Never query another keychain on failure.
enum KakaLegacyLockKeychain {
    static func read() throws -> Data {
        let service = (Bundle.main.bundleIdentifier ?? "PassLock") + ".screen-lock.v3"
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "device",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        #if os(macOS) && !DEBUG
        query[kSecUseDataProtectionKeychain as String] = true
        #endif
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { throw KakaAppLockError.unavailable }
        return data
    }
}

protocol KakaAppLockAuthenticating: AnyObject {
    func authenticate(reason: String) async throws -> Data
    func cancel()
}

final class KakaAppLockPrompt: KakaAppLockAuthenticating {
    private let context = LAContext()

    static var biometry: KakaAppLock.Biometry {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .none }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        default: return .none
        }
    }

    func cancel() { context.invalidate() }

    func authenticate(reason: String) async throws -> Data {
        let policy = LAPolicy.deviceOwnerAuthenticationWithBiometrics
        context.localizedFallbackTitle = ""
        guard !reason.isEmpty, context.canEvaluatePolicy(policy, error: nil) else {
            throw KakaAppLockError.biometricsUnavailable
        }
        do {
            let success = try await withTaskCancellationHandler {
                try await context.evaluatePolicy(policy, localizedReason: reason)
            } onCancel: {
                self.cancel()
            }
            guard success else { throw KakaAppLockError.authenticationFailed }
        } catch let error as LAError {
            switch error.code {
            case .appCancel, .systemCancel, .userCancel, .userFallback, .invalidContext:
                throw KakaAppLockError.cancelled
            case .biometryLockout, .biometryNotAvailable, .biometryNotEnrolled:
                throw KakaAppLockError.biometricsUnavailable
            default:
                throw KakaAppLockError.authenticationFailed
            }
        } catch { throw KakaAppLockError.authenticationFailed }
        let enrollment: Data?
        if #available(iOS 18.0, macOS 15.0, *) {
            enrollment = context.domainState.biometry.stateHash
        } else {
            enrollment = context.evaluatedPolicyDomainState
        }
        guard let enrollment else { throw KakaAppLockError.biometricsUnavailable }
        return enrollment
    }
}
