import SwiftUI

/// The last page always offers the annual plan. Only its billing terms and
/// call to action change when StoreKit confirms an introductory trial.
struct KakaTrialOffer<Actions: View, Footer: View>: View {
    @ObservedObject var store: KakaStore
    let showPlans: () -> Void
    let dismiss: () -> Void
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var footer: () -> Footer

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 665
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 8)
                    header(compact: compact)
                    Spacer(minLength: compact ? 14 : 24)
                    benefits
                    if !store.hasProAccess {
                        Spacer(minLength: compact ? 12 : 20)
                        annualPrice
                        Button(action: showPlans) {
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
                    KakaIntroductionProgress(page: .introOffer)
                    actions()
                    if !store.hasProAccess {
                        Button(action: dismiss) {
                            Text(KakaL("继续免费使用", "Continue for free"))
                                .font(.body.weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .disabled(store.busy)
                        .accessibilityIdentifier("offer.free")
                    }
                    footer()
                }
                .frame(maxWidth: 410, minHeight: max(0, viewport.size.height - 14))
                .padding(.horizontal, 18).padding(.vertical, 7)
                .frame(maxWidth: .infinity)
            }
        }
        .multilineTextAlignment(.center)
        .buttonStyle(.plain)
        .foregroundColor(KakaTheme.primary)
        .tint(KakaTheme.tint)
        .background(KakaBackdrop())
        .environment(\.colorScheme, .dark)
    }

    private var headline: String {
        if store.hasProAccess { return KakaL("已开通专业版", "PassLock Pro is active") }
        if store.trialDays == 3 { return KakaL("前 3 天无需付费", "No charge for the first 3 days") }
        return store.trialTitle ?? KakaL("解锁全部专业版功能", "Unlock all Pro features")
    }

    private func header(compact: Bool) -> some View {
        VStack(spacing: compact ? 5 : 9) {
            Image("ProCrown")
                .resizable().interpolation(.high).scaledToFit()
                .frame(height: compact ? 70 : 104)
                .shadow(color: KakaTheme.selection.opacity(0.36), radius: 18, y: 6)
                .background {
                    RadialGradient(colors: [KakaTheme.tint.opacity(0.25), .clear],
                                   center: .center, startRadius: 5, endRadius: 115)
                        .frame(width: 270, height: 240)
                }
                .accessibilityHidden(true)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.9)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: appeared)
                .onAppear { appeared = true }
                .padding(.bottom, compact ? 2 : 7)
            HStack(spacing: 5) {
                Text(verbatim: KakaBrand.name)
                Text(verbatim: "Pro")
                    .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0xFFD29E), KakaTheme.rgb(0xFFA0DE)],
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

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(KakaProBenefit.items) { item in
                if item.id != KakaProBenefit.items.first?.id {
                    Divider().padding(.leading, 47)
                }
                HStack(spacing: 13) {
                    KakaGlyph(item.symbol, color: KakaTheme.tint, size: 34).accessibilityHidden(true)
                    Text(item.detail).font(.body.weight(.medium))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 9)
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
