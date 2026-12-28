import SwiftUI

struct KakaOfferBackground: View {
    static let ink = KakaTheme.rgb(0x09142C)
    static let muted = KakaTheme.rgb(0x374765)
    static let blue = KakaTheme.rgb(0x255CD7)

    var body: some View {
        LinearGradient(colors: [0xBDF3EF, 0xDBE9FF, 0xECEFFF, 0xFFE6EF].map(KakaTheme.rgb),
                       startPoint: UnitPoint(x: 0.26, y: 0), endPoint: UnitPoint(x: 0.74, y: 1))
            .ignoresSafeArea()
    }
}

struct KakaIntroButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(KakaOfferBackground.ink, in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.74 : 1) : 0.5)
            .contentShape(Capsule())
    }
}

/// Keep the steps, price and bottom action together even on small screens
/// where the entire offer needs to scroll at larger accessibility sizes.
struct KakaTrialOffer<Actions: View, Footer: View>: View {
    @ObservedObject var store: KakaStore
    let showPlans: () -> Void
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var footer: () -> Footer

    private var trial: String? { store.hasProAccess ? nil : store.trialDuration }

    var body: some View {
        GeometryReader { area in
            let compact = area.size.height < 710
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: compact ? 8 : 14)
                    KakaOfferSeal()
                        .scaleEffect(compact ? 0.76 : 1)
                        .frame(height: compact ? 104 : 138)
                    Spacer(minLength: compact ? 12 : 20)
                    heading
                    Spacer(minLength: compact ? 15 : 35)
                    if let trial {
                        timeline(duration: trial, compact: compact)
                    } else {
                        benefits
                    }
                    Spacer(minLength: compact ? 12 : 24)
                    if !store.hasProAccess {
                        Button(action: showPlans) {
                            HStack(spacing: 3) {
                                Text(KakaL("一次买断", "Get lifetime access"))
                                Image(systemName: "chevron.forward").font(.footnote.bold())
                            }.font(.subheadline.weight(.medium)).foregroundColor(KakaOfferBackground.blue)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("offer.buyout")
                        .disabled(store.busy)
                        Spacer(minLength: compact ? 8 : 22)
                    }
                    if trial != nil {
                        Label {
                            Text(KakaL("今天无需付费", "Nothing to pay today"))
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(KakaTheme.rgb(0x008577))
                        }.font(.subheadline.weight(.medium)).padding(.bottom, 11)
                    }
                    actions()
                    footer().padding(.top, 6)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 435, minHeight: max(0, area.size.height - 10))
                .padding(.horizontal, 24).padding(.vertical, 5)
                .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
        .foregroundColor(KakaOfferBackground.ink)
        .background(KakaOfferBackground())
        .environment(\.colorScheme, .light)
    }

    private var heading: some View {
        VStack(spacing: 9) {
            Text(store.hasProAccess ? KakaL("已开通专业版", "PassLock Pro is active") :
                    (store.trialTitle ?? store.title(.annual) ?? KakaBrand.name + " Pro"))
                .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if !store.hasProAccess, let price = store.price(.annual) {
                Text(trial != nil
                     ? String(format: KakaL("之后每年 %@，自动续订。", "Then %@ per year. Renews automatically."), price)
                     : store.billing(.annual))
                    .font(.body).foregroundColor(KakaOfferBackground.muted)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func timeline(duration: String, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 19 : 34) {
            step("lock.open.fill", KakaL("今天", "Today"), KakaL("解锁全部专业版功能", "Unlock all Pro features"))
            if (store.trialDays ?? 3) > 2 {
                step("clock.fill", KakaL("第 2 天", "Day 2"), KakaL("继续免费使用专业版", "Keep using Pro for free"))
            }
            step("creditcard.fill", String(format: KakaL("%@后开始扣费", "Billing starts after %@"), duration),
                 KakaL("可随时取消", "Cancel anytime"))
        }
        .background(alignment: .leading) {
            LinearGradient(colors: [KakaTheme.rgb(0xABC9FF), KakaTheme.rgb(0xBED4FF), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: 4).padding(.leading, 17).padding(.top, 18)
                .padding(.bottom, compact ? -15 : -44)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(spacing: 18) {
            Image(systemName: symbol).font(.body.weight(.medium)).foregroundColor(.white)
                .frame(width: 38, height: 38).background(KakaTheme.rgb(0x3066E5), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundColor(KakaOfferBackground.muted)
            }
        }.accessibilityElement(children: .combine)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(KakaProBenefit.items) { item in
                step(item.symbol, item.title, item.detail)
            }
        }.multilineTextAlignment(.leading)
    }
}

/// An enamel vault dial with a gold key and a turquoise verification tag.
private struct KakaOfferSeal: View {
    var body: some View {
        ZStack {
            HStack(spacing: 146) {
                wave
                wave
            }
            Circle()
                .fill(LinearGradient(colors: [KakaTheme.rgb(0x152968), KakaTheme.rgb(0x030B2D)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(KakaTheme.rgb(0x061235), lineWidth: 1.5))
                .shadow(color: KakaTheme.rgb(0x1B3891).opacity(0.2), radius: 9, y: 6)
            ForEach(0..<5, id: \.self) { index in
                Circle().inset(by: CGFloat(5 + 4 * index))
                    .stroke(AngularGradient(colors: [0x02092C, 0x245CFF, 0x030B27, 0x174DE7, 0x02092C].map(KakaTheme.rgb),
                                            center: .center, angle: .degrees(Double(index) * 21)), lineWidth: 1.2)
            }
            Circle().fill(LinearGradient(colors: [0xFFD13A, 0xFF7000, 0xFA4309].map(KakaTheme.rgb),
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 66, height: 66)
                .overlay(Image(systemName: "key.fill").font(.system(size: 34, weight: .bold))
                    .rotationEffect(.degrees(40)).foregroundColor(.white))
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [0x16F4D3, 0x00BCA8].map(KakaTheme.rgb),
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.35)))
                Circle().fill(KakaOfferBackground.ink).frame(width: 7, height: 7).offset(y: -17)
                Capsule().stroke(KakaTheme.rgb(0xC5FFE3), lineWidth: 2.4)
                    .frame(width: 9, height: 19).rotationEffect(.degrees(18)).offset(x: 2, y: -24)
                Image(systemName: "checkmark").font(.system(size: 21, weight: .black))
                    .foregroundColor(.white).rotationEffect(.degrees(-22)).offset(y: 3)
            }.frame(width: 36, height: 46).rotationEffect(.degrees(23)).offset(x: 40, y: 28)
            sparkle(18, 59, -53)
            sparkle(11, 67, -35)
            sparkle(13, -69, 36)
            sparkle(8, -63, -41)
        }.frame(width: 136, height: 136).accessibilityHidden(true)
    }

    private var wave: some View {
        HStack(spacing: 3) {
            ForEach(0..<7, id: \.self) { index in
                Capsule().fill(KakaTheme.rgb(0x5288FF))
                    .frame(width: 3, height: CGFloat(22 - 6 * abs(index - 3)))
            }
        }.fixedSize()
    }

    private func sparkle(_ size: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        Image(systemName: "sparkle").font(.system(size: size)).foregroundColor(KakaTheme.rgb(0xFFCE16))
            .offset(x: x, y: y)
    }
}
