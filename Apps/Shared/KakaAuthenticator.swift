import SwiftUI

/// Gallery examples use synthetic numbers. There is no account or secret input in this prototype.
struct KakaAuthenticator: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingExamples: Bool?

    private var examples: Bool { showingExamples ?? nav.isPreview }

    var body: some View {
        VStack(spacing: 22) {
            if examples {
                sampleList
            } else {
                VStack(spacing: 16) {
                    illustration
                    Text(KakaL("验证码", "Verification codes"))
                        .font(.system(.title2, design: .rounded).bold())
                    Text(KakaL("添加账户后，即可在这里查看动态验证码。",
                               "Add an account to generate verification codes here."))
                        .foregroundColor(KakaTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 52)
            }
            KakaAction(examples ? KakaL("隐藏示例", "Hide examples") : KakaL("查看示例", "Show examples"),
                       icon: examples ? "eye.slash" : "eye", primary: false) {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { showingExamples = !examples }
            }
            .frame(maxWidth: 320)
            .accessibilityIdentifier("authenticator.examples")
        }
        .frame(maxWidth: .infinity)
    }

    private var illustration: some View {
        ZStack {
            Circle().fill(nav.theme.glow.opacity(0.3)).blur(radius: 22)
            Circle().strokeBorder(nav.theme.accent.opacity(0.25), lineWidth: 1)
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 74)).foregroundStyle(nav.theme.action)
            HStack(spacing: 7) {
                ForEach(0..<6, id: \.self) { _ in Circle().frame(width: 6, height: 6) }
            }
            .foregroundColor(nav.theme.accent).padding(12)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(nav.theme.accent.opacity(0.42)))
            .offset(y: 52)
        }
        .frame(width: 146, height: 146)
        .padding(.bottom, 8).accessibilityHidden(true)
    }

    private var sampleList: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let second = Int(timeline.date.timeIntervalSince1970)
            let remaining = 30 - second % 30
            VStack(spacing: 14) {
                HStack {
                    Text(KakaL("验证码", "Verification codes")).font(.title2.bold())
                    Spacer()
                    ZStack {
                        Circle().stroke(KakaTheme.line, lineWidth: 3)
                        Circle().trim(from: 0, to: CGFloat(remaining) / 30)
                            .stroke(remaining <= 5 ? KakaTheme.amber : nav.theme.accent,
                                    style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(verbatim: String(remaining)).font(.subheadline.monospacedDigit().bold())
                    }
                    .frame(width: 40, height: 40)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(seconds(remaining)))
                }
                .padding(.horizontal, 4)
                ForEach(0..<3, id: \.self) { index in
                    sample(index: index, period: second / 30)
                }
                KakaHint(KakaL("示例验证码，无法用于登录。", "Sample codes won’t work for sign-in."))
                    .accessibilityIdentifier("authenticator.disclaimer")
            }
        }
    }

    private func seconds(_ value: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.second]
        formatter.unitsStyle = .full
        return formatter.string(from: Double(value)) ?? String(value)
    }

    private func sample(index: Int, period: Int) -> some View {
        let names = ["GitHub", "Dropbox", "Notion"]
        let symbols = ["terminal.fill", "shippingbox.fill", "doc.text.fill"]
        let colors = [nav.theme.accent, KakaTheme.blue, KakaTheme.amber]
        let digits = String(format: "%06d", (period * 137531 + index * 325913) % 1000000)
        return KakaPanel {
            HStack(spacing: 14) {
                KakaGlyph(symbols[index], color: colors[index], size: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: names[index]).font(.headline)
                    Text(verbatim: "alex@example.com").font(.subheadline).foregroundColor(KakaTheme.secondary)
                    Text(verbatim: String(digits.prefix(3)) + " " + digits.suffix(3))
                        .font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit())
                        .foregroundColor(nav.theme.accent).minimumScaleFactor(0.7)
                        .accessibilityLabel(Text(digits.map(String.init).joined(separator: " ")))
                }
                Spacer(minLength: 0)
            }
            .padding(16)
        }
    }
}
