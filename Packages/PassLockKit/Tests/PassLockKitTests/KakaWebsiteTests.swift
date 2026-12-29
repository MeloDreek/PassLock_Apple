import CryptoKit
import Foundation
import XCTest
@testable import PassLockKit

final class KakaWebsiteTests: XCTestCase {
    func testBrowserURLKeepsWebPathsAndRejectsOtherSchemes() {
        XCTAssertEqual(KakaWebsite(url: " example.org:8443/login?a=1#tab ").browserURL?.absoluteString,
                       "https://example.org:8443/login?a=1#tab")
        XCTAssertEqual(KakaWebsite(url: "http://example.org/a%20b").browserURL?.absoluteString,
                       "http://example.org/a%20b")
        XCTAssertEqual(KakaWebsite(url: "2001:db8::1").browserURL?.absoluteString, "https://[2001:db8::1]")
        for value in ["", "file:///tmp/demo", "javascript:alert(1)", "app://open", "https://", "https://user@example.org"] {
            XCTAssertNil(KakaWebsite(url: value).browserURL)
        }
    }

    private let key = SymmetricKey(size: .bits256)
    private var keyData: Data { key.withUnsafeBytes { Data($0) } }

    private func login(_ websites: [String], user: String = "person") -> KakaItem {
        var item = KakaItem(kind: .login)
        item.title = "Test login"
        item[.username] = user
        item.websites = websites.map { KakaWebsite(url: $0) }
        item.password = "initial"
        return item
    }

    private func document(_ items: [KakaItem]) throws -> KakaVaultDocument {
        var document = KakaVaultDocument()
        for item in items { try document.save(item) }
        return document
    }

    // Synthetic records independent of the current Swift encoder.
    private func legacyVault(schema: Int = 1) throws -> Data {
        let id = UUID()
        let created = Date(timeIntervalSinceReferenceDate: 123_456_000)
        var old: [String: Any] = [
            "id": UUID().uuidString, "kind": "login", "title": "Original", "note": "Keep me",
            "createdAt": created, "updatedAt": created.addingTimeInterval(20), "favorite": true, "attachments": [],
            "history": [["id": UUID().uuidString, "password": "previous", "replacedAt": created.addingTimeInterval(10)]],
            "values": ["username": "person", "website": "primary.test", "password": "current"]
        ]
        if schema == 2 {
            old["websites"] = ["primary.test", "secondary.test"]
            old["values"] = ["username": "person", "password": "current"]
        }
        let clear = try PropertyListSerialization.data(
            fromPropertyList: ["id": id.uuidString, "schema": schema, "items": [old]], format: .binary, options: 0
        )
        let prefix = Data("PassLock.Vault/1\n".utf8) + withUnsafeBytes(of: id.uuid) { Data($0) }
        let header = prefix + withUnsafeBytes(of: UInt32(clear.count + 28).bigEndian) { Data($0) }
        return header + (try XCTUnwrap(AES.GCM.seal(clear, using: key, authenticating: header).combined))
    }

    func testLegacyCredentialsHaveStableIDsAndUseAvailableDatesAcrossDevices() throws {
        for version in [1, 2] {
            let bytes = try legacyVault(schema: version)
            let first = try KakaVaultArchive.open(bytes, keyData: keyData)
            let second = try KakaVaultArchive.open(bytes, keyData: keyData)
            XCTAssertEqual(first.document, second.document)
            XCTAssertEqual(first.bytes, bytes)
            let item = try XCTUnwrap(first.document.items.first)
            XCTAssertEqual(item.websites.map(\.url), version == 1 ? ["primary.test"] : ["primary.test", "secondary.test"])
            XCTAssertEqual(Set(item.websites.map(\.id)).count, item.websites.count)
            XCTAssertTrue(item.websites.allSatisfy { $0.createdAt == item.createdAt })
            XCTAssertEqual(item.history.first?.createdAt, item.createdAt)
            XCTAssertEqual(item.currentPassword?.createdAt, item.createdAt.addingTimeInterval(10))
            XCTAssertEqual(item.currentPassword?.password, "current")
            let saved = try first.updating(first.document)
            XCTAssertEqual(try KakaVaultArchive.open(saved.bytes, keyData: keyData).document, first.document)
        }
    }

    func testOldEncryptedRecordGainsAndLosesSitesWithoutChangingPasswordHistory() throws {
        let bytes = try legacyVault()
        let archive = try KakaVaultArchive.open(bytes, keyData: keyData)
        XCTAssertEqual(archive.bytes, bytes)
        var target = archive.document
        var edit = try XCTUnwrap(target.items.first)
        XCTAssertEqual(edit.websites.map(\.url), ["primary.test"])
        XCTAssertEqual(edit.history.map(\.password), ["previous"])
        edit.websites.append(KakaWebsite(url: "https://alias.test/login"))
        try target.save(edit)
        let saved = try archive.updating(target)
        XCTAssertNil(saved.bytes.range(of: Data("alias.test".utf8)))
        let reopened = try KakaVaultArchive.open(saved.bytes, keyData: keyData)
        XCTAssertEqual(reopened.document, target)
        var copy = reopened.document
        edit = copy.items[0]
        XCTAssertEqual(edit.note, "Keep me")
        XCTAssertTrue(edit.favorite)
        XCTAssertEqual(edit.history, archive.document.items[0].history)
        edit.password = "changed"
        try copy.save(edit)
        XCTAssertEqual(copy.items[0].history.map(\.password), ["current", "previous"])
        try copy.restore(copy.items[0].history[0].id, for: edit.id)
        edit = copy.items[0]
        XCTAssertEqual(edit.websites.map(\.url), ["primary.test", "https://alias.test/login"])
        edit[.website] = ""
        XCTAssertEqual(edit.site, "https://alias.test/login")
        edit.websites = []
        try copy.save(edit)
        let last = try KakaVaultArchive.open(reopened.updating(copy).bytes, keyData: keyData).document
        XCTAssertTrue(last.items[0].websites.isEmpty)
        XCTAssertEqual(last.items[0].history, edit.history)
        XCTAssertEqual(last.items[0].password, "current")
    }

    func testEveryWebsiteTemplateKeepsDraftRowsAndNormalizesOnCommitOnly() throws {
        let archive = try KakaVaultArchive.create(keyData: keyData)
        var target = archive.document
        let rows = ["  one.test  ", "", "one.test", "\n", "two.test", "two.test/path", "two.test/Path"]
        for kind in KakaKind.allCases where kind.fields.contains(.website) {
            var item = KakaItem(kind: kind)
            item.title = kind.rawValue
            if kind.hasPassword { item.password = "test" }
            for row in rows { item.websites.append(KakaWebsite(url: row)) }
            XCTAssertEqual(item.websites.map(\.url), rows)
            try target.save(item)
        }
        let copy = try KakaVaultArchive.open(archive.updating(target).bytes, keyData: keyData)
        XCTAssertEqual(copy.document.items.count, 6)
        for item in copy.document.items {
            XCTAssertEqual(item.websites.map(\.url), ["one.test", "two.test", "two.test/path", "two.test/Path"])
            XCTAssertEqual(item[.website], "one.test")
            XCTAssertEqual(item.websiteHosts, ["one.test", "two.test"])
        }
        var bad = KakaItem(kind: .note)
        bad.title = "Invalid"
        bad.websites = [KakaWebsite(url: "site.test"), KakaWebsite(url: "other.test")]
        XCTAssertThrowsError(try target.save(bad))
    }

    func testCandidateHostsUseOnlyExplicitValidWebAddresses() {
        let item = login([
            "HTTPS://Portal.Example.test.:443/sign-in", "portal.example.test/new", "http://app.example.test:8080",
            "localhost:8000", "https://[::1]/login", "https://bücher.test", "xn--bcher-kva.test/login",
            "accounts.test/login?next=https://redirect.test/", "https://[invalid]/",
            "file:///Users/test", "https://not a host", "ftp://example.test", "https://safe.test@other.test",
            "https://", "https://.bad.test", "https://wrong.test:99999", "https://evil.test%2Fother"
        ])
        XCTAssertEqual(item.websiteHosts, ["portal.example.test", "app.example.test", "localhost", "::1",
                                           "xn--bcher-kva.test", "accounts.test"])
    }

    func testSharedAliasesMergeOnceInLocalOrderAndKeepBothPreservesEveryURL() throws {
        let a = login(["one.test", "two.test", "third.test"])
        let b = login(["four.test", "third.test", "https://TWO.test/login"])
        var local = try document([a])
        let source = try document([b])
        let expectedWebsites = local.items[0].websites + source.items[0].websites.filter { $0.url != "third.test" }
        let match = KakaImportPlan(source: source, destination: local)
        XCTAssertEqual(match.rows.first?.status, .conflict)
        XCTAssertEqual(match.rows.first?.local?.id, a.id)
        XCTAssertTrue(match.rows[0].allowed.contains(.merge))
        try local.apply(match, decisions: [b.id: .merge])
        XCTAssertEqual(local.items[0].websites, expectedWebsites)
        XCTAssertEqual(KakaImportPlan(source: source, destination: local).rows.first?.status, .duplicate)

        var changed = local
        var edit = changed.items[0]
        edit.websites.append(KakaWebsite(url: "only-in-copy.test"))
        try changed.save(edit)
        let kept = KakaImportPlan(source: changed, destination: local)
        XCTAssertEqual(kept.rows.first?.status, .conflict)
        try local.apply(kept, decisions: [edit.id: .keepBoth])
        XCTAssertEqual(local.items[1].websites, changed.items[0].websites)
        XCTAssertNotEqual(local.items[1].id, a.id)
        XCTAssertEqual(KakaImportPlan(source: changed, destination: local).rows.first?.status, .duplicate)
    }

    func testAliasConflictsRequireSameUserAndUnambiguousTarget() throws {
        let a = login(["one.test", "two.test"])
        let b = login(["third.test"])
        let local = try document([a, b])
        let ambiguous = login(["two.test", "third.test"])
        let other = login(["one.test"], user: "other")
        let rows = KakaImportPlan(source: try document([ambiguous, other]), destination: local).rows
        XCTAssertEqual(rows.map(\.status), [.conflict, .new])
        XCTAssertNil(rows[0].local)
        XCTAssertFalse(rows[0].allowed.contains(.merge))

        let x = login(["one.test", "x.test"])
        let y = login(["two.test", "y.test"])
        let split = KakaImportPlan(source: try document([x, y]), destination: local)
        XCTAssertTrue(split.rows[0].allowed.contains(.merge))
        XCTAssertFalse(split.rows[1].allowed.contains(.merge))
    }
}
