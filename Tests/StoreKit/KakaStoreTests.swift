#if targetEnvironment(simulator) || os(macOS)
import StoreKit
import StoreKitTest
import XCTest
@testable import PassLock

/// Uses local StoreKit catalogs. No App Store account is required.
@available(iOS 17, macOS 14, *)
final class KakaStoreTests: XCTestCase {
    func testPremiumGrant() {
        var grant = KakaProGrant()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let expiry = start.addingTimeInterval(60)
        grant.update(date: start, verified: false, active: true, expiration: nil, subscription: false)
        XCTAssertFalse(grant.isActive(at: start))
        grant.update(date: start, verified: true, active: true, expiration: expiry, subscription: true)
        XCTAssertTrue(grant.isActive(at: start))
        XCTAssertTrue(grant.subscription)
        XCTAssertFalse(grant.isActive(at: expiry))
        grant.update(date: expiry, verified: true, active: true, expiration: nil, subscription: false)
        XCTAssertTrue(grant.isActive(at: .distantFuture))
        XCTAssertFalse(grant.subscription)
        grant.update(date: expiry.addingTimeInterval(2), verified: true, active: false,
                     expiration: nil, subscription: false)
        grant.update(date: expiry, verified: true, active: true, expiration: nil, subscription: false)
        XCTAssertFalse(grant.isActive(at: .distantFuture))
    }

    @MainActor
    func testDelayedEntitlementDelivery() async {
        var scans = 0
        let eventual = await KakaStore.confirmPurchase {
            scans += 1
            return scans < 3 ? .failed : .success
        }
        XCTAssertEqual(eventual, .success)
        XCTAssertEqual(scans, 3)

        scans = 0
        let missing = await KakaStore.confirmPurchase {
            scans += 1
            return .failed
        }
        XCTAssertEqual(missing, .failed)
        XCTAssertEqual(scans, 4)

        scans = 0
        let unverifiable = await KakaStore.confirmPurchase {
            scans += 1
            return .unverified
        }
        XCTAssertEqual(unverifiable, .unverified)
        XCTAssertEqual(scans, 1)

        scans = 0
        let cancelled = await Task { @MainActor in
            await KakaStore.confirmPurchase {
                scans += 1
                withUnsafeCurrentTask { $0?.cancel() }
                return .failed
            }
        }.value
        XCTAssertEqual(cancelled, .cancelled)
        XCTAssertEqual(scans, 1)
    }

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
        // Startup alone must prepare all three products and the trial, even before
        // onboarding or a paywall has appeared. A second window shares this work.
        store.start()
        XCTAssertTrue(store.isLoading)
        store.start()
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

        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .appStoreSync)
        let restoreCancelled = await store.restore()
        XCTAssertEqual(restoreCancelled, .cancelled)
        XCTAssertFalse(store.hasProAccess)
        try await session.setSimulatedError(nil, forAPI: .appStoreSync)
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
        #if os(macOS)
        // The macOS test service can retain pre-expiry entitlements until sync.
        let expired = await store.restore()
        XCTAssertEqual(expired, .nothingToRestore)
        #endif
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
        XCTAssertEqual(session.allTransactions().filter {
            $0.productIdentifier == individual.id && $0.state == .purchased
        }.count, 1)
        try session.refundTransaction(identifier: purchase.identifier)
        #if os(macOS)
        let refunded = await store.restore()
        XCTAssertEqual(refunded, .nothingToRestore)
        #endif
        try await waitFor { !store.hasProAccess }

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
    func testPendingApproval() async throws {
        let session = try SKTestSession(configurationFileNamed: "PassLock")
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
        session.askToBuyEnabled = true
        let pending = await store.purchase(.familyLifetime)
        XCTAssertEqual(pending, .pending)
        XCTAssertFalse(store.hasProAccess)
        let request = try XCTUnwrap(session.allTransactions().first { $0.state == .deferred })
        try session.declineAskToBuyTransaction(identifier: request.identifier)
        XCTAssertFalse(store.hasProAccess)

        let pendingApproval = await store.purchase(.lifetime)
        XCTAssertEqual(pendingApproval, .pending)
        XCTAssertFalse(store.hasProAccess)
        let approval = try XCTUnwrap(session.allTransactions().first {
            $0.productIdentifier == KakaProPlan.lifetime.productID && $0.state == .deferred
        })
        try session.approveAskToBuyTransaction(identifier: approval.identifier)
        #if os(macOS)
        let approvalRestored = await store.restore()
        XCTAssertEqual(approvalRestored, .success)
        #endif
        try await waitFor { store.hasProAccess }
        XCTAssertFalse(store.hasSubscription)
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
        #if os(macOS)
        // Use a verified local purchase to seed ownership. This host does not
        // support the simulated off-device purchase used on iOS.
        let historicalPlans = try await Product.products(for: [KakaProPlan.familyLifetime.productID])
        let historical = try XCTUnwrap(historicalPlans.first)
        guard historical.displayPrice == "$16.49", !historical.isFamilyShareable, session.disableDialogs else {
            return XCTFail("Missing local test configuration")
        }
        guard case .success(.verified(let transaction)) = try await historical.purchase() else {
            return XCTFail("Missing purchase")
        }
        XCTAssertEqual(transaction.environment, .xcode)
        await transaction.finish()
        #else
        _ = try await session.buyProduct(identifier: KakaProPlan.familyLifetime.productID)
        try await waitFor { store.hasProAccess }
        #endif
        let restored = await store.restore()
        XCTAssertEqual(restored, .success)
        XCTAssertTrue(store.hasProAccess)
    }

    @MainActor
    func testLegacyMonthly() async throws {
        try await checkLegacySubscription("monthly")
    }

    @MainActor
    func testLegacyQuarterly() async throws {
        try await checkLegacySubscription("seasonly")
    }

    @MainActor
    private func checkLegacySubscription(_ sku: String) async throws {
        let session = try SKTestSession(configurationFileNamed: "PassLock-\(sku)")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }

        // Seed a paid term with renewal disabled before starting the new app.
        let id = "com.SecretVault.www.\(sku)"
        let products = try await Product.products(for: [id])
        let product = try XCTUnwrap(products.first)
        guard product.displayPrice == "$8.49", session.disableDialogs else {
            return XCTFail("Missing local test configuration")
        }
        guard case .success(.verified(let transaction)) = try await product.purchase() else {
            return XCTFail("Missing legacy purchase")
        }
        XCTAssertEqual(transaction.environment, .xcode)
        await transaction.finish()
        let purchase = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == id })
        try session.disableAutoRenewForTransaction(identifier: purchase.identifier)

        let store = KakaStore.shared
        await store.load()
        try await waitFor { store.entitlementsReady && !store.isLoading }
        XCTAssertTrue(store.hasProAccess)
        XCTAssertTrue(store.hasSubscription)
        XCTAssertFalse(store.canPurchase(.lifetime))
        let restored = await store.restore()
        XCTAssertEqual(restored, .success)
        try session.expireSubscription(productIdentifier: id)
        let expired = await store.restore()
        XCTAssertEqual(expired, .nothingToRestore)
        XCTAssertFalse(store.hasProAccess)
        XCTAssertFalse(store.hasSubscription)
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
        if #available(iOS 17.2, macOS 14.2, *) { XCTAssertNil(transaction.offer) }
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
