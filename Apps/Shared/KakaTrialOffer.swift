import SwiftUI

/// The last page always offers the annual plan. Only its billing terms and
/// call to action change when StoreKit confirms an introductory trial.
struct KakaTrialOffer: View {
    @Environment(\.kakaSpacious) private var spacious
    @ObservedObject var store: KakaStore
    let dismiss: () -> Void
    @State private var showingPlans = false

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 560
            let artworkHeight = min(spacious ? 212 : 144, max(74, viewport.size.height - 364))
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 8)
                    header(compact: compact, artworkHeight: artworkHeight)
                    Spacer(minLength: compact ? 14 : 24)
                    benefits(compact: compact)
                    if !store.hasProAccess {
                        Spacer(minLength: compact ? 12 : 20)
                        annualPrice
                        Button { showingPlans = true } label: {
                            HStack(spacing: 4) {
                                Text(KakaL("一次买断", "Get lifetime access"))
                                Image(systemName: "chevron.forward").font(.caption.bold())
                            }
                            .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.tint)
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("offer.buyout")
                        .disabled(store.busy)
                    }
                    Spacer(minLength: compact ? 3 : 10)
                }
                .frame(maxWidth: spacious ? 540 : 410, minHeight: max(0, viewport.size.height - 14))
                .padding(.horizontal, 18).padding(.vertical, 7)
                .frame(maxWidth: .infinity)
            }
        }
        .multilineTextAlignment(.center)
        .buttonStyle(.plain)
        .foregroundColor(KakaTheme.primary)
        .tint(KakaTheme.tint)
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

    private var headline: String {
        if store.hasProAccess { return KakaL("已开通专业版", "PassLock Pro is active") }
        if store.trialDays == 3 { return KakaL("前 3 天无需付费", "No charge for the first 3 days") }
        return store.trialTitle ?? KakaL("解锁全部专业版功能", "Unlock all Pro features")
    }

    private func header(compact: Bool, artworkHeight: CGFloat) -> some View {
        VStack(spacing: compact ? 5 : 9) {
            KakaProIllustration(height: artworkHeight)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.9)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: appeared)
                .onAppear { appeared = true }
                .padding(.bottom, compact ? 2 : 7)
            HStack(spacing: 5) {
                Text(verbatim: KakaBrand.name)
                Text(verbatim: "Pro")
                    .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0xD8C6FF), KakaTheme.tint],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .font(.headline)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .combine)
            Text(headline)
                .font((compact ? Font.title : .largeTitle).bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("offer.headline")
        }
    }

    private func benefits(compact: Bool) -> some View {
        let iconSize: CGFloat = compact ? 28 : 34
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(KakaProBenefit.items) { item in
                if item.id != KakaProBenefit.items.first?.id {
                    Divider().padding(.leading, iconSize + 13)
                }
                HStack(spacing: 13) {
                    KakaGlyph(item.symbol, color: KakaTheme.tint, size: iconSize).accessibilityHidden(true)
                    Text(item.detail).font(.body.weight(.medium))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, compact ? 6 : 9)
                .accessibilityIdentifier("offer.benefit." + item.id)
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 3)
        .kakaSurface(19)
    }

    private var annualPrice: some View {
        VStack(spacing: 7) {
            let title = store.title(.annual) ?? KakaL("年度订阅", "Annual")
            let price = store.price(.annual)
            HStack(spacing: 9) {
                Image(systemName: "calendar").foregroundColor(KakaTheme.tint)
                    .accessibilityHidden(true)
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let price, !typeSize.isAccessibilitySize {
                    Text(verbatim: price).foregroundColor(KakaTheme.tint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.font(.headline)
            if price != nil {
                Text(store.billing(.annual)).font(.footnote)
                    .foregroundColor(KakaTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("offer.annual")
    }
}

struct KakaIntroButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        configuration.label.font(.body.weight(.semibold)).foregroundColor(KakaTheme.onBrand)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(shape.fill(KakaTheme.brandGradient))
            .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.55)
            .contentShape(shape)
    }
}

/// A beveled vault and a password card, drawn at one scale for both offer sizes.
struct KakaProIllustration: View {
    let height: CGFloat

    var body: some View {
        ZStack {
            Ellipse()
                .fill(KakaTheme.selection.opacity(0.32))
                .frame(width: 154, height: 90).blur(radius: 25)
            vault
                .rotationEffect(.degrees(-9))
                .offset(x: -14, y: -4)
            credential
                .rotationEffect(.degrees(10))
                .offset(x: 39, y: 31)
            spark(16, x: 58, y: -41)
            spark(8, x: 72, y: -29)
            spark(11, x: -83, y: 18)
        }
        .frame(width: 208, height: 144)
        .scaleEffect(height / 144)
        .frame(width: height * 208 / 144, height: height)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func gradient(_ colors: Int...) -> LinearGradient {
        LinearGradient(colors: colors.map(KakaTheme.rgb), startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var vault: some View {
        let caseShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let door = RoundedRectangle(cornerRadius: 17, style: .continuous)
        return ZStack {
            caseShape.fill(gradient(0x9773FF, 0x6136DB, 0x3D238E)).offset(x: 5, y: 7)
            caseShape.fill(gradient(0xE2CDFF, 0xA67AFF, 0x7242FB))
                .overlay(caseShape.strokeBorder(.white.opacity(0.52)))
            door.fill(gradient(0x47239C, 0x6D3CEC, 0xC5A9FF)).padding(8)
            door.fill(gradient(0xAB81FF, 0x794EF4, 0x4D24BB)).padding(11)
            ForEach([-23, 23], id: \.self) { y in
                Capsule().fill(gradient(0xE4DAFF, 0xB999FF, 0x7046EE))
                    .frame(width: 10, height: 21)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.45)))
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 2)
                    .offset(x: -48, y: CGFloat(y))
            }
            dial.offset(x: -3)
        }
        .frame(width: 116, height: 110)
        .shadow(color: KakaTheme.rgb(0x30106E).opacity(0.32), radius: 9, y: 7)
    }

    private var dial: some View {
        ZStack {
            Circle().fill(gradient(0xF8EEFF, 0xCFC5FF, 0x8971D2))
            Circle().fill(gradient(0x381786, 0x7648ED)).padding(4)
            Circle().stroke(.white.opacity(0.64), style: StrokeStyle(lineWidth: 3, dash: [1.4, 4.1]))
                .padding(8)
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(gradient(0xFFFFFF, 0xD4C8FF))
                    .frame(width: 7, height: 22).offset(y: -9)
                    .rotationEffect(.degrees(Double(i * 120 + 24)))
            }
            Circle().fill(gradient(0xFFFFFF, 0xBDABFF)).frame(width: 18, height: 18)
            Circle().fill(gradient(0x9976FF, 0x4525BA)).frame(width: 10, height: 10)
        }
        .frame(width: 58, height: 58)
        .shadow(color: .black.opacity(0.28), radius: 2, y: 3)
    }

    private var credential: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return VStack(alignment: .leading, spacing: 9) {
            Image(systemName: "key.fill").font(.system(size: 19, weight: .semibold))
                .foregroundStyle(gradient(0xFFF7C2, 0xFFBE5C))
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { _ in
                    Circle().fill(.white).frame(width: 4.5, height: 4.5)
                }
            }
        }
        .padding(12)
        .background(shape.fill(gradient(0x615193, 0x32285F, 0x171331)))
        .overlay(shape.strokeBorder(gradient(0xFCF7FF, 0xB8A0FF, 0x6B56B8), lineWidth: 1.3))
        .shadow(color: .black.opacity(0.32), radius: 5, y: 5)
    }

    private func spark(_ size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Image(systemName: "sparkle").font(.system(size: size, weight: .semibold))
            .foregroundStyle(gradient(0xFFF7DC, 0xFFBE63))
            .shadow(color: .orange.opacity(0.45), radius: 4)
            .offset(x: x, y: y)
    }
}
