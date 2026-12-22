import Foundation
import LocalAuthentication
import Security

protocol KakaAppLockStorage {
    func read() throws -> Data?
    func write(_ data: Data, creating: Bool) throws
    func remove() throws
}

struct KakaAppLockKeychain: KakaAppLockStorage {
    private var query: [String: Any] {
        let service = (Bundle.main.bundleIdentifier ?? "PassLock") + ".screen-lock.v3"
        var attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "device"
        ]
        #if os(macOS) && !DEBUG
        attributes[kSecUseDataProtectionKeychain as String] = true
        #endif
        return attributes
    }

    // The local marker lets us distinguish a missing keychain entry from a
    // first launch. Like the ThisDeviceOnly item, it must stay out of backups.
    private func marker() throws -> URL {
        guard let root = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true)
        else { throw KakaAppLockError.unavailable }
        return root.appendingPathComponent("PassLock.AppLock.Enabled")
    }

    func read() throws -> Data? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let code = SecItemCopyMatching(request as CFDictionary, &result)
        if code == errSecItemNotFound {
            let url = try marker()
            do { _ = try FileManager.default.attributesOfItem(atPath: url.path) }
            catch CocoaError.fileReadNoSuchFile { return nil }
            catch { throw KakaAppLockError.unavailable }
            throw KakaAppLockError.unavailable
        }
        guard code == errSecSuccess, let data = result as? Data else { throw KakaAppLockError.unavailable }
        return data
    }

    func write(_ data: Data, creating: Bool) throws {
        if creating {
            var item = query
            item[kSecValueData as String] = data
            // Ad hoc macOS Debug builds only have the local login keychain.
            // Never retry a failed production request in another keychain.
            #if !os(macOS) || !DEBUG
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            #endif
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw KakaAppLockError.unavailable }
            do {
                var url = try marker()
                try Data().write(to: url, options: .atomic)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try url.setResourceValues(values)
            } catch {
                try? remove()
                throw KakaAppLockError.unavailable
            }
        } else {
            let updated = [kSecValueData as String: data]
            guard SecItemUpdate(query as CFDictionary, updated as CFDictionary) == errSecSuccess else {
                throw KakaAppLockError.unavailable
            }
        }
    }

    func remove() throws {
        let url = try marker()
        do { try FileManager.default.removeItem(at: url) }
        catch CocoaError.fileNoSuchFile { /* No marker to remove. */ }
        catch { throw KakaAppLockError.unavailable }
        guard SecItemDelete(query as CFDictionary) == errSecSuccess else { throw KakaAppLockError.unavailable }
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
