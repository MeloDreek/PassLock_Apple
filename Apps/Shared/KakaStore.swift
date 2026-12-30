import Combine
import Foundation
import StoreKit
#if !PASSLOCK_STOREKIT_TEST_HOST
import RevenueCat
#endif

enum KakaProPlan: String, CaseIterable, Identifiable, Sendable {
    case annual, lifetime, familyLifetime

    var id: String { rawValue }
    var isLifetime: Bool { self != .annual }

    var productID: String {
        switch self {
        case .annual: return "com.SecretVault.www.yearly"
        case .lifetime: return "com.SecretVault.www.lifetimeOffer"
        case .familyLifetime: return "com.SecretVault.www.lifetimePremium"
        }
    }

    fileprivate func accepts(_ product: Product) -> Bool {
        guard product.id == productID, !product.displayName.isEmpty, !product.displayPrice.isEmpty else { return false }
        switch self {
        case .annual:
            guard product.type == .autoRenewable, let period = product.subscription?.subscriptionPeriod else { return false }
            return (period.unit == .year && period.value == 1) || (period.unit == .month && period.value == 12)
        case .lifetime:
            return product.type == .nonConsumable
        case .familyLifetime:
            return product.type == .nonConsumable && product.isFamilyShareable
        }
    }
}

/// A signed RevenueCat response can arrive after a newer refresh or refund.
/// Keep the date even for an empty entitlement so older results cannot undo it.
struct KakaProGrant {
    private var requestDate = Date.distantPast
    private var active = false
    private(set) var expiration: Date?
    private(set) var subscription = false

    mutating func update(date: Date, verified: Bool, active: Bool, expiration: Date?, subscription: Bool) {
        guard verified, date >= requestDate else { return }
        requestDate = date
        self.active = active
        self.expiration = expiration
        self.subscription = subscription
    }

    func isActive(at now: Date) -> Bool {
        active && (expiration.map { $0 > now } ?? true)
    }
}

/// RevenueCat owns checkout and transaction finishing. StoreKit also provides
/// local verification for existing purchases when the network is unavailable.
@MainActor
final class KakaStore: ObservableObject {
    static let shared = KakaStore()

    enum Outcome: Equatable, Sendable {
        case success, cancelled, pending, unavailable, failed, unverified, nothingToRestore
    }

    @Published private(set) var hasProAccess = false
    @Published private(set) var hasSubscription = false
    @Published private(set) var entitlementsReady = false
    @Published private(set) var isLoading = false
    @Published private(set) var busy = false
    @Published private(set) var trialPeriod: DateComponents?
    var trialDays: Int? {
        trialPeriod?.day ?? trialPeriod?.weekOfYear.map { $0 * 7 }
    }

    private var started = false
    private var grant = KakaProGrant()
    #if !PASSLOCK_STOREKIT_TEST_HOST
    private var purchases: Purchases?

    private func configurePurchases() {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "KakaRevenueCatAPIKey") as? String,
              key.hasPrefix("appl_"), key.count > 5 else { return }
        let builder = RevenueCat.Configuration.builder(withAPIKey: key)
            .with(purchasesAreCompletedBy: .revenueCat, storeKitVersion: .storeKit2)
            .with(entitlementVerificationMode: .informational)
            .with(automaticDeviceIdentifierCollectionEnabled: false)
            .with(diagnosticsEnabled: false)
        #if os(macOS)
        // Scope the SDK cache to this app even in an unsandboxed test host.
        _ = builder.with(userDefaults: .standard)
        #endif
        let client = Purchases.configure(with: builder.build())
        purchases = client
        client.attribution.enableAdServicesAttributionTokenCollection()
        if let cached = client.cachedCustomerInfo { receive(cached) }
        Task {
            for await info in client.customerInfoStream {
                receive(info)
                await refreshAccess()
            }
        }
        Task {
            guard let info = try? await client.customerInfo() else { return }
            receive(info)
            await refreshAccess()
        }
    }

    private func receive(_ info: CustomerInfo) {
        let premium = info.entitlements["premium"]
        grant.update(date: info.requestDate, verified: info.entitlements.verification.isVerified,
                     active: premium?.isActiveInCurrentEnvironment == true, expiration: premium?.expirationDate,
                     subscription: !info.activeSubscriptions.isDisjoint(with: [
                        KakaProPlan.annual.productID, "com.SecretVault.www.monthly", "com.SecretVault.www.seasonly"
                     ]))
    }
    #endif
    private var loadTask: Task<Void, Never>?
    private var nextRefresh = Date.distantPast
    private var expirationTask: Task<Void, Never>?
    private var entitlementTask: Task<Bool, Never>?
    private var entitlementRevision = 0
    private var eligibilityRevision = 0
    private var storefrontID: String?
    private var locale = ""
    @Published private var products: [KakaProPlan: Product] = [:]

    /// The app's catalog cache contains only localized product labels.
    /// RevenueCat manages its own signed customer information cache.
    private struct Labels: Codable {
        let title: String
        let price: String
    }

    private struct Snapshot: Codable {
        let storefrontID: String
        let locale: String
        let date: Date
        let labels: [String: Labels]
    }

    private static let cacheKey = "PassLock.v3.store.productLabels"
    @Published private var cached: [String: Labels] = [:]

    private init() {}

    func product(_ plan: KakaProPlan) -> Product? { products[plan] }
    func title(_ plan: KakaProPlan) -> String? { products[plan]?.displayName ?? cached[plan.productID]?.title }
    func price(_ plan: KakaProPlan) -> String? { products[plan]?.displayPrice ?? cached[plan.productID]?.price }

    func canPurchase(_ plan: KakaProPlan) -> Bool {
        #if !PASSLOCK_STOREKIT_TEST_HOST
        guard purchases != nil else { return false }
        #endif
        return entitlementsReady && !hasProAccess && !busy && !isLoading && products[plan] != nil && AppStore.canMakePayments
    }

    func start() {
        guard !started else { return }
        started = true
        #if !PASSLOCK_STOREKIT_TEST_HOST
        configurePurchases()
        #endif
        Task {
            for await update in StoreKit.Transaction.updates {
                guard case .verified(let transaction) = update, Self.recognizes(transaction) else { continue }
                #if PASSLOCK_STOREKIT_TEST_HOST
                await deliver(transaction)
                #else
                await refreshAccess()
                #endif
            }
        }
        Task {
            for await status in Product.SubscriptionInfo.Status.updates {
                guard case .verified(let transaction) = status.transaction, Self.recognizes(transaction) else { continue }
                await refreshAccess()
            }
        }
        Task {
            for await storefront in Storefront.updates {
                await storefrontChanged(to: storefront.id)
            }
        }
        Task {
            for await _ in NotificationCenter.default.notifications(named: NSLocale.currentLocaleDidChangeNotification) {
                if locale != Self.currentLocale { await invalidateCatalog() }
            }
        }
        Task { await refreshAccess() }
        // Start the request before any onboarding, lock or paywall view takes ownership
        // of the screen. Every window and presentation shares the same task.
        requestCatalog()
    }

    func resume() {
        guard started else { start(); return }
        Task {
            await refreshAccess()
            let pending = loadTask
            await pending?.value
            let current = await Storefront.current?.id
            if storefrontID != current || locale != Self.currentLocale {
                await invalidateCatalog()
            } else if nextRefresh <= Date() {
                await load()
            } else if pending == nil {
                await refreshEligibility()
            }
        }
    }

    // MARK: - Catalog

    private static var currentLocale: String {
        Locale.autoupdatingCurrent.identifier + "|" + (Bundle.main.preferredLocalizations.first ?? "")
    }

    private func storefrontChanged(to id: String) async {
        if id != storefrontID || locale != Self.currentLocale {
            await invalidateCatalog()
        }
        await refreshAccess()
    }

    private func invalidateCatalog() async {
        loadTask?.cancel()
        loadTask = nil
        eligibilityRevision += 1
        trialPeriod = nil
        products = [:]
        cached = [:]
        await load(force: true)
    }

    func load(force: Bool = false) async {
        start()
        await requestCatalog(force: force)?.value
    }

    @discardableResult private func requestCatalog(force: Bool = false) -> Task<Void, Never>? {
        if let loadTask { return loadTask }
        if !force && locale == Self.currentLocale && nextRefresh > Date() { return nil }

        // A refreshed catalog may no longer include the old introductory offer.
        // Never carry trial messaging over to a replacement Product.
        trialPeriod = nil
        isLoading = true
        let request = Task {
            let id = await Storefront.current?.id
            guard !Task.isCancelled else { return }
            if id != storefrontID || locale != Self.currentLocale {
                products = [:]
                trialPeriod = nil
            }
            storefrontID = id
            locale = Self.currentLocale
            readLabels()
            do {
                let fetched = try await Product.products(for: KakaProPlan.allCases.map(\.productID))
                try Task.checkCancellation()
                var catalog: [KakaProPlan: Product] = [:]
                for plan in KakaProPlan.allCases {
                    catalog[plan] = fetched.first(where: plan.accepts)
                }
                products = catalog
                saveLabels()
                nextRefresh = Date().addingTimeInterval(catalog.count == KakaProPlan.allCases.count ? 3600 : 30)
            } catch {
                guard !Task.isCancelled else { return }
                // Display-only labels may still be available. An expired
                // or unavailable Product can never be used at checkout.
                products = [:]
                nextRefresh = Date().addingTimeInterval(30)
            }
            await refreshEligibility()
            guard !Task.isCancelled else { return }
            isLoading = false
            loadTask = nil
        }
        loadTask = request
        return request
    }

    private func readLabels() {
        guard let storefrontID, let data = UserDefaults.standard.data(forKey: Self.cacheKey),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              snapshot.storefrontID == storefrontID, snapshot.locale == locale,
              (0..<86_400).contains(Date().timeIntervalSince(snapshot.date)) else {
            cached = [:]
            return
        }
        cached = snapshot.labels
    }

    private func saveLabels() {
        let labels = Dictionary(uniqueKeysWithValues: products.values.map {
            ($0.id, Labels(title: $0.displayName, price: $0.displayPrice))
        })
        cached = labels
        guard let storefrontID else { return }
        let snapshot = Snapshot(storefrontID: storefrontID, locale: locale, date: Date(), labels: labels)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.cacheKey)
        }
    }

    @discardableResult private func refreshEligibility() async -> Bool {
        eligibilityRevision += 1
        let revision = eligibilityRevision
        guard !hasProAccess, let subscription = products[.annual]?.subscription,
              let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial,
              offer.period.value > 0, offer.periodCount > 0 else {
            trialPeriod = nil
            return true
        }
        let length = offer.period.value * offer.periodCount
        let period: DateComponents
        switch offer.period.unit {
        case .day: period = DateComponents(day: length)
        case .week: period = DateComponents(weekOfYear: length)
        case .month: period = DateComponents(month: length)
        case .year: period = DateComponents(year: length)
        default:
            trialPeriod = nil
            return true
        }
        let eligible = await subscription.isEligibleForIntroOffer
        guard revision == eligibilityRevision, !Task.isCancelled else { return false }
        trialPeriod = eligible ? period : nil
        return true
    }

    // MARK: - Ownership

    private static func recognizes(_ transaction: StoreKit.Transaction) -> Bool {
        // Honor existing purchases even when a product is no longer available for sale.
        switch transaction.productID {
        case KakaProPlan.annual.productID, "com.SecretVault.www.monthly", "com.SecretVault.www.seasonly":
            return transaction.productType == .autoRenewable
        case KakaProPlan.lifetime.productID, KakaProPlan.familyLifetime.productID:
            return transaction.productType == .nonConsumable
        default:
            return false
        }
    }

    /// Serialize entitlement scans. A transaction arriving during an earlier
    /// scan must be reconciled after it, even across several Mac windows.
    @discardableResult private func refreshAccess() async -> Bool {
        let previous = entitlementTask
        entitlementRevision += 1
        let revision = entitlementRevision
        let task = Task {
            _ = await previous?.value
            var entitled = false
            var subscribed = false
            var verificationFailed = false
            var expiration: Date?
            for await result in StoreKit.Transaction.currentEntitlements {
                switch result {
                case .verified(let transaction):
                    guard Self.recognizes(transaction), transaction.revocationDate == nil, !transaction.isUpgraded else { continue }
                    entitled = true
                    if transaction.productType == .autoRenewable { subscribed = true }
                    if let end = transaction.expirationDate { expiration = min(expiration ?? end, end) }
                case .unverified(let transaction, _):
                    if Self.recognizes(transaction) { verificationFailed = true }
                }
            }
            if grant.isActive(at: Date()) {
                entitled = true
                subscribed = subscribed || grant.subscription
                if let end = grant.expiration { expiration = min(expiration ?? end, end) }
            }
            let changed = hasProAccess != entitled
            if changed { hasProAccess = entitled }
            if subscribed != hasSubscription { hasSubscription = subscribed }
            if !entitlementsReady { entitlementsReady = true }
            recheck(at: expiration)
            if changed {
                trialPeriod = nil
                Task { await refreshEligibility() }
            }
            return verificationFailed
        }
        entitlementTask = task
        let result = await task.value
        if entitlementRevision == revision { entitlementTask = nil }
        return result
    }

    private func recheck(at expiration: Date?) {
        expirationTask?.cancel()
        guard let expiration else { return }
        // StoreKit includes active billing grace periods in currentEntitlements,
        // even after the original expiration date. Let StoreKit decide access.
        let interval = expiration.timeIntervalSinceNow
        let delay = interval > 0 ? min(interval + 1, 86_400) : 60
        expirationTask = Task {
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            catch { return }
            await refreshAccess()
        }
    }

    #if PASSLOCK_STOREKIT_TEST_HOST
    @discardableResult private func deliver(_ transaction: StoreKit.Transaction) async -> Outcome {
        let unverified = await refreshAccess()
        if hasProAccess {
            await transaction.finish()
            return .success
        }
        if unverified { return .unverified }
        if transaction.revocationDate != nil || transaction.isUpgraded ||
            transaction.expirationDate.map({ $0 <= Date() }) == true {
            await transaction.finish()
            return .unavailable
        }
        return .failed
    }
    #else
    private func purchaseError(_ error: Error) async -> Outcome {
        let nsError = error as NSError
        let code = nsError.domain == RevenueCat.ErrorCode.errorDomain
            ? RevenueCat.ErrorCode(rawValue: nsError.code) : nil
        switch code {
        case .purchaseCancelledError: return .cancelled
        case .paymentPendingError: return .pending
        case .signatureVerificationFailed: return .unverified
        case .productNotAvailableForPurchaseError, .purchaseNotAllowedError: return .unavailable
        default:
            // Apple may have already charged the user before receipt upload failed.
            await refreshAccess()
            return hasProAccess ? .success : .failed
        }
    }
    #endif

    // A verified checkout can arrive before currentEntitlements reflects it.
    // Retry only delivery. Never repeat checkout or finish an undelivered purchase.
    static func confirmPurchase(_ deliver: () async -> Outcome) async -> Outcome {
        var result = await deliver()
        for delay in [100_000_000, 250_000_000, 500_000_000] as [UInt64] {
            guard result == .failed else { return result }
            do { try await Task.sleep(nanoseconds: delay) }
            catch { return .cancelled }
            result = await deliver()
        }
        return result
    }

    // MARK: - Explicit user actions

    func purchase(_ plan: KakaProPlan) async -> Outcome {
        guard !Task.isCancelled, canPurchase(plan), let selected = products[plan] else { return .unavailable }
        busy = true
        defer { busy = false }
        let period = trialPeriod
        let id = await Storefront.current?.id
        guard id == storefrontID, locale == Self.currentLocale else {
            await invalidateCatalog()
            return .unavailable
        }
        await load()
        if plan == .annual, !(await refreshEligibility()) { return .unavailable }
        guard let current = products[plan], selected.displayPrice == current.displayPrice,
              selected.displayName == current.displayName, plan != .annual || period == trialPeriod,
              storefrontID == id, locale == Self.currentLocale,
              !hasProAccess, !isLoading, !Task.isCancelled else { return .unavailable }
        #if PASSLOCK_STOREKIT_TEST_HOST
        do {
            switch try await current.purchase(options: [.onStorefrontChange { _ in false }]) {
            case .success(let result):
                guard case .verified(let transaction) = result, transaction.productID == plan.productID,
                      Self.recognizes(transaction) else { return .unverified }
                return await Self.confirmPurchase { await deliver(transaction) }
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .failed
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            return .failed
        }
        #else
        guard let purchases else { return .unavailable }
        let checkoutProduct: StoreProduct
        if #available(iOS 16, macOS 13, *) {
            checkoutProduct = StoreProduct(sk2Product: current)
        } else {
            // RevenueCat uses StoreKit 1 on iOS 15 and macOS 12.
            guard let compatible = await purchases.products([current.id]).first,
                  compatible.productIdentifier == current.id, compatible.price == current.price,
                  compatible.currencyCode == current.priceFormatStyle.currencyCode,
                  await Storefront.current?.id == id, !hasProAccess, !Task.isCancelled else { return .unavailable }
            checkoutProduct = compatible
        }
        do {
            let result = try await purchases.purchase(product: checkoutProduct)
            guard !result.userCancelled else { return .cancelled }
            receive(result.customerInfo)
            return await Self.confirmPurchase {
                let unverified = await refreshAccess()
                if hasProAccess { return .success }
                return unverified || !result.customerInfo.entitlements.verification.isVerified ? .unverified : .failed
            }
        } catch {
            return await purchaseError(error)
        }
        #endif
    }

    func restore() async -> Outcome {
        guard !Task.isCancelled, !busy else { return .unavailable }
        start()
        busy = true
        defer { busy = false }
        #if PASSLOCK_STOREKIT_TEST_HOST
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            return .failed
        }
        let verifiedResponse = true
        #else
        guard let purchases else { return .unavailable }
        let verifiedResponse: Bool
        do {
            let info = try await purchases.restorePurchases()
            receive(info)
            verifiedResponse = info.entitlements.verification.isVerified
        } catch {
            return await purchaseError(error)
        }
        #endif
        let unverified = await refreshAccess()
        await refreshEligibility()
        if hasProAccess { return .success }
        return unverified || !verifiedResponse ? .unverified : .nothingToRestore
    }
}
