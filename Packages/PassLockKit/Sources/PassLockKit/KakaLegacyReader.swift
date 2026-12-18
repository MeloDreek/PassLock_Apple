import CryptoKit
import Foundation
import SmartCodable

/// 2.7.0 的 JSON 是 Base64 文本，图片是 AES.GCM combined 原始字节。
public struct KakaLegacyReader {
    public enum KakaFailure: Error {
        case missingKey, invalidKeySize, invalidBase64, invalidRecord
    }

    private let key: SymmetricKey

    public init(keyData: Data) throws {
        guard keyData.count == 32 else { throw KakaFailure.invalidKeySize }
        key = SymmetricKey(data: keyData)
    }

    public func decryptAttachment(_ data: Data) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }

    public func decryptJSON(_ base64: Data) throws -> Data {
        guard let combined = Data(base64Encoded: base64) else { throw KakaFailure.invalidBase64 }
        return try decryptAttachment(combined)
    }

    /// 仅供旧版预检。迁移原文另存，避免默认值掩盖缺失字段。
    public func recordID(in base64: Data) throws -> String {
        let json = try decryptJSON(base64)
        guard let fields = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              let id = fields["recordId"] as? String, !id.isEmpty,
              let header = KakaLegacyHeader.deserialize(from: fields),
              header.recordId == id else { throw KakaFailure.invalidRecord }
        return id
    }
}

private struct KakaLegacyHeader: SmartDecodable {
    var recordId = ""
}
