import CryptoKit
import Foundation
@testable import PassLockKit
import XCTest

final class KakaLegacyMigrationTests: XCTestCase {
    private let files = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    private let family = "recordType_family"
    private var destination: URL { root.appendingPathComponent("Vaults") }
    private var journal: URL { root.appendingPathComponent("State/receipts") }
    private var store: KakaVaultStore { KakaVaultStore(directory: destination) }
    private var names: [String: String] {
        ["recordType_password": "Personal", family: "Family", "recordType_company": "Work",
         "recordType_other": "Other", "website": "Websites", "CopiedPasswords": "Copies"]
    }

    override func setUpWithError() throws {
        try files.createDirectory(at: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try files.removeItem(at: root)
    }

    private func migration() throws -> KakaLegacyMigration {
        try KakaLegacyMigration(directory: destination, journalURL: journal, key: key)
    }

    private func encrypted(_ object: Any) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: object)
        let box = try AES.GCM.seal(data, using: SymmetricKey(data: key))
        return try XCTUnwrap(box.combined).base64EncodedData()
    }

    private func note(_ id: String, text: String = "First", owner: String = "owner",
                      vault: String = "recordType_family", assets: [String] = []) throws -> KakaLegacyRecord {
        let fields: [String: Any] = ["recordType": vault, "recordId": id, "userID": owner,
                                     "storageType": "secretNotes", "notes": text, "customTitle": "Note",
                                     "isCollection": false, "createDate": 100, "assetIdArray": assets]
        return try KakaLegacyRecord(vault: vault, id: id, data: encrypted(fields))
    }

    func testEveryLockAndProfileMustBeReadable() throws {
        let reader = try KakaLegacyReader(keyData: key)
        XCTAssertFalse(try reader.verify(locks: [], passcode: nil))
        let off = try encrypted(["isPasswordEnble": false])
        XCTAssertFalse(try reader.verify(locks: [off], passcode: nil))
        for pin in ["0123", "001234"] {
            let on = try encrypted(["isPasswordEnble": true, "password": pin] as [String: Any])
            XCTAssertTrue(try reader.verify(locks: [off, on], passcode: nil))
            XCTAssertTrue(try reader.verify(locks: [on, off], passcode: pin))
            XCTAssertThrowsError(try reader.verify(locks: [off, on], passcode: "1111")) {
                XCTAssertEqual($0 as? KakaLegacyError, .incorrectPasscode)
            }
            let invalid = try encrypted(["isPasswordEnble": true, "password": "abcd"] as [String: Any])
            for bad in [invalid, try encrypted(["isPasswordEnble": 0]), Data([1])] {
                XCTAssertThrowsError(try reader.verify(locks: [on, bad], passcode: pin)) {
                    XCTAssertEqual($0 as? KakaLegacyError, .invalidLock)
                }
            }
        }
        XCTAssertEqual(try reader.profileID(nil), "")
        XCTAssertEqual(try reader.profileID(encrypted(["userID": "owner"])), "owner")
        for bad in [Data(), try encrypted(["unknown": 1])] {
            XCTAssertThrowsError(try reader.profileID(bad)) {
                XCTAssertEqual($0 as? KakaLegacyError, .invalidIdentity)
            }
        }
    }

    func testPreviewQuarantinesBadInputsAndNeverWrites() throws {
        let input = root.appendingPathComponent("Legacy")
        let book = input.appendingPathComponent(family)
        try files.createDirectory(at: book, withIntermediateDirectories: true)
        let originals = try ["good": note("good").data, "corrupt": Data([1, 2]),
                             "mismatch": note("not-mismatch").data,
                             "foreign": note("foreign", owner: "another").data,
                             "missing": note("missing", assets: ["not-found"]).data,
                             "misfiled": note("misfiled", vault: "recordType_other").data]
        for (name, bytes) in originals {
            try bytes.write(to: book.appendingPathComponent(name + ".json"))
        }
        let outside = root.appendingPathComponent("external")
        try note("link").data.write(to: outside)
        try files.createSymbolicLink(at: book.appendingPathComponent("link.json"), withDestinationURL: outside)
        let before = try files.subpathsOfDirectory(atPath: root.path).sorted()
        let source = try KakaLegacyLocal.load(root: input, owner: "owner")
        XCTAssertEqual(source.records.count, originals.count)
        XCTAssertEqual(source.failures, 1)
        let flow = try migration()
        let preview = try flow.preview(local: [source], names: names)
        XCTAssertEqual(preview.failures, 6)
        XCTAssertEqual(preview.groups.flatMap(\.rows).count, 1)
        XCTAssertThrowsError(try flow.preview(local: [], cloud: .init(owner: "", records: []), names: names))
        XCTAssertThrowsError(try flow.commit(preview, selecting: []))
        XCTAssertThrowsError(try flow.commit(preview, selecting: [Data([1])]))
        XCTAssertEqual(try files.subpathsOfDirectory(atPath: root.path).sorted(), before)
        for (name, bytes) in originals {
            XCTAssertTrue(try Data(contentsOf: book.appendingPathComponent(name + ".json")) == bytes)
        }
    }

    func testSelectionSurvivesNameCollisionEditRenameAndOlderCloudVersion() throws {
        let original = try KakaVaultArchive.create(keyData: key)
        try store.create("Family", archive: original)
        let local = try KakaLegacySource(owner: "owner", records: [note("a"), note("b")])
        // Independent encryption and an outer owner on the verified private cloud record.
        let cloud = try KakaLegacySource(owner: "owner", records: [note("a", owner: ""),
                                                                  note("b", text: "Older")])
        let flow = try migration()
        let preview = try flow.preview(local: [local], cloud: cloud, names: names)
        XCTAssertEqual(preview.failures, 0)
        XCTAssertEqual(preview.imported, 0)
        XCTAssertEqual(preview.duplicates, 1)
        let rows = preview.groups.flatMap(\.rows)
        let conflicts = rows.filter(\.conflict)
        XCTAssertEqual(conflicts.count, 2)
        let selected = try XCTUnwrap(rows.first { !$0.conflict })
        let output = try flow.commit(preview, selecting: [selected.id], excluding: ["family 2"])
        XCTAssertEqual(output, ["Family 3"])
        XCTAssertTrue(try store.exportData(for: "Family") == original.bytes)
        XCTAssertThrowsError(try flow.commit(preview, selecting: [selected.id])) {
            XCTAssertEqual($0 as? KakaLegacyError, .stale)
        }
        let opened = try KakaVaultArchive.open(store.exportData(for: "Family 3"), keyData: key)
        XCTAssertEqual(opened.document.items, [try selected.restored(using: KakaLegacyReader(keyData: key))])
        var document = opened.document
        var edited = try selected.restored(using: KakaLegacyReader(keyData: key))
        edited.note = "Newer"
        try document.save(edited)
        let newer = try opened.updating(document)
        try store.save(newer, for: "Family 3", replacing: opened.bytes)
        try store.rename("Family 3", to: "Renamed")
        let restarted = try migration()
        let again = try restarted.preview(local: [local], cloud: cloud, names: names)
        XCTAssertEqual(again.skipped, 2)
        XCTAssertEqual(again.groups.flatMap(\.rows).map(\.id), conflicts.map(\.id))
        let copies = try restarted.commit(again, selecting: Set(conflicts.map(\.id)))
        XCTAssertEqual(copies.count, 2)
        let notes = try copies.flatMap { try KakaVaultArchive.open(store.exportData(for: $0), keyData: key).document.items }
        XCTAssertEqual(Set(notes.map(\.note)), ["First", "Older"])
        XCTAssertTrue(try store.exportData(for: "Renamed") == newer.bytes)
        let complete = try restarted.preview(local: [local], cloud: cloud, names: names)
        XCTAssertTrue(complete.groups.isEmpty)
        XCTAssertEqual(complete.skipped, 4)
        let changed = try KakaLegacySource(owner: "owner", records: [note("a", text: "Earlier")])
        let proposed = try restarted.preview(local: [], cloud: changed, names: names)
        XCTAssertEqual(proposed.groups.flatMap(\.rows).map(\.conflict), [true])
        XCTAssertTrue(try store.exportData(for: "Renamed") == newer.bytes)
    }

    func testOfflineItemsStaySeparateAndSharedAttachmentIDsAreQuarantined() throws {
        let flow = try migration()
        let offline = try note("offline", owner: "")
        let local = KakaLegacySource(owner: "owner", records: [offline])
        let shared = try KakaLegacySource(owner: "owner", records: [note("offline", owner: "")])
        let preview = try flow.preview(local: [local, shared], cloud: shared, names: names)
        XCTAssertEqual(preview.skipped, 1)
        XCTAssertEqual(preview.groups.count, 2)
        XCTAssertEqual(Set(try preview.groups.flatMap(\.rows).map { try $0.restored(using: KakaLegacyReader(keyData: key)).id }).count, 2)

        let bytes = try XCTUnwrap(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        let image = try XCTUnwrap(AES.GCM.seal(bytes, using: SymmetricKey(data: key)).combined)
        let valid = try note("local", assets: ["image"])
        let foreign = try note("foreign", owner: "another", assets: ["image"])
        let buffer = KakaLegacyImageBuffer()
        try buffer.insert(image, for: "image")
        let only = KakaLegacySource(owner: "owner", records: [valid], images: buffer)
        let usable = try flow.preview(local: [only], names: names)
        XCTAssertEqual(try usable.groups.first?.rows.first?.restored(using: KakaLegacyReader(keyData: key)).attachments.first?.data, bytes)
        let ambiguous = KakaLegacySource(owner: "owner", records: [valid, foreign], images: buffer)
        let denied = try flow.preview(local: [ambiguous], names: names)
        XCTAssertTrue(denied.groups.isEmpty)
        XCTAssertGreaterThanOrEqual(denied.failures, 2)

        for book in [family, "recordType_other"] {
            let folder = root.appendingPathComponent(book + "/password_file")
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try (book == family ? image : Data([0])).write(to: folder.appendingPathComponent("image"))
        }
        let scanned = try KakaLegacyLocal.load(root: root, owner: "owner")
        XCTAssertTrue(scanned.imageIDs.isEmpty)
        XCTAssertGreaterThan(scanned.failures, 0)
    }

    func testCloudDatesAndLanguageChangesDoNotCreateConflicts() throws {
        let record = try note("synced")
        let remote = KakaLegacyRecord(vault: family, id: record.id, data: record.data,
                                      createdAt: Date(timeIntervalSince1970: 332),
                                      modifiedAt: Date(timeIntervalSince1970: 450))
        let copied = try KakaLegacyRecord(vault: "CopiedPasswords", id: "generated",
                                         data: encrypted(["passwordID": "generated", "password": "synthetic"]))
        let flow = try migration()
        let preview = try flow.preview(local: [], cloud: .init(owner: "owner", records: [remote, copied]), names: names)
        let synced = try XCTUnwrap(preview.groups.first?.rows.first)
        XCTAssertEqual(synced.updatedAt, Date(timeIntervalSince1970: 450))
        let ids = Set(preview.groups.flatMap(\.rows).map(\.id))
        XCTAssertEqual(ids.count, 2)
        _ = try flow.commit(preview, selecting: ids)
        var translated = names
        translated["CopiedPasswords"] = "Kopierte Passwörter"
        let next = try flow.preview(local: [.init(owner: "owner", records: [record, copied])], names: translated)
        XCTAssertTrue(next.groups.isEmpty)
        XCTAssertEqual(next.skipped, 2)
    }

    func testCloudBookmarkWithoutPayloadIDUsesServerNameAndRemainsOptIn() throws {
        let record = try KakaLegacyRecord(vault: "website", id: "server-bookmark",
            data: encrypted(["websiteUrl": "https://example.test/path", "webName": "Example"]))
        let source = KakaLegacySource(owner: "owner", records: [record])
        let flow = try migration()
        let preview = try flow.preview(local: [], cloud: source, names: names)
        XCTAssertEqual(preview.failures, 0)
        XCTAssertEqual(preview.groups.count, 1)
        let group = try XCTUnwrap(preview.groups.first)
        XCTAssertTrue(group.auxiliary)
        let row = try XCTUnwrap(group.rows.first)
        XCTAssertTrue(row.fromCloud)
        let output = try flow.commit(preview, selecting: [row.id])
        let bytes = try store.exportData(for: XCTUnwrap(output.first))
        let document = try KakaVaultArchive.open(bytes, keyData: key).document
        XCTAssertEqual(document.items.first?.websites.first?.url, "https://example.test/path")
        XCTAssertTrue(document.autoFillEntries.isEmpty)
        let retry = try migration().preview(local: [], cloud: source, names: names)
        XCTAssertEqual(retry.skipped, 1)
        XCTAssertTrue(retry.groups.isEmpty)
    }

    func testCloudBookmarkFallbackRejectsLocalInvalidAndForeignRecords() throws {
        func bookmark(_ id: String, _ fields: [String: Any]) throws -> KakaLegacyRecord {
            try KakaLegacyRecord(vault: "website", id: id, data: encrypted(fields))
        }
        let local = try KakaLegacySource(owner: "owner", records: [
            bookmark("local-file", ["host": "example.test"])
        ])
        let remote = try KakaLegacySource(owner: "owner", records: [
            bookmark("mismatched", ["recordWebId": "other-full-id", "host": "example.test"]),
            bookmark("malformed", ["recordWebId": 123, "host": "example.test"]),
            bookmark("foreign", ["userID": "other", "host": "example.test"]),
            bookmark("empty", ["webName": "No URL"])
        ])
        let preview = try migration().preview(local: [local], cloud: remote, names: names)
        XCTAssertTrue(preview.groups.isEmpty)
        XCTAssertEqual(preview.failures, 5)
    }

    func testVerifiedCloudOwnerRecoversOnlyMatchingOrphansAsOptIn() throws {
        let local = try KakaLegacySource(owner: "other", records: [
            note("saved"), note("orphan"), note("foreign", owner: "other"), note("offline", owner: "")
        ])
        let bookmark = try KakaLegacyRecord(vault: "website", id: "new-server-name",
            data: encrypted(["recordWebId": "", "host": "example.test"]))
        let cloud = try KakaLegacySource(owner: "owner", records: [note("saved"), bookmark])
        let result = try migration().preview(local: [local], cloud: cloud, names: names, recoverMatchingAccountOnly: true)
        let rows = result.groups.flatMap(\.rows)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows.filter(\.fromCloud).count, 2)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertEqual(result.failures, 0)
        XCTAssertEqual(result.groups.filter(\.auxiliary).count, 2)
        let item = try XCTUnwrap(rows.first { !$0.fromCloud })
        XCTAssertTrue(try item.restored(using: KakaLegacyReader(keyData: key)).note == "First")
        let unverified = try migration().preview(local: [local], names: names, recoverMatchingAccountOnly: true)
        XCTAssertTrue(unverified.groups.isEmpty)
    }

    func testReturningOutputInvalidatesAReimportPreview() throws {
        let source = try KakaLegacySource(owner: "owner", records: [note("returning")])
        let flow = try migration()
        let initial = try flow.preview(local: [source], names: names)
        let selection = Set(initial.groups.flatMap(\.rows).map(\.id))
        let output = try flow.commit(initial, selecting: selection)
        let vault = destination.appendingPathComponent(try XCTUnwrap(output.first) + KakaVaultStore.suffix)
        let away = root.appendingPathComponent("Away.passlock")
        try files.moveItem(at: vault, to: away)
        let retry = try flow.preview(local: [source], names: names)
        XCTAssertEqual(retry.groups.count, 1)
        try files.moveItem(at: away, to: vault)
        XCTAssertThrowsError(try flow.commit(retry, selecting: selection)) {
            XCTAssertEqual($0 as? KakaLegacyError, .stale)
        }
        XCTAssertEqual(try store.list(), output)
    }

    func testInterruptedBatchReconcilesReceiptsAgainstAuthenticatedOutput() throws {
        let source = try KakaLegacySource(owner: "owner",
                                          records: [note("a"), note("b", vault: "recordType_other")])
        let flow = try migration()
        let preview = try flow.preview(local: [source], names: names)
        try files.createDirectory(at: destination, withIntermediateDirectories: true)
        // Occupy the second path with an unrecognized file after preview.
        let blocked = destination.appendingPathComponent("Other.passlock")
        let sentinel = Data("unrelated".utf8)
        try sentinel.write(to: blocked)
        XCTAssertThrowsError(try flow.commit(preview, selecting: Set(preview.groups.flatMap(\.rows).map(\.id))))
        XCTAssertEqual(try Data(contentsOf: blocked), sentinel)
        let first = try store.exportData(for: "Family")
        try files.moveItem(at: blocked, to: root.appendingPathComponent("preserved"))
        let restarted = try migration()
        let retry = try restarted.preview(local: [source], names: names)
        XCTAssertEqual(retry.skipped, 1)
        XCTAssertEqual(retry.groups.map(\.name), ["Other"])
        XCTAssertEqual(try restarted.commit(retry, selecting: Set(retry.groups.flatMap(\.rows).map(\.id))), ["Other"])
        XCTAssertTrue(try store.exportData(for: "Family") == first)
        XCTAssertTrue(try restarted.preview(local: [source], names: names).groups.isEmpty)
        try Data([0]).write(to: journal)
        XCTAssertThrowsError(try restarted.preview(local: [source], names: names))
        XCTAssertEqual(try store.list(), ["Family", "Other"])
    }

    func testUIKitUpgradeFixtureReadbackAndAlternateLocalSource() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["PASSLOCK_UPGRADE_FIXTURE"],
              let compatibility = environment["PASSLOCK_FIXTURES"] else {
            throw XCTSkip("The isolated UIKit upgrade and compatibility fixtures are optional.")
        }
        let legacy = URL(fileURLWithPath: path)
        let key = try Data(contentsOf: URL(fileURLWithPath: compatibility).appendingPathComponent("Key/legacy-aes256.key"))
        let books = try Data(contentsOf: legacy.appendingPathComponent("GroupDefaults/kICloud_PassBooksKey.txt"))
        let local = legacy.appendingPathComponent("Local")
        // UIKit created these records offline. Keep the empty owner namespace
        // when the same files are later discovered in a different local sandbox.
        let group = try KakaLegacyLocal.load(root: local, owner: "", books: books)
        XCTAssertEqual(group.records.count, 48)
        XCTAssertEqual(group.imageIDs.count, 48)
        let flow = try KakaLegacyMigration(directory: destination, journalURL: journal, key: key)
        let preview = try flow.preview(local: [group], names: names)
        XCTAssertEqual(preview.failures, 0)
        XCTAssertEqual(preview.skipped, 0)
        XCTAssertEqual(preview.groups.count, 4)
        let selected = preview.groups.flatMap(\.rows)
        XCTAssertEqual(selected.count, 48)
        XCTAssertFalse(selected.contains(where: \.conflict))
        let output = try flow.commit(preview, selecting: Set(selected.map(\.id)))
        XCTAssertEqual(output.count, 4)
        let reopened = try output.flatMap { name in
            try KakaVaultArchive.open(store.exportData(for: name), keyData: key).document.items
        }
        XCTAssertTrue(try reopened == selected.map { try $0.restored(using: KakaLegacyReader(keyData: key)) })
        XCTAssertEqual(Set(reopened.map(\.id)).count, 48)
        XCTAssertEqual(reopened.flatMap(\.history).count, 32)
        XCTAssertEqual(reopened.filter(\.favorite).count, 12)
        XCTAssertEqual(reopened.flatMap(\.attachments).count, 48)

        let fallback = root.appendingPathComponent("Documents")
        try files.copyItem(at: local, to: fallback)
        let documents = try KakaLegacyLocal.load(root: fallback, owner: "")
        let restarted = try KakaLegacyMigration(directory: destination, journalURL: journal, key: key)
        let retry = try restarted.preview(local: [documents], names: names)
        XCTAssertEqual(retry.failures, 0)
        XCTAssertEqual(retry.skipped, 48)
        XCTAssertTrue(retry.groups.isEmpty)
        XCTAssertEqual(Set(try store.list()), Set(output))
    }

    func testSyntheticUIKitLibraryToSelectedVaultsAndRetry() throws {
        guard let path = ProcessInfo.processInfo.environment["PASSLOCK_FIXTURES"] else {
            throw XCTSkip("Private 2.7.0 compatibility fixtures are optional.")
        }
        let legacy = URL(fileURLWithPath: path)
        let key = try Data(contentsOf: legacy.appendingPathComponent("Key/legacy-aes256.key"))
        let fixtures = legacy.appendingPathComponent("Fixtures")
        let books = try Data(contentsOf: fixtures.appendingPathComponent("GroupDefaults/kICloud_PassBooksKey.txt"))
        let local = try KakaLegacyLocal.load(root: fixtures.appendingPathComponent("Local"), owner: "synthetic-user", books: books)
        XCTAssertEqual(local.failures, 0)
        XCTAssertEqual(local.records.count, 14)
        XCTAssertEqual(local.imageIDs.count, 12)
        let flow = try KakaLegacyMigration(directory: destination, journalURL: journal, key: key)
        let preview = try flow.preview(local: [local], names: names)
        XCTAssertEqual(preview.failures, 0)
        let core = preview.groups.filter { !$0.auxiliary }
        let selected = core.flatMap(\.rows)
        XCTAssertEqual(core.count, 4)
        XCTAssertEqual(selected.count, 12)
        XCTAssertFalse(files.fileExists(atPath: destination.path))
        XCTAssertFalse(files.fileExists(atPath: journal.path))
        let output = try flow.commit(preview, selecting: Set(selected.map(\.id)))
        XCTAssertEqual(output.count, 4)
        for (group, name) in zip(core, output) {
            let document = try KakaVaultArchive.open(store.exportData(for: name), keyData: key).document
            XCTAssertTrue(try document.items == group.rows.map { try $0.restored(using: KakaLegacyReader(keyData: key)) })
            XCTAssertEqual(document.items.flatMap(\.attachments).count, 3)
            XCTAssertEqual(document.items.flatMap(\.history).count, 1)
        }
        let pending = try flow.preview(local: [local], names: names)
        XCTAssertEqual(pending.skipped, 12)
        XCTAssertEqual(pending.groups.count, 2)
        XCTAssertTrue(pending.groups.allSatisfy(\.auxiliary))
        let extra = try flow.commit(pending, selecting: Set(pending.groups.flatMap(\.rows).map(\.id)))
        for name in extra {
            let document = try KakaVaultArchive.open(store.exportData(for: name), keyData: key).document
            XCTAssertTrue(document.autoFillEntries.isEmpty)
        }
        XCTAssertEqual(try flow.preview(local: [local], names: names).skipped, 14)
    }
}
