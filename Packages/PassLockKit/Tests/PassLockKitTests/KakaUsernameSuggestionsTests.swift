import XCTest
import PassLockKit

final class KakaUsernameSuggestionsTests: XCTestCase {
    private func item(_ name: String, kind: KakaKind = .login) -> KakaItem {
        var item = KakaItem(kind: kind)
        item.title = "Example"
        item[kind == .email ? .email : .username] = name
        return item
    }

    func testOnlyLoginIdentifiersInTheSuppliedVaultAreSuggested() {
        let items = KakaKind.allCases.map { kind in
            var record = item(kind.rawValue, kind: kind)
            record.note = "Do not suggest notes"
            record[.number] = "12345"
            record[.token] = "example-token"
            record.password = "example-password"
            if kind != .email { record[.email] = "contact@example.org" }
            return record
        }
        let suggestions = KakaUsernameSuggestions(items: items)
        XCTAssertEqual(suggestions.matches("").sorted(), ["api", "email", "login", "server"])
        XCTAssertTrue(KakaUsernameSuggestions(items: []).matches("").isEmpty)
    }

    func testExcludesEditedRecordAndInvalidNamesWithoutHidingOtherUses() {
        let current = item("draft")
        let other = item("valid")
        let items = [current, other, item(""), item(" \t "), item("two\nlines")]
        XCTAssertEqual(KakaUsernameSuggestions(items: items, excluding: current.id).matches(""), ["valid"])
        let sameName = KakaUsernameSuggestions(items: [other, item("valid")], excluding: other.id)
        XCTAssertEqual(sameName.matches(""), ["valid"])
    }

    func testRanksByFrequencyThenMostRecentUpdateThenStableName() throws {
        var vault = KakaVaultDocument(id: UUID())
        for (name, timestamp) in [("older", 2), ("newer", 1), ("newer", 3), ("older", 1), ("z", 4), ("a", 4)] {
            try vault.save(item(name), at: Date(timeIntervalSince1970: TimeInterval(timestamp)))
        }
        let expected = ["newer", "older", "a", "z"]
        XCTAssertEqual(KakaUsernameSuggestions(items: vault.items).matches(""), expected)
        XCTAssertEqual(KakaUsernameSuggestions(items: vault.items.reversed()).matches(""), expected)
    }

    func testPartialMatchesPreferPrefixesBeforeApplyingLimit() {
        let names = ["dev.Alice", "dev.Alice", "Alice@example.org", "Bob", "Cat", "Dan", "Eva"]
        let suggestions = KakaUsernameSuggestions(items: names.map { item($0) })
        XCTAssertEqual(suggestions.matches("").count, 5)
        XCTAssertEqual(suggestions.matches("aLi"), ["Alice@example.org", "dev.Alice"])
        XCTAssertEqual(suggestions.matches("aLi", limit: 1), ["Alice@example.org"])
        XCTAssertEqual(suggestions.matches("alice@EXAMPLE.ORG"), ["Alice@example.org"])
        XCTAssertTrue(suggestions.matches("Alice@example.org").isEmpty)
        XCTAssertTrue(suggestions.matches("a", limit: 0).isEmpty)
        XCTAssertTrue(suggestions.matches("", limit: -1).isEmpty)
    }

    func testPreservesCaseSensitiveAndUnicodeDistinctUsernames() {
        let names = ["Admin", "admin", "caf\u{e9}", "cafe\u{301}", " first last "]
        let suggestions = KakaUsernameSuggestions(items: names.map { item($0) })
        XCTAssertEqual(suggestions.matches("Admin"), ["admin"])
        XCTAssertEqual(suggestions.matches("caf").count, 2)
        XCTAssertEqual(suggestions.matches("first"), [" first last "])
    }

    func testEmailSuggestionsOnlyReadDeclaredAddressesAndUsernames() {
        let items = KakaKind.allCases.map { kind in
            var record = item("\(kind.rawValue)@example.org", kind: kind)
            if kind != .email { record[.email] = "contact-\(kind.rawValue)@example.org" }
            record.note = "note@example.org"
            record.password = "secret@example.org"
            return record
        }
        let suggestions = KakaUsernameSuggestions(items: items, emailOnly: true)
        XCTAssertEqual(suggestions.matches("", limit: 100).sorted(), [
            "api@example.org", "contact-identity@example.org", "contact-license@example.org",
            "email@example.org", "login@example.org", "server@example.org"
        ])
    }

    func testEmailFilteringPrecedesRankingAndLimit() {
        let repeated = "Alex+home@example.co.uk"
        let current = item("editing@example.net")
        let frequentNames = ["Alex", "123456", "Alex_dev"].flatMap { name in (0..<4).map { _ in item(name) } }
        let items = frequentNames + [item("work@example.org"), item(repeated), item(repeated, kind: .email), current]
        let emails = KakaUsernameSuggestions(items: items, excluding: current.id, emailOnly: true)
        XCTAssertEqual(emails.matches("", limit: 1), [repeated])
        XCTAssertEqual(emails.matches("EXAMPLE"), [repeated, "work@example.org"])
        XCTAssertEqual(emails.matches("al"), [repeated])
        XCTAssertTrue(emails.matches(repeated).isEmpty)
        XCTAssertEqual(Set(KakaUsernameSuggestions(items: items).matches("", limit: 3)),
                       ["Alex", "123456", "Alex_dev"])
    }

    func testEmailSuggestionsRespectInternationalAddressesAndRejectMalformedNames() {
        let valid = ["用户@示例.中国", "a.b@my-domain.test", "o'connor@example.com", "mail@xn--fsq.xn--fiqs8s"]
        let invalid = ["@example.org", "bad@", "a@@example.org", "a@localhost", "a b@example.org",
                       "bad@x.123", "bad@example.c", "name@example.org/path", "name@example.org:80",
                       "a..b@example.org", "a.@example.org", ".b@example.org", "a@a..com", "a@example.org.",
                       "bad@-example.org", "bad@my_site.org", "bad@example-.org", "bad@example.org\n"]
        let items = (valid + invalid).map { item($0, kind: .email) }
        let emails = KakaUsernameSuggestions(items: items, emailOnly: true)
        XCTAssertEqual(Set(emails.matches("", limit: items.count)), Set(valid))
    }
}
