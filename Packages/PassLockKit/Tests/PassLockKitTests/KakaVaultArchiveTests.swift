import CryptoKit
import Foundation
import XCTest
@testable import PassLockKit

final class KakaVaultArchiveTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let keyData = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    private let start = Date(timeIntervalSinceReferenceDate: 765_432_100)
    private var store: KakaVaultStore { KakaVaultStore(directory: directory) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func expect<T>(_ error: KakaVaultError, _ action: @autoclosure () throws -> T,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try action(), file: file, line: line) {
            XCTAssertEqual($0 as? KakaVaultError, error, file: file, line: line)
        }
    }

    func testEveryTemplateRoundTripsInOnePortableFile() throws {
        let initial = try KakaVaultArchive.create(keyData: keyData)
        var document = initial.document
        let photo = Data("synthetic-private-photo-contents".utf8)
        for kind in KakaKind.allCases {
            var item = KakaItem(kind: kind)
            item.title = "  private-title-\(kind.rawValue)  "
            item.note = "private-note-\n旅行 🧳"
            item.favorite = kind == .login
            for field in kind.fields { item[field] = "private-field-\(field.rawValue)" }
            item.attachments = [
                KakaAttachment(name: "private-first.png", data: photo),
                KakaAttachment(name: "second.jpg", data: Data([0x00, 0xff, 0x00, 0x42]))
            ]
            try document.save(item, at: start)
        }
        let saved = try initial.updating(document)
        try store.create("Trip", archive: saved)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["Trip.passlock"])
        let copy = try store.exportData(for: "Trip")
        for marker in ["private-title", "private-note", "private-field", "private-first.png"] {
            XCTAssertNil(copy.range(of: Data(marker.utf8)))
        }
        XCTAssertNil(copy.range(of: photo))
        let other = KakaVaultStore(directory: directory.appendingPathComponent("Other"))
        try other.importVault(from: directory.appendingPathComponent("Trip.passlock"))
        let reopened = try KakaVaultArchive.open(other.exportData(for: "Trip"), keyData: keyData)
        XCTAssertEqual(reopened.document, document)
        XCTAssertEqual(reopened.document.items.map(\.kind), KakaKind.allCases)
        for item in reopened.document.items {
            XCTAssertEqual(item.title, "private-title-\(item.kind.rawValue)")
            XCTAssertEqual(item.favorite, item.kind == .login)
            XCTAssertEqual(item.attachments.map(\.name), ["private-first.png", "second.jpg"])
            XCTAssertTrue(item.history.isEmpty)
        }
    }

    func testDisablingAutomaticHistoryPreservesPriorRevisionsPhotosAndRecovery() throws {
        let initial = try KakaVaultArchive.create(keyData: keyData)
        var document = initial.document
        var login = KakaItem(kind: .login)
        login.title = "Example"
        login.password = "first"
        login.attachments = [KakaAttachment(name: "1.png", data: Data([1])),
                             KakaAttachment(name: "2.png", data: Data([2]))]
        try document.save(login, at: start)
        login = try XCTUnwrap(document.items.first)
        login.password = "second"
        try document.save(login, at: start.addingTimeInterval(1))
        let previous = try XCTUnwrap(document.items.first)
        let original = try XCTUnwrap(previous.history.first)

        for value in ["second", "third", "", "fourth"] {
            login = try XCTUnwrap(document.items.first)
            let current = login.currentPassword
            login.password = value
            login.note += "A"
            try document.save(login, recordPasswordChange: false)
            let saved = try XCTUnwrap(document.items.first)
            XCTAssertEqual(saved.password, value)
            if value == "second" { XCTAssertEqual(saved.currentPassword, current) }
            XCTAssertEqual(saved.history, [original])
            XCTAssertEqual(saved.attachments, previous.attachments)
        }
        let bytes = try initial.updating(document).bytes
        var reopened = try KakaVaultArchive.open(bytes, keyData: keyData).document
        XCTAssertEqual(reopened, document)
        try reopened.restore(original.id, for: login.id)
        XCTAssertEqual(reopened.items.first?.password, original.password)
        XCTAssertEqual(reopened.items.first?.history.last, original)
    }

    func testPasswordHistorySurvivesEditsClearingRestorationAndReopening() throws {
        let initial = try KakaVaultArchive.create(keyData: keyData)
        var document = initial.document
        let composed = "  test-password-Café  "
        let decomposed = "  test-password-Cafe\u{301}  "
        for kind in KakaKind.allCases where kind.hasPassword {
            var original = KakaItem(kind: kind)
            original.title = kind.rawValue
            original.password = composed
            try document.save(original, at: start)
            var edited = try XCTUnwrap(document.items.last)
            edited.note = "New note"
            edited.favorite = true
            try document.save(edited, at: start.addingTimeInterval(1))
            edited = try XCTUnwrap(document.items.last)
            XCTAssertTrue(edited.history.isEmpty)
            edited.password = decomposed
            try document.save(edited, at: start.addingTimeInterval(2))
            edited = try XCTUnwrap(document.items.last)
            let first = try XCTUnwrap(edited.history.first)
            XCTAssertEqual(Data(first.password.utf8), Data(composed.utf8))
            XCTAssertEqual(first.replacedAt, start.addingTimeInterval(2))
            edited.password = ""
            if kind == .password {
                expect(.invalidItem, try document.save(edited, at: start.addingTimeInterval(3)))
                XCTAssertEqual(document.items.last?.history.count, 1)
            } else {
                try document.save(edited, at: start.addingTimeInterval(3))
                XCTAssertEqual(document.items.last?.password, "")
                XCTAssertEqual(document.items.last?.history.count, 2)
            }
            try document.restore(first.id, for: edited.id, at: start.addingTimeInterval(4))
            let restored = try XCTUnwrap(document.items.last)
            XCTAssertEqual(Data(restored.password.utf8), Data(composed.utf8))
            XCTAssertEqual(restored.history.map { Data($0.password.utf8) }, [Data(decomposed.utf8), Data(composed.utf8)])
            XCTAssertEqual(restored.history.last?.id, first.id)
            XCTAssertEqual(restored.createdAt, start)
            XCTAssertEqual(restored.updatedAt, start.addingTimeInterval(4))
            XCTAssertTrue(restored.favorite)
            XCTAssertEqual(restored.note, "New note")
        }
        let bytes = try initial.updating(document).bytes
        XCTAssertNil(bytes.range(of: Data("test-password".utf8)))
        let recovered = try KakaVaultArchive.open(bytes, keyData: keyData).document
        XCTAssertEqual(recovered, document)
        for item in recovered.items {
            XCTAssertEqual(Data(item.password.utf8), Data(composed.utf8))
            let latest = try XCTUnwrap(item.history.first)
            XCTAssertEqual(Data(latest.password.utf8), Data(decomposed.utf8))
        }
    }

    func testRevisionsBelongToOneItemAndDeletionPersists() throws {
        let archive = try KakaVaultArchive.create(keyData: keyData)
        var document = archive.document
        var one = KakaItem(kind: .password)
        one.title = "First"
        one.password = "original"
        try document.save(one, at: start)
        one = try XCTUnwrap(document.items.first)
        one.password = "replacement"
        try document.save(one, at: start.addingTimeInterval(1))
        let revision = try XCTUnwrap(document.items.first?.history.first)
        var two = KakaItem(kind: .password)
        two.title = "Second"
        two.password = "other"
        try document.save(two, at: start)
        expect(.invalidItem, try document.restore(revision.id, for: two.id))
        XCTAssertEqual(document.items.last?.password, two.password)
        try document.remove(one.id)
        expect(.invalidItem, try document.restore(revision.id, for: one.id))
        expect(.invalidItem, try document.remove(one.id))
        let saved = try archive.updating(document)
        let items = try KakaVaultArchive.open(saved.bytes, keyData: keyData).document.items
        XCTAssertEqual(items.map(\.id), [two.id])
        XCTAssertTrue(try XCTUnwrap(items.first).history.isEmpty)
    }

    func testInvalidFieldsAndAttachmentsDoNotMutateDocument() throws {
        var document = KakaVaultDocument()
        var note = KakaItem(kind: .note)
        note.title = "   \n"
        expect(.invalidItem, try document.save(note))
        note.title = "Note"
        note.password = "unsupported"
        expect(.invalidItem, try document.save(note))

        var album = KakaItem(kind: .photos)
        album.title = "Photos"
        expect(.invalidItem, try document.save(album))
        let file = KakaAttachment(name: "one", data: Data([1]))
        album.attachments = [file, file]
        expect(.invalidItem, try document.save(album))
        album.attachments = [KakaAttachment(name: "empty", data: Data())]
        expect(.tooLarge, try document.save(album))
        album.attachments = [KakaAttachment(name: "large", data: Data(count: KakaAttachment.maxBytes + 1))]
        expect(.tooLarge, try document.save(album))
        album.attachments = (0...KakaAttachment.maxCount).map { KakaAttachment(name: String($0), data: Data([1])) }
        expect(.tooLarge, try document.save(album))
        XCTAssertTrue(document.items.isEmpty)
        album.attachments.removeLast()
        try document.save(album)
        XCTAssertEqual(document.items.first?.attachments.count, KakaAttachment.maxCount)
    }

    func testTotalAttachmentLimitIsCheckedAcrossItemsBeforeWriting() throws {
        let archive = try KakaVaultArchive.create(keyData: keyData)
        try store.create("Files", archive: archive)
        var document = archive.document
        let payload = Data(count: KakaAttachment.maxBytes)
        for index in 0...(KakaVaultArchive.maxBytes / payload.count) {
            var item = KakaItem(kind: .photos)
            item.title = "Album \(index)"
            item.attachments = [KakaAttachment(name: "attachment.png", data: payload)]
            try document.save(item, at: start)
        }
        expect(.tooLarge, try archive.updating(document))
        XCTAssertEqual(try store.exportData(for: "Files"), archive.bytes)
    }

    func testInvalidKeyLengthIsRejectedOnCreateAndOpen() throws {
        let archive = try KakaVaultArchive.create(keyData: keyData)
        for count in [0, 16, 31, 33] {
            XCTAssertThrowsError(try KakaVaultArchive.create(keyData: Data(count: count)))
            XCTAssertThrowsError(try KakaVaultArchive.open(archive.bytes, keyData: Data(count: count)))
        }
    }

    func testWrongKeyCorruptionAndTruncationAreRejected() throws {
        let archive = try KakaVaultArchive.create(keyData: keyData)
        let bytes = archive.bytes
        XCTAssertNotEqual(try archive.updating(archive.document).bytes, bytes)
        expect(.authentication, try KakaVaultArchive.open(bytes, keyData: Data(count: 32)))
        for invalid in [Data(), Data(bytes.dropLast()), bytes + Data([0])] {
            expect(.invalidFile, try KakaVaultArchive.open(invalid, keyData: keyData))
        }
        let prefix = Data("PassLock.Vault/1\n".utf8)
        for index in [0, prefix.count - 2] {
            var malformed = bytes
            malformed[index] ^= 0xff
            expect(.invalidFile, try KakaVaultArchive.open(malformed, keyData: keyData))
        }
        for index in [prefix.count + 1, bytes.count / 2, bytes.count - 1] {
            var changed = bytes
            changed[index] ^= 1
            expect(.authentication, try KakaVaultArchive.open(changed, keyData: keyData))
        }
    }

    func testDamagedImportCannotInstallACopyOrBookmark() throws {
        var bytes = try KakaVaultArchive.create(keyData: keyData).bytes
        bytes[bytes.count - 1] ^= 1
        let source = directory.appendingPathComponent("Copy.passlock")
        try bytes.write(to: source)
        func verify(_ data: Data) throws {
            _ = try KakaVaultArchive.open(data, keyData: keyData)
        }
        let destination = KakaVaultStore(directory: directory.appendingPathComponent("Other"))
        expect(.authentication, try destination.importVault(from: source, validate: verify))
        XCTAssertTrue(try destination.list().isEmpty)
        #if os(macOS)
        let catalog = KakaMacVaultFiles(directory: directory.appendingPathComponent("Bookmarks"))
        expect(.authentication, try catalog.open(source, excluding: [], validate: verify))
        XCTAssertTrue(catalog.restore(excluding: []).isEmpty)
        #endif
        XCTAssertEqual(try Data(contentsOf: source), bytes)
    }

    func testEmptyMarkerUpgradePreservesVaultIdentityAndRejectsReplay() throws {
        let id = UUID()
        let marker = Data("PassLock.Empty/1\n\(id.uuidString)".utf8)
        try marker.write(to: directory.appendingPathComponent("Old.passlock"))
        XCTAssertEqual(try store.list(), ["Old"])
        let bytes = try store.exportData(for: "Old")
        XCTAssertNil(KakaVaultArchive.emptyID(in: marker + Data([0])))
        let oldID = try XCTUnwrap(KakaVaultArchive.emptyID(in: bytes))
        let archive = try KakaVaultArchive.create(id: oldID, keyData: keyData)
        let unrelated = try KakaVaultArchive.create(keyData: keyData)
        expect(.conflict, try store.save(unrelated, for: "Old", replacing: bytes))
        try store.save(archive, for: "Old", replacing: bytes)
        expect(.conflict, try store.save(unrelated, for: "Old", replacing: archive.bytes))
        expect(.conflict, try store.save(archive, for: "Old", replacing: bytes))
        let saved = try store.exportData(for: "Old")
        XCTAssertNil(KakaVaultArchive.emptyID(in: saved))
        let reopened = try KakaVaultArchive.open(saved, keyData: keyData)
        XCTAssertEqual(reopened.document.id, id)
        XCTAssertTrue(reopened.document.items.isEmpty)
    }

    func testSameClockEditsAndDeletedDraftsCannotOverwrite() throws {
        var document = KakaVaultDocument()
        var item = KakaItem(kind: .note)
        item.title = "Initial"
        try document.save(item, at: start)
        let stale = try XCTUnwrap(document.items.first)
        var edited = stale
        edited.title = "New"
        try document.save(edited, at: start)
        expect(.conflict, try document.save(stale, at: start))
        XCTAssertEqual(document.items.first?.title, "New")
        try document.remove(stale.id)
        expect(.conflict, try document.save(stale))
        XCTAssertTrue(document.items.isEmpty)
    }

    func testConflictingEditsAndDifferentDocumentCannotOverwriteNewerData() throws {
        let initial = try KakaVaultArchive.create(keyData: keyData)
        try store.create("Vault", archive: initial)
        var document = initial.document
        var item = KakaItem(kind: .note)
        item.title = "Note"
        try document.save(item, at: start)
        let stale = try XCTUnwrap(document.items.first)
        item = stale
        item.note = "edit to retain"
        try document.save(item, at: start.addingTimeInterval(1))
        expect(.conflict, try document.save(stale, at: start.addingTimeInterval(2)))
        expect(.conflict, try initial.updating(KakaVaultDocument()))
        let saved = try initial.updating(document)
        try store.save(saved, for: "Vault", replacing: initial.bytes)
        let secondWindow = KakaVaultStore(directory: directory)
        expect(.conflict, try secondWindow.save(initial, for: "Vault", replacing: initial.bytes))
        let reopened = try KakaVaultArchive.open(store.exportData(for: "Vault"), keyData: keyData)
        XCTAssertEqual(reopened.document.items.first?.note, "edit to retain")
        XCTAssertEqual(reopened.bytes, saved.bytes)
    }

    #if os(macOS)
    func testMacBookmarkReopensAfterAtomicSaveAndRejectsStaleWindow() throws {
        let bookmarks = directory.appendingPathComponent("Bookmarks")
        let path = directory.appendingPathComponent("Studio.passlock")
        let catalog = KakaMacVaultFiles(directory: bookmarks)
        let initial = try KakaVaultArchive.create(keyData: keyData)
        let name = try catalog.create(at: path, excluding: [], archive: initial)
        let bookmark = try XCTUnwrap(catalog.bookmarkID(for: name))
        var document = initial.document
        var item = KakaItem(kind: .login)
        item.title = "Work"
        item.password = "synthetic-value"
        try document.save(item)
        let saved = try initial.updating(document)
        try catalog.save(saved, for: name, replacing: initial.bytes)
        XCTAssertEqual(try Data(contentsOf: path), saved.bytes)
        let reopened = KakaMacVaultFiles(directory: bookmarks)
        XCTAssertEqual(reopened.restore(excluding: []), [name])
        XCTAssertEqual(reopened.bookmarkID(for: name), bookmark)
        XCTAssertEqual(try KakaVaultArchive.open(reopened.data(for: name), keyData: keyData).document, document)
        expect(.conflict, try reopened.save(initial, for: name, replacing: initial.bytes))
        XCTAssertEqual(try reopened.data(for: name), saved.bytes)
    }
    #endif
}
