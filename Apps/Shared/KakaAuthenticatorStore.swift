import Foundation
import LocalAuthentication
import PassLockKit
import Security

/// The account list is device-wide within the host app. Neither the AutoFill
/// extension nor an exported vault should receive the second factor.
actor KakaAuthenticatorStore {
    static let shared = KakaAuthenticatorStore()
    static let changed = Notification.Name("PassLock.authenticator.changed")
    enum Failure: Error { case unavailable, duplicate, conflict }

    private func query(id: UUID? = nil) throws -> [String: Any] {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "KakaAuthenticatorAccessGroup") as? String,
              let bundleID = Bundle.main.bundleIdentifier, group.hasSuffix("." + bundleID),
              group.count > bundleID.count + 1 else { throw Failure.unavailable }
        // Explicitly target the application identifier. The default group is
        // shared with the credential provider in these targets.
        let context = LAContext()
        context.interactionNotAllowed = true
        var fields: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.SecretVault.www.authenticator.totp.v1",
            kSecAttrAccessGroup as String: group,
            kSecAttrSynchronizable as String: false,
            kSecUseDataProtectionKeychain as String: true,
            kSecUseAuthenticationContext as String: context
        ]
        if let id { fields[kSecAttrAccount as String] = id.uuidString }
        return fields
    }

    func accounts() throws -> [KakaTOTP] {
        var request = try query()
        request[kSecMatchLimit as String] = kSecMatchLimitAll
        request[kSecReturnData as String] = true
        request[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let rows = result as? [[String: Any]] else { throw Failure.unavailable }
        let decoder = PropertyListDecoder()
        return try rows.map { row -> KakaTOTP in
            guard let data = row[kSecValueData as String] as? Data,
                  let account = try? decoder.decode(KakaTOTP.self, from: data),
                  row[kSecAttrAccount as String] as? String == account.id.uuidString else { throw Failure.unavailable }
            return account
        }.sorted {
            if $0.issuer != $1.issuer { return $0.issuer.localizedStandardCompare($1.issuer) == .orderedAscending }
            return $0.account.localizedStandardCompare($1.account) == .orderedAscending
        }
    }

    func save(_ account: KakaTOTP, replacing previous: KakaTOTP?) throws {
        try Task.checkCancellation()
        let existing = try accounts()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(account)
        var fields = try query(id: account.id)
        let status: OSStatus
        if let previous {
            guard previous.id == account.id, existing.contains(previous), previous.hasSameSecret(as: account)
            else { throw Failure.conflict }
            status = SecItemUpdate(fields as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        } else {
            guard !existing.contains(where: { $0.hasSameSecret(as: account) }) else { throw Failure.duplicate }
            fields[kSecValueData as String] = data
            fields[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(fields as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure.unavailable }
    }

    func remove(_ account: KakaTOTP) throws {
        try Task.checkCancellation()
        guard try accounts().contains(account) else { throw Failure.conflict }
        let request = try query(id: account.id)
        guard SecItemDelete(request as CFDictionary) == errSecSuccess else { throw Failure.unavailable }
    }
}
