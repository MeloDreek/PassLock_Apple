import CryptoKit
import Foundation
import XCTest
@testable import KakaAutoFillKit
import PassLockKit

final class KakaAutoFillTests: XCTestCase {
    private func login(user: String = "person", site: String = "example.test") -> KakaItem {
        var item = KakaItem(kind: .login)
        item.title = "Sample"
        item[.username] = user
        item[.website] = site
        item.password = "sample-current"
        return item
    }

    func testHostNormalizationMatchesBareNamesAndHTTPURLsOnly() {
        for (input, output) in [
            (" Example.TEST. ", "example.test"),
            ("HTTPS://EXAMPLE.test:8443/a?next=https://other.test", "example.test"),
            ("https://bücher.test/sign-in", "xn--bcher-kva.test"),
            ("example.test/login#https://other.test", "example.test"),
            ("http://user.example.test/", "user.example.test"),
            ("[2001:0db8::1]:80", "2001:db8::1"),
            ("::1", "::1"),
            ("localhost:8443", "localhost")
        ] {
            XCTAssertEqual(KakaFillHost.normalize(input), output)
            XCTAssertEqual(KakaFillHost.normalize(output), output)
        }
        for input in [
            "", "https://", "//example.test", "file:///foo", "ftp://example.test",
            "https://sample@other.test", "https://sample.test:pass@other.test", "a.test\\@other.test",
            "https://%65xample.test", "example.test%00.other.test", "exa\u{200b}mple.test", "a b.test",
            "a..test", ".example.test", "bad-.test", "x.test:65536", "x.test:0", "x.test:bad",
            "https://x.test:99999999999999999999999999999", "https://x.test:", "https://[invalid]"
        ] {
            XCTAssertNil(KakaFillHost.normalize(input), input)
        }
    }

    func testProjectionOnlyIncludesCurrentWebsiteLoginsAndEmailAccounts() throws {
        var document = KakaVaultDocument()
        var item = login()
        item.websites += [
            KakaWebsite(url: "https://example.test/path?token=discard"),
            KakaWebsite(url: "http://Alias.test:9000/login"),
            KakaWebsite(url: "ftp://unused.test")
        ]
        item.note = "never include this note"
        item.attachments = [KakaAttachment(name: "attachment.jpg", data: Data("photo contents".utf8))]
        try document.save(item)
        item = document.items[0]
        item.password = "updated"
        try document.save(item)

        var mail = KakaItem(kind: .email)
        mail.title = "Mail"
        mail[.email] = "person@example.test"
        mail[.website] = "mail.example.test"
        mail.password = "mail password"
        try document.save(mail)
        try document.save(login(user: "  "))
        try document.save(login(site: "ftp://invalid.test"))
        var retired = login()
        try document.save(retired)
        retired = try XCTUnwrap(document.items.last)
        retired.password = ""
        try document.save(retired)
        for kind in [KakaKind.password, .wifi, .server, .license, .api, .note] {
            var other = KakaItem(kind: kind)
            other.title = kind.rawValue
            if kind.hasPassword { other.password = "unused" }
            if kind.fields.contains(.username) { other[.username] = "person" }
            if kind.fields.contains(.website) { other[.website] = "example.test" }
            try document.save(other)
        }

        let entries = document.autoFillEntries
        XCTAssertEqual(entries.map(\.id), [item.id, mail.id])
        XCTAssertEqual(entries.map(\.username), ["person", "person@example.test"])
        XCTAssertEqual(entries.map(\.hosts), [["example.test", "alias.test"], ["mail.example.test"]])
        XCTAssertEqual(entries.map(\.password), ["updated", "mail password"])
        let encoded = try JSONEncoder().encode(entries)
        for forbidden in ["token=discard", "sample-current", "unused", "attachment", "never include", "history"] {
            XCTAssertNil(encoded.range(of: Data(forbidden.utf8)))
        }
    }

    func testExactIdentityCannotCrossHostsUsersVaultsOrGenerations() throws {
        var document = KakaVaultDocument()
        var first = login()
        first.websites.append(KakaWebsite(url: "www.example.test"))
        try document.save(first)
        try document.save(login(user: "second"))
        let snapshot = KakaFillSnapshot(vaultID: document.id, entries: document.autoFillEntries)
        let entry = try XCTUnwrap(snapshot.entries.first)
        let id = snapshot.recordIdentifier(for: entry, host: "example.test")
        XCTAssertEqual(snapshot.resolve(recordIdentifier: id, username: entry.username,
                                        host: "https://EXAMPLE.test/login"), entry)
        for domain in ["other.test", "www.example.test", "example.test.other.test", "exampl\u{435}.test", ""] {
            XCTAssertNil(snapshot.resolve(recordIdentifier: id, username: entry.username, host: domain))
        }
        XCTAssertNil(snapshot.resolve(recordIdentifier: id, username: "second", host: "example.test"))
        for changed in [
            KakaFillSnapshot(vaultID: document.id, entries: snapshot.entries),
            KakaFillSnapshot(generation: snapshot.generation, vaultID: UUID(), entries: snapshot.entries)
        ] {
            XCTAssertNil(changed.resolve(recordIdentifier: id, username: entry.username, host: "example.test"))
        }
    }

    func testImportEditRemovalAndPasswordByteChangesRefreshTheProjection() throws {
        var source = KakaVaultDocument()
        var item = login(site: "https://primary.test/path")
        item.password = "\u{e9}"
        try source.save(item)
        var document = KakaVaultDocument()
        try document.apply(KakaImportPlan(source: source, destination: document), decisions: [:])
        let original = document.autoFillEntries
        XCTAssertEqual(original.first?.hosts, ["primary.test"])
        item = document.items[0]
        item.password = "e\u{301}"
        try document.save(item)
        XCTAssertNotEqual(document.autoFillEntries, original)
        item = document.items[0]
        item[.website] = "secondary.test"
        try document.save(item)
        XCTAssertEqual(document.autoFillEntries.first?.hosts, ["secondary.test"])
        try document.remove(item.id)
        XCTAssertTrue(document.autoFillEntries.isEmpty)
    }

    func testIndependentReaderRejectsTamperingOldBytesAndMissingKeys() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let keys = MemoryKeys()
        let writer = KakaFillStore(directory: directory, keys: keys)
        let reader = KakaFillStore(directory: directory, keys: keys)
        XCTAssertNil(try reader.read())
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        XCTAssertNil(try keys.read())
        var document = KakaVaultDocument()
        try document.save(login())
        let original = KakaFillSnapshot(vaultID: document.id, entries: document.autoFillEntries)
        try writer.replace(original)
        XCTAssertEqual(try reader.read(), original)
        XCTAssertTrue(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        let url = directory.appendingPathComponent("credentials.bin")
        let encrypted = try Data(contentsOf: url)
        for secret in ["Sample", "person", "example.test", "sample-current"] {
            XCTAssertNil(encrypted.range(of: Data(secret.utf8)))
        }
        var modified = encrypted
        modified[modified.count - 1] ^= 1
        try modified.write(to: url)
        XCTAssertThrowsError(try reader.read())
        let next = KakaFillSnapshot(vaultID: UUID(), entries: [])
        try writer.replace(next)
        XCTAssertEqual(try reader.read(), next)
        try encrypted.write(to: url)
        XCTAssertThrowsError(try reader.read())
        try writer.invalidate()
        XCTAssertNil(try reader.read())
        XCTAssertNil(try keys.read())
        try encrypted.write(to: url)
        XCTAssertNil(try reader.read())
        XCTAssertNil(try keys.read())
        try writer.invalidate()
        try writer.invalidate()
    }

    func testAuthorizationEpochExpiresOpenPickersAndFailsClosedWhenRemoved() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let keys = MemoryKeys()
        let writer = KakaFillStore(directory: directory, keys: keys)
        let reader = KakaFillStore(directory: directory, keys: keys)
        XCTAssertThrowsError(try reader.authorizationID())
        var document = KakaVaultDocument()
        try document.save(login())
        let snapshot = KakaFillSnapshot(vaultID: document.id, entries: document.autoFillEntries)
        try writer.replace(snapshot)
        let first = try reader.authorizationID()
        keys.locked = true
        try writer.resetAuthorization()
        let second = try reader.authorizationID()
        XCTAssertNotEqual(first, second)
        XCTAssertThrowsError(try reader.read())
        keys.locked = false
        XCTAssertEqual(try reader.read(), snapshot)
        try writer.replace(snapshot)
        XCTAssertNotEqual(try reader.authorizationID(), second)
        let epoch = directory.appendingPathComponent("authorization")
        try Data("invalid".utf8).write(to: epoch)
        XCTAssertThrowsError(try reader.authorizationID())
        XCTAssertThrowsError(try reader.read())
        try FileManager.default.removeItem(at: epoch)
        XCTAssertThrowsError(try reader.authorizationID())
        XCTAssertThrowsError(try reader.read())
        try writer.replace(snapshot)
        try writer.invalidate()
        XCTAssertThrowsError(try reader.authorizationID())
    }

    func testWebsiteThumbnailsAreOptionalAndBoundToThePublication() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = KakaFillStore(directory: directory, keys: MemoryKeys())
        let snapshot = KakaFillSnapshot(vaultID: UUID(), entries: [])
        let icons = ["private.example": Data("image".utf8)]
        try store.replace(snapshot)
        try store.publishThumbnails(icons, for: snapshot.generation)
        let file = directory.appendingPathComponent("thumbnails.bin")
        XCTAssertNil(try Data(contentsOf: file).range(of: Data("private.example".utf8)))
        XCTAssertEqual(store.thumbnails(for: snapshot.generation), icons)
        XCTAssertTrue(store.thumbnails(for: UUID()).isEmpty)
        try Data("broken".utf8).write(to: file)
        XCTAssertTrue(store.thumbnails(for: snapshot.generation).isEmpty)
        XCTAssertEqual(try store.read()?.generation, snapshot.generation)
        try store.publishThumbnails(icons, for: snapshot.generation)
        try store.replace(KakaFillSnapshot(vaultID: UUID(), entries: []))
        XCTAssertTrue(store.thumbnails(for: snapshot.generation).isEmpty)
        try store.invalidate()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testSharedDirectoryAliasCannotRedirectReadsOrDeleteAnotherFile() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let other = root.appendingPathComponent("other")
        let link = root.appendingPathComponent("link")
        try files.createDirectory(at: other, withIntermediateDirectories: true)
        try files.createSymbolicLink(at: link, withDestinationURL: other)
        let marker = other.appendingPathComponent("authorization")
        let value = Data(UUID().uuidString.utf8)
        try value.write(to: marker)
        let store = KakaFillStore(directory: link, keys: MemoryKeys())
        XCTAssertThrowsError(try store.authorizationID())
        XCTAssertThrowsError(try store.resetAuthorization())
        XCTAssertThrowsError(try store.invalidate())
        XCTAssertEqual(try Data(contentsOf: marker), value)
    }

    func testLockedKeychainStillRemovesSharedFileAndFailedUpdateCannotServeOldCredentials() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let keys = MemoryKeys()
        let writer = KakaFillStore(directory: directory, keys: keys)
        var document = KakaVaultDocument()
        try document.save(login())
        let snapshot = KakaFillSnapshot(vaultID: document.id, entries: document.autoFillEntries)
        try writer.replace(snapshot)
        keys.locked = true
        XCTAssertThrowsError(try writer.read())
        XCTAssertThrowsError(try writer.invalidate())
        keys.locked = false
        XCTAssertNil(try writer.read())
        try writer.replace(snapshot)
        keys.locked = true
        XCTAssertThrowsError(try writer.replace(KakaFillSnapshot(vaultID: UUID(), entries: [])))
        keys.locked = false
        XCTAssertNil(try writer.read())
    }
}

/// Each test exclusively owns a synchronous, in-memory keychain substitute.
private final class MemoryKeys: KakaFillKeys, @unchecked Sendable {
    var locked = false
    private var key: SymmetricKey?
    private enum Failure: Error { case locked }

    func read() throws -> SymmetricKey? {
        guard !locked else { throw Failure.locked }
        return key
    }

    func replace(_ key: SymmetricKey) throws {
        guard !locked else { throw Failure.locked }
        self.key = key
    }

    func remove() throws {
        guard !locked else { throw Failure.locked }
        key = nil
    }
}
