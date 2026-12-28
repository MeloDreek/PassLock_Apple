#if targetEnvironment(simulator)
import StoreKit
import StoreKitTest
import XCTest
@testable import PassLock

/// Uses local StoreKit catalogs. No App Store account is required.
@available(iOS 17, *)
final class KakaStoreTests: XCTestCase {
    @MainActor
    func testCatalogAndEntitlementLifecycle() async throws {
        let session = try SKTestSession(configurationFileNamed: "PassLock")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }

        let store = KakaStore.shared
        store.start()
        await store.load()
        try await waitFor { store.entitlementsReady && !store.isLoading }
        XCTAssertFalse(store.hasProAccess)
        XCTAssertEqual(store.trialDays, 3)
        let annual = try XCTUnwrap(store.product(.annual))
        XCTAssertEqual(annual.subscription?.introductoryOffer?.paymentMode, .freeTrial)
        XCTAssertEqual(annual.displayName, "Annual Pro")
        XCTAssertEqual(annual.displayPrice, "$8.49")
        XCTAssertEqual(store.title(.annual), annual.displayName)
        XCTAssertEqual(store.price(.annual), annual.displayPrice)
        XCTAssertEqual(store.product(.lifetime)?.displayName, "Lifetime Pro")
        XCTAssertEqual(store.product(.lifetime)?.displayPrice, "$16.49")

        // A second presentation must reuse the catalog even when the API is offline.
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        await store.load()
        XCTAssertNotNil(store.product(.annual))
        XCTAssertTrue(store.canPurchase(.annual))
        await store.load(force: true)
        XCTAssertNil(store.product(.annual))
        XCTAssertFalse(store.canPurchase(.annual))
        XCTAssertNil(store.trialDays)
        XCTAssertEqual(store.title(.annual), annual.displayName)
        XCTAssertEqual(store.price(.annual), annual.displayPrice)
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await store.load(force: true)
        XCTAssertEqual(store.trialDays, 3)

        let emptyRestore = await store.restore()
        XCTAssertEqual(emptyRestore, .nothingToRestore)
        let trial = await store.purchase(.annual)
        XCTAssertEqual(trial, .success)
        XCTAssertTrue(store.hasProAccess)
        XCTAssertTrue(store.hasSubscription)
        XCTAssertNil(store.trialDays)
        XCTAssertFalse(store.canPurchase(.lifetime))
        guard case .verified(let transaction) = await Transaction.latest(for: annual.id) else {
            return XCTFail("Expected a verified subscription")
        }
        XCTAssertEqual(transaction.environment, .xcode)
        let restored = await store.restore()
        XCTAssertEqual(restored, .success)
        try session.expireSubscription(productIdentifier: annual.id)
        try await waitFor { !store.hasProAccess }
        await store.load(force: true)
        XCTAssertNotNil(store.product(.annual)?.subscription?.introductoryOffer)
        XCTAssertNil(store.trialPeriod)
        XCTAssertNil(store.trialDays)

        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        let cancelled = await store.purchase(.lifetime)
        XCTAssertEqual(cancelled, .cancelled)
        XCTAssertFalse(store.hasProAccess)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        let lifetime = await store.purchase(.lifetime)
        XCTAssertEqual(lifetime, .success)
        XCTAssertTrue(store.hasProAccess)
        XCTAssertFalse(store.hasSubscription)
        let purchase = try XCTUnwrap(session.allTransactions().first {
            $0.productIdentifier == KakaProPlan.lifetime.productID
        })
        try session.refundTransaction(identifier: purchase.identifier)
        try await waitFor { !store.hasProAccess }

        session.askToBuyEnabled = true
        let pending = await store.purchase(.annual)
        XCTAssertEqual(pending, .pending)
        XCTAssertFalse(store.hasProAccess)
        let request = try XCTUnwrap(session.allTransactions().first { $0.state == .deferred })
        try session.declineAskToBuyTransaction(identifier: request.identifier)
        session.askToBuyEnabled = false

        // A retired plan is restorable but must not appear in the catalog.
        let legacy = "com.SecretVault.www.lifetimeOffer"
        XCTAssertFalse(KakaProPlan.allCases.contains { $0.productID == legacy })
        _ = try await session.buyProduct(identifier: legacy)
        try await waitFor { store.hasProAccess }
        let legacyRestore = await store.restore()
        XCTAssertEqual(legacyRestore, .success)
    }

    @MainActor
    func testAnnualWithoutIntroductoryOffer() async throws {
        let session = try SKTestSession(configurationFileNamed: "PassLockNoTrial")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }

        let store = KakaStore.shared
        await store.load()
        try await waitFor { store.entitlementsReady && !store.isLoading }
        XCTAssertFalse(store.hasProAccess)
        let annual = try XCTUnwrap(store.product(.annual))
        let subscription = try XCTUnwrap(annual.subscription)
        XCTAssertNil(subscription.introductoryOffer)
        XCTAssertEqual(store.title(.annual), "Annual Pro")
        XCTAssertEqual(store.price(.annual), "$8.49")
        XCTAssertNil(store.trialPeriod)
        XCTAssertNil(store.trialDays)
        XCTAssertTrue(store.canPurchase(.annual))

        let result = await store.purchase(.annual)
        XCTAssertEqual(result, .success)
        XCTAssertTrue(store.hasSubscription)
        XCTAssertTrue(store.hasProAccess)
        guard case .verified(let transaction) = await Transaction.latest(for: annual.id) else {
            return XCTFail("Expected a verified annual purchase")
        }
        XCTAssertEqual(transaction.environment, .xcode)
        if #available(iOS 17.2, *) { XCTAssertNil(transaction.offer) }
    }

    @MainActor
    private func waitFor(_ condition: () -> Bool, line: UInt = #line) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("Timed out waiting for a StoreKit update", line: line)
    }
}
#endif
