import CryptoKit
import Foundation
import XCTest
@testable import PassLockKit

final class KakaCSVImportTests: XCTestCase {
    private let chrome = "name,url,username,password,note\r\n"
    private let apple = "Title,URL,Username,Password,Notes,OTPAuth\n"
    private let edge = "name,url,username,password\r\n"
    private let onePassword = "Title,Url,Username,Password,OTPAuth,Favorite,Archived,Tags,Notes\n"
    private let bitwarden = "folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n"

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

    func testEdgeFourColumnAndNoteVariants() throws {
        let basic = try parse("\u{FEFF}" + edge + "Site,example.test, user ,  pass  \r\n", .edge)
        let item = try XCTUnwrap(basic.document.items.first)
        XCTAssertEqual(item.account, " user ")
        XCTAssertEqual(item.password, "  pass  ")
        XCTAssertTrue(item.note.isEmpty)
        for field in ["note", "Notes"] {
            let csv = "Username,\(field),Password,URL,Name\r\n" +
                "user,\"line 1\r\nline 2, \"\"ok\"\"\",\"a,b\",https://example.test/login,Site"
            let login = try XCTUnwrap(parse(csv, .edge).document.items.first)
            XCTAssertEqual(login.note, "line 1\r\nline 2, \"ok\"")
            XCTAssertEqual(login.password, "a,b")
            XCTAssertEqual(login.websiteHosts, ["example.test"])
        }
    }

    func testOnePasswordKeepsFavoritesAndSkipsArchivedAndIncompleteRows() throws {
        let csv = onePassword +
            "Site,https://example.test, account ,\"a,\"\"b\",otpauth://totp/MOCK,true,false,ignored,\" note\nline \"\n" +
            "Archived,old.test,user,old,,false,true,,\n" +
            "Invalid status,old.test,user,old,,false,unknown,,\n" +
            "No password,no.test,user,,EXAMPLE,false,false,,\n" +
            "App,,,local,,0,0,,"
        let result = try parse(csv, .onePassword)
        XCTAssertEqual(result.skippedCount, 3)
        XCTAssertEqual(result.otpCount, 2)
        XCTAssertEqual(result.document.items.count, 2)
        let item = try XCTUnwrap(result.document.items.first)
        XCTAssertTrue(item.favorite)
        XCTAssertEqual(item.account, " account ")
        XCTAssertEqual(item.password, "a,\"b")
        XCTAssertEqual(item.note, " note\nline ")
        XCTAssertEqual(result.document.items.last?.favorite, false)
        XCTAssertEqual(result.document.autoFillEntries.count, 1)
    }

    func testOnePasswordLegacyCommonFieldsDoNotConvertOtherCategories() throws {
        let csv = "First One-time Password,Notes,Password,Title,Type,URL,Username\n" +
            "TEST,Details,pw,Site,Login,example.test,user\n" +
            ",Notes,content,Personal,Secure Note,other.test,user"
        let result = try parse(csv, .onePassword)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.otpCount, 1)
        XCTAssertEqual(result.document.items.first?.note, "Details")
        XCTAssertEqual(result.document.items.first?.password, "pw")
        let minimal = "Title,Website,Username,Password,Notes\nSite,example.test,user,pass,text"
        XCTAssertEqual(try parse(minimal, .onePassword).document.items.first?.note, "text")
    }

    func testBitwardenPreservesMultipleURIsButNeverCopiesCustomFieldsOrTOTP() throws {
        let csv = bitwarden +
            "Personal,1,login,Site,\" a, b \",\"hidden: HIDDEN\nother: value\",1," +
            "\"https://one.test/a,b, https://two.test/path\r\nhttps://one.test/a,b\nandroidapp://app.test\"," +
            " user ,\" pass,\r\nword \",SECRET\n" +
            ",,note,Secure note,private,,,example.test,user,password,\n" +
            ",,card,Card,,,,example.test,user,password,\n" +
            ",,login,Empty,,,,example.test,user,,"
        let result = try parse(csv, .bitwarden)
        XCTAssertEqual(result.document.items.count, 1)
        XCTAssertEqual(result.skippedCount, 3)
        XCTAssertEqual(result.otpCount, 1)
        let item = try XCTUnwrap(result.document.items.first)
        XCTAssertTrue(item.favorite)
        XCTAssertEqual(item.websites.map(\.url), ["https://one.test/a,b", "https://two.test/path", "androidapp://app.test"])
        XCTAssertEqual(item.websiteHosts, ["one.test", "two.test"])
        XCTAssertEqual(item.note, " a, b ")
        XCTAssertEqual(item.account, " user ")
        XCTAssertEqual(item.password, " pass,\r\nword ")
        let bytes = try PropertyListEncoder().encode(result.document)
        for value in ["HIDDEN", "SECRET", "Personal"] {
            XCTAssertNil(bytes.range(of: Data(value.utf8)))
        }
    }

    func testBitwardenSharedAndLegacyExports() throws {
        let shared = "collections,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n" +
            "\"Team,Shared\",login,Test,,otpauth://totp/EXAMPLE,0,\"one.test,two.test\",user,pw,\n" +
            "Team,login,Test,,other,0,\"https://one.test/,two.test\",user,pw,\n" +
            "Team,login,Test,,other,0,\"https://one.test/?a=x,two.test\",user,pw,\n" +
            "Team,login,Secret,otpauth://totp/EXAMPLE,,0,example.test,user,pw,"
        let result = try parse(shared, .bitwarden)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.otpCount, 2)
        XCTAssertEqual(result.document.items.first?.favorite, false)
        XCTAssertEqual(result.document.items.first?.websiteHosts, ["one.test", "two.test"])
        XCTAssertEqual(result.document.items.dropFirst().first?.websiteHosts, ["one.test", "two.test"])
        XCTAssertEqual(result.document.items.last?.websiteHosts, ["one.test"])
        let legacy = "folder,favorite,type,name,notes,fields,login_uri,login_username,login_password,login_totp\n" +
            ",,login,,,,-,u,p,\n,,login,,,,https://example.test/login,u,p,"
        XCTAssertEqual(try parse(legacy, .bitwarden).document.items.last?.title, "example.test")
    }

    func testRejectsWrongSourceAndAmbiguousOrShiftedHeaders() {
        let invalid: [(KakaCSVImport.Source, String)] = [
            (.edge, onePassword), (.onePassword, edge), (.bitwarden, apple),
            (.edge, "name,url,username,password,note,notes\n"),
            (.onePassword, "Title,Url,Website,Username,Password\n"),
            (.onePassword, "Title,URL,Username,Password,OTPAuth,First One-Time Password\n"),
            (.bitwarden, "name,login_uri,login_username,login_password\n"),
            (.bitwarden, "type,name,url,username,password\n"),
            (.bitwarden, "type,name,login_uri,login_username,login_password,unknown\n"),
            (.edge, edge + "Site,example.test,user,pw,extra"),
            (.onePassword, onePassword + "Site,example.test,user,pw,,true,false,"),
            (.bitwarden, bitwarden + ",,login,Title,,,0,\"https://example.test,user,pw,")
        ]
        for (source, text) in invalid {
            XCTAssertThrowsError(try parse(text, source)) { XCTAssertEqual($0 as? KakaCSVError, .invalidFormat) }
        }
    }

    func testCrossProviderPreviewAndMergeKeepHistoryAndSecondaryHosts() throws {
        let edgeCopy = try parse(edge + "Site,example.test,user,old", .edge)
        var local = edgeCopy.document
        let same = try parse(onePassword + "Site,example.test,user,old,,false,false,,", .onePassword)
        XCTAssertEqual(KakaImportPlan(source: same.document, destination: local).rows.first?.status, .duplicate)
        let csv = bitwarden + ",1,login,Site,,,0,\"alternate.test,example.test\",user,new,"
        let update = KakaImportPlan(source: try parse(csv, .bitwarden).document, destination: local)
        let row = try XCTUnwrap(update.rows.first)
        XCTAssertEqual(row.status, .conflict)
        XCTAssertEqual(row.defaultAction, .skip)
        try local.apply(update, decisions: [row.id: .merge])
        let merged = try XCTUnwrap(local.items.first)
        XCTAssertTrue(merged.favorite)
        XCTAssertEqual(merged.password, "new")
        XCTAssertEqual(merged.history.first?.password, "old")
        XCTAssertEqual(merged.websiteHosts, ["example.test", "alternate.test"])
        let reimport = KakaImportPlan(source: try parse(csv, .bitwarden).document, destination: local)
        XCTAssertEqual(reimport.rows.first?.status, .duplicate)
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

    /// Opt in with any combination of export paths. Never log a path,
    /// assertion operand containing user data, or underlying I/O error.
    func testLocalExportsInMemoryIfProvided() throws {
        let env = ProcessInfo.processInfo.environment
        let inputs: [(KakaCSVImport.Source, String)] = [
            (.apple, "PASSLOCK_APPLE_CSV"), (.chrome, "PASSLOCK_CHROME_CSV"),
            (.edge, "PASSLOCK_EDGE_CSV"), (.onePassword, "PASSLOCK_1PASSWORD_CSV"),
            (.bitwarden, "PASSLOCK_BITWARDEN_CSV")
        ]
        let exports = inputs.compactMap { source, name in
            env[name].flatMap { $0.isEmpty ? nil : (source, $0) }
        }
        guard !exports.isEmpty else {
            throw XCTSkip("No local password exports configured.")
        }
        do {
            let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            var archive = try KakaVaultArchive.create(keyData: key)
            for (source, path) in exports {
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
