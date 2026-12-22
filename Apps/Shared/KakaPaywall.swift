import SwiftUI

/// Store prices and trial eligibility are mock values until the store is connected.
private enum KakaProPlan {
    case monthly, annual, lifetimeOffer, lifetimeFamily

    var title: String {
        switch self {
        case .monthly: return KakaL("月度会员", "Monthly")
        case .annual: return KakaL("年度订阅", "Annual")
        case .lifetimeOffer: return KakaL("终身会员 · 优惠", "Lifetime offer")
        case .lifetimeFamily: return KakaL("终身会员 · 家庭", "Lifetime family")
        }
    }

    var price: String {
        switch self {
        case .monthly: return Self.samplePrice(1.49, yuan: 8)
        case .annual: return Self.samplePrice(6.99, yuan: 48)
        case .lifetimeOffer: return Self.samplePrice(12.99, yuan: 88)
        case .lifetimeFamily: return Self.samplePrice(17.99, yuan: 128)
        }
    }

    // Preserve the two sample currencies, formatting the USD price in the
    // interface language. StoreKit displayPrice will replace these samples.
    private static func samplePrice(_ dollars: Decimal, yuan: Int) -> String {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        if language == "zh-Hans" { return "¥" + String(yuan) }
        return dollars.formatted(.currency(code: "USD").locale(Locale(identifier: language)))
    }

    var period: String {
        switch self {
        case .monthly: return KakaL("每月", "per month")
        case .annual: return KakaL("每年", "per year")
        case .lifetimeOffer, .lifetimeFamily: return KakaL("买断", "once")
        }
    }

    var action: String {
        switch self {
        case .monthly: return KakaL("订阅月度会员", "Subscribe monthly")
        case .annual: return KakaL("免费试用 3 天", "Try free for 3 days")
        case .lifetimeOffer: return KakaL("一次买断", "Get lifetime access")
        case .lifetimeFamily: return KakaL("买断家庭共享版", "Get lifetime family access")
        }
    }

    var details: String {
        switch self {
        case .monthly:
            return String(format: KakaL("每月 %@ 自动续费，可在 App Store 取消。",
                                         "Renews at %@ per month. Cancel in the App Store."), price)
        case .annual:
            return String(format: KakaL("符合条件的用户可免费试用 3 天，之后每年 %@ 自动续费，可在 App Store 取消。",
                                         "Eligible users get 3 days free, then %@ per year. Renews automatically. Cancel in the App Store."), price)
        case .lifetimeOffer:
            return String(format: KakaL("一次支付 %@，仅限个人使用，不自动续费。",
                                         "Pay %@ once for personal use. No renewal."), price)
        case .lifetimeFamily:
            return String(format: KakaL("一次支付 %@，与家人共享会员权益。各自的密码和保险库仍然独立。",
                                         "Pay %@ once. Share Pro with your family. Everyone’s passwords and vaults stay private."), price)
        }
    }
}

struct KakaPaywall: View {
    let onboarding: Bool
    let dismiss: () -> Void

    var body: some View {
        if onboarding {
            KakaIntroOffer(dismiss: dismiss)
        } else {
            KakaPlanPicker(dismiss: dismiss)
        }
    }
}

/// The last onboarding slide offers the two personal plans. The full plan
/// picker (including monthly and Family Sharing) stays in Settings.
private struct KakaIntroOffer: View {
    let dismiss: () -> Void
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var annual = true
    @State private var showingPreview = false
    @State private var restoring = false
    @State private var appeared = false
    private var theme: KakaTheme { nav.theme }
    private var plan: KakaProPlan { annual ? .annual : .lifetimeOffer }
    private func label(forYearly yearly: Bool) -> String {
        yearly ? KakaL("年度订阅", "Annual") : KakaL("终身会员", "Lifetime access")
    }

    #if os(macOS)
    private let compact = true
    #else
    private let compact = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 6).frame(maxHeight: 72)
            KakaProEmblem(theme: theme)
                .frame(height: compact ? 84 : 145)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.83)
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.72), value: appeared)
                .onAppear { appeared = true }
                .onDisappear { appeared = false }
            Text(KakaPage.premium.title)
                .font(.system(compact ? .title : .largeTitle, design: .rounded).bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.top, compact ? 9 : 14)
            Text(KakaL("不限登录项，每条记录可附多张图片。", "Unlimited logins and more photos per item."))
                .font(.body).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 9)
            Spacer(minLength: compact ? 16 : 26).frame(maxHeight: 68)
            VStack(spacing: 12) {
                choice(yearly: true)
                choice(yearly: false)
            }
            ZStack {
                let renewal = String(format: KakaL("3 天后按 %@/年自动续费，可随时取消。",
                                                     "After 3 days, renews at %@ per year. Cancel anytime."), KakaProPlan.annual.price)
                Text(renewal).hidden().accessibilityHidden(true)
                Text(annual ? renewal : KakaL("一次买断，无需续费。", "One-time purchase"))
                    .id(annual).transition(.opacity)
            }
            .font(.footnote).foregroundColor(KakaTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, compact ? 9 : 14)
            Spacer(minLength: compact ? 4 : 16).frame(maxHeight: 45)
            KakaIntroductionProgress(page: .introOffer)
            KakaAction(plan.action, icon: "") { showingPreview = true }
                .shadow(color: theme.glow.opacity(0.32), radius: 15, y: 6)
                .accessibilityIdentifier("offer.purchase")
                .alert(KakaL("购买预览", "Purchase preview"), isPresented: $showingPreview) {
                    Button(KakaL("知道了", "OK")) {}
                } message: {
                    Text(label(forYearly: annual) + " · " + plan.price + "\n" + KakaL("预览不会开始试用或扣费。", "This preview won’t start a trial or charge you."))
                }
            Button(KakaL("继续免费使用", "Continue for free"), action: dismiss)
                .font(.body.weight(.medium)).frame(minHeight: compact ? 34 : 48).padding(.top, 4)
                .accessibilityIdentifier("offer.free")
            footer
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 410).frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.19), value: annual)
    }

    private func choice(yearly: Bool) -> some View {
        let selected = annual == yearly
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        let name = label(forYearly: yearly)
        let cost = yearly ? KakaProPlan.annual.price : KakaProPlan.lifetimeOffer.price
        let label = Text(name).font(.headline).fixedSize(horizontal: false, vertical: true)
        let price = Text(verbatim: cost).font(.system(.title3, design: .rounded).bold())
            .foregroundColor(selected ? theme.accent : KakaTheme.primary)
        return Button {
            annual = yearly
        } label: {
            HStack(spacing: 13) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundColor(selected ? theme.accent : KakaTheme.muted)
                    .accessibilityHidden(true)
                if typeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 4) { label; price }
                    Spacer(minLength: 0)
                } else {
                    label
                    Spacer(minLength: 0)
                    price.fixedSize()
                }
            }
            .multilineTextAlignment(.leading).padding(.horizontal, 18).padding(.vertical, 12)
            .frame(minHeight: compact ? 50 : 66).background(shape.fill(selected ? theme.accent.opacity(0.11) : .white.opacity(0.045)))
            .overlay(shape.strokeBorder(selected ? theme.accent : KakaTheme.line, lineWidth: selected ? 1.6 : 1))
            .contentShape(shape)
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.984))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(yearly ? "offer.annual" : "offer.lifetime")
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
            .alert(KakaL("恢复购买预览", "Restore purchases preview"), isPresented: $restoring) {
                Button(KakaL("知道了", "OK")) {}
            } message: {
                Text(KakaL("预览版暂时无法恢复购买。", "This preview can’t restore purchases."))
            }
    }

    @ViewBuilder private var legal: some View {
        if let privacy = KakaBrand.legalLinks.privacy {
            Link(KakaL("隐私政策", "Privacy Policy"), destination: privacy)
                .frame(minHeight: compact ? 32 : 44)
        }
        if let terms = KakaBrand.legalLinks.terms {
            Link(KakaL("服务条款", "Terms of Service"), destination: terms)
                .frame(minHeight: compact ? 32 : 44)
        }
    }
}

private struct KakaPlanPicker: View {
    let dismiss: () -> Void
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var notice: KakaOfferNotice?
    @State private var selection: KakaProPlan
    @State private var family: Bool

    init(dismiss: @escaping () -> Void) {
        self.dismiss = dismiss
        #if DEBUG
        let previewFamily = CommandLine.arguments.contains("--family-offer")
        _selection = State(initialValue: previewFamily ? .lifetimeFamily : .annual)
        _family = State(initialValue: previewFamily)
        #else
        _selection = State(initialValue: .annual)
        _family = State(initialValue: false)
        #endif
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            benefits
            VStack(spacing: 9) {
                option(.monthly)
                option(.annual)
                option(family ? .lifetimeFamily : .lifetimeOffer)
            }
            Text(selection.details)
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .id(selection).transition(.opacity)
            checkout
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selection)
        .alert(item: $notice) { selection in
            Alert(title: Text(selection.title), message: Text(selection.message),
                  dismissButton: .default(Text(KakaL("知道了", "OK"))))
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            KakaProEmblem(theme: nav.theme).frame(height: 76)
            HStack(spacing: 8) {
                Text(verbatim: KakaBrand.name)
                Text(verbatim: "Pro").foregroundStyle(nav.theme.action)
            }
            .font(.system(.title, design: .rounded).bold())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }

    private var benefits: some View {
        let columns = typeSize >= .xxLarge ? 1 : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 10) {
            benefit(KakaL("不限登录项", "Unlimited logins"), "key.fill", nav.theme.accent)
            benefit(KakaL("多图附件", "Multiple photos"), "photo.on.rectangle.angled", KakaTheme.blue)
            benefit(KakaL("进阶生成器", "Pro generator"), "wand.and.stars", KakaTheme.mint)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private func benefit(_ title: String, _ symbol: String, _ color: Color) -> some View {
        if typeSize >= .xxLarge {
            HStack(spacing: 12) {
                KakaGlyph(symbol, color: color, size: 32)
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
            }
        } else {
            VStack(spacing: 6) {
                KakaGlyph(symbol, color: color, size: 34)
                Text(title).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
            }
        }
    }

    private func option(_ plan: KakaProPlan) -> some View {
        let selected = selection == plan
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return VStack(spacing: 0) {
            Button {
                selection = plan
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        Image(systemName: "circle").foregroundColor(KakaTheme.muted)
                            .opacity(selected ? 0 : 1)
                        Image(systemName: "checkmark.circle.fill").foregroundColor(nav.theme.accent)
                            .scaleEffect(selected || reduceMotion ? 1 : 0.68)
                            .opacity(selected ? 1 : 0)
                            .animation(reduceMotion ? nil : .spring(response: 0.27, dampingFraction: 0.8),
                                       value: selected)
                    }.font(.title2).accessibilityHidden(true)
                    if typeSize >= .xxLarge {
                        VStack(alignment: .leading, spacing: 6) {
                            planName(plan)
                            price(plan)
                        }
                        Spacer(minLength: 0)
                    } else {
                        planName(plan)
                        Spacer(minLength: 0)
                        price(plan)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 15).padding(.vertical, 9)
                .frame(minHeight: 54).contentShape(Rectangle())
            }
            .buttonStyle(KakaPressStyle(pressedScale: 0.985))
            .accessibilityAddTraits(selected ? .isSelected : [])
            if plan == .lifetimeOffer || plan == .lifetimeFamily {
                KakaDivider()
                Toggle(isOn: Binding(get: { family }, set: { newValue in
                    family = newValue
                    selection = newValue ? .lifetimeFamily : .lifetimeOffer
                })) {
                    Label(KakaL("家人共享", "Family Sharing"), systemImage: "person.2.fill")
                        .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                }
                .toggleStyle(.switch).tint(nav.theme.accent)
                .padding(.horizontal, 15).padding(.vertical, 4)
                .frame(minHeight: 46)
            }
        }
        .background(shape.fill(selected ? nav.theme.accent.opacity(0.105) : .clear))
        .kakaGlass(19)
        .overlay(shape.strokeBorder(selected ? nav.theme.accent : .clear, lineWidth: 1.5).allowsHitTesting(false))
    }

    @ViewBuilder private func planName(_ plan: KakaProPlan) -> some View {
        Text(plan.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            .id(plan).transition(.opacity)
        if plan == .annual {
            Text(KakaL("试用 3 天", "3 days free"))
                .font(.caption.weight(.semibold)).foregroundColor(nav.theme.accent)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(nav.theme.accent.opacity(0.13), in: Capsule())
        }
    }

    private func price(_ plan: KakaProPlan) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(plan.price).font(.system(.headline, design: .rounded).bold())
            Text(plan.period).font(.caption).foregroundColor(KakaTheme.secondary)
        }
        .foregroundColor(selection == plan ? nav.theme.accent : KakaTheme.primary)
        .fixedSize(horizontal: false, vertical: true)
        .id(plan.price).transition(.opacity)
    }

    private var checkout: some View {
        VStack(spacing: 5) {
            KakaAction(selection.action, icon: "sparkles") {
                notice = .purchase(selection)
            }
            .shadow(color: nav.theme.glow.opacity(0.25), radius: 14, y: 6)
            Text(KakaL("价格和权益仅供预览，不会扣费。", "Sample price and benefits. You won’t be charged."))
                .font(.footnote).foregroundColor(KakaTheme.secondary)
            if typeSize.isAccessibilitySize {
                VStack(spacing: 0) { alternatives }
            } else {
                HStack(spacing: 12) { alternatives }
            }
            Text(KakaL("免费版支持离线使用、迁移和备份。已有项目始终可以查看和编辑。",
                       "Offline access, migration and backups are free. You can always view and edit existing items."))
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
            HStack(spacing: 18) {
                Button(KakaPage.terms.title) { nav.go(.terms) }.frame(minHeight: 44)
                Button(KakaPage.dataPrivacy.title) { nav.go(.dataPrivacy) }.frame(minHeight: 44)
            }.font(.footnote).foregroundColor(nav.theme.accent)
        }.multilineTextAlignment(.center)
    }

    @ViewBuilder private var alternatives: some View {
        Button { notice = .restore } label: {
            Text(KakaL("恢复购买", "Restore purchases"))
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.foregroundColor(nav.theme.accent).font(.subheadline.weight(.semibold))
        if !typeSize.isAccessibilitySize {
            Rectangle().fill(KakaTheme.line).frame(width: 1, height: 16)
        }
        Button(action: dismiss) {
            Text(KakaL("以后再说", "Maybe later"))
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.font(.subheadline.weight(.medium))
    }
}

private enum KakaOfferNotice: Identifiable {
    case purchase(KakaProPlan), restore
    var id: String { title }
    var title: String {
        switch self {
        case .purchase: return KakaL("购买预览", "Purchase preview")
        case .restore: return KakaL("恢复购买预览", "Restore purchases preview")
        }
    }
    var message: String {
        switch self {
        case .purchase(let plan):
            return plan.title + "\n" + plan.details + "\n\n" +
                KakaL("当前演示不会开始试用、发起交易或更改你的权益。",
                      "This demo won’t start a trial, make a purchase or change your access.")
        case .restore:
            return KakaL("如果你已在旧版购买，请用原来的 Apple 账户恢复购买。预览版未连接 App Store，无法核对购买记录。",
                         "If you bought an earlier version, restore using the same Apple Account. This preview is offline and can’t check your purchases.")
        }
    }
}

/// A faceted star cut around a keyhole, drawn entirely with the active palette.
private struct KakaProEmblem: View {
    let theme: KakaTheme

    var body: some View {
        Canvas { context, size in
            let origin = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.height * 0.47, size.width / 5)
            context.translateBy(x: origin.x, y: origin.y)
            context.scaleBy(x: r, y: r)
            let halo = Path(ellipseIn: CGRect(x: -2.3, y: -2.3, width: 4.6, height: 4.6))
            context.drawLayer { glow in
                glow.scaleBy(x: 1.0, y: 0.46)
                glow.fill(halo, with: .radialGradient(
                    Gradient(colors: [theme.accent.opacity(0.56), theme.glow.opacity(0.25), .clear]),
                    center: .zero, startRadius: 0, endRadius: 2.3))
            }
            for radius: CGFloat in [1.48, 1.93] {
                var ring = Path(ellipseIn: CGRect(x: -radius, y: -0.55, width: 2 * radius, height: 1.1))
                ring = ring.applying(CGAffineTransform(rotationAngle: -0.23))
                context.stroke(ring, with: .color(theme.accent.opacity(0.24)), lineWidth: 0.013)
            }
            let points = (0..<10).map { i -> CGPoint in
                let angle = CGFloat(i) * .pi / 5 - .pi / 2
                let radius: CGFloat = i.isMultiple(of: 2) ? 1 : 0.56
                return CGPoint(x: radius * cos(angle), y: radius * sin(angle) + 0.07)
            }
            var star = Path()
            star.addLines(points)
            star.closeSubpath()
            let tint = Gradient(colors: [.white, theme.accent, theme.glow])
            context.fill(star, with: .linearGradient(tint, startPoint: CGPoint(x: -0.5, y: -0.9),
                                                      endPoint: CGPoint(x: 0.5, y: 0.96)))
            for i in points.indices {
                var facet = Path()
                facet.addLines([.zero, points[i], points[(i + 1) % 10]])
                facet.closeSubpath()
                let shade = i.isMultiple(of: 2) ? theme.glow.opacity(0.48) : Color.white.opacity(0.28)
                context.fill(facet, with: .color(shade))
            }
            context.stroke(star, with: .color(theme.accent), style: StrokeStyle(lineWidth: 0.070, lineJoin: .round))
            context.stroke(star, with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: 0.016, lineJoin: .round))

            var keyhole = Path()
            keyhole.addArc(center: CGPoint(x: 0, y: -0.08), radius: 0.16,
                           startAngle: .degrees(116), endAngle: .degrees(64), clockwise: false)
            keyhole.addLine(to: CGPoint(x: 0.115, y: 0.26))
            keyhole.addLine(to: CGPoint(x: -0.115, y: 0.26))
            keyhole.closeSubpath()
            context.fill(keyhole, with: .color(KakaTheme.base))
            context.stroke(keyhole, with: .color(.white.opacity(0.65)), lineWidth: 0.02)
            spark(&context, at: CGPoint(x: -1.4, y: -0.35), radius: 0.13)
            spark(&context, at: CGPoint(x: 1.54, y: 0.12), radius: 0.17)
            spark(&context, at: CGPoint(x: 1.07, y: -0.76), radius: 0.075)
            spark(&context, at: CGPoint(x: -0.99, y: 0.65), radius: 0.085)
        }.accessibilityHidden(true)
    }

    private func spark(_ context: inout GraphicsContext, at center: CGPoint, radius: CGFloat) {
        var star = Path()
        star.move(to: CGPoint(x: center.x, y: center.y - radius))
        for direction in [CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1), CGPoint(x: -1, y: 0), CGPoint(x: 0, y: -1)] {
            star.addQuadCurve(to: CGPoint(x: center.x + direction.x * radius, y: center.y + direction.y * radius),
                              control: center)
        }
        context.fill(star, with: .color(.white))
    }
}
