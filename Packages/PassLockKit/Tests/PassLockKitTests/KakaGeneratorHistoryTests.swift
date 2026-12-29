import Foundation
@testable import PassLockKit
import XCTest

final class KakaGeneratorHistoryTests: XCTestCase {
    typealias Entry = KakaGeneratorHistory.Entry

    // Accessed only from one history actor at a time. No test writes to a real keychain.
    private final class Memory: KakaGeneratorHistory.Storage, @unchecked Sendable {
        private var rows: [UUID: Entry] = [:]
        var reads = 0

        func entry(id: UUID) throws -> Entry {
            reads += 1
            return try XCTUnwrap(rows[id])
        }

        func deadlines() -> [(id: UUID, date: Date)] {
            rows.values.map { ($0.id, $0.expiresAt) }
        }

        func save(_ entry: Entry, replacing: Bool) throws {
            XCTAssertEqual(rows[entry.id] != nil, replacing)
            let data = try PropertyListEncoder().encode(entry)
            rows[entry.id] = try PropertyListDecoder().decode(Entry.self, from: data)
        }

        func delete(id: UUID?) {
            if let id { rows[id] = nil } else { rows.removeAll() }
        }
    }

    func testReopenOrderRefreshAndClear() async throws {
        let storage = Memory()
        var history = KakaGeneratorHistory(storage: storage)
        let now = Date()
        try await history.record("", kind: .random, at: now)
        for index in 0..<8 {
            try await history.record("example-\(index)", kind: .memorable, at: now.addingTimeInterval(Double(index)))
        }
        history = KakaGeneratorHistory(storage: storage)
        let before = try await history.recent(at: now.addingTimeInterval(20))
        XCTAssertEqual(before.map(\.value), (0..<8).reversed().map { "example-\($0)" })
        try await history.record("example-0", kind: .random, at: now.addingTimeInterval(30))
        let after = try await history.recent(at: now.addingTimeInterval(30))
        XCTAssertEqual(after.count, 8)
        XCTAssertEqual(after.first?.id, before.last?.id)
        XCTAssertEqual(after.first?.kind, .random)
        XCTAssertEqual(after.first?.usedAt, now.addingTimeInterval(30))
        try await history.clear()
        let cleared = try await KakaGeneratorHistory(storage: storage).recent()
        XCTAssertTrue(cleared.isEmpty)
    }

    func testOneCalendarMonthExpiresEvenWhenClosed() async throws {
        let storage = Memory()
        let history = KakaGeneratorHistory(storage: storage)
        let parser = ISO8601DateFormatter()
        let january = try XCTUnwrap(parser.date(from: "2028-01-31T13:00:00Z"))
        let february = try XCTUnwrap(parser.date(from: "2028-02-29T13:00:00Z"))
        try await history.record("123456", kind: .pin, at: january)
        try await history.record("654321", kind: .pin, at: january.addingTimeInterval(60))
        let earlier = try await history.recent(at: february.addingTimeInterval(-1))
        XCTAssertEqual(earlier.count, 2)
        let beforeExpiry = storage.reads
        let boundary = try await history.recent(at: february)
        XCTAssertEqual(boundary.map(\.value), ["654321"])
        XCTAssertEqual(storage.reads - beforeExpiry, 1)
        let reads = storage.reads
        try await history.purgeExpired(at: february)
        XCTAssertEqual(reads, storage.reads)
        XCTAssertEqual(storage.deadlines().count, 1)
        try await history.purgeExpired(at: february.addingTimeInterval(60))
        XCTAssertTrue(storage.deadlines().isEmpty)
    }
}
