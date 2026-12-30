import Foundation
import CryptoKit
import XCTest
import PassLockKit

final class KakaVaultStoreTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var directory: URL { root.appendingPathComponent("Vaults") }
    private var store: KakaVaultStore { KakaVaultStore(directory: directory) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func expect(_ error: KakaVaultError, _ call: @autoclosure () throws -> String,
                        file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try call(), file: file, line: line) {
            XCTAssertEqual($0 as? KakaVaultError, error, file: file, line: line)
        }
    }

    func testCreateAndReopen() throws {
        XCTAssertEqual(try store.list(), [])
        XCTAssertEqual(try store.create("  旅行 📷 .PassLock \n"), "旅行 📷")
        let bytes = try Data(contentsOf: directory.appendingPathComponent("旅行 📷.passlock"))
        XCTAssertTrue(bytes.starts(with: Data("PassLock.Vault/1\n".utf8)))
        XCTAssertEqual(try store.list(), ["旅行 📷"])
        try store.create("Work")
        XCTAssertNotEqual(try Data(contentsOf: directory.appendingPathComponent("Work.passlock")), bytes)
    }

    func testDatedBackupCanOpenAlongsideOriginal() throws {
        let name = try store.create("旅行 📷")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let backup = try KakaVaultStore.backupName(for: name + ".passlock", at: date)
        XCTAssertTrue(backup.hasPrefix(name + " "))
        XCTAssertNotEqual(backup, try KakaVaultStore.backupName(for: name, at: date.addingTimeInterval(1)))
        let url = root.appendingPathComponent(backup + KakaVaultStore.suffix)
        let bytes = try store.exportData(for: name)
        try bytes.write(to: url)
        XCTAssertEqual(try store.importVault(from: url), backup)
        XCTAssertEqual(try store.exportData(for: name), bytes)
        XCTAssertEqual(try store.exportData(for: backup), bytes)
        let long = try KakaVaultStore.backupName(for: String(repeating: "库", count: 82))
        XCTAssertLessThanOrEqual((long + KakaVaultStore.suffix).utf8.count, 255)
    }

    func testRejectedNamesDoNotWriteFiles() throws {
        for name in ["", "  \n\t", ".", "..", ".passlock", ".hidden", "\u{200B}", "/test", "a/b", "a\\b",
                     "a:b", "a\0b", "a\tb", "a\nb", "a\u{202E}b", "bad.", "a.passlock.PASSLOCK",
                     String(repeating: "中", count: 83)] {
            expect(.invalidName, try store.create(name))
        }
        XCTAssertEqual(try store.list(), [])
        let longest = String(repeating: "中", count: 82)
        XCTAssertEqual(try store.create(longest), longest)
    }

    func testFoldedCollisionAndRenamePreserveFile() throws {
        let original = "Cafe\u{0301}"
        let name = try store.create(original)
        XCTAssertEqual(Array(name.utf8), Array("Café".utf8))
        let bytes = try Data(contentsOf: directory.appendingPathComponent(name + ".passlock"))
        expect(.duplicate, try store.create("  CAFÉ.passlock "))
        try store.create("Work")
        expect(.duplicate, try store.rename(original, to: "work"))
        expect(.invalidName, try store.rename(original, to: "../Work"))
        expect(.invalidFile, try store.rename("Missing", to: "New"))
        XCTAssertEqual(try store.rename(original, to: name), name)
        XCTAssertEqual(try store.rename(name, to: "CAFÉ"), "CAFÉ")
        XCTAssertEqual(try store.rename("CAFÉ", to: "Home.passlock"), "Home")
        XCTAssertEqual(try store.list(), ["Home", "Work"])
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("Home.passlock")), bytes)
    }

    func testImportDoesNotMoveOrOverwrite() throws {
        try KakaVaultStore(directory: root).create("Travel")
        let source = root.appendingPathComponent("Travel.passlock")
        let original = try Data(contentsOf: source)
        XCTAssertEqual(try store.importVault(from: source), "Travel")
        let target = directory.appendingPathComponent("Travel.passlock")
        expect(.duplicate, try store.importVault(from: source))
        XCTAssertEqual(try Data(contentsOf: source), original)
        XCTAssertEqual(try Data(contentsOf: target), original)
        XCTAssertEqual(try store.list(), ["Travel"])
    }

    func testPreviewDoesNotInstallOrAcceptAChangedFile() throws {
        let source = KakaVaultStore(directory: root)
        try source.create("Shared")
        let url = root.appendingPathComponent("Shared.passlock")
        let reviewed = try KakaVaultStore.readCandidate(at: url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        try source.create("Replacement")
        let replacement = try source.exportData(for: "Replacement")
        try replacement.write(to: url, options: .atomic)
        expect(.conflict, try store.importVault(from: url) { current in
            guard current == reviewed else { throw KakaVaultError.conflict }
        })
        XCTAssertEqual(try store.list(), [])
        XCTAssertEqual(try KakaVaultStore.readCandidate(at: url), replacement)
    }

    func testOpenExportedCopyReusesOnlyIdenticalOriginal() throws {
        let name = try store.create("Home")
        let original = directory.appendingPathComponent("Home.passlock")
        let snapshot = try store.exportData(for: name)
        XCTAssertEqual(snapshot, try Data(contentsOf: original))
        let copy = root.appendingPathComponent("Home.passlock")
        try snapshot.write(to: copy)
        XCTAssertEqual(try store.importVault(from: copy, reusingIdenticalCopy: true), name)
        XCTAssertEqual(try store.list(), [name])
        try KakaVaultStore(directory: root).create("Another")
        try Data(contentsOf: root.appendingPathComponent("Another.passlock")).write(to: copy)
        expect(.duplicate, try store.importVault(from: copy, reusingIdenticalCopy: true))
        XCTAssertEqual(try Data(contentsOf: original), snapshot)
    }

    func testExportRejectsDirectoriesLinksAndInvalidFiles() throws {
        try store.create("One")
        let url = directory.appendingPathComponent("One.passlock")
        let link = directory.appendingPathComponent("Link.passlock")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("Folder.passlock"),
                                                withIntermediateDirectories: false)
        try Data("not a vault".utf8).write(to: url)
        for name in ["One", "Link", "Folder", "Missing", "../One"] {
            XCTAssertThrowsError(try store.exportData(for: name))
        }
    }

    func testRejectUnrelatedCorruptLargeAndLinkedFiles() throws {
        try store.create("OK")
        let source = directory.appendingPathComponent("OK.passlock")
        let bytes = try Data(contentsOf: source)
        let damaged = directory.appendingPathComponent("Bad.passlock")
        for data in [Data(), Data(repeating: 1, count: bytes.count), bytes + Data([0]),
                     Data(repeating: 0, count: 1_000_000)] {
            try data.write(to: damaged)
            expect(.invalidFile, try store.importVault(from: damaged))
            expect(.invalidFile, try store.rename("Bad", to: "Other"))
            expect(.duplicate, try store.create("bad"))
            XCTAssertEqual(try Data(contentsOf: damaged), data)
        }
        let wrongType = directory.appendingPathComponent("File.txt")
        try bytes.write(to: wrongType)
        expect(.invalidFile, try store.importVault(from: wrongType))
        let link = directory.appendingPathComponent("Linked.passlock")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        expect(.invalidFile, try store.importVault(from: link))
        expect(.invalidFile, try store.rename("Linked", to: "Other"))
        expect(.duplicate, try store.create("Linked"))
        XCTAssertEqual(try store.list(), ["OK"])
        XCTAssertEqual(try Data(contentsOf: source), bytes)
    }

    func testLinkedDirectoryIsNotUsed() throws {
        let other = root.appendingPathComponent("Unrelated")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: directory, withDestinationURL: other)
        expect(.unavailable, try store.create("Blocked"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: other.path), [])
    }

    func testTwoWindowsCannotCreateSameName() throws {
        let folder = directory
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do {
                try KakaVaultStore(directory: folder).create(index.isMultiple(of: 2) ? "One" : "one")
            } catch {
                XCTAssertEqual(error as? KakaVaultError, .duplicate)
            }
        }
        XCTAssertEqual(try store.list().map { $0.lowercased() }, ["one"])
    }
}

extension KakaVaultStore {
    @discardableResult func create(_ name: String) throws -> String {
        let secret = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return try create(name, archive: KakaVaultArchive.create(keyData: secret))
    }
}
