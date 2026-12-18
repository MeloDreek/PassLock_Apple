import Foundation
import PassLockKit

extension KakaLegacyReader {
    /// 仅在发起旧数据导入时调用。启动页与 AutoFill 均不读取密钥。
    static func localReader() throws -> KakaLegacyReader {
        #if DEBUG
        if let url = Bundle.main.url(forResource: "legacy-aes256", withExtension: "key") {
            return try KakaLegacyReader(keyData: Data(contentsOf: url))
        }
        #endif
        throw KakaFailure.missingKey
    }
}
