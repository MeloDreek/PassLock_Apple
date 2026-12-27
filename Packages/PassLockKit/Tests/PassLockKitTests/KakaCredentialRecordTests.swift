import Foundation
import XCTest
@testable import PassLockKit

final class KakaCredentialRecordTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 765_432_100)

    func testPasswordIDsTrackCommittedVersionsAcrossEveryPasswordTemplate() throws {
        for kind in KakaKind.allCases where kind.hasPassword {
            var document = KakaVaultDocument()
            var draft = KakaItem(kind: kind)
            draft.title = kind.rawValue
            draft[.password] = " Café "
            try document.save(draft, at: start)
            draft = document.items[0]
            let original = try XCTUnwrap(draft.currentPassword)
            XCTAssertEqual(draft.passwords, [original])
            XCTAssertEqual(original.createdAt, start)
            XCTAssertNil(original.replacedAt)

            draft.password = "unfinished"
            draft.password = original.password
            draft.favorite.toggle()
            try document.save(draft, at: start.addingTimeInterval(1))
            draft = document.items[0]
            XCTAssertEqual(draft.passwords, [original])

            // Unicode-equivalent text with different bytes is a new password.
            draft.password = " Cafe\u{301} "
            let changed = start.addingTimeInterval(2)
            try document.save(draft, at: changed)
            draft = document.items[0]
            let current = try XCTUnwrap(draft.currentPassword)
            XCTAssertNotEqual(current.id, original.id)
            XCTAssertEqual(current.createdAt, changed)
            XCTAssertEqual(draft.history.map(\.id), [original.id])
            XCTAssertEqual(draft.history.first?.createdAt, start)
            XCTAssertEqual(draft.history.first?.replacedAt, changed)

            if kind != .password {
                draft.password = ""
                try document.save(draft, at: start.addingTimeInterval(3))
                XCTAssertNil(document.items[0].currentPassword)
                XCTAssertEqual(document.items[0].passwords.count, 2)
                XCTAssertTrue(document.items[0].passwords.allSatisfy { $0.replacedAt != nil })
            }
            let restored = start.addingTimeInterval(4)
            try document.restore(original.id, for: draft.id, at: restored)
            draft = document.items[0]
            XCTAssertEqual(draft.currentPassword?.createdAt, restored)
            XCTAssertEqual(Data(draft.password.utf8), Data(original.password.utf8))
            XCTAssertEqual(draft.history.map(\.id), [current.id, original.id])
            XCTAssertEqual(Set(draft.passwords.map(\.id)).count, 3)
            XCTAssertEqual(draft.passwords.filter { $0.replacedAt == nil }.count, 1)
        }
    }

    func testEditingAndReorderingSitesRetainsIdentityAndOnlyChangesRelevantDates() throws {
        var document = KakaVaultDocument()
        var draft = KakaItem(kind: .login)
        draft.title = "Account"
        draft[.website] = "one.test"
        draft.websites.append(KakaWebsite(url: "two.test"))
        try document.save(draft, at: start)
        draft = document.items[0]
        let original = draft.websites
        XCTAssertTrue(original.allSatisfy { $0.createdAt == start && $0.updatedAt == start })

        draft.websites.reverse()
        draft.websites[1].url = "  one.test "
        draft.websites.append(KakaWebsite(url: "two.test"))
        try document.save(draft, at: start.addingTimeInterval(1))
        draft = document.items[0]
        XCTAssertEqual(draft.websites, Array(original.reversed()))

        draft.websites[0].url = "two.test/path"
        draft.websites.append(KakaWebsite(url: "three.test"))
        let edited = start.addingTimeInterval(2)
        try document.save(draft, at: edited)
        let sites = document.items[0].websites
        XCTAssertEqual(sites.map(\.url), ["two.test/path", "one.test", "three.test"])
        XCTAssertEqual(sites[0].id, original[1].id)
        XCTAssertEqual(sites[0].createdAt, start)
        XCTAssertEqual(sites[0].updatedAt, edited)
        XCTAssertEqual(sites[1], original[0])
        XCTAssertEqual(sites[2].createdAt, edited)
        XCTAssertEqual(sites[2].updatedAt, edited)
    }

    func testImportOfRestoredPasswordRetainsTheActiveLifetimeAndOriginalIDs() throws {
        var target = KakaVaultDocument()
        var login = KakaItem(kind: .login)
        login.title = "Account"
        login.password = "original"
        try target.save(login, at: start)
        var source = target
        login = source.items[0]
        let original = try XCTUnwrap(login.currentPassword)
        login.password = "another"
        try source.save(login, at: start.addingTimeInterval(2))
        try source.restore(original.id, for: login.id, at: start.addingTimeInterval(3))

        let plan = KakaImportPlan(source: source, destination: target)
        try target.apply(plan, decisions: [login.id: .merge])
        XCTAssertEqual(target.items[0].passwords, source.items[0].passwords)
        XCTAssertEqual(KakaImportPlan(source: source, destination: target).rows.first?.status, .duplicate)
    }

    func testDivergingEditsToTheSameWebsiteKeepBothAddressesAfterExplicitMerge() throws {
        var target = KakaVaultDocument()
        var login = KakaItem(kind: .login)
        login.title = "Account"
        login[.website] = "original.test"
        try target.save(login, at: start)
        var source = target
        login = source.items[0]
        login.websites[0].url = "local.test"
        try target.save(login, at: start.addingTimeInterval(1))
        login.websites[0].url = "remote.test"
        try source.save(login, at: start.addingTimeInterval(2))
        let plan = KakaImportPlan(source: source, destination: target)
        try target.apply(plan, decisions: [login.id: .merge])
        let sites = target.items[0].websites
        XCTAssertEqual(sites.map(\.url), ["local.test", "remote.test"])
        XCTAssertEqual(Set(sites.map(\.id)).count, 2)
        XCTAssertEqual(sites.first?.id, login.websites[0].id)
        XCTAssertEqual(sites.last?.updatedAt, source.items[0].websites[0].updatedAt)
        XCTAssertEqual(KakaImportPlan(source: source, destination: target).rows.first?.status, .duplicate)
    }

    private typealias Fields = [String: Any]

    private func wire(_ sites: [String]) throws -> Fields {
        var document = KakaVaultDocument()
        var item = KakaItem(kind: .login)
        item.title = "Account"
        item[.username] = "person"
        item.websites = sites.map { KakaWebsite(url: $0) }
        item.password = "first"
        try document.save(item, at: start)
        item = document.items[0]
        item.password = "second"
        try document.save(item, at: start.addingTimeInterval(1))
        let data = try JSONEncoder().encode(document)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? Fields)
    }

    func testSchemaThreeStoresOnlyObjectArraysForSingleAndMultipleCredentials() throws {
        for sites in [["one.test"], ["one.test", "two.test"]] {
            let payload = try wire(sites)
            XCTAssertEqual(payload["schema"] as? Int, 3)
            let item = try XCTUnwrap((payload["items"] as? [Fields])?.first)
            let values = try XCTUnwrap(item["values"] as? Fields)
            XCTAssertEqual(values["username"] as? String, "person")
            XCTAssertNil(values["website"])
            XCTAssertNil(values["password"])
            XCTAssertNil(item["history"])
            let addresses = try XCTUnwrap(item["websites"] as? [Fields])
            let passwords = try XCTUnwrap(item["passwords"] as? [Fields])
            XCTAssertEqual(addresses.compactMap { $0["url"] as? String }, sites)
            XCTAssertEqual(passwords.compactMap { $0["password"] as? String }.sorted(), ["first", "second"])
            XCTAssertTrue((addresses + passwords).allSatisfy { $0["id"] != nil && $0["createdAt"] != nil })
            XCTAssertTrue(addresses.allSatisfy { $0["updatedAt"] != nil })
            XCTAssertEqual(passwords.compactMap { $0["replacedAt"] as? Double }.count, 1)
        }
    }

    func testRejectsMislabelledMixedAndAmbiguousCredentialRecords() throws {
        let payload = try wire(["one.test", "two.test"])
        let item = try XCTUnwrap((payload["items"] as? [Fields])?.first)
        func reject(_ fields: Fields, schema: Int = 3, line: UInt = #line) throws {
            var copy = payload
            copy["items"] = [fields]
            copy["schema"] = schema
            let data = try JSONSerialization.data(withJSONObject: copy)
            XCTAssertThrowsError(try JSONDecoder().decode(KakaVaultDocument.self, from: data).validate(), line: line)
        }
        for version in [1, 2, 4] { try reject(item, schema: version) }
        for name in ["website", "password"] {
            var invalid = item
            invalid["values"] = [name: "legacy"]
            try reject(invalid)
        }
        var invalid = item
        invalid["websites"] = ["one.test", "two.test"]
        try reject(invalid)
        var passwords = try XCTUnwrap(item["passwords"] as? [Fields])
        for index in passwords.indices { passwords[index].removeValue(forKey: "replacedAt") }
        invalid = item
        invalid["passwords"] = passwords
        try reject(invalid)
        var websites = try XCTUnwrap(item["websites"] as? [Fields])
        let duplicateID = websites[0]["id"]
        websites[1]["id"] = duplicateID
        invalid = item
        invalid["websites"] = websites
        try reject(invalid)
    }
}
