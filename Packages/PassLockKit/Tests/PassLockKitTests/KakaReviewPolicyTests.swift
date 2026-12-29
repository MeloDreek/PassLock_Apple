import Foundation
import PassLockKit
import XCTest

final class KakaReviewPolicyTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private let day: TimeInterval = 86_400

    func testNeedsFourCompletionsAndOneDayOfUse() {
        var policy = KakaReviewPolicy()
        for _ in 0..<3 { policy.recordCompletion(at: start) }
        XCTAssertFalse(policy.isEligible(version: "3.0", at: start + 2 * day))
        policy.recordCompletion(at: start)
        XCTAssertFalse(policy.isEligible(version: "3.0", at: start + day - 1))
        XCTAssertTrue(policy.isEligible(version: "3.0", at: start + day))
        XCTAssertFalse(policy.isEligible(version: "", at: start + day))
    }

    func testEligibilityChecksDoNotSpendAnOpportunityAndRequestsSurviveRelaunch() throws {
        var policy = KakaReviewPolicy()
        for _ in 0..<4 { policy.recordCompletion(at: start) }
        let nextDay = start + day
        XCTAssertTrue(policy.isEligible(version: "3", at: nextDay))
        XCTAssertTrue(policy.isEligible(version: "3", at: nextDay + 30))
        policy.recordRequest(version: "3", at: nextDay)
        let data = try JSONEncoder().encode(policy)
        var restored = try JSONDecoder().decode(KakaReviewPolicy.self, from: data)
        XCTAssertFalse(restored.isEligible(version: "4", at: nextDay + 365 * day))
        for _ in 0..<4 { restored.recordCompletion(at: nextDay + day) }
        XCTAssertFalse(restored.isEligible(version: "3", at: nextDay + 365 * day))
        XCTAssertFalse(restored.isEligible(version: "4", at: nextDay + 125 * day - 1))
        XCTAssertTrue(restored.isEligible(version: "4", at: nextDay + 125 * day))
    }

    func testManualReviewBeforeFirstCompletionAlsoSuppressesAutomaticPrompts() {
        var policy = KakaReviewPolicy()
        policy.recordRequest(version: "3", at: start)
        for _ in 0..<4 { policy.recordCompletion(at: start + day) }
        XCTAssertFalse(policy.isEligible(version: "3", at: start + 200 * day))
        XCTAssertFalse(policy.isEligible(version: "4", at: start + 2 * day))
        XCTAssertFalse(policy.isEligible(version: "4", at: start - day))
    }
}
