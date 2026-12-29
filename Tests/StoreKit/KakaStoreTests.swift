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
        let individual = try XCTUnwrap(store.product(.lifetime))
        XCTAssertEqual(individual.id, "com.SecretVault.www.lifetimeOffer")
        XCTAssertEqual(individual.displayName, "Lifetime Pro")
        XCTAssertEqual(individual.displayPrice, "$9.49")
        XCTAssertFalse(individual.isFamilyShareable)
        let family = try XCTUnwrap(store.product(.familyLifetime))
        XCTAssertEqual(family.id, "com.SecretVault.www.lifetimePremium")
        XCTAssertEqual(family.displayName, "Lifetime Pro for Families")
        XCTAssertEqual(family.displayPrice, "$16.49")
        XCTAssertTrue(family.isFamilyShareable)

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
        XCTAssertEqual(store.price(.lifetime), individual.displayPrice)
        XCTAssertEqual(store.price(.familyLifetime), family.displayPrice)
        XCTAssertFalse(store.canPurchase(.lifetime))
        XCTAssertFalse(store.canPurchase(.familyLifetime))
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
        XCTAssertFalse(store.canPurchase(.familyLifetime))
        let individualRestore = await store.restore()
        XCTAssertEqual(individualRestore, .success)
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

        let shared = await store.purchase(.familyLifetime)
        XCTAssertEqual(shared, .success)
        XCTAssertTrue(store.hasProAccess)
        XCTAssertFalse(store.hasSubscription)
        XCTAssertFalse(store.canPurchase(.lifetime))
        XCTAssertTrue(session.allTransactions().contains { $0.productIdentifier == family.id })
        let familyRestore = await store.restore()
        XCTAssertEqual(familyRestore, .success)
    }

    @MainActor
    func testFamilySharingUnavailable() async throws {
        let session = try SKTestSession(configurationFileNamed: "PassLockNoSharing")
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
        XCTAssertTrue(store.canPurchase(.lifetime))
        XCTAssertNil(store.product(.familyLifetime))
        let unavailable = await store.purchase(.familyLifetime)
        XCTAssertEqual(unavailable, .unavailable)

        // Existing owners must keep Pro even if the product can't be sold as a family plan.
        _ = try await session.buyProduct(identifier: KakaProPlan.familyLifetime.productID)
        try await waitFor { store.hasProAccess }
        let restored = await store.restore()
        XCTAssertEqual(restored, .success)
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
