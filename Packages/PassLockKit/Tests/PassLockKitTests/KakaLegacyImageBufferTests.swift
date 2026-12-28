import CryptoKit
import Foundation
import PassLockKit
import XCTest

final class KakaLegacyImageBufferTests: XCTestCase {
    private let key = SymmetricKey(size: .bits256)

    private func encrypted(_ size: Int) throws -> Data {
        let box = try AES.GCM.seal(Data(repeating: 0, count: size - 28), using: key)
        return try XCTUnwrap(box.combined)
    }

    func testUnknownIDAndDuplicatesDoNotMutateContents() throws {
        let buffer = KakaLegacyImageBuffer()
        XCTAssertThrowsError(try buffer.read("absent")) {
            XCTAssertEqual($0 as? KakaVaultError, .invalidFile)
        }
        XCTAssertThrowsError(try buffer.insert(Data(), for: "empty"))
        XCTAssertTrue(buffer.ids.isEmpty)
        let original = try encrypted(128)
        try buffer.insert(original, for: "first")
        XCTAssertThrowsError(try buffer.insert(encrypted(192), for: "first")) {
            XCTAssertEqual($0 as? KakaVaultError, .duplicate)
        }
        XCTAssertEqual(buffer.ids, ["first"])
        XCTAssertTrue(buffer.contains("first"))
        XCTAssertFalse(buffer.contains("absent"))
        XCTAssertEqual(try buffer.read("first"), original)
    }

    func testSpillReadsExactRangesRepeatedlyAndOutOfOrder() throws {
        let buffer = KakaLegacyImageBuffer()
        let block = try encrypted(4 * 1024 * 1024)
        for index in 0..<4 { try buffer.insert(block, for: "memory-\(index)") }
        let first = try encrypted(2 * 1024 * 1024 + 13)
        let second = try encrypted(1024 * 1024 + 37)
        // Exercise a non-zero startIndex as well as an unaligned file offset.
        try buffer.insert((Data([0, 0]) + first).dropFirst(2), for: "first")
        try buffer.insert(second, for: "second")
        XCTAssertThrowsError(try buffer.insert(block, for: "first")) {
            XCTAssertEqual($0 as? KakaVaultError, .duplicate)
        }
        for _ in 0..<3 {
            XCTAssertEqual(try buffer.read("second"), second)
            XCTAssertEqual(try buffer.read("memory-1"), block)
            XCTAssertEqual(try buffer.read("first"), first)
        }
        XCTAssertEqual(buffer.ids.count, 6)
        XCTAssertThrowsError(try buffer.read("unwritten"))
    }

    func testConcurrentAppendsDoNotOverwriteExistingRanges() throws {
        let buffer = KakaLegacyImageBuffer()
        let block = try encrypted(4 * 1024 * 1024)
        for index in 0..<4 { try buffer.insert(block, for: "memory-\(index)") }
        let payloads = try (0..<32).map { try encrypted(64 * 1024 + $0) }
        DispatchQueue.concurrentPerform(iterations: payloads.count) { index in
            let id = "file-\(index)"
            do {
                try buffer.insert(payloads[index], for: id)
                XCTAssertTrue(buffer.contains(id))
                XCTAssertEqual(try buffer.read(id), payloads[index])
                try buffer.insert(payloads[index], for: "shared")
            } catch KakaVaultError.duplicate {
                // Exactly one writer may reserve the shared ID.
            } catch {
                XCTFail("Concurrent buffer operation failed")
            }
        }
        XCTAssertEqual(buffer.ids.count, payloads.count + 5)
        XCTAssertTrue(payloads.contains(try buffer.read("shared")))
        for index in payloads.indices {
            XCTAssertEqual(try buffer.read("file-\(index)"), payloads[index])
        }
    }
}
