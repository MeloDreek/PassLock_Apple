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
    private var theme: KakaTheme { nav.theme }

    static var summary: String {
        KakaL("多保险库、多图附件和历史密码。", "Multiple vaults, more photos and password history.")
    }

    init(onboarding: Bool, dismiss: @escaping () -> Void) {
        self.onboarding = onboarding
        self.dismiss = dismiss
        #if DEBUG
        if CommandLine.arguments.contains("--lifetime") {
            _plan = State(initialValue: .lifetime)
        }
        #endif
    }

    #if os(macOS)
    private let compact = true
    #else
    private let compact = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 4).frame(maxHeight: 72)
            header
            Spacer(minLength: compact ? 16 : 22).frame(maxHeight: onboarding ? 68 : 34)
            VStack(spacing: 10) {
                ForEach(KakaProPlan.allCases, id: \.self) { choice($0) }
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
            .padding(.top, compact ? 10 : 12)
            Spacer(minLength: onboarding ? 6 : 16).frame(maxHeight: onboarding ? 45 : 24)
            if onboarding { KakaIntroductionProgress(page: .introOffer) }
            checkout
            footer
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 410).frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.19), value: plan)
    }

    @ViewBuilder private var header: some View {
        Group {
            if onboarding {
                KakaProEmblem(theme: theme).frame(height: compact ? 84 : 145)
            } else {
                KakaProCards(theme: theme, expanded: appeared || reduceMotion)
            }
        }
        .accessibilityHidden(true)
        .scaleEffect(appeared || reduceMotion ? 1 : 0.86)
        .animation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.8), value: appeared)
        .onAppear { appeared = true }
        .onDisappear { appeared = false }

        Text(onboarding ? KakaPage.premium.title : KakaBrand.name + " Pro")
            .font(.system(compact ? .title : .largeTitle, design: .rounded).bold())
            .accessibilityAddTraits(.isHeader)
            .padding(.top, compact ? 9 : 14)
        if onboarding {
            Text(Self.summary).font(.body).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 9)
        } else {
            VStack(alignment: .leading, spacing: compact ? 10 : 13) {
                benefit("square.stack.3d.up.fill", KakaL("工作和生活，分库存放", "Separate work and personal vaults"))
                benefit("photo.on.rectangle.angled", KakaL("每条记录可附多张图片", "Attach multiple photos per item"))
                benefit("clock.arrow.circlepath", KakaL("随时查看历史密码", "Look up past passwords"))
            }
            .padding(.vertical, compact ? 16 : 20)
            Text(KakaL("免费版含 1 个保险库，密码不限量，支持自动填充和导出。",
                       "Free includes one vault, unlimited passwords, AutoFill and export."))
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundColor(theme.accent).frame(width: 24).accessibilityHidden(true)
            Text(text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }.font(.body.weight(.medium))
    }

    private func choice(_ option: KakaProPlan) -> some View {
        let selected = option == plan
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        let price = Text(verbatim: option.price).font(.system(.title3, design: .rounded).bold())
            .foregroundColor(selected ? theme.accent : KakaTheme.primary)

        return Button {
            plan = option
        } label: {
            HStack(spacing: 13) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundColor(selected ? theme.accent : KakaTheme.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title).font(.headline)
                    if option == .annual && !onboarding {
                        Text(KakaL("免费试用 3 天", "3 days free"))
                            .font(.caption.weight(.semibold)).foregroundColor(theme.accent)
                    }
                    if typeSize >= .xxLarge { price }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if typeSize < .xxLarge { price.fixedSize() }
            }
            .multilineTextAlignment(.leading).padding(.horizontal, 17).padding(.vertical, 9)
            .frame(minHeight: compact ? 54 : 66)
            .background(shape.fill(selected ? theme.accent.opacity(0.11) : .white.opacity(0.045)))
            .overlay(shape.strokeBorder(selected ? theme.accent : KakaTheme.line, lineWidth: selected ? 1.6 : 1))
            .contentShape(shape)
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.984))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(option == .annual ? "offer.annual" : "offer.lifetime")
    }

    @ViewBuilder private var checkout: some View {
        KakaAction(plan.action, icon: "") { showingPreview = true }
            .shadow(color: theme.glow.opacity(0.32), radius: 15, y: 6)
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

private struct KakaProCards: View {
    let theme: KakaTheme
    let expanded: Bool

    var body: some View {
        let card = RoundedRectangle(cornerRadius: 15, style: .continuous)
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                card.fill(theme.glow.opacity(0.65))
                    .overlay(card.strokeBorder(theme.accent.opacity(0.55), lineWidth: 1))
                    .overlay {
                        Image(systemName: side < 0 ? "briefcase.fill" : "person.fill")
                            .foregroundColor(theme.accent)
                            .font(.system(size: 14)).offset(x: side * 32, y: -14)
                    }
                    .rotationEffect(.degrees(expanded ? 16 * side : 0))
                    .offset(x: expanded ? side * 39 : 0, y: 4)
            }
            card.fill(theme.action)
                .overlay(card.strokeBorder(.white.opacity(0.6), lineWidth: 1))
                .overlay {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: "key.fill").font(.system(size: 21))
                            Spacer()
                            Image(systemName: "sparkles").font(.system(size: 15))
                        }
                        HStack(spacing: 5) {
                            ForEach(0..<6, id: \.self) { _ in Circle().frame(width: 5, height: 5) }
                        }
                    }.foregroundColor(theme.onAccent).padding(.horizontal, 14)
                }
                .shadow(color: .black.opacity(0.25), radius: 8, y: 5)
                .offset(y: -5)
        }
        .frame(width: 108, height: 72)
        .shadow(color: theme.glow.opacity(0.32), radius: 26)
        .frame(height: 110)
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
