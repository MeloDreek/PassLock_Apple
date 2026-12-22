import SwiftUI

struct KakaIntroductionProgress: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let page: KakaPage

    var body: some View {
        let steps = KakaPage.introduction
        let index = steps.firstIndex(of: page) ?? 0
        HStack(spacing: 0) {
            ForEach(steps.indices, id: \.self) { i in
                let dot = Capsule().fill(i <= index ? nav.theme.accent : Color.secondary.opacity(0.4))
                    .frame(width: index == i ? 24 : 7, height: 7)
                #if os(macOS)
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                        nav.introductionPage = steps[i]
                    }
                } label: {
                    dot.padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                #else
                dot.padding(.horizontal, 4)
                #endif
            }
        }
        #if os(iOS)
        .padding(.bottom, 18)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KakaL("新手引导", "Onboarding"))
        .accessibilityValue("\(index + 1) / \(steps.count)")
        .accessibilityIdentifier("intro.progress")
        .accessibilityAdjustableAction { direction in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                nav.moveIntroduction(by: direction == .increment ? 1 : -1)
            }
        }
    }
}

struct KakaIntroduction: View {
    let page: KakaPage
    let advance: () -> Void
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filled = false
    @State private var revealed = false
    private var theme: KakaTheme { nav.theme }
    private var expanded: Bool { reduceMotion || revealed }
    #if os(macOS)
    private let compact = true
    #else
    private let compact = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: compact ? 8 : 15)
            illustration
                .frame(height: 270)
                .scaleEffect(compact ? 0.72 : 1)
                .frame(height: compact ? 185 : 270)
                .frame(maxWidth: .infinity)
                .onAppear { revealed = true }
                .onDisappear { revealed = false }
            Spacer(minLength: compact ? 12 : 26)
            VStack(spacing: compact ? 9 : 15) {
                Text(title)
                    .font(.system(compact ? .title : .largeTitle, design: .rounded).bold())
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).foregroundColor(KakaTheme.secondary).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 370)
            }.multilineTextAlignment(.center).padding(.horizontal, 6)
            Spacer(minLength: compact ? 6 : 22)
            KakaIntroductionProgress(page: page)
            VStack(spacing: compact ? 2 : 7) {
                KakaAction(KakaL("继续", "Continue"), icon: "", action: advance)
                    .shadow(color: theme.glow.opacity(0.33), radius: 17, y: 6)
                secondary
            }.frame(maxWidth: 410)
        }
    }

    private var title: String {
        switch page {
        case .welcome: return KakaL("密码和图片，\n一起收好。", "Your passwords and photos, together.")
        case .introFill: return KakaL("自动填充密码", "AutoFill your passwords")
        default: return KakaL("换设备，带上备份", "Take a backup with you")
        }
    }

    private var detail: String {
        switch page {
        case .welcome:
            return KakaL("登录信息、笔记和图片都保存在本机。\n无需注册，离线也能查看。",
                         "Keep logins, notes and photos on this device. No sign-up required. Works offline.")
        case .introFill:
            return KakaL("登录 App 或网站时，选中系统推荐的账号，用户名和密码就会一起填好。",
                         "Choose a suggested account when signing in to an app or website. AutoFill enters both your username and password.")
        default:
            return KakaL("新资料不会自动同步到 iCloud。换机或卸载前，请导出 .passlock 文件，另存到设备之外。",
                         "New items won’t sync to iCloud automatically. Before switching devices or uninstalling, export a .passlock file and save it outside this device.")
        }
    }

    @ViewBuilder private var secondary: some View {
        switch page {
        case .welcome:
            HStack(spacing: 10) {
                if let privacy = KakaBrand.legalLinks.privacy {
                    Link(destination: privacy) {
                        Text(KakaL("隐私政策", "Privacy Policy")).frame(minHeight: 46).padding(.horizontal, 6)
                            .contentShape(Rectangle())
                    }
                }
                Rectangle().fill(KakaTheme.line).frame(width: 1, height: 14).accessibilityHidden(true)
                if let terms = KakaBrand.legalLinks.terms {
                    Link(destination: terms) {
                        Text(KakaL("服务条款", "Terms of Service")).frame(minHeight: 46).padding(.horizontal, 6)
                            .contentShape(Rectangle())
                    }
                }
            }.font(.subheadline.weight(.medium)).foregroundColor(theme.accent)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        case .introFill:
            Button(KakaL("查看开启方式", "How to enable AutoFill")) { nav.go(.autofill) }
                .font(.subheadline.weight(.medium)).foregroundColor(theme.accent).frame(minHeight: 46)
        default:
            Button(KakaL("了解本地存储与隐私", "About local storage and privacy")) { nav.go(.dataPrivacy) }
                .font(.subheadline.weight(.medium)).foregroundColor(theme.accent).frame(minHeight: 46)
        }
    }

    private var illustration: some View {
        ZStack {
            switch page {
            case .welcome: bundle
            case .introFill: sample
            default: backup
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KakaIntroOrbit(theme: theme))
            .animation(reduceMotion ? nil : .spring(response: 0.54, dampingFraction: 0.83), value: expanded)
    }

    private var bundle: some View {
        ZStack {
            KakaArtwork(index: 1)
                .frame(width: 184, height: 124).clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .padding(5).background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 21))
                .rotationEffect(.degrees(expanded ? -14 : -2))
                .offset(x: expanded ? -30 : -10, y: expanded ? -41 : -15)
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    KakaMark(size: 47)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(KakaPage.vault.title).font(.headline)
                        Text(verbatim: "mia@example.com").font(.footnote).foregroundColor(KakaTheme.secondary)
                    }
                }
                HStack(spacing: 5) {
                    ForEach(0..<10, id: \.self) { _ in
                        Circle().fill(theme.accent).frame(width: 6, height: 6)
                    }
                    Spacer()
                    Image(systemName: "key.fill").foregroundColor(theme.accent)
                }
            }.padding(19).frame(width: 228)
                .background(KakaIntroSurface(theme: theme))
                .rotationEffect(.degrees(expanded ? 7 : 0))
                .offset(x: expanded ? 19 : 8, y: expanded ? 32 : 15)
            Image(systemName: "lock.fill").font(.title2)
                .foregroundColor(theme.onAccent).frame(width: 52, height: 52)
                .background(Circle().fill(theme.action))
                .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1.2))
                .shadow(color: theme.glow.opacity(0.55), radius: 14)
                .scaleEffect(expanded ? 1 : 0.7)
                .offset(x: 94, y: -37)
        }.accessibilityHidden(true)
    }

    private var sample: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.caption)
                Text(verbatim: "example.com").font(.subheadline.weight(.medium))
            }.foregroundColor(KakaTheme.secondary)
            VStack(spacing: 0) {
                sampleRow("person", KakaL("用户名", "Username"), "mia@example.com")
                KakaDivider()
                sampleRow("key", KakaL("密码", "Password"), "••••••••••••")
            }.background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 15))
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) { filled.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: filled ? "checkmark.circle.fill" : "key.fill")
                        .id(filled)
                        .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
                    Text(filled ? KakaL("已填入 · 重试", "Filled · Try again") : KakaL("填入示例账号", "Fill sample login"))
                }.font(.subheadline.weight(.semibold)).foregroundColor(theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(theme.accent.opacity(0.12), in: Capsule())
            }
        }.padding(17).frame(maxWidth: 296)
            .background(KakaIntroSurface(theme: theme))
            .scaleEffect(expanded ? 1 : 0.95)
    }

    private func sampleRow(_ icon: String, _ label: String, _ text: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).frame(width: 20).foregroundColor(filled ? theme.accent : KakaTheme.secondary)
            Text(verbatim: filled ? text : label).font(.subheadline)
                .foregroundColor(filled ? KakaTheme.primary : KakaTheme.muted)
                .id(filled)
                .transition(reduceMotion ? .identity : .asymmetric(
                    insertion: .offset(y: 5).combined(with: .opacity),
                    removal: .offset(y: -5).combined(with: .opacity)))
            Spacer(minLength: 0)
        }.frame(minHeight: 46).padding(.horizontal, 13)
    }

    private var backup: some View {
        ZStack {
            HStack(spacing: 0) {
                Image(systemName: "iphone").font(.system(size: 80, weight: .thin))
                Spacer()
                Image(systemName: "laptopcomputer").font(.system(size: 66, weight: .light))
            }.frame(maxWidth: 312).foregroundColor(theme.accent.opacity(0.72)).offset(y: 35)
            VStack(spacing: 13) {
                Image(systemName: "lock.shield.fill").font(.system(size: 54)).foregroundStyle(theme.action)
                Text(verbatim: ".passlock").font(.system(.headline, design: .monospaced))
            }.frame(width: 135, height: 160)
                .background(KakaIntroSurface(theme: theme))
                .rotationEffect(.degrees(expanded ? -7 : 0)).offset(y: expanded ? -21 : 0)
            Image(systemName: "arrow.left.arrow.right").font(.title3.bold())
                .frame(width: 56, height: 56).foregroundColor(theme.onAccent)
                .background(Circle().fill(theme.action)).overlay(Circle().strokeBorder(.white.opacity(0.6)))
                .scaleEffect(expanded ? 1 : 0.72)
                .offset(x: 51, y: 49)
        }.accessibilityHidden(true)
    }
}

private struct KakaIntroSurface: View {
    let theme: KakaTheme
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 25, style: .continuous)
        shape.fill(KakaTheme.base)
            .overlay(shape.fill(LinearGradient(colors: [theme.glow.opacity(0.44), Color.white.opacity(0.08)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [theme.accent.opacity(0.75), Color.white.opacity(0.14)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 20, y: 12)
    }
}

private struct KakaIntroOrbit: View {
    let theme: KakaTheme
    var body: some View {
        ZStack {
            RadialGradient(colors: [theme.glow.opacity(0.55), .clear], center: .center,
                           startRadius: 16, endRadius: 180)
            ForEach(0..<3, id: \.self) { index in
                Circle().stroke(theme.accent.opacity(0.18 - Double(index) * 0.04), lineWidth: 0.8)
                    .frame(width: 208 + 52 * CGFloat(index), height: 208 + 52 * CGFloat(index))
            }
            ForEach(0..<6, id: \.self) { index in
                let angle = Double(index) * .pi / 3 + 0.19
                Image(systemName: index % 3 == 0 ? "sparkle" : "circle.fill")
                    .font(.system(size: index % 3 == 0 ? 16 : 5)).foregroundColor(theme.accent)
                    .shadow(color: theme.accent.opacity(0.6), radius: 5)
                    .offset(x: cos(angle) * 150, y: sin(angle) * 120)
            }
        }.accessibilityHidden(true)
    }
}
