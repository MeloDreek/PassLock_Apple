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
    let title: String

    static let items = [
        Self(id: "vaults", symbol: "square.stack.3d.up.fill",
             title: KakaL("工作和生活，分库存放", "Separate work and personal vaults")),
        Self(id: "photos", symbol: "photo.on.rectangle.angled",
             title: KakaL("每条记录可附多张图片", "Attach multiple photos per item")),
        Self(id: "history", symbol: "clock.arrow.circlepath",
             title: KakaL("随时查看历史密码", "Look up past passwords"))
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
            let margin = max(compact ? 24 : 20, (viewport.size.width - 430) / 2)
            let top = max(12, min((viewport.size.height - (compact ? 530 : 635)) / 2.5, 230))
            scrollingContent(margin: margin, top: top)
                .background(KakaBackdrop())
        }
        .foregroundColor(KakaTheme.primary)
        .tint(KakaTheme.violet)
        .buttonStyle(.plain)
        .environment(\.colorScheme, .dark)
    }

    // The List owns scrolling, including long translations and additional benefits.
    @ViewBuilder private func scrollingContent(margin: CGFloat, top: CGFloat) -> some View {
        let list = List {
            Group {
                header.padding(.top, top).padding(.bottom, compact ? 11 : 16)
                ForEach(KakaProBenefit.items) { item in
                    benefit(item)
                }
                options
            }
            .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin))
            .listRowBackground(Color.clear)
            .kakaOfferRow()
        }
        .listStyle(.plain)
        if #available(iOS 16, macOS 13, *) {
            list.scrollContentBackground(.hidden)
        } else {
            list
        }
    }

    private var header: some View {
        VStack(spacing: compact ? 10 : 14) {
            let size: CGFloat = compact ? 62 : 72
            KakaMark(size: size)
                .shadow(color: .black.opacity(0.42), radius: 10, y: 5)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: size * 0.2, weight: .semibold))
                        .foregroundStyle(KakaTheme.onBrand)
                        .frame(width: size * 0.44, height: size * 0.44)
                        .background(KakaTheme.brandGradient, in: Circle())
                        .overlay(Circle().strokeBorder(KakaTheme.base, lineWidth: 2))
                        .offset(x: 6, y: 4)
                }
                .accessibilityHidden(true)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.92)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: appeared)
                .onAppear { appeared = true }
            HStack(spacing: 7) {
                Text(verbatim: KakaBrand.name)
                Text(verbatim: "Pro").foregroundColor(KakaTheme.violet)
            }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .combine)
            .font(.title.bold())
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        #if os(macOS)
        // A sheet hides the window's primary toolbar action. Keep the close
        // control with the header so it never covers rows as the list scrolls.
        .overlay(alignment: .topTrailing) {
            if nav.isPresentedFlow {
                KakaOfferCloseButton()
                    .buttonStyle(.plain)
                    .background(Color.white.opacity(0.1), in: Circle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        #endif
    }

    private func benefit(_ item: KakaProBenefit) -> some View {
        HStack(spacing: 13) {
            KakaGlyph(item.symbol, color: KakaTheme.violet, size: compact ? 28 : 32)
            Text(item.title)
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .font(.subheadline.bold())
                .foregroundStyle(KakaTheme.violet)
                .accessibilityHidden(true)
        }
        .padding(.vertical, compact ? 7 : 9)
        .overlay(alignment: .bottom) {
            if item.id != KakaProBenefit.items.last?.id {
                Divider().padding(.leading, compact ? 41 : 45)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("offer.benefit." + item.id)
    }

    private var options: some View {
        VStack(spacing: 0) {
            if !onboarding {
                Text(KakaL("免费版含 1 个保险库，密码不限量，支持自动填充和导出。",
                           "Free includes one vault, unlimited passwords, AutoFill and export."))
                    .font(.footnote).foregroundColor(KakaTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            plans.padding(.top, compact ? 18 : 22)
            ZStack {
                // Reserve the longer notice so switching plans keeps the button still.
                ForEach(KakaProPlan.allCases, id: \.self) { option in
                    Text(option.details).opacity(plan == option ? 1 : 0)
                        .accessibilityHidden(plan != option)
                }
            }
            .font(.footnote).foregroundColor(KakaTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, compact ? 12 : 16)
            if onboarding { KakaIntroductionProgress(page: .introOffer) }
            checkout
            footer
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, 12)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.19), value: plan)
    }

    @ViewBuilder private var plans: some View {
        if typeSize >= .xxLarge {
            VStack(spacing: 10) { choices }
        } else {
            HStack(spacing: 12) { choices }
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var choices: some View {
        ForEach(KakaProPlan.allCases, id: \.self) { option in
            let selected = option == plan
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            Button { plan = option } label: {
                VStack(alignment: .leading, spacing: compact ? 9 : 12) {
                    HStack(alignment: .top, spacing: 6) {
                        Text(option.title).font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.headline)
                            .foregroundColor(selected ? KakaTheme.violet : KakaTheme.muted)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: option.price)
                        .font(.title.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.62)
                        .foregroundColor(selected ? KakaTheme.violet : KakaTheme.primary)
                }
                .multilineTextAlignment(.leading)
                .padding(compact ? 13 : 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(shape.fill(selected ? KakaTheme.selection.opacity(0.18) : .clear))
                .kakaSurface()
                .overlay(shape.strokeBorder(selected ? KakaTheme.violet : .clear, lineWidth: 1.5))
                .contentShape(shape)
            }
            .buttonStyle(KakaPressStyle(pressedScale: 0.984))
            .accessibilityLabel(Text(option.title + " · " + option.price))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(option == .annual ? "offer.annual" : "offer.lifetime")
        }
    }

    @ViewBuilder private var checkout: some View {
        Button { showingPreview = true } label: {
            Text(plan.action).font(.headline).foregroundStyle(KakaTheme.onBrand)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: compact ? 46 : 52)
                .background(KakaTheme.brandGradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(KakaPressStyle())
        .accessibilityIdentifier("offer.purchase")
        .alert(KakaL("购买预览", "Purchase preview"), isPresented: $showingPreview) {
            Button(KakaL("知道了", "OK")) {}
        } message: {
            Text(plan.title + " · " + plan.price + "\n" + KakaL("预览不会开始试用或扣费。", "This preview won’t start a trial or charge you."))
        }
        Button(action: dismiss) {
            Text(KakaL("继续免费使用", "Continue for free"))
                .font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: compact ? 34 : 48)
                .contentShape(Rectangle())
        }
        .padding(.top, 4)
        .accessibilityIdentifier("offer.free")
    }

    @ViewBuilder private var footer: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 0) { restore; legal }
        } else if #available(iOS 16.0, macOS 13.0, *) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { restore; legal }.fixedSize()
                VStack(spacing: 0) {
                    restore
                    HStack(spacing: 16) { legal }
                }
            }
        } else {
            VStack(spacing: 0) { restore; HStack(spacing: 16) { legal } }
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

    @ViewBuilder private var legal: some View {
        let privacy = KakaL("隐私政策", "Privacy Policy")
        let terms = KakaL("服务条款", "Terms of Service")
        if onboarding {
            if let url = KakaBrand.legalLinks.privacy {
                Link(privacy, destination: url).frame(minHeight: compact ? 32 : 44)
            }
            if let url = KakaBrand.legalLinks.terms {
                Link(terms, destination: url).frame(minHeight: compact ? 32 : 44)
            }
        } else {
            Button(privacy) { nav.go(.dataPrivacy) }.frame(minHeight: compact ? 32 : 44)
                .accessibilityIdentifier("offer.privacy")
            Button(terms) { nav.go(.terms) }.frame(minHeight: compact ? 32 : 44)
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

private extension View {
    @ViewBuilder func kakaOfferRow() -> some View {
        if #available(iOS 15, macOS 13, *) {
            listRowSeparator(.hidden)
        } else {
            self
        }
    }
}
