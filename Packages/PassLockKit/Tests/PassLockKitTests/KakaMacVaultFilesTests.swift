#if os(macOS)
import Foundation
import CryptoKit
import XCTest
@testable import PassLockKit

final class KakaMacVaultFilesTests: XCTestCase {
    private let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var bookmarks: URL { temporary.appendingPathComponent("Bookmarks") }
    private var vaults: KakaMacVaultFiles { KakaMacVaultFiles(directory: bookmarks) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: temporary)
    }

    func testRestoreOpenInPlaceAndRenameAcrossFolders() throws {
        let home = temporary.appendingPathComponent("Home.passlock")
        let initial = vaults
        XCTAssertEqual(try initial.create(at: home, excluding: []), "Home")
        let contents = try Data(contentsOf: home)
        let reopened = vaults
        XCTAssertEqual(reopened.restore(excluding: []), ["Home"])
        XCTAssertEqual(try reopened.open(home, excluding: ["Home"]), "Home")
        try reopened.verify("Home")
        let other = temporary.appendingPathComponent("Another")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        let target = other.appendingPathComponent("Family.passlock")
        XCTAssertEqual(try reopened.rename("Home", to: target, excluding: ["Home"]), "Family")
        XCTAssertEqual(try Data(contentsOf: target), contents)
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.path))
        let restored = vaults
        XCTAssertEqual(restored.restore(excluding: []), ["Family"])
        XCTAssertEqual(restored.url(for: "Family")?.standardizedFileURL, target.standardizedFileURL)
        XCTAssertFalse(restored.contains("Home"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: bookmarks.path).count, 1)
    }

    func testConflictsAndMissingFilesNeverReplaceOrRecreate() throws {
        let catalog = vaults
        let first = temporary.appendingPathComponent("Home.passlock")
        let other = temporary.appendingPathComponent("Other.passlock")
        try KakaVaultStore(directory: temporary).create("Home")
        try KakaVaultStore(directory: temporary).create("Other")
        let initial = try Data(contentsOf: first)
        let existing = try Data(contentsOf: other)
        XCTAssertThrowsError(try catalog.open(first, excluding: ["home"]))
        XCTAssertThrowsError(try catalog.create(at: first, excluding: []))
        XCTAssertEqual(try catalog.open(first, excluding: []), "Home")
        XCTAssertThrowsError(try catalog.rename("Home", to: other, excluding: ["Home"]))
        XCTAssertEqual(try Data(contentsOf: other), existing)
        XCTAssertEqual(try Data(contentsOf: first), initial)
        try FileManager.default.removeItem(at: first)
        XCTAssertThrowsError(try catalog.verify("Home"))
        XCTAssertEqual(vaults.restore(excluding: []), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
    }

    func testExternalFileMoveAndMalformedBookmark() throws {
        let first = temporary.appendingPathComponent("Work.passlock")
        let moved = temporary.appendingPathComponent("Studio.passlock")
        let catalog = vaults
        _ = try catalog.create(at: first, excluding: [])
        try FileManager.default.moveItem(at: first, to: moved)
        try Data("corrupt".utf8).write(to: bookmarks.appendingPathComponent("bad.bookmark"))
        let reopened = vaults
        XCTAssertEqual(reopened.restore(excluding: []), ["Studio"])
        try reopened.verify("Studio")
        XCTAssertEqual(vaults.restore(excluding: ["studio"]), [])
    }

    func testOnlyAcceptsValidVaultFiles() throws {
        let catalog = vaults
        let bad = temporary.appendingPathComponent("Bad.passlock")
        let wrong = temporary.appendingPathComponent("Wrong.txt")
        try Data([0, 1, 2]).write(to: bad)
        XCTAssertThrowsError(try catalog.open(bad, excluding: []))
        XCTAssertThrowsError(try catalog.create(at: wrong, excluding: []))
        XCTAssertThrowsError(try catalog.create(at: temporary.appendingPathComponent("Name.passlock"), excluding: ["name"]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: wrong.path))
    }

    func testTrashFailureKeepsBookmarkAndSuccessRetiresIt() throws {
        let home = temporary.appendingPathComponent("Home.passlock")
        let archived = temporary.appendingPathComponent("Trash/Home.passlock")
        try FileManager.default.createDirectory(at: archived.deletingLastPathComponent(), withIntermediateDirectories: false)
        let initial = vaults
        _ = try initial.create(at: home, excluding: [])
        let key = try XCTUnwrap(initial.bookmarkID(for: "Home"))
        let catalog = vaults
        XCTAssertEqual(catalog.restore(excluding: []), ["Home"])
        XCTAssertEqual(catalog.bookmarkID(for: "Home"), key)
        let target = try catalog.trashTarget(for: "Home", legacyDirectory: nil)
        XCTAssertEqual(target.url.standardizedFileURL, home.standardizedFileURL)
        XCTAssertThrowsError(try catalog.moveToTrash(target) { _ in throw CocoaError(.fileWriteNoPermission) })
        XCTAssertEqual(vaults.restore(excluding: []), ["Home"])
        try catalog.verify("Home")
        // Use an isolated destination, never the user's Trash.
        try catalog.moveToTrash(target) { try FileManager.default.moveItem(at: $0, to: archived) }
        XCTAssertFalse(catalog.contains("Home"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: archived.path))
        XCTAssertEqual(vaults.restore(excluding: []), [])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: bookmarks.path).isEmpty)
    }

    func testTrashRejectsReplacementDuringConfirmation() throws {
        let home = temporary.appendingPathComponent("Home.passlock")
        let catalog = vaults
        _ = try catalog.create(at: home, excluding: [])
        let target = try catalog.trashTarget(for: "Home", legacyDirectory: nil)
        let saved = try Data(contentsOf: home)
        try saved.write(to: home, options: .atomic)
        XCTAssertThrowsError(try catalog.moveToTrash(target) { _ in XCTFail("Replacement was touched") })
        XCTAssertEqual(try Data(contentsOf: home), saved)
    }

    func testTrashLegacyFileOnlyAcceptsConfirmedVault() throws {
        let catalog = vaults
        let store = KakaVaultStore(directory: temporary)
        _ = try store.create("Local")
        XCTAssertThrowsError(try catalog.trashTarget(for: "../Local", legacyDirectory: temporary))
        let target = try catalog.trashTarget(for: "Local", legacyDirectory: temporary)
        let other = KakaVaultStore.marker + Data(UUID().uuidString.utf8)
        try other.write(to: target.url)
        XCTAssertThrowsError(try catalog.moveToTrash(target) { _ in XCTFail("Edited vault was touched") })
        let updated = try catalog.trashTarget(for: "Local", legacyDirectory: temporary)
        try catalog.moveToTrash(updated) { try FileManager.default.moveItem(at: $0, to: temporary.appendingPathComponent("Moved")) }
        XCTAssertEqual(try store.list(), [])
    }
}

private extension KakaMacVaultFiles {
    func create(at url: URL, excluding names: [String]) throws -> String {
        let secret = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return try create(at: url, excluding: names, archive: KakaVaultArchive.create(keyData: secret))
    }
}
#endif
