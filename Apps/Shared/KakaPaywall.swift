import SwiftUI

/// Sample StoreKit products. Prices and trial eligibility are previews.
enum KakaProPlan: CaseIterable {
    case annual, lifetime

    var title: String {
        switch self {
        case .annual: return KakaL("年度订阅", "Annual")
        case .lifetime: return KakaL("终身会员", "Lifetime access")
        }
    }

    var price: String {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        if language == "zh-Hans" { return self == .annual ? "¥48" : "¥88" }
        let dollars: Decimal = self == .annual ? 6.99 : 12.99
        return dollars.formatted(.currency(code: "USD").locale(Locale(identifier: language)))
    }

    var subtitle: String { self == .annual ? action : details }

    var action: String {
        switch self {
        case .annual: return KakaL("免费试用 3 天", "Try free for 3 days")
        case .lifetime: return KakaL("一次买断", "Get lifetime access")
        }
    }

    var details: String {
        switch self {
        case .annual:
            return String(format: KakaL("3 天后按 %@/年自动续费，可随时取消。",
                                         "After 3 days, renews at %@ per year. Cancel anytime."), price)
        case .lifetime:
            return KakaL("一次买断，无需续费。", "One-time purchase")
        }
    }
}

/// Each benefit is one native List row. Keep the identifier stable across translations.
private struct KakaProBenefit: Identifiable {
    let id: String
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    static let items = [
        Self(id: "vaults", symbol: "square.stack.3d.up.fill", tint: KakaTheme.tint,
             title: KakaPage.vault.title,
             detail: KakaL("工作和生活，分库存放", "Separate work and personal vaults")),
        Self(id: "photos", symbol: "photo.on.rectangle.angled", tint: KakaTheme.rgb(0xE24E97),
             title: KakaL("图片附件", "Photos"),
             detail: KakaL("每条记录可附多张图片", "Attach multiple photos per item")),
        Self(id: "history", symbol: "clock.arrow.circlepath", tint: KakaTheme.rgb(0x3980ED),
             title: KakaPage.history.title,
             detail: KakaL("随时查看历史密码", "Look up past passwords"))
    ]
}

struct KakaPaywall: View {
    let onboarding: Bool
    let dismiss: () -> Void
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var plan: KakaProPlan = .annual
    @State private var showingPreview = false
    @State private var restoring = false
    @State private var appeared = false

    static var summary: String {
        KakaL("多保险库、多图附件和历史密码。", "Multiple vaults, more photos and password history.")
    }

    init(onboarding: Bool, dismiss: @escaping () -> Void) {
        self.onboarding = onboarding
        self.dismiss = dismiss
    }

    #if os(macOS)
    private let compact = true
    #else
    private let compact = false
    #endif

    var body: some View {
        GeometryReader { viewport in
            // Keep the controls scrollable in landscape and at large text sizes.
            let pinned = viewport.size.height >= 440 && !typeSize.isAccessibilitySize
            VStack(spacing: 0) {
                scrollingContent(pinned: pinned, short: viewport.size.height < 625)
                if pinned {
                    checkout
                        .padding(.horizontal, 18)
                        .frame(maxWidth: 600)
                        .frame(maxWidth: .infinity)
                        .background(KakaTheme.base.opacity(0.92).ignoresSafeArea(edges: .bottom))
                        .overlay(alignment: .top) { Divider() }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .background(KakaBackdrop())
        .foregroundColor(KakaTheme.primary)
        .tint(KakaTheme.tint)
        .buttonStyle(.plain)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func scrollingContent(pinned: Bool, short: Bool) -> some View {
        let inset: CGFloat = compact ? 10 : 18
        let rows = Group {
            VStack(spacing: 0) {
                header(short: short)
                plans
                Text(KakaL("会员权益", "What’s included"))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 16)
                    .padding(.bottom, 5)
            }
            ForEach(KakaProBenefit.items) { item in
                benefit(item)
            }
            VStack(spacing: 0) {
                if !onboarding {
                    Text(KakaL("免费版含 1 个保险库，密码不限量，支持导出。",
                               "Free includes one vault, unlimited passwords and export."))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                }
                if !pinned { checkout.foregroundColor(KakaTheme.primary) }
                footer
            }
            .font(.footnote)
            .foregroundColor(KakaTheme.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset))
        let list = List {
            if #available(iOS 15, macOS 13, *) {
                rows.listRowSeparator(.hidden)
            } else {
                rows
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: 600)
        if #available(iOS 16, macOS 13, *) {
            list.scrollContentBackground(.hidden)
        } else {
            list
        }
    }

    private func header(short: Bool) -> some View {
        VStack(spacing: 6) {
            Image("ProCrown")
                .resizable().interpolation(.high).scaledToFit()
                .frame(height: short ? 72 : 88)
                .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                .background {
                    RadialGradient(colors: [KakaTheme.tint.opacity(0.34), .clear],
                                   center: .center, startRadius: 2, endRadius: short ? 70 : 107)
                        .frame(width: 230, height: 230)
                }
                .accessibilityHidden(true)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.9)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: appeared)
                .onAppear { appeared = true }
                .padding(.bottom, short ? 2 : 6)
            HStack(spacing: 7) {
                Text(verbatim: KakaBrand.name)
                Text(verbatim: "Pro")
                    .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0xFFD29E), KakaTheme.rgb(0xFFA0DE)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .combine)
            .font(.title.bold())
            .accessibilityAddTraits(.isHeader)
            Text(Self.summary)
                .font(.subheadline).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, compact ? 14 : 6)
        .padding(.bottom, short ? 14 : 16)
        #if os(macOS)
        .overlay(alignment: .topTrailing) {
            if nav.isPresentedFlow {
                KakaOfferCloseButton()
                    .buttonStyle(.plain)
                    .background(Color.white.opacity(0.1), in: Circle())
                    .keyboardShortcut(.cancelAction)
                    .padding(.top, 12)
            }
        }
        #endif
    }

    private var plans: some View {
        KakaPanel {
            ForEach(KakaProPlan.allCases, id: \.self) { option in
                if option != KakaProPlan.allCases.first { KakaDivider() }
                choice(option)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: plan)
    }

    private func choice(_ option: KakaProPlan) -> some View {
        let selected = option == plan
        let price = Text(verbatim: option.price)
            .font(.title3.bold().monospacedDigit())
            .fixedSize(horizontal: false, vertical: true)
        return Button { plan = option } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(selected ? KakaTheme.tint : KakaTheme.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(option.title).font(.headline)
                    Text(option.subtitle).font(.subheadline)
                        .foregroundColor(selected ? KakaTheme.primary : KakaTheme.secondary)
                    if typeSize.isAccessibilitySize { price }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    price.layoutPriority(1)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: compact ? 58 : 60)
            .background(selected ? KakaTheme.tint.opacity(0.2) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.99))
        .accessibilityLabel(Text([option.title, option.subtitle, option.price].joined(separator: ", ")))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(option == .annual ? "offer.annual" : "offer.lifetime")
    }

    private func benefit(_ item: KakaProBenefit) -> some View {
        HStack(spacing: 13) {
            Image(systemName: item.symbol)
                .font(.system(size: compact ? 16 : 18, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: compact ? 32 : 36, height: compact ? 32 : 36)
                .background(LinearGradient(colors: [item.tint, item.tint.opacity(0.72)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.body.weight(.semibold))
                Text(item.detail).font(.subheadline).foregroundColor(KakaTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, compact ? 10 : 8)
        .overlay(alignment: .top) {
            if #available(iOS 15, macOS 13, *), item.id != KakaProBenefit.items.first?.id {
                Divider().padding(.leading, compact ? 45 : 49)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("offer.benefit." + item.id)
    }

    private var checkout: some View {
        VStack(spacing: 0) {
            if onboarding { KakaIntroductionProgress(page: .introOffer) }
            Button { showingPreview = true } label: {
                let action = plan == .annual ? plan.action : plan.action + " · " + plan.price
                Text(action).font(.headline).foregroundStyle(KakaTheme.onBrand)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: compact ? 44 : 52)
                    .background(KakaTheme.brandGradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(KakaPressStyle())
            .accessibilityIdentifier("offer.purchase")
            .alert(KakaL("购买预览", "Purchase preview"), isPresented: $showingPreview) {
                Button(KakaL("知道了", "OK")) {}
            } message: {
                Text(plan.title + " · " + plan.price + "\n" + KakaL("预览不会开始试用或扣费。", "This preview won’t start a trial or charge you."))
            }
            ZStack {
                // Reserve the longer notice so switching plans keeps the button still.
                ForEach(KakaProPlan.allCases, id: \.self) { option in
                    Text(option.details).opacity(plan == option ? 1 : 0)
                        .accessibilityHidden(plan != option)
                }
            }
            .font(.footnote).foregroundColor(KakaTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            Button(action: dismiss) {
                Text(KakaL("继续免费使用", "Continue for free"))
                    .font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: compact ? 34 : 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("offer.free")
        }
        .multilineTextAlignment(.center)
        .padding(.top, compact && onboarding ? 3 : 12)
        .padding(.bottom, compact ? 5 : 0)
    }

    @ViewBuilder private var footer: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 0) { restore; privacy; terms }
        } else if #available(iOS 16.0, macOS 13.0, *) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { privacy; restore; terms }.fixedSize()
                VStack(spacing: 0) {
                    restore
                    HStack(spacing: 16) { privacy; terms }
                }
            }
        } else {
            VStack(spacing: 0) { restore; HStack(spacing: 16) { privacy; terms } }
        }
    }

    private var restore: some View {
        Button(KakaL("恢复购买", "Restore purchases")) { restoring = true }
            .frame(minHeight: compact ? 32 : 44)
            .accessibilityIdentifier("offer.restore")
            .alert(KakaL("恢复购买预览", "Restore purchases preview"), isPresented: $restoring) {
                Button(KakaL("知道了", "OK")) {}
            } message: {
                Text(KakaL("预览版暂时无法恢复购买。", "This preview can’t restore purchases."))
            }
    }

    @ViewBuilder private var privacy: some View {
        if let url = KakaBrand.legalLinks.privacy {
            Link(KakaL("隐私政策", "Privacy Policy"), destination: url)
                .frame(minHeight: compact ? 32 : 44)
                .accessibilityIdentifier("offer.privacy")
        }
    }

    @ViewBuilder private var terms: some View {
        if let url = KakaBrand.legalLinks.terms {
            Link(KakaL("服务条款", "Terms of Service"), destination: url)
                .frame(minHeight: compact ? 32 : 44)
                .accessibilityIdentifier("offer.terms")
        }
    }
}

struct KakaOfferCloseButton: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Button(action: nav.home) {
            Image(systemName: "xmark").frame(minWidth: 28, minHeight: 30)
        }
        .accessibilityLabel(Text(KakaL("关闭", "Close")))
    }
}

struct KakaOfferToolbar: ViewModifier {
    @EnvironmentObject private var nav: KakaNavigator

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .primaryAction) {
                if nav.showingOffer {
                    #if os(macOS)
                    if !nav.isPresentedFlow { KakaOfferCloseButton() }
                    #else
                    KakaOfferCloseButton()
                    #endif
                }
            }
        }
    }
}
