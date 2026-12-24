import XCTest
@testable import PassLockKit

final class KakaPasswordCheckTests: XCTestCase {
    private func login(_ password: String) -> KakaItem {
        var item = KakaItem(kind: .login)
        item.title = "Test"
        item.password = password
        return item
    }

    func testOverlappingIssuesOnlyCountOnceInSummary() {
        let a = login("sample"), b = login("sample"), c = login("sample")
        let d = login("demo-record-42")
        let check = KakaPasswordCheck([a,b,c,d,login(""),KakaItem(kind: .note)])
        XCTAssertEqual(check.checked, [a.id,b.id,c.id,d.id])
        XCTAssertEqual(check[.weak], [a.id,b.id,c.id])
        XCTAssertEqual(check[.reused], check[.weak])
        XCTAssertEqual(check.flagged.count, 3)
        XCTAssertEqual(check[.unflagged], [d.id])
    }

    func testPiePartitionsEvenWhenFiltersOverlap() {
        let items = ["abc", "abc", "short", "test-entry-123", "test-entry-123", "demo-record-42", ""].map(login)
        let check = KakaPasswordCheck(items)
        XCTAssertEqual(check[.weak].count, 3)
        XCTAssertEqual(check[.reused].count, 4)
        XCTAssertEqual(check[.both], [items[0].id, items[1].id])
        XCTAssertEqual(check.sectorCount(.weak), 1)
        XCTAssertEqual(check.sectorCount(.reused), 2)
        XCTAssertEqual(check.sectorCount(.both), 2)
        XCTAssertEqual(check.sectorCount(.unflagged), 1)
        XCTAssertEqual(KakaPasswordCheck.Filter.allCases.map(check.sectorCount).reduce(0, +), check.checked.count)
    }

    func testWeaknessThresholdsAndExactReuseAcrossCategories() {
        let short = login("12345678901"), repetitive = login("abcabcabcabc")
        let boundary = login("abcdabcdabcd")
        let composed = login("sample-1234-\u{e9}")
        let decomposed = login("sample-1234-e\u{301}")
        var email = KakaItem(kind: .email)
        email.password = composed.password
        let check = KakaPasswordCheck([short,repetitive,boundary,composed,decomposed,email])
        XCTAssertEqual(check[.weak], [short.id,repetitive.id])
        XCTAssertEqual(check[.reused], [composed.id,email.id])
        XCTAssertEqual(check[.unflagged], [boundary.id,decomposed.id])
    }

    func testRecheckIgnoresHistoryAndOtherVaults() throws {
        var doc = KakaVaultDocument(id: UUID())
        var a = login("test-record-1")
        let b = login(a.password)
        try doc.save(a)
        try doc.save(b)
        XCTAssertEqual(KakaPasswordCheck(doc.items)[.reused], [a.id,b.id])
        a = doc.items[0]
        a.password = "test-record-2"
        try doc.save(a)
        XCTAssertEqual(doc.items.first { $0.id == a.id }?.history.count, 1)
        XCTAssertEqual(KakaPasswordCheck(doc.items)[.unflagged], [a.id,b.id])
        XCTAssertTrue(KakaPasswordCheck([]).checked.isEmpty)
    }
}
