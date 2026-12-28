import CryptoKit
import Foundation
import XCTest
@testable import PassLockKit

final class KakaCSVImportTests: XCTestCase {
    private let chrome = "name,url,username,password,note\r\n"
    private let apple = "Title,URL,Username,Password,Notes,OTPAuth\n"

    private func parse(_ text: String, _ source: KakaCSVImport.Source = .chrome) throws -> KakaCSVImport {
        try KakaCSVImport.parse(Data(text.utf8), source: source)
    }

    func testChromePreservesExactFieldsAndEmbeddedLineEndings() throws {
        let csv = "\u{FEFF}" + chrome + "\r\n" +
            "\"A, \"\"B\"\"\",https://example.test/login, user ,\"  p,\"\"e\u{301}\r\n \"," +
            "\"first line\r\nsecond\nthird\rlast \"\r\n" +
            "B,other.example.test,second, abc  ,"
        let result = try parse(csv)
        XCTAssertEqual(result.document.items.count, 2)
        let first = try XCTUnwrap(result.document.items.first)
        XCTAssertEqual(first.kind, .login)
        XCTAssertEqual(first.title, "A, \"B\"")
        XCTAssertEqual(first.account, " user ")
        XCTAssertEqual(first.websites.map(\.url), ["https://example.test/login"])
        XCTAssertEqual(first.websiteHosts, ["example.test"])
        XCTAssertEqual(first.websites.first?.createdAtIsEstimated, true)
        XCTAssertEqual(first.currentPassword?.createdAtIsEstimated, true)
        XCTAssertEqual(Data(first.password.utf8), Data("  p,\"e\u{301}\r\n ".utf8))
        XCTAssertEqual(first.note, "first line\r\nsecond\nthird\rlast ")
        XCTAssertEqual(result.document.items.last?.password, " abc  ")
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(result.otpCount, 0)
    }

    func testAppleOptionalValuesAlternateColumnOrderAndMissingFields() throws {
        let csv = "PASSWORD, title,Username,URL\r" +
            "pass,\"A\nB\",,\r" +
            "   ,,name,https://example.test/signin\r" +
            ",No password,user,other.test\r" +
            "secret,,private-user,"
        let result = try parse(csv, .apple)
        XCTAssertEqual(result.document.items.count, 2)
        XCTAssertEqual(result.document.items.first?.title, "A\nB")
        XCTAssertTrue(result.document.items.first?.websites.isEmpty == true)
        XCTAssertEqual(result.document.items.last?.title, "example.test")
        XCTAssertEqual(result.document.items.last?.password, "   ")
        XCTAssertEqual(result.skippedCount, 2)
        XCTAssertEqual(result.document.autoFillEntries.count, 1)
    }

    func testOTPSecretsAreExcludedAndOmissionsReported() throws {
        let provisioning = "otpauth://totp/Fake?secret=EXAMPLE"
        let csv = apple +
            "Site,example.test,login,password, keep ,\(provisioning)\n" +
            "Authenticator,,,,,\(provisioning)\n" +
            "Misplaced,\(provisioning),user,password,,"
        let result = try parse(csv, .apple)
        XCTAssertEqual(result.otpCount, 3)
        XCTAssertEqual(result.skippedCount, 2)
        XCTAssertEqual(result.document.items.count, 1)
        XCTAssertEqual(result.document.items.first?.note, " keep ")
        let encoded = try PropertyListEncoder().encode(result.document)
        XCTAssertNil(encoded.range(of: Data("EXAMPLE".utf8)))
        let none = try parse(apple + "Title,,,,,\(provisioning)", .apple)
        XCTAssertTrue(none.document.items.isEmpty)
        XCTAssertEqual(none.skippedCount, 1)
        XCTAssertEqual(none.otpCount, 1)
    }

    func testRejectsMalformedOrShiftedRowsWithoutPartialResults() throws {
        let valid = chrome + "Example,example.test,name,pass,\n"
        for text in [
            apple + "Example,example.test,user,password,,",
            "name,url,username,password,password\nExample,example.test,user,one,two",
            "name,url,username,unknown\nExample,example.test,user,password",
            "name,url,username,password,unexpected\nExample,example.test,user,pass,unknown",
            valid + "Example,example.test,user,password",
            valid + "Example,example.test,user,password,extra,field",
            valid + "Example,example.test,user,\"unclosed,note",
            valid + "Example,example.test,user,\"closed\"junk,note",
            valid + "Example,example.test,user,broken\"quote,note",
            valid + "Example,example.test,user,pa\u{0}ss,note"
        ] {
            XCTAssertThrowsError(try parse(text)) {
                XCTAssertEqual($0 as? KakaCSVError, .invalidFormat)
            }
        }
        var invalidEncoding = Data(valid.utf8)
        invalidEncoding.append(0xff)
        XCTAssertThrowsError(try KakaCSVImport.parse(invalidEncoding, source: .chrome)) {
            XCTAssertEqual($0 as? KakaCSVError, .invalidFormat)
        }
        for text in ["", "\u{feff}\r\n", chrome, chrome + "\n\n"] {
            XCTAssertThrowsError(try parse(text)) { XCTAssertEqual($0 as? KakaCSVError, .empty) }
        }
    }

    func testBoundsIncludeSkippedRows() {
        XCTAssertThrowsError(try KakaCSVImport.parse(Data(count: KakaCSVImport.maxBytes + 1), source: .chrome)) {
            XCTAssertEqual($0 as? KakaCSVError, .tooLarge)
        }
        XCTAssertThrowsError(try parse(chrome + String(repeating: ",,,,\n", count: KakaCSVImport.maxRows + 1))) {
            XCTAssertEqual($0 as? KakaCSVError, .tooLarge)
        }
    }

    func testReviewRejectsChangedFileAndSymbolicLinks() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".csv")
        let link = url.appendingPathExtension("link")
        defer {
            try? FileManager.default.removeItem(at: link)
            try? FileManager.default.removeItem(at: url)
        }
        try Data((chrome + "Site,example.test,login,first,").utf8).write(to: url)
        let preview = try KakaCSVImport.preview(at: url, source: .chrome)
        XCTAssertTrue(try preview.matchesFile(at: url))
        try Data((chrome + "Site,example.test,login,other,").utf8).write(to: url)
        XCTAssertFalse(try preview.matchesFile(at: url))
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        XCTAssertThrowsError(try KakaCSVImport.preview(at: link, source: .chrome))
    }

    func testPreviewDetectsDuplicatesAndRequiresReviewForChangedPasswords() throws {
        let row = "Site,example.test,login,first,\n"
        let result = try parse(chrome + row + row + "Site,example.test,login,second,")
        var local = KakaVaultDocument()
        let plan = KakaImportPlan(source: result.document, destination: local)
        XCTAssertEqual(plan.rows.map(\.status), [.new, .duplicate, .conflict])
        try local.apply(plan, decisions: [:])
        XCTAssertEqual(local.items.count, 1)
        let appleCopy = try parse(apple + "Site,example.test,login,first,,", .apple)
        let repeated = KakaImportPlan(source: appleCopy.document, destination: local)
        XCTAssertEqual(repeated.rows.first?.status, .duplicate)
        let changed = try parse(apple + "Site,example.test,login,second,,", .apple)
        let update = KakaImportPlan(source: changed.document, destination: local)
        let match = try XCTUnwrap(update.rows.first)
        XCTAssertEqual(match.defaultAction, .skip)
        try local.apply(update, decisions: [match.id: .merge])
        XCTAssertEqual(local.items.first?.password, "second")
        XCTAssertEqual(local.items.first?.history.first?.password, "first")
    }

    /// Opt in by setting both paths in the test process. Never log a path,
    /// assertion operand containing user data, or underlying I/O error.
    func testLocalExportsInMemoryIfProvided() throws {
        let env = ProcessInfo.processInfo.environment
        guard let applePath = env["PASSLOCK_APPLE_CSV"], let chromePath = env["PASSLOCK_CHROME_CSV"] else {
            throw XCTSkip("No local password exports configured.")
        }
        do {
            let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            var archive = try KakaVaultArchive.create(keyData: key)
            for (source, path) in [(KakaCSVImport.Source.apple, applePath), (.chrome, chromePath)] {
                let url = URL(fileURLWithPath: path)
                let result = try KakaCSVImport.preview(at: url, source: source)
                XCTAssertTrue(try result.matchesFile(at: url))
                var destination = archive.document
                let plan = KakaImportPlan(source: result.document, destination: destination)
                let conflicts = plan.rows.filter { $0.status == .conflict }
                let duplicates = plan.rows.filter { $0.status == .duplicate }.count
                let decisions = Dictionary(uniqueKeysWithValues: conflicts.map { ($0.id, KakaImportAction.keepBoth) })
                try destination.apply(plan, decisions: decisions)
                XCTAssertEqual(destination.items.count, archive.document.items.count + plan.rows.count - duplicates)
                archive = try KakaVaultArchive.open(archive.updating(destination).bytes, keyData: key)
                XCTAssertTrue(archive.document == destination)
                let repeated = try KakaCSVImport.preview(at: url, source: source)
                let recheck = KakaImportPlan(source: repeated.document, destination: archive.document)
                let matched = recheck.rows.filter { $0.status == .duplicate }.count
                XCTAssertGreaterThan(plan.rows.count, 0)
                XCTAssertEqual(matched, plan.rows.count)
                print("CSV \(source) rows=\(plan.rows.count) skipped=\(result.skippedCount) otp=\(result.otpCount) " +
                      "duplicates=\(duplicates) conflicts=\(conflicts.count) total=\(destination.items.count) repeat=\(matched)")
            }
        } catch {
            XCTFail("Local CSV import verification failed.")
        }
    }
}
