import Foundation
import PassLockKit
import XCTest

final class KakaVaultMigrationTests: XCTestCase {
    private let files = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var legacy: URL { root.appendingPathComponent("Application Support/Vaults", isDirectory: true) }
    private var documents: URL { root.appendingPathComponent("Documents", isDirectory: true) }
    private var old: KakaVaultStore { KakaVaultStore(directory: legacy) }
    private var current: KakaVaultStore { KakaVaultStore(directory: documents) }

    override func setUpWithError() throws {
        try files.createDirectory(at: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try files.removeItem(at: root)
    }

    private func createMarker(_ name: String) throws {
        try files.createDirectory(at: legacy, withIntermediateDirectories: true)
        let marker = Data(("PassLock.Empty/1\n" + UUID().uuidString).utf8)
        try marker.write(to: legacy.appendingPathComponent(name + ".passlock"))
    }

    private func migrate() throws -> [String: String] {
        try KakaVaultMigration.migrate(from: legacy, to: documents)
    }

    func testCleanInstallAndMigrationDoNotResurrectDeletedVaults() throws {
        XCTAssertTrue(try migrate().isEmpty)
        try createMarker("Home")
        let data = try Data(contentsOf: legacy.appendingPathComponent("Home.passlock"))
        XCTAssertEqual(try migrate(), ["Home": "Home"])
        let url = documents.appendingPathComponent("Home.passlock")
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertTrue(try old.list().isEmpty)
        try files.removeItem(at: url)
        XCTAssertTrue(try migrate().isEmpty)
        XCTAssertTrue(try current.list().isEmpty)
    }

    func testMatchingIdentityUnderAnotherNameIsNotImportedTwice() throws {
        try createMarker("Before")
        let copy = documents.appendingPathComponent("After.passlock")
        try files.createDirectory(at: documents, withIntermediateDirectories: true)
        try files.copyItem(at: legacy.appendingPathComponent("Before.passlock"), to: copy)
        XCTAssertEqual(try migrate(), ["Before": "After"])
        XCTAssertEqual(try current.list(), ["After"])
        try files.removeItem(at: copy)
        XCTAssertTrue(try migrate().isEmpty)
        XCTAssertTrue(try current.list().isEmpty)
    }

    func testCaseFoldedConflictReservesOtherNamesAndPreservesBytes() throws {
        try current.create("TRAVEL")
        try createMarker("Travel")
        try createMarker("Travel 2")
        let existing = documents.appendingPathComponent("TRAVEL.passlock")
        let before = try Data(contentsOf: existing)
        let incoming = try Data(contentsOf: legacy.appendingPathComponent("Travel.passlock"))
        XCTAssertEqual(try migrate(), ["Travel": "Travel 3", "Travel 2": "Travel 2"])
        XCTAssertEqual(try Data(contentsOf: existing), before)
        XCTAssertEqual(try Data(contentsOf: documents.appendingPathComponent("Travel 3.passlock")), incoming)
        XCTAssertTrue(try migrate().isEmpty)
    }

    func testMaximumNameTruncatesOnWholeCharacter() throws {
        let longest = String(repeating: "家", count: 82)
        try createMarker(longest)
        try current.create(longest)
        XCTAssertEqual(try migrate()[longest], String(longest.dropLast()) + " 2")
        XCTAssertEqual(try current.list().count, 2)
    }

    func testUnrecognizedRecordsLinksAndOccupiedDestinationsAreUntouched() throws {
        try createMarker("Actual")
        try current.create("Other")
        let other = documents.appendingPathComponent("Other.passlock")
        let link = legacy.appendingPathComponent("Linked.passlock")
        try files.createSymbolicLink(at: link, withDestinationURL: other)
        let invalid = legacy.appendingPathComponent("Invalid.passlock")
        try Data("unknown format".utf8).write(to: invalid)
        let blocked = documents.appendingPathComponent("Actual.passlock")
        try Data("reserved".utf8).write(to: blocked)
        XCTAssertEqual(try migrate(), ["Actual": "Actual 2"])
        XCTAssertEqual(try Data(contentsOf: blocked), Data("reserved".utf8))
        XCTAssertEqual(try Data(contentsOf: invalid), Data("unknown format".utf8))
        XCTAssertEqual(try files.destinationOfSymbolicLink(atPath: link.path), other.path)
    }

    func testAliasedAndLinkedDirectoriesAreRejected() throws {
        try createMarker("One")
        XCTAssertThrowsError(try KakaVaultMigration.migrate(from: legacy, to: legacy))
        try files.createSymbolicLink(at: documents, withDestinationURL: root)
        XCTAssertThrowsError(try migrate())
        XCTAssertEqual(try old.list(), ["One"])
        XCTAssertFalse(files.fileExists(atPath: root.appendingPathComponent("One.passlock").path))
        XCTAssertThrowsError(try KakaVaultMigration.migrate(from: documents, to: legacy))
    }
}
