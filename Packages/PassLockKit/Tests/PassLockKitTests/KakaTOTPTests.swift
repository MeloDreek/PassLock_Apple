import Foundation
import PassLockKit
import XCTest

final class KakaTOTPTests: XCTestCase {
    private let sample = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"

    func testRFC6238AppendixB() throws {
        // Public test inputs from RFC 6238 Appendix B, with the 20, 32 and 64 byte seeds.
        let seeds: [(KakaTOTP.Algorithm, String)] = [
            (.sha1, sample),
            (.sha256, sample + "GEZDGNBVGY3TQOJQGEZA"),
            (.sha512, sample + sample + sample + "GEZDGNA")
        ]
        let examples: [(TimeInterval, [String])] = [
            (59, ["94287082", "46119246", "90693936"]),
            (1_111_111_109, ["07081804", "68084774", "25091201"]),
            (1_111_111_111, ["14050471", "67062674", "99943326"]),
            (1_234_567_890, ["89005924", "91819424", "93441116"]),
            (2_000_000_000, ["69279037", "90698825", "38618901"]),
            (20_000_000_000, ["65353130", "77737706", "47863826"])
        ]
        for (index, seed) in seeds.enumerated() {
            let token = try KakaTOTP(issuer: "", account: "Test", secret: seed.1, algorithm: seed.0, digits: 8)
            for (time, expected) in examples {
                XCTAssertEqual(token.code(at: Date(timeIntervalSince1970: time)), expected[index])
            }
        }
    }

    func testPeriodsChangeExactlyAtBoundary() throws {
        for period in [15, 30, 45, 60, 90] {
            let token = try KakaTOTP(issuer: "", account: "Test", secret: sample, period: period)
            let start = Date(timeIntervalSince1970: Double(period))
            let last = start.addingTimeInterval(Double(period) - 0.01)
            let next = start.addingTimeInterval(Double(period))
            XCTAssertEqual(token.code(at: start), "287082")
            XCTAssertEqual(token.code(at: last), "287082")
            XCTAssertEqual(token.code(at: next), "359152")
            XCTAssertEqual(token.remaining(at: start), period)
            XCTAssertEqual(token.remaining(at: last), 1)
            XCTAssertEqual(token.remaining(at: next), period)
        }
    }

    func testSetupURIAndManualEntryMatch() throws {
        let text = "otpauth://totp/Example%20Co%3A%20test+alias%40example.com?secret=\(sample)"
        let parsed = try KakaTOTP(uri: text + "&issuer=Example%20Co&algorithm=sha-256&digits=8&period=45")
        XCTAssertEqual(parsed.issuer, "Example Co")
        XCTAssertEqual(parsed.account, "test+alias@example.com")
        XCTAssertEqual(parsed.algorithm, .sha256)
        XCTAssertEqual(parsed.digits, 8)
        XCTAssertEqual(parsed.period, 45)
        let basic = try KakaTOTP(uri: text)
        XCTAssertEqual(basic.issuer, "Example Co")
        XCTAssertEqual(basic.digits, 6)
        XCTAssertEqual(basic.period, 30)
        XCTAssertEqual(basic.algorithm, .sha1)
        let duplicate = try KakaTOTP(issuer: "", account: "Other", secret: "gezd gnbv-gy3tqoJQ\ngezdgnbvgy3tqojq")
        XCTAssertTrue(duplicate.hasSameSecret(as: parsed))
        XCTAssertEqual(duplicate.code(at: .distantFuture), basic.code(at: .distantFuture))
        let padded = try KakaTOTP(uri: "otpauth://totp/Account?secret=GEZDGNBVGY3TQOJQGE======")
        XCTAssertEqual(padded.issuer, "")
        XCTAssertFalse(padded.hasSameSecret(as: basic))
        let issuerOnly = try KakaTOTP(uri: "otpauth://totp/?secret=\(sample)&issuer=Example")
        XCTAssertEqual(issuerOnly.account, "Example")
    }

    func testRejectsMalformedAndUnsupportedEnrollments() {
        let uri = "otpauth://totp/Example:account?secret=\(sample)"
        for input in [
            "duo://activation", "https://example.com", "otpauth://hotp/test?secret=\(sample)&counter=1",
            "otpauth://totp@evil.test/name?secret=\(sample)", "otpauth://totp/test?issuer=sample",
            "otpauth://totp/?secret=\(sample)", "otpauth://totp/%ZZ?secret=\(sample)",
            "otpauth://totp/test%0Aname?secret=\(sample)", "otpauth://totp/name?secret=",
            uri + "#other", uri + "&issuer=Other", uri + "&SECRET=\(sample)", uri + "&period=0",
            uri + "&algorithm=MD5", uri + "&period", uri + "&digits=7", uri + "&period=-30",
            uri + "&digits=6&digits=8", uri + "&counter=1", uri + "&encoder=steam",
            uri + "&period=999999999999999999999999"
        ] {
            XCTAssertThrowsError(try KakaTOTP(uri: input)) { error in
                XCTAssertTrue(error is KakaTOTP.ValidationError)
                XCTAssertFalse(String(describing: error).contains(self.sample))
            }
        }
    }

    func testRejectsInvalidBase32AndSettings() {
        for seed in ["", "ABC", "0189", sample + "=", sample + "A", sample + "AB",
                     sample + "AA=", sample + "A=A", sample + "\u{200B}", String(repeating: "A", count: 208)] {
            XCTAssertThrowsError(try KakaTOTP(issuer: "", account: "Test", secret: seed)) { error in
                XCTAssertEqual(error as? KakaTOTP.ValidationError, .invalidSecret)
            }
        }
        XCTAssertThrowsError(try KakaTOTP(issuer: "Test", account: "  ", secret: sample))
        XCTAssertThrowsError(try KakaTOTP(issuer: "", account: "Test", secret: sample, digits: 7))
        XCTAssertThrowsError(try KakaTOTP(issuer: "", account: "Test", secret: sample, period: 0))
    }

    func testCodecValidatesSettingsAndPreservesIdentity() throws {
        var token = try KakaTOTP(issuer: "Example", account: "account", secret: sample, algorithm: .sha512, period: 60)
        token.account = "renamed"
        let data = try PropertyListEncoder().encode(token)
        let restored = try PropertyListDecoder().decode(KakaTOTP.self, from: data)
        XCTAssertEqual(restored, token)
        XCTAssertEqual(restored.id, token.id)
        XCTAssertTrue(restored.hasSameSecret(as: token))
        let json = try JSONEncoder().encode(token)
        let values = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])
        for (key, badValue) in ["key": "", "account": " ", "digits": 10, "period": 0, "algorithm": "bad"] as [String: Any] {
            var altered = values
            altered[key] = badValue
            let invalid = try JSONSerialization.data(withJSONObject: altered)
            XCTAssertThrowsError(try JSONDecoder().decode(KakaTOTP.self, from: invalid))
        }
        token.account = ""
        XCTAssertThrowsError(try PropertyListEncoder().encode(token))
    }
}
