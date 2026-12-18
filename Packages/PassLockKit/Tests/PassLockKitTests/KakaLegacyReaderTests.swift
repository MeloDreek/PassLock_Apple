import CryptoKit
import Foundation
import XCTest
@testable import PassLockKit

final class KakaLegacyReaderTests: XCTestCase {
    func testTextAndAttachment() throws {
        let secret = SymmetricKey(size: .bits256)
        let reader = try KakaLegacyReader(keyData: secret.withUnsafeBytes { Data($0) })
        let json = Data(#"{"recordId":"sample","extra":"保留原始数据"}"#.utf8)
        let combined = try XCTUnwrap(AES.GCM.seal(json, using: secret).combined)
        let encoded = combined.base64EncodedData()
        XCTAssertEqual(try reader.decryptJSON(encoded), json)
        XCTAssertEqual(try reader.recordID(in: encoded), "sample")
        XCTAssertEqual(try reader.decryptAttachment(combined), json)
        var corrupt = combined
        corrupt[corrupt.count - 1] ^= 1
        XCTAssertThrowsError(try reader.decryptAttachment(corrupt))
        XCTAssertThrowsError(try reader.decryptJSON(json))
        XCTAssertThrowsError(try KakaLegacyReader(keyData: Data()))
    }

    func testLocalUpgradeFixture() throws {
        guard let path = ProcessInfo.processInfo.environment["PASSLOCK_FIXTURES"] else {
            throw XCTSkip("Private 2.7.0 compatibility fixtures are optional.")
        }
        let root = URL(fileURLWithPath: path)
        let key = try Data(contentsOf: root.appendingPathComponent("Key/legacy-aes256.key"))
        let reader = try KakaLegacyReader(keyData: key)
        let local = root.appendingPathComponent("Fixtures/Local/recordType_password")
        let json = try Data(contentsOf: local.appendingPathComponent("sample-0-password.json"))
        XCTAssertEqual(try reader.recordID(in: json), "sample-0-password")
        let image = try Data(contentsOf: local.appendingPathComponent("password_file/sample-0-password-asset-0"))
        XCTAssertFalse(try reader.decryptAttachment(image).isEmpty)
    }
}
