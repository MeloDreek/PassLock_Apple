import SwiftUI
import StoreKit

extension KakaStore {
    var trialDuration: String? {
        guard let trialPeriod else { return nil }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.year, .month, .weekOfMonth, .day]
        formatter.unitsStyle = .full
        var calendar = Calendar.current
        calendar.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        formatter.calendar = calendar
        if let weeks = trialPeriod.weekOfYear {
            return formatter.string(from: DateComponents(weekOfMonth: weeks))
        }
        return formatter.string(from: trialPeriod)
    }

    var trialTitle: String? {
        if trialDays == 3 { return KakaL("免费试用 3 天", "Try free for 3 days") }
        return trialDuration.map { String(format: KakaL("免费试用 %@", "Try free for %@"), $0) }
    }

    func billing(_ plan: KakaProPlan) -> String {
        guard let price = price(plan) else { return "" }
        if plan == .lifetime { return KakaL("一次买断，无需续费。", "One-time purchase") }
        if trialDays == 3 {
            return String(format: KakaL("3 天后按 %@/年自动续费，可随时取消。",
                                        "After 3 days, renews at %@ per year. Cancel anytime."), price)
        }
        let renewal = String(format: KakaL("每年自动续费 %@，可随时取消。", "Renews at %@ per year. Cancel anytime."), price)
        return trialTitle.map { $0 + " · " + renewal } ?? renewal
    }
}

struct KakaProBenefit: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
    let more: String

    static let items = [
        Self(id: "vaults", symbol: "square.stack.3d.up", title: KakaPage.vault.title,
             detail: KakaL("工作和生活，分库存放", "Separate work and personal vaults"),
             more: KakaL("密码、笔记和图片保存在 .passlock 文件里，存放位置和备份时间由您决定。",
                         "Passwords, notes and photos stay in your .passlock file. You choose where to keep it and when to back it up.")),
        Self(id: "photos", symbol: "photo.on.rectangle.angled", title: KakaL("图片附件", "Photos"),
             detail: KakaL("每条记录可附多张图片", "Attach multiple photos per item"),
             more: KakaL("每个项目最多可添加 12 张图片。", "Each item can have up to 12 photos.")),
        Self(id: "history", symbol: "clock.arrow.circlepath", title: KakaPage.history.title,
             detail: KakaL("随时查看历史密码", "Look up past passwords"),
             more: KakaL("保存新密码时，之前的密码会出现在这里。", "When you save a new password, your previous password will appear here."))
    ]
}

struct KakaPaywall: View {
    let onboarding: Bool
    let dismiss: () -> Void
    @ObservedObject private var store = KakaStore.shared
    @State private var selected = KakaProPlan.lifetime
    @State private var light = false
    @State private var showingPlans = false
    @State private var notice: String?
    @State private var operation: Task<Void, Never>?
    @State private var expanded: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sizeCategory) private var sizeCategory

    static var summary: String {
        KakaL("多保险库、多图附件和历史密码。", "Multiple vaults, more photos and password history.")
    }

    private var accent: Color { KakaTheme.rgb(light ? 0x0067D6 : 0x0A84FF) }
    private var surface: Color { KakaTheme.rgb(light ? 0xFFFFFF : 0x1C1C1E) }
    private var scheme: ColorScheme { light ? .light : .dark }
    private var plan: KakaProPlan { onboarding ? .annual : selected }
    private var ready: Bool { store.product(plan) != nil }
    private var compactText: Bool { !sizeCategory.isAccessibilityCategory }

    var body: some View {
        Group {
            if onboarding {
                trial
            } else {
                plans
                    .environment(\.colorScheme, scheme)
                    .preferredColorScheme(scheme)
            }
        }
        .task { await store.load() }
        .interactiveDismissDisabled(operation != nil)
        .onDisappear {
            operation?.cancel()
            operation = nil
        }
        .alert(KakaBrand.name + " Pro", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button(KakaL("知道了", "OK")) { notice = nil }
        } message: {
            Text(notice ?? "")
        }
    }

    private var trial: some View {
        KakaTrialOffer(store: store, showPlans: { showingPlans = true }) {
            primaryAction.buttonStyle(KakaIntroButtonStyle())
        } footer: {
            links.foregroundColor(KakaOfferBackground.muted)
        }
        .overlay(alignment: .topTrailing) {
            closeButton.foregroundColor(KakaOfferBackground.muted.opacity(0.76))
                .padding(.trailing, 12).padding(.top, 6)
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingPlans, onDismiss: afterPlans) {
            KakaPaywall(onboarding: false) { showingPlans = false }
                .overlay { KakaPrivacyCover() }
        }
        #else
        .sheet(isPresented: $showingPlans, onDismiss: afterPlans) {
            KakaPaywall(onboarding: false) { showingPlans = false }
                .frame(minWidth: 480, idealWidth: 520, minHeight: 530, idealHeight: 735)
        }
        #endif
    }

    private func afterPlans() {
        if store.hasProAccess { dismiss() }
    }

    private var plans: some View {
        GeometryReader { area in
            let compact = area.size.height < 715
            ScrollView {
                VStack(spacing: compact ? 22 : 32) {
                    VStack(spacing: 9) {
                        Image("ProCrown").resizable().interpolation(.high).scaledToFit()
                            .frame(width: compact ? 113 : 149, height: compact ? 94 : 125)
                            .padding(.bottom, compact ? 4 : 8).accessibilityHidden(true)
                        Text(store.hasProAccess ? KakaL("已开通专业版", "PassLock Pro is active") : KakaPage.premium.title)
                            .font(.title3.bold()).accessibilityAddTraits(.isHeader)
                        Text(Self.summary).font(.subheadline)
                    }.multilineTextAlignment(.center).padding(.top, compact ? 60 : 92)
                    if !store.hasProAccess { productList }
                    benefits
                    information
                    links.foregroundColor(.secondary)
                }
                .frame(maxWidth: 560).padding(.horizontal, 16).padding(.bottom, 10)
                .frame(maxWidth: .infinity)
            }
            .overlay(alignment: .top) { tools }
            .safeAreaInset(edge: .bottom, spacing: 0) { checkout }
        }
        .background((light ? KakaTheme.rgb(0xF2F2F7) : Color.black).ignoresSafeArea())
        .foregroundColor(.primary)
        .buttonStyle(.plain)
        .tint(accent)
    }

    private var tools: some View {
        HStack {
            closeButton.background(.regularMaterial, in: Circle())
            Spacer()
            Button { light.toggle() } label: {
                Image(systemName: light ? "moon" : "sun.max").font(.system(size: 21))
                    .frame(width: 44, height: 44).background(.regularMaterial, in: Circle())
                    .contentShape(Circle())
            }
            .accessibilityLabel(light ? KakaAppearance.dark.title : KakaAppearance.light.title)
            .accessibilityIdentifier("offer.appearance")
        }.padding(.horizontal, 16).padding(.vertical, 6)
            .background {
                LinearGradient(colors: [(light ? KakaTheme.rgb(0xF2F2F7) : Color.black).opacity(0.98), .clear],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .top)
            }
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark").font(.system(size: onboarding ? 19 : 21, weight: .regular))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(operation != nil)
        .accessibilityLabel(onboarding ? KakaL("继续免费使用", "Continue for free") : KakaL("关闭", "Close"))
        .accessibilityIdentifier(onboarding ? "offer.free" : "offer.close")
    }

    private var productList: some View {
        VStack(spacing: 0) {
            ForEach(KakaProPlan.allCases) { option in
                if option != .annual { Divider().padding(.horizontal, 20) }
                Button { selected = option } label: {
                    HStack(spacing: 13) {
                        Image(systemName: selected == option ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(accent).font(.body).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            if let title = store.title(option) {
                                Text(title).font(.body.weight(.semibold))
                            } else {
                                Text(option == .annual ? KakaL("年度订阅", "Annual") : KakaL("终身会员", "Lifetime access"))
                                    .font(.body.weight(.semibold))
                            }
                            if option == .lifetime {
                                Text(KakaL("推荐", "Recommended")).font(.caption2.bold())
                                    .foregroundColor(.white).padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(KakaTheme.rgb(0xE32F40), in: RoundedRectangle(cornerRadius: 5))
                            } else if let title = store.trialTitle {
                                Text(title).font(.footnote).foregroundColor(.secondary)
                            }
                            if !compactText { price(option) }
                        }
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if compactText { price(option) }
                    }
                    .padding(.horizontal, 17).padding(.vertical, 12)
                    .frame(minHeight: 70).contentShape(Rectangle())
                }
                .disabled(store.busy)
                .accessibilityAddTraits(selected == option ? .isSelected : [])
                .accessibilityIdentifier("offer." + option.rawValue)
            }
        }
        .background(surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder private func price(_ option: KakaProPlan) -> some View {
        if let price = store.price(option) {
            Text(price).font(.headline).lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
        } else if store.isLoading {
            ProgressView().controlSize(.small)
        } else {
            Text("—").foregroundColor(.secondary)
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading(KakaL("会员权益", "What’s included"))
            VStack(spacing: 0) {
                ForEach(KakaProBenefit.items) { item in
                    if item.id != KakaProBenefit.items.first?.id { Divider().padding(.leading, 59).padding(.trailing, 18) }
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            expanded = expanded == item.id ? nil : item.id
                        }
                    } label: {
                        HStack(spacing: 13) {
                            Image(systemName: item.symbol).font(.title2).frame(width: 29).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.title).font(.body.weight(.medium))
                                Text(item.detail).foregroundColor(.secondary)
                                if expanded == item.id { Text(item.more).foregroundColor(.secondary) }
                            }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: expanded == item.id ? "chevron.down" : "chevron.forward")
                                .foregroundColor(.secondary).font(.caption.bold())
                        }
                        .multilineTextAlignment(.leading).padding(17).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("offer.benefit." + item.id)
                }
            }.background(surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.headline).foregroundColor(.secondary)
            .padding(.horizontal, 19).accessibilityAddTraits(.isHeader)
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading(KakaL("专业版方案", "Pro plans"))
            VStack(alignment: .leading, spacing: 13) {
                Text(KakaL("免费版含 1 个保险库，密码不限量，支持导出。", "Free includes one vault, unlimited passwords and export."))
                Text(KakaL("确认购买或免费试用结束后，费用将从你的 Apple 账户扣除。订阅会自动续期，如需取消，请至少提前 24 小时操作。",
                           "Your Apple Account is charged when you confirm a purchase or when your free trial ends. Subscriptions renew automatically unless canceled at least 24 hours before renewal."))
                Text(KakaL("使用原购买所用的 Apple 账户核对权益。恢复购买不会恢复保险库资料。",
                           "Use the original Apple Account to check your purchases. Restoring purchases doesn’t recover vault data."))
                Link(KakaL("管理订阅", "Manage subscriptions"), destination: KakaBrand.subscriptionsURL)
                    .foregroundColor(accent)
            }
            .font(.subheadline).foregroundColor(.secondary).lineSpacing(3)
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        }
    }

    private var checkout: some View {
        VStack(spacing: 0) {
            Divider()
            VStack(spacing: 8) {
                primaryAction
                    .buttonStyle(KakaCheckoutStyle())
                if ready && !store.hasProAccess {
                    Text(store.billing(plan))
                        .font(.caption).foregroundColor(.secondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 560).padding(.horizontal, 20).padding(.vertical, 12)
        }
        .background(surface.ignoresSafeArea(edges: .bottom))
    }

    private var actionTitle: String {
        if store.hasProAccess { return KakaL("继续", "Continue") }
        if plan == .lifetime { return KakaL("一次买断", "Get lifetime access") }
        return store.trialTitle == nil ? KakaL("订阅", "Subscribe") : KakaL("开始免费试用", "Start free trial")
    }

    @ViewBuilder private var primaryAction: some View {
        if !AppStore.canMakePayments && !store.hasProAccess {
            Text(KakaL("此设备已停用 App 内购买。", "In-app purchases are disabled on this device."))
                .font(.footnote)
        } else if !ready && !store.isLoading && !store.hasProAccess {
            Text(KakaL("暂时无法加载 App Store 信息。", "Couldn’t load App Store information."))
                .font(.footnote).padding(.bottom, 6)
            Button(KakaL("重试", "Try again")) { Task { await store.load(force: true) } }
                .disabled(store.busy).accessibilityIdentifier("offer.retry")
        } else {
            Button {
                if store.hasProAccess { dismiss(); return }
                run(plan)
            } label: {
                if store.busy || (!store.hasProAccess && (store.isLoading || !store.entitlementsReady)) {
                    ProgressView().tint(.white).accessibilityLabel(KakaL("正在加载 App Store 信息…", "Loading App Store information…"))
                } else {
                    Text(actionTitle)
                }
            }
            .disabled(store.busy || (!store.hasProAccess && !store.canPurchase(plan)))
            .accessibilityIdentifier("offer.purchase")
        }
    }

    private var links: some View {
        HStack(spacing: 8) {
            if let url = KakaBrand.legalLinks.privacy {
                Link(KakaL("隐私政策", "Privacy Policy"), destination: url)
                    .accessibilityIdentifier("offer.privacy")
            }
            Spacer(minLength: 0)
            Button { run(nil) } label: {
                Text(KakaL("恢复购买", "Restore purchases"))
                    .font(onboarding ? .subheadline.weight(.medium) : .footnote)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(store.busy)
            .accessibilityIdentifier("offer.restore")
            Spacer(minLength: 0)
            if let url = KakaBrand.legalLinks.terms {
                Link(KakaL("服务条款", "Terms of Service"), destination: url)
                    .accessibilityIdentifier("offer.terms")
            }
        }
        .font(.caption).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    // The task belongs to the visible paywall. Navigating away during a
    // storefront or eligibility refresh must not start checkout from a hidden view.
    private func run(_ purchase: KakaProPlan?) {
        guard operation == nil else { return }
        operation = Task { @MainActor in
            let result: KakaStore.Outcome
            if let purchase { result = await store.purchase(purchase) }
            else { result = await store.restore() }
            guard !Task.isCancelled else { return }
            operation = nil
            handle(result)
        }
    }

    private func handle(_ result: KakaStore.Outcome) {
        switch result {
        case .success: dismiss()
        case .cancelled: break
        case .pending:
            notice = KakaL("购买请求正在等待批准。", "Your purchase is pending approval.")
        case .nothingToRestore:
            notice = KakaL("此 Apple 账户下没有可恢复的购买项目。", "No active purchases were found for this Apple Account.")
        case .unverified:
            notice = KakaL("App Store 无法验证这笔购买，请重试。", "The App Store couldn’t verify your purchase. Please try again.")
        case .unavailable, .failed:
            notice = KakaL("操作未完成，请重试。", "Couldn’t complete your request. Please try again.")
        }
    }
}

private struct KakaCheckoutStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundColor(.white)
            .multilineTextAlignment(.center).padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(KakaTheme.rgb(0x007AF5), in: RoundedRectangle(cornerRadius: 7))
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.55)
            .contentShape(Rectangle())
    }
}
