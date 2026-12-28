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
                let dot = Capsule().fill(i <= index ? KakaOfferBackground.blue : KakaOfferBackground.blue.opacity(0.2))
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
                Text(title).foregroundColor(KakaOfferBackground.ink)
                    .font((compact ? Font.title : .largeTitle).bold())
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).foregroundColor(KakaOfferBackground.muted).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 370)
            }.multilineTextAlignment(.center).padding(.horizontal, 6)
            Spacer(minLength: compact ? 6 : 22)
            KakaIntroductionProgress(page: page)
            VStack(spacing: compact ? 2 : 7) {
                Button(action: advance) {
                    Text(KakaL("继续", "Continue"))
                }
                .buttonStyle(KakaIntroButtonStyle())
                .accessibilityIdentifier("intro.continue")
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
            }.font(.subheadline.weight(.medium)).foregroundColor(KakaOfferBackground.blue)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        case .introFill:
            Button(KakaL("查看开启方式", "How to enable AutoFill")) { nav.go(.autofill) }
                .font(.subheadline.weight(.medium)).foregroundColor(KakaOfferBackground.blue).frame(minHeight: 46)
        default:
            Button(KakaL("了解本地存储与隐私", "About local storage and privacy")) { nav.go(.dataPrivacy) }
                .font(.subheadline.weight(.medium)).foregroundColor(KakaOfferBackground.blue).frame(minHeight: 46)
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
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: expanded)
    }

    /// The visible parts of the three cards identify an image, a note and a login.
    private var bundle: some View {
        ZStack {
            attachment("photo", width: 184)
                .offset(y: expanded ? -70 : -34)
            attachment("note.text", width: 208)
                .offset(y: expanded ? -28 : -8)
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 9) {
                    Image(systemName: "key.fill").font(.title2)
                    Text(KakaL("登录项", "Login")).font(.subheadline.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                HStack(spacing: 5) {
                    ForEach(0..<10, id: \.self) { _ in Circle().frame(width: 5, height: 5) }
                    Spacer()
                    Image(systemName: "lock.fill").font(.title3)
                }
            }
            .foregroundColor(KakaTheme.onBrand)
            .padding(20).frame(width: 232)
            .background(KakaTheme.brandGradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: KakaTheme.selection.opacity(0.24), radius: 13, y: 7)
            .offset(y: expanded ? 55 : 20)
        }
        .accessibilityHidden(true)
    }

    private func attachment(_ icon: String, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.headline).frame(width: 22).foregroundStyle(theme.accent)
                Capsule().fill(KakaTheme.muted.opacity(0.5)).frame(width: 65, height: 5)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).frame(height: 42)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: 84)
        .background(KakaIntroSurface())
    }

    private var sample: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.caption)
                Text(KakaL("自动填充密码", "AutoFill your passwords")).font(.subheadline.weight(.medium))
            }.foregroundColor(KakaTheme.secondary)
            VStack(spacing: 0) {
                sampleRow("person", KakaL("用户名", "Username"), "••••••@••••••")
                KakaDivider()
                sampleRow("key", KakaL("密码", "Password"), "••••••••••••")
            }.background(KakaTheme.subtle, in: RoundedRectangle(cornerRadius: 10))
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.23)) { filled.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: filled ? "checkmark.circle.fill" : "key.fill")
                        .id(filled)
                        .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
                    Text(filled ? KakaL("已填入 · 重试", "Filled · Try again") : KakaL("填入示例账号", "Fill sample login"))
                }.font(.subheadline.weight(.semibold)).foregroundColor(KakaTheme.onBrand)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(KakaTheme.brandGradient, in: RoundedRectangle(cornerRadius: 10))
            }
        }.padding(17).frame(maxWidth: 296)
            .background(KakaIntroSurface())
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
        VStack(spacing: 20) {
            VStack(spacing: 13) {
                Image(systemName: "doc.fill").font(.system(size: 67, weight: .regular))
                    .foregroundStyle(KakaTheme.brandGradient)
                    .overlay(Image(systemName: "lock.fill").font(.title3)
                        .foregroundColor(KakaTheme.onBrand).offset(y: 8))
                Text(verbatim: ".passlock").font(.system(.subheadline, design: .monospaced).weight(.medium))
            }
            .offset(y: expanded ? 0 : 12)
            HStack(spacing: 15) {
                Image(systemName: "iphone").font(.system(size: 60, weight: .light))
                    .frame(width: 70)
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 29, weight: .regular))
                    .foregroundColor(KakaTheme.secondary)
                Image(systemName: "laptopcomputer").font(.system(size: 48, weight: .light))
                    .frame(width: 70)
            }
            .padding(.top, 12)
            .overlay(Rectangle().fill(KakaTheme.line).frame(height: 1), alignment: .top)
        }
        .foregroundColor(KakaOfferBackground.blue)
        .accessibilityHidden(true)
    }
}

private struct KakaIntroSurface: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape.fill(KakaTheme.surface)
            .overlay(shape.strokeBorder(KakaTheme.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 5)
    }
}
