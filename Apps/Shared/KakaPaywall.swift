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
        if plan.isLifetime { return KakaL("一次买断，无需续费。", "One-time purchase") }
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

    static let fullBenefits = [
        Self(id: "templates", symbol: "square.grid.2x2", title: KakaL("全部项目类型", "All item types"),
             detail: "",
             more: KakaL("登录项和私密笔记免费，升级后还可添加银行卡、证件、Wi-Fi 等。",
                         "Logins and secure notes are free. Pro adds cards, IDs, Wi-Fi and more."))
    ] + items
}

struct KakaPaywall: View {
    @Environment(\.kakaSpacious) private var spacious
    let onboarding: Bool
    let dismiss: () -> Void
    @ObservedObject private var store = KakaStore.shared
    @State private var lifetime = KakaProPlan.lifetime
    @State private var annualSelected = false
    @State private var light = false
    @State private var notice: String?
    @State private var operation: Task<Void, Never>?
    @State private var collapsedBenefits: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sizeCategory) private var sizeCategory

    static var summary: String {
        KakaL("多保险库、多图附件和历史密码。", "Multiple vaults, more photos and password history.")
    }

    private var accent: Color { KakaTheme.tint }
    private var scheme: ColorScheme { light ? .light : .dark }
    private var plan: KakaProPlan { onboarding || annualSelected ? .annual : lifetime }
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
        .task { if !onboarding { await store.load() } }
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
        VStack(spacing: 0) {
            primaryAction.buttonStyle(KakaIntroButtonStyle())
            restoreButton.foregroundColor(KakaTheme.secondary)
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.center)
    }

    private var plans: some View {
        GeometryReader { area in
            let compact = area.size.height < 715
            ScrollView {
                VStack(spacing: compact ? 20 : 26) {
                    VStack(spacing: 9) {
                        KakaProIllustration(height: compact ? 112 : (spacious ? 204 : 148))
                            .padding(.bottom, compact ? 4 : 8)
                        Text(store.hasProAccess ? KakaL("已开通专业版", "PassLock Pro is active") : KakaPage.premium.title)
                            .font(.title.bold()).accessibilityAddTraits(.isHeader)
                        Text(Self.summary).font(.subheadline).foregroundColor(KakaTheme.secondary)
                    }.multilineTextAlignment(.center).padding(.top, compact ? 44 : 54)
                    if !store.hasProAccess {
                        VStack(spacing: 6) {
                            productList
                            lifetimeSwitch
                        }
                    }
                    benefits
                    information
                    links.foregroundColor(KakaTheme.secondary)
                }
                .frame(maxWidth: spacious ? 680 : 560).padding(.horizontal, 16).padding(.bottom, 10)
                .frame(maxWidth: .infinity)
            }
            .overlay(alignment: .top) { tools }
            .safeAreaInset(edge: .bottom, spacing: 0) { checkout }
        }
        .background(KakaBackdrop())
        .foregroundColor(KakaTheme.primary)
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
                LinearGradient(colors: [KakaTheme.base.opacity(0.7), .clear],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .top)
            }
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            Image(systemName: "xmark").font(.system(size: 21, weight: .regular))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(operation != nil)
        .accessibilityLabel(KakaL("关闭", "Close"))
        .accessibilityIdentifier("offer.close")
    }

    private var productList: some View {
        VStack(spacing: 0) {
            ForEach([KakaProPlan.annual, lifetime]) { option in
                if option != .annual { Divider().padding(.horizontal, 20) }
                Button { annualSelected = option == .annual } label: {
                    HStack(spacing: 13) {
                        Image(systemName: plan == option ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(accent).font(.body).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            if let title = store.title(option) {
                                Text(title).font(.body.weight(.semibold))
                            } else {
                                Text(option == .annual ? KakaL("年度订阅", "Annual") : KakaL("终身会员", "Lifetime access"))
                                    .font(.body.weight(.semibold))
                            }
                            if option.isLifetime {
                                Text(option == .familyLifetime ? KakaL("家人共享", "Family Sharing") : KakaL("推荐", "Recommended"))
                                    .font(.caption2.bold())
                                    .foregroundColor(accent).padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
                            } else if let title = store.trialTitle {
                                Text(title).font(.footnote).foregroundColor(KakaTheme.secondary)
                            }
                            if !compactText { price(option) }
                        }
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if compactText { price(option) }
                    }
                    .padding(.horizontal, 17).padding(.vertical, 12)
                    .frame(minHeight: 70).contentShape(Rectangle())
                    .background(plan == option ? accent.opacity(0.10) : Color.clear)
                }
                .disabled(store.busy || operation != nil)
                .accessibilityAddTraits(plan == option ? .isSelected : [])
                .accessibilityIdentifier("offer." + option.rawValue)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .kakaSurface(19)
    }

    @ViewBuilder private var lifetimeSwitch: some View {
        let family = lifetime == .familyLifetime
        if family || store.product(.familyLifetime) != nil {
            Button {
                lifetime = family ? .lifetime : .familyLifetime
                annualSelected = false
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: family ? "person" : "person.2").accessibilityHidden(true)
                    Text(family ? KakaL("切换为个人版", "Switch to individual")
                                : KakaL("切换为家人共享", "Switch to Family Sharing"))
                        .underline()
                }
                .font(.subheadline.weight(.medium)).foregroundColor(accent)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(store.busy || operation != nil || store.isLoading)
            .accessibilityIdentifier("offer.switchLifetime")
        }
    }

    @ViewBuilder private func price(_ option: KakaProPlan) -> some View {
        if let price = store.price(option) {
            Text(price).font(.headline).lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
        } else if store.isLoading {
            ProgressView().controlSize(.small)
        } else {
            Text("—").foregroundColor(KakaTheme.secondary)
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading(KakaL("会员权益", "What’s included"))
            VStack(spacing: 0) {
                ForEach(KakaProBenefit.fullBenefits) { item in
                    let collapsed = collapsedBenefits.contains(item.id)
                    if item.id != KakaProBenefit.fullBenefits.first?.id { Divider().padding(.leading, 65).padding(.trailing, 18) }
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            if collapsed { collapsedBenefits.remove(item.id) }
                            else { collapsedBenefits.insert(item.id) }
                        }
                    } label: {
                        HStack(spacing: 13) {
                            KakaGlyph(item.symbol, color: accent, size: 35).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.title).font(.body.weight(.medium))
                                if !item.detail.isEmpty { Text(item.detail).foregroundColor(KakaTheme.secondary) }
                                if !collapsed { Text(item.more).foregroundColor(KakaTheme.secondary) }
                            }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: collapsed ? "chevron.forward" : "chevron.down")
                                .foregroundColor(KakaTheme.secondary).font(.caption.bold())
                        }
                        .multilineTextAlignment(.leading).padding(17).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("offer.benefit." + item.id)
                }
            }.kakaSurface(19)
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.headline).foregroundColor(KakaTheme.secondary)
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
            .font(.subheadline).foregroundColor(KakaTheme.secondary).lineSpacing(3)
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .kakaSurface(19)
        }
    }

    private var checkout: some View {
        VStack(spacing: 0) {
            Divider()
            VStack(spacing: 8) {
                primaryAction
                    .buttonStyle(KakaIntroButtonStyle())
                if ready && !store.hasProAccess {
                    Text(checkoutSummary)
                        .font(.caption).foregroundColor(KakaTheme.secondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: spacious ? 680 : 560).padding(.horizontal, 20).padding(.vertical, 12)
        }
        .background(KakaTheme.base.ignoresSafeArea(edges: .bottom))
    }

    private var checkoutSummary: String {
        guard plan.isLifetime, let price = store.price(plan) else { return store.billing(plan) }
        let label = plan == .familyLifetime ? KakaL("家人共享", "Family Sharing") + " · " : ""
        return label + price + " · " + store.billing(plan)
    }

    private var actionTitle: String {
        if store.hasProAccess { return KakaL("继续", "Continue") }
        if onboarding { return store.trialTitle ?? KakaL("开始使用", "Get started") }
        if plan.isLifetime { return KakaL("一次买断", "Get lifetime access") }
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

    private var restoreButton: some View {
        Button { run(nil) } label: {
            Text(KakaL("恢复购买", "Restore purchases"))
                .font(onboarding ? .subheadline.weight(.medium) : .footnote)
                .frame(minHeight: 46).contentShape(Rectangle())
        }
        .disabled(store.busy)
        .accessibilityIdentifier("offer.restore")
    }

    private var links: some View {
        HStack(spacing: 8) {
            if let url = KakaBrand.legalLinks.privacy {
                Link(KakaL("隐私政策", "Privacy Policy"), destination: url)
                    .accessibilityIdentifier("offer.privacy")
            }
            Spacer(minLength: 0)
            restoreButton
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
