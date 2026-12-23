import Foundation
import PassLockKit

/// Shared by the two host apps. No fallback or device-specific replacement.
enum KakaVaultKey {
    static func load() throws -> Data {
        guard let url = Bundle.main.url(forResource: "legacy-aes256", withExtension: "key"),
              let data = try? Data(contentsOf: url), data.count == 32 else {
            throw KakaVaultError.authentication
        }
        return data
    }
}

extension KakaLegacyReader {
    static func localReader() throws -> KakaLegacyReader {
        try KakaLegacyReader(keyData: KakaVaultKey.load())
    }
}
