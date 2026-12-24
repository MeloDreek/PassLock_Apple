import CryptoKit
import Foundation
import XCTest
@testable import PassLockKit

final class KakaImportPlanTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 765_000_000)

    private func login(_ username: String = "test", password: String = "initial",
                       website: String = "https://example.test/login") -> KakaItem {
        var item = KakaItem(kind: .login)
        item.title = "Same title"
        item[.username] = username
        item[.website] = website
        item.password = password
        return item
    }

    private func photo(_ name: String) -> KakaAttachment {
        KakaAttachment(name: name + ".png", data: Data(name.utf8))
    }

    private func document(_ items: [KakaItem]) throws -> KakaVaultDocument {
        var doc = KakaVaultDocument()
        for item in items { try doc.save(item, at: start) }
        return doc
    }

    private func changingPassword(_ original: KakaVaultDocument, to password: String, after seconds: Double) throws -> KakaVaultDocument {
        var result = original
        var entry = try XCTUnwrap(original.items.first)
        entry.password = password
        try result.save(entry, at: start.addingTimeInterval(seconds))
        return result
    }

    func testAllCategoriesSurviveTransferWithoutRegeneratingHistoryOrPictures() throws {
        let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let original = try KakaVaultArchive.create(keyData: key)
        var source = original.document
        for kind in KakaKind.allCases {
            var item = KakaItem(kind: kind)
            item.title = kind.rawValue
            item.attachments = [photo("one"), photo("two")]
            item.favorite = true
            item.note = "First line\nSecond line"
            for field in kind.fields { item[field] = field.rawValue }
            try source.save(item, at: start)
            if kind.hasPassword {
                var edited = try XCTUnwrap(source.items.last)
                edited.password = "updated"
                try source.save(edited, at: start.addingTimeInterval(1))
            }
        }
        let sourceBytes = try original.updating(source).bytes
        let copy = try KakaVaultArchive.open(sourceBytes, keyData: key).document
        let local = try KakaVaultArchive.create(keyData: key)
        var target = local.document
        let plan = KakaImportPlan(source: copy, destination: target)
        XCTAssertEqual(plan.rows.count, KakaKind.allCases.count)
        XCTAssertTrue(plan.rows.allSatisfy { $0.status == .new && $0.defaultAction == .add })
        try target.apply(plan, decisions: [:])
        XCTAssertEqual(target.id, local.document.id)
        let returned = try KakaVaultArchive.open(local.updating(target).bytes, keyData: key).document
        XCTAssertEqual(returned.items, source.items)
        let repeatPlan = KakaImportPlan(source: returned, destination: source)
        XCTAssertTrue(repeatPlan.rows.allSatisfy { $0.status == .duplicate && $0.allowed == [.skip] })
        try source.apply(repeatPlan, decisions: [:])
        XCTAssertEqual(source, copy)
    }

    func testDuplicateWithDifferentIDsAndSourceRepeatsAreFiltered() throws {
        var first = login()
        first.attachments = [photo("one")]
        var second = login()
        second.attachments = [photo("one")]
        let source = try document([first, second, login(password: "new"), login("other")])
        var target = KakaVaultDocument()
        let plan = KakaImportPlan(source: source, destination: target)
        XCTAssertEqual(plan.rows.map(\.status), [.new, .duplicate, .conflict, .new])
        XCTAssertFalse(plan.rows[2].allowed.contains(.merge))
        try target.apply(plan, decisions: [:])
        XCTAssertEqual(target.items.map(\.account), ["test", "other"])
        let fresh = try document([second])
        let repeatPlan = KakaImportPlan(source: fresh, destination: target)
        XCTAssertEqual(repeatPlan.rows.first?.status, .duplicate)
        XCTAssertThrowsError(try target.apply(repeatPlan, decisions: [second.id: .keepBoth]))
        XCTAssertEqual(target.items.count, 2)
    }

    func testAccountHintsDoNotMergeDifferentUsernamesOrHosts() throws {
        let local = try document([login()])
        let otherUsers = [login("second"), login(website: "other.test"), login(""), login(password: "changed", website: "ExAmPle.test")]
        let plan = KakaImportPlan(source: try document(otherUsers), destination: local)
        XCTAssertEqual(plan.rows.map(\.status), [.new, .new, .new, .conflict])
        XCTAssertTrue(plan.rows[3].allowed.contains(.merge))
        XCTAssertEqual(plan.rows[3].defaultAction, .skip)
        let ambiguous = try document([login(), login(password: "different")])
        let one = try document([login(password: "candidate")])
        let match = try XCTUnwrap(KakaImportPlan(source: one, destination: ambiguous).rows.first)
        XCTAssertNil(match.local)
        XCTAssertEqual(match.status, .conflict)
        XCTAssertFalse(match.allowed.contains(.merge))
    }

    func testMergeUnitesLocalAndImportedValuesPreservesByteSensitiveHistoryAndIsIdempotent() throws {
        let originalPassword = "  Caf\u{00e9}  "
        let importedPassword = "  Cafe\u{0301}  "
        var a = login(password: "older")
        a.note = "A"
        a.favorite = true
        a.attachments = [photo("same"), photo("local")]
        var b = login(password: "previous")
        b.note = "B"
        b.attachments = [photo("same"), photo("imported")]
        var local = try changingPassword(document([a]), to: originalPassword, after: 1)
        let source = try changingPassword(document([b]), to: importedPassword, after: 2)
        let before = local
        let plan = KakaImportPlan(source: source, destination: local)
        try local.apply(plan, decisions: [:])
        XCTAssertEqual(local, before)
        try local.apply(plan, decisions: [b.id: .merge])
        let item = try XCTUnwrap(local.items.first)
        XCTAssertEqual(item.id, a.id)
        XCTAssertTrue(item.favorite)
        XCTAssertEqual(item.note, "A\n\nB")
        XCTAssertEqual(item.attachments.map(\.name), ["same.png", "local.png", "imported.png"])
        XCTAssertEqual(Data(item.password.utf8), Data(importedPassword.utf8))
        XCTAssertEqual(item.history.map { Data($0.password.utf8) },
                       [originalPassword, "previous", "older"].map { Data($0.utf8) })
        XCTAssertEqual(source.items.first?.note, "B")
        let repeatPlan = KakaImportPlan(source: source, destination: local)
        XCTAssertEqual(repeatPlan.rows.first?.status, .duplicate)
        try local.apply(repeatPlan, decisions: [:])
        XCTAssertEqual(local.items, [item])
    }

    func testStandalonePasswordsWithNoSiteRequireExplicitReviewEvenForEquivalentUnicode() throws {
        var a = KakaItem(kind: .password)
        a.title = "Gate"
        a.password = "Caf\u{00e9}"
        var b = KakaItem(kind: .password)
        b.title = "Gate"
        b.password = "Cafe\u{0301}"
        var target = try document([a])
        let source = try document([b])
        let plan = KakaImportPlan(source: source, destination: target)
        XCTAssertEqual(plan.rows.first?.status, .conflict)
        XCTAssertEqual(plan.rows.first?.defaultAction, .skip)
        try target.apply(plan, decisions: [b.id: .merge])
        XCTAssertEqual(Data(target.items[0].password.utf8), Data(b.password.utf8))
        XCTAssertEqual(target.items[0].history.map { Data($0.password.utf8) }, [Data(a.password.utf8)])
        XCTAssertEqual(KakaImportPlan(source: source, destination: target).rows.first?.status, .duplicate)
    }

    func testSameIDWithEditedFieldsKeepsMissingLocalValuesAndOriginalHistoryTime() throws {
        var local = try document([login()])
        var source = try changingPassword(local, to: "new", after: 10)
        var edited = source.items[0]
        edited.title = "Renamed"
        edited[.website] = ""
        edited[.username] = "changed"
        try source.save(edited)
        let plan = KakaImportPlan(source: source, destination: local)
        XCTAssertEqual(plan.rows.first?.status, .conflict)
        try local.apply(plan, decisions: [edited.id: .merge])
        XCTAssertEqual(local.items.count, 1)
        XCTAssertEqual(local.items[0].site, "https://example.test/login")
        XCTAssertEqual(local.items[0].account, "changed")
        XCTAssertEqual(local.items[0].history, edited.history)
        XCTAssertEqual(local.items[0].history.first?.replacedAt, start.addingTimeInterval(10))
    }

    func testKeepBothRekeysACollisionAndRecognizesTheCopyOnReimport() throws {
        var local = try document([login()])
        let original = local.items[0]
        let source = try changingPassword(local, to: "new", after: 10)
        let plan = KakaImportPlan(source: source, destination: local)
        try local.apply(plan, decisions: [original.id: .keepBoth])
        XCTAssertEqual(local.items.count, 2)
        XCTAssertEqual(local.items[0], original)
        XCTAssertNotEqual(local.items[1].id, original.id)
        XCTAssertEqual(local.items[1].history, source.items[0].history)
        let repeatPlan = KakaImportPlan(source: source, destination: local)
        XCTAssertEqual(repeatPlan.rows.first?.status, .duplicate)
        try local.apply(repeatPlan, decisions: [:])
        XCTAssertEqual(local.items.count, 2)
    }

    func testDifferentKindWithCollidingIdentifierCannotBeMerged() throws {
        var target = try document([login()])
        var note = KakaItem(kind: .note)
        note.title = "Private note"
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(note)) as? [String: Any])
        object["id"] = target.items[0].id.uuidString
        let changed = try JSONDecoder().decode(KakaItem.self, from: JSONSerialization.data(withJSONObject: object))
        let plan = KakaImportPlan(source: try document([changed]), destination: target)
        XCTAssertEqual(plan.rows.first?.status, .conflict)
        XCTAssertFalse(plan.rows[0].allowed.contains(.merge))
        XCTAssertThrowsError(try target.apply(plan, decisions: [changed.id: .merge]))
        try target.apply(plan, decisions: [changed.id: .keepBoth])
        XCTAssertEqual(target.items.map(\.kind), [.login, .note])
    }

    func testStaleUnknownAndInvalidDecisionsAreRejectedAtomically() throws {
        var target = try document([login()])
        let original = target
        let source = try document([login("first"), login(password: "changed")])
        let plan = KakaImportPlan(source: source, destination: target)
        XCTAssertThrowsError(try target.apply(plan, decisions: [source.items[1].id: .add]))
        XCTAssertThrowsError(try target.apply(plan, decisions: [UUID(): .skip]))
        XCTAssertEqual(target, original)
        try target.save(login("modified"))
        XCTAssertThrowsError(try target.apply(plan, decisions: [:]))
        XCTAssertEqual(target.items.map(\.account), ["test", "modified"])
    }

    func testRejectedPhotoOverflowRollsBackAllEarlierAdds() throws {
        var local = login()
        local.attachments = (0..<KakaAttachment.maxCount).map { photo(String($0)) }
        var target = try document([local])
        var incoming = login()
        incoming.attachments = [photo("one more")]
        let source = try document([login("new"), incoming])
        let plan = KakaImportPlan(source: source, destination: target)
        let original = target
        XCTAssertThrowsError(try target.apply(plan, decisions: [incoming.id: .merge])) {
            XCTAssertEqual($0 as? KakaVaultError, .tooLarge)
        }
        XCTAssertEqual(target, original)
    }

    func testTwoWayMergePreservesNotesWithoutAppendingTheOriginalAgain() throws {
        var one = KakaItem(kind: .note)
        one.title = "Instructions"
        one.note = "North\n\nEast"
        var two = KakaItem(kind: .note)
        two.title = one.title
        two.note = "South  "
        var phone = try document([one])
        var mac = try document([two])
        try mac.apply(KakaImportPlan(source: phone, destination: mac), decisions: [one.id: .merge])
        try phone.apply(KakaImportPlan(source: mac, destination: phone), decisions: [two.id: .merge])
        XCTAssertEqual(phone.items[0].note, "South  \n\nNorth\n\nEast")
        XCTAssertEqual(KakaImportPlan(source: phone, destination: mac).rows.first?.status, .duplicate)
        XCTAssertEqual(KakaImportPlan(source: mac, destination: phone).rows.first?.status, .duplicate)
    }

    func testCombinedVaultLimitRejectsEvenIfEachInputFitsSeparately() throws {
        let payload = Data(count: KakaAttachment.maxBytes)
        let items = (0...(KakaVaultArchive.maxBytes / KakaAttachment.maxBytes)).map { index in
            var item = KakaItem(kind: .photos)
            item.title = "Set \(index)"
            item.attachments = [KakaAttachment(name: "image.png", data: payload)]
            return item
        }
        let source = try document(Array(items.prefix(4)))
        var local = try document(Array(items.dropFirst(4)))
        let original = local
        let plan = KakaImportPlan(source: source, destination: local)
        XCTAssertThrowsError(try local.apply(plan, decisions: [:])) {
            XCTAssertEqual($0 as? KakaVaultError, .tooLarge)
        }
        XCTAssertEqual(local, original)
    }
}
