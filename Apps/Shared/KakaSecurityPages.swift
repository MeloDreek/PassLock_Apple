import SwiftUI
import PassLockKit

struct KakaSecurityPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .generator: KakaGenerator()
            case .generatorHistory: KakaExampleHistory()
            case .health: health
            case .weak, .reused: risks
            case .reminders: KakaReviewReminder()
            case .settings: settings
            case .privacy: KakaPrivacyOptions()
            case .lock: lock
            case .pin: KakaPinPreview()
            case .appearance: appearance
            case .help: help
            case .about: about
            default: EmptyView()
            }
        }
    }

    private var health: some View {
        VStack(spacing: 18) {
            KakaHealthDial(theme: nav.theme)
            KakaPanel {
                KakaRow(KakaPage.weak.title, icon: "exclamationmark.triangle.fill",
                        color: KakaTheme.red, value: KakaL("2 个账号", "2 accounts")) { nav.go(.weak) }
                KakaDivider()
                KakaRow(KakaPage.reused.title, icon: "square.on.square.fill",
                        color: KakaTheme.amber, value: KakaL("1 组 · 2 个账号", "1 group · 2 accounts")) { nav.go(.reused) }
            }
            KakaPanel {
                KakaRow(KakaL("复查提醒", "Review reminders"), icon: "bell.badge.fill",
                        color: KakaTheme.blue) { nav.go(.reminders) }
                KakaDivider()
                KakaRow(KakaPage.generator.title, icon: "wand.and.stars",
                        color: nav.theme.accent) { nav.go(.generator) }
            }
            KakaHint(KakaL("只在本机检查当前密码。一个账号涉及多种风险时，计数只算一次。",
                           "Only current passwords are checked, on this device. Accounts with multiple issues count once."))
        }
    }

    private var risks: some View {
        let weak = page == .weak
        let ids = weak ? [4, 7] : [3, 5]
        let accounts = nav.items.filter { ids.contains($0.id) }
        return VStack(spacing: 16) {
            KakaPanel {
                KakaIntro(icon: weak ? "exclamationmark.triangle.fill" : "square.on.square.fill",
                          color: weak ? KakaTheme.red : KakaTheme.amber,
                          title: weak ? KakaL("2 个密码容易被猜到", "2 easy-to-guess passwords") :
                            KakaL("2 个账号共用同一密码", "2 accounts share a password"),
                          detail: KakaL("先前往对应网站更改密码，再更新保险库中的登录项。",
                                        "Change each password on its website, then update the login in your vault."))
            }
            KakaSection(weak ? KakaL("受影响的账号", "Affected accounts") : KakaL("重复组 1", "Group 1")) {
                ForEach(accounts) { account in
                    if account.id != accounts.first?.id { KakaDivider() }
                    Button { nav.select(account) } label: {
                        HStack(spacing: 12) {
                            KakaItemIcon(item: account, size: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(account.title).font(.headline)
                                Text(account.account).font(.subheadline).foregroundColor(KakaTheme.secondary).lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.subheadline).foregroundColor(KakaTheme.muted)
                        }.padding(16).contentShape(Rectangle())
                    }
                }
            }
            KakaAction(KakaL("生成新密码", "Generate a password"), icon: "wand.and.stars") { nav.go(.generator) }
        }
    }

    private var settings: some View {
        VStack(spacing: 16) {
            KakaPanel {
                KakaIntro(icon: "crown.fill", color: nav.theme.accent, title: KakaBrand.name + " Pro",
                          detail: KakaL("按月、按年或一次买断，解锁更多登录项与多图附件。",
                                        "Monthly, yearly or lifetime access to unlimited logins and multiple attachments."))
                KakaAction(KakaL("查看专业版", "Explore Pro"), icon: "sparkles") { nav.go(.premium) }
                    .padding([.horizontal, .bottom], 16)
            }
            KakaPanel {
                KakaRow(KakaPage.privacy.title, icon: "lock.shield.fill",
                        color: nav.theme.accent) { nav.go(.privacy) }
                KakaDivider()
                KakaRow(KakaPage.autofill.title, icon: "key.fill",
                        color: KakaTheme.mint) { nav.go(.autofill) }
                KakaDivider()
                KakaRow(KakaPage.appearance.title, icon: "paintpalette.fill",
                        color: KakaTheme.blue, value: nav.theme.name) { nav.go(.appearance) }
            }
            KakaPanel {
                KakaRow(KakaPage.manageVaults.title, icon: "folder.fill",
                        color: nav.theme.accent) { nav.go(.manageVaults) }
                KakaDivider()
                KakaRow(KakaPage.backup.title, icon: "externaldrive.fill",
                        color: KakaTheme.blue) { nav.go(.backup) }
                KakaDivider()
                KakaRow(KakaL("导入旧版数据", "Import legacy data"), icon: "icloud.and.arrow.down.fill",
                        color: KakaTheme.mint) { nav.go(.migration) }
            }
            KakaPanel {
                KakaRow(KakaL("重看新手引导", "Replay onboarding"), icon: "sparkles",
                        color: nav.theme.accent) { nav.go(.welcome) }
                KakaDivider()
                KakaRow(KakaPage.help.title, icon: "questionmark.circle.fill",
                        color: KakaTheme.amber) { nav.go(.help) }
                KakaDivider()
                KakaRow(KakaPage.about.title, icon: "info.circle.fill",
                        color: KakaTheme.blue, value: "3.0.0") { nav.go(.about) }
                KakaDivider()
                KakaRow(KakaL("浏览全部页面", "Preview all screens"), icon: "rectangle.grid.2x2.fill",
                        color: nav.theme.accent) { nav.go(.review) }
            }
            KakaAction(KakaL("立即锁定", "Lock now"), icon: "lock.fill", primary: false) { nav.go(.lock) }
                .accessibilityIdentifier("lock.now")
        }
    }

    private var lock: some View {
        VStack(spacing: 20) {
            KakaMark(size: 92).shadow(color: nav.theme.glow.opacity(0.4), radius: 35).padding(.top, 40)
            Text(KakaBrand.name).font(.largeTitle.bold())
            Label(KakaL("保险库已锁定", "Vault locked"), systemImage: "lock.fill")
                .foregroundColor(KakaTheme.secondary)
            KakaAction(KakaL("解锁保险库", "Unlock vault"), icon: KakaPrivacyOptions.biometricIcon) { nav.home() }
                .padding(.top, 28)
            KakaAction(KakaL("使用密码", "Use passcode"), icon: "number", primary: false) { nav.go(.pin) }
            KakaHint(KakaL("解锁演示，不会调用系统认证。", "Unlock preview only. System authentication is inactive."))
        }.frame(maxWidth: 380)
    }

    private var appearance: some View {
        VStack(spacing: 16) {
            KakaPanel {
                KakaIntro(icon: "paintpalette.fill", color: nav.theme.accent, title: nav.theme.name,
                          detail: KakaL("按钮、仪表盘和导航会随主题色一起变化。",
                                        "See the selected accent on buttons, gauges, and navigation."))
                KakaAction(KakaL("预览安全检查", "Preview security check"), icon: "checkmark.shield.fill") {
                    nav.go(.health)
                }.padding([.horizontal, .bottom], 16)
            }
            KakaSection(KakaL("主题色", "Accent color")) {
                ForEach(KakaTheme.allCases) { theme in
                    if theme != KakaTheme.allCases.first { KakaDivider() }
                    Button { nav.theme = theme } label: {
                        HStack(spacing: 14) {
                            Circle().fill(theme.action).frame(width: 32, height: 32)
                            Text(theme.name).font(.headline)
                            Spacer()
                            if nav.theme == theme {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(theme.accent).font(.title2)
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
                    }.accessibilityAddTraits(nav.theme == theme ? .isSelected : [])
                }
            }
        }
    }

    private var help: some View {
        VStack(spacing: 16) {
            KakaSection(KakaL("常见问题", "Common questions")) {
                KakaAnswer(title: KakaL("如何在新设备上恢复？", "How do I move to a new device?"),
                           answer: KakaL("在原设备导出整库 .passlock 文件，传到新设备后打开并核对内容，再确认导入。",
                                         "Export your vault as a .passlock file. Transfer it to the new device, open it, review the contents, and confirm the import."))
                KakaDivider()
                KakaAnswer(title: KakaL("卸载后能找回数据吗？", "Can I reinstall without losing data?"),
                           answer: KakaL("卸载可能移除本机数据。请先把备份存到应用外，并确认可以恢复。",
                                         "Uninstalling can remove local data. First save a backup outside the app and verify that you can restore it."))
                KakaDivider()
                KakaAnswer(title: KakaL("旧版 iCloud 数据在哪里？", "Where is my old iCloud data?"),
                           answer: KakaL("在设置中选择“导入旧版数据”。新版数据保存在本机，不再自动同步到 iCloud。",
                                         "Choose Import legacy data in Settings. New data stays on this device and no longer syncs automatically to iCloud."))
            }
            KakaPanel {
                KakaRow(KakaL("设置自动填充", "Set up AutoFill"), icon: "key.fill", color: KakaTheme.mint) { nav.go(.autofill) }
                KakaDivider()
                contact
            }
            KakaHint(KakaL("请勿在反馈中附上密码、私密图片或备份文件。",
                           "Keep passwords, private photos, and backups out of support requests."))
        }
    }

    private var contact: some View {
        KakaRow(KakaL("联系支持", "Contact support"), icon: "envelope.fill", color: KakaTheme.blue,
                detail: KakaBrand.supportEmail, chevron: false)
    }

    private var about: some View {
        VStack(spacing: 18) {
            KakaMark(size: 84).padding(.top, 14)
            Text(KakaBrand.name).font(.title.bold())
            Text(KakaL("版本", "Version") + " 3.0.0").foregroundColor(KakaTheme.secondary)
            KakaPanel {
                KakaIntro(icon: "internaldrive.fill", color: nav.theme.accent, title: KakaL("本地离线", "Local & offline"),
                          detail: KakaL("登录项、笔记和图片保存在本机。请定期导出备份。",
                                        "Logins, notes, and photos stay on your device. Export a backup regularly."))
                KakaDivider()
                KakaRow(KakaPage.privacy.title, icon: "hand.raised.fill",
                        color: KakaTheme.mint) { nav.go(.privacy) }
                KakaDivider()
                KakaRow(KakaPage.transparency.title, icon: "eye.fill", color: nav.theme.accent) { nav.go(.transparency) }
                KakaDivider()
                KakaRow(KakaPage.thirdParty.title, icon: "shippingbox.fill", color: KakaTheme.blue) { nav.go(.thirdParty) }
                KakaDivider()
                KakaRow(KakaPage.terms.title, icon: "doc.text", color: KakaTheme.amber) { nav.go(.terms) }
                KakaDivider()
                contact
            }
        }
    }
}

private struct KakaIntro: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.title2).foregroundColor(color)
                .frame(width: 54, height: 54).background(color.opacity(0.13), in: Circle()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title3.bold())
                Text(detail).font(.subheadline).foregroundColor(KakaTheme.secondary)
            }.fixedSize(horizontal: false, vertical: true)
        }.padding(16)
    }
}

private struct KakaAnswer: View {
    let title: String
    let answer: String
    var body: some View {
        DisclosureGroup {
            Text(answer).font(.subheadline).foregroundColor(KakaTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
        } label: { Text(title).font(.headline) }.padding(16)
    }
}

// MARK: - Security check

private struct KakaHealthDial: View {
    let theme: KakaTheme
    private let checked = 8
    private let safe = 4

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let center = CGPoint(x: width / 2, y: width / 2)
            let radius = width * 0.423
            let value = Double(safe) / Double(checked)
            let stroke = StrokeStyle(lineWidth: width * 0.032, lineCap: .round)
            ZStack {
                Circle().fill(RadialGradient(colors: [theme.glow.opacity(0.18), .clear],
                                             center: .center, startRadius: 0, endRadius: radius))
                    .frame(width: radius * 2, height: radius * 2).position(center)
                ForEach(0...80, id: \.self) { index in
                    let t = Double(index) / 80
                    let major = index.isMultiple(of: 10)
                    Path { line in
                        line.move(to: point(t, center, width * 0.463))
                        line.addLine(to: point(t, center, width * (major ? 0.5 : 0.481)))
                    }.stroke(theme.accent.opacity(major ? 0.85 : 0.36),
                             style: StrokeStyle(lineWidth: major ? 2.2 : 1.2, lineCap: .round))
                    if index.isMultiple(of: 20) {
                        Text(String(index / 10)).font(.system(size: width * 0.042, weight: .medium, design: .rounded))
                            .foregroundColor(KakaTheme.muted).position(point(t, center, width * 0.345))
                    }
                }
                arc(1, center, radius).stroke(theme.accent.opacity(0.22), style: stroke)
                arc(value, center, radius).stroke(theme.action, style: stroke)
                    .shadow(color: theme.glow.opacity(0.55), radius: 8)
                Circle().fill(Color.white)
                    .overlay(Circle().stroke(theme.accent, lineWidth: 2))
                    .shadow(color: theme.accent, radius: 7)
                    .frame(width: width * 0.058, height: width * 0.058)
                    .position(point(value, center, radius))
                VStack(spacing: 4) {
                    Image(systemName: "checkmark.shield.fill").font(.system(size: width * 0.078))
                        .foregroundColor(theme.accent)
                    Text(String(safe)).font(.system(size: width * 0.19, weight: .semibold, design: .rounded))
                    Text(KakaL("安全密码", "Safe passwords")).font(.headline).foregroundColor(KakaTheme.secondary)
                }.position(center)
                Text(KakaL("已检查 8 个账号", "8 accounts checked")).font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 9).kakaGlass(24)
                    .position(x: center.x, y: width * 0.795)
            }
        }
        .aspectRatio(1.14, contentMode: .fit).frame(maxWidth: 390)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KakaL("8 个账号中有 4 个密码安全", "4 of 8 passwords are safe"))
    }

    private func angle(_ fraction: Double) -> Angle { .degrees(140 + 260 * fraction) }

    private func point(_ fraction: Double, _ center: CGPoint, _ radius: CGFloat) -> CGPoint {
        let direction = angle(fraction).radians
        return CGPoint(x: center.x + radius * CGFloat(cos(direction)), y: center.y + radius * CGFloat(sin(direction)))
    }

    private func arc(_ fraction: Double, _ center: CGPoint, _ radius: CGFloat) -> Path {
        Path { path in
            path.addArc(center: center, radius: radius, startAngle: angle(0), endAngle: angle(fraction), clockwise: false)
        }
    }
}

private struct KakaReviewReminder: View {
    @State private var enabled = true
    @State private var frequency = 1
    var body: some View {
        VStack(spacing: 16) {
            KakaPanel {
                KakaToggle(KakaL("提醒我检查密码", "Remind me to check passwords"), icon: "bell.fill",
                           color: KakaTheme.amber, isOn: $enabled)
                if enabled {
                    KakaDivider()
                    Picker(KakaL("提醒频率", "Frequency"), selection: $frequency) {
                        Text(KakaL("每周", "Weekly")).tag(0)
                        Text(KakaL("每月", "Every month")).tag(1)
                        Text(KakaL("每季度", "Quarterly")).tag(2)
                    }.pickerStyle(.segmented).padding(16)
                }
            }
            KakaSection(KakaL("通知预览", "Notification preview")) {
                HStack(spacing: 12) {
                    KakaMark(size: 42)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(KakaBrand.name).font(.headline)
                        Text(KakaL("该检查密码安全了。", "Time to review your passwords.")).font(.subheadline)
                    }
                }.padding(16)
            }
            KakaHint(KakaL("提醒不会包含账号、标题或密码。", "Reminders never include account names, titles, or passwords."))
        }
    }
}

// MARK: - Device protection

private struct KakaPrivacyOptions: View {
    @EnvironmentObject private var nav: KakaNavigator
    @ObservedObject private var session = KakaLockSession.shared
    @State private var biometrics = true
    @AppStorage("PassLock.v3.privacyCover") private var cover = true
    @State private var timeout = 1
    @State private var clear = 0

    #if os(macOS)
    static let biometricIcon = "touchid"
    #else
    static let biometricIcon = "faceid"
    #endif

    var body: some View {
        let minute = KakaL("1 分钟", "1 minute")
        let five = KakaL("5 分钟", "5 minutes")
        VStack(spacing: 16) {
            if !nav.isPreview {
                KakaLockOptions()
            } else {
                KakaSection(KakaL("解锁", "Unlock")) {
                    KakaToggle(KakaL("生物识别", "Biometrics"), icon: Self.biometricIcon,
                               color: KakaTheme.mint, isOn: $biometrics)
                    KakaDivider()
                    selection(KakaL("自动锁定", "Auto-lock"), "lock.fill", $timeout,
                              KakaLockDelay.fiveMinutes.options.map(\.title))
                    KakaDivider()
                    KakaRow(KakaL("锁定预览", "Preview lock screen"), icon: "lock.rectangle.fill",
                            color: KakaTheme.blue) { nav.go(.lock) }
                }
            }
            KakaSection(KakaL("隐私保护", "Privacy")) {
                KakaToggle(KakaL("在后台隐藏内容", "Hide content in background"), icon: "eye.slash.fill",
                           color: KakaTheme.blue, isOn: nav.isPreview || session.enabled ? .constant(true) : $cover)
                    .disabled(!nav.isPreview && session.enabled)
                KakaDivider()
                selection(KakaL("清理剪贴板", "Clear clipboard"), "doc.on.clipboard", $clear,
                          [KakaL("30 秒", "30 seconds"), minute, five, KakaL("永不", "Never")])
            }
            KakaPanel {
                KakaRow(KakaPage.health.title, icon: "checkmark.shield.fill",
                        color: KakaTheme.mint) { nav.go(.health) }
                KakaDivider()
                KakaRow(KakaL("复查提醒", "Review reminders"), icon: "bell.fill",
                        color: KakaTheme.amber) { nav.go(.reminders) }
            }
            KakaHint(KakaL("仅清理本应用复制且未被改写的内容。", "Only unchanged clipboard items copied from this app are cleared."))
        }
    }

    private func selection(_ label: String, _ icon: String, _ index: Binding<Int>, _ values: [String]) -> some View {
        HStack(spacing: 12) {
            KakaGlyph(icon, color: nav.theme.accent, size: 31)
            Text(label).font(.body.weight(.medium))
            Spacer(minLength: 0)
            Picker(label, selection: index) {
                ForEach(values.indices, id: \.self) { i in Text(values[i]).tag(i) }
            }.labelsHidden().pickerStyle(.menu).fixedSize()
        }.padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 56)
    }
}

private struct KakaPinPreview: View {
    @EnvironmentObject private var nav: KakaNavigator
    // Count taps only. A prototype must never receive or keep a real passcode.
    @State private var count = 0

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundColor(nav.theme.accent)
            Text(KakaL("演示用键盘，请随意点按六次", "Demo keypad. Tap any six digits."))
                .font(.headline).multilineTextAlignment(.center)
            HStack(spacing: 16) {
                ForEach(0..<6, id: \.self) { i in
                    Circle().fill(i < count ? nav.theme.accent : KakaTheme.line).frame(width: 15, height: 15)
                }
            }.accessibilityElement(children: .ignore).accessibilityLabel("\(count) / 6")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                ForEach(1...9, id: \.self) { key($0) }
                Button(KakaL("取消", "Cancel")) { nav.back() }.frame(minHeight: 44)
                key(0)
                Button { count = max(0, count - 1) } label: {
                    Image(systemName: "delete.left").font(.title2).frame(width: 52, height: 52)
                }.accessibilityLabel(KakaL("删除一位", "Delete digit"))
            }
        }.frame(maxWidth: 295).padding(.top, 20)
    }

    private func key(_ digit: Int) -> some View {
        Button {
            count += 1
            if count >= 6 { nav.home() }
        } label: {
            Text(String(digit)).font(.system(size: 29, weight: .medium, design: .rounded))
                .frame(width: 66, height: 66).kakaGlass(33)
        }
    }
}

// MARK: - Generator preview

private struct KakaGenerator: View {
    @EnvironmentObject private var nav: KakaNavigator
    @State private var mode = 0
    @State private var lengths: [Double] = [16, 4, 6]
    @State private var uppercase = true
    @State private var digits = true
    @State private var symbols = true
    @State private var separator = "-"
    @State private var offset = 0

    // Deterministic fixtures, never suitable for real credentials.
    private var sample: String {
        let length = Int(lengths[mode])
        let pool: [String]
        switch mode {
        case 1:
            pool = ["lark", "fern", "dawn", "tide", "beach", "coral", "lily", "cloud"]
        case 2:
            pool = "248679031575".map { String($0) }
        default:
            let pattern = "mK7!zB3@dW9+vR4*qP8&nH5#tF6$"
            pool = pattern.filter { character in
                if character.isNumber { return digits }
                if character.isUppercase { return uppercase }
                return character.isLowercase || symbols
            }.map { String($0) }
        }
        return (0..<length).map { pool[($0 + offset) % pool.count] }.joined(separator: mode == 1 ? separator : "")
    }

    private var coloredSample: Text {
        sample.reduce(Text("")) { result, character in
            let color = character.isNumber ? KakaTheme.blue : (character.isLetter ? KakaTheme.primary : nav.theme.accent)
            return result + Text(verbatim: String(character)).foregroundColor(color)
        }
    }

    private var inEditor: Bool { nav.previous == .editLogin || nav.previous == .newLogin }

    var body: some View {
        VStack(spacing: 16) {
            Picker(KakaL("密码类型", "Password type"), selection: $mode) {
                Text(KakaL("随机", "Random")).tag(0)
                Text(KakaL("易记", "Memorable")).tag(1)
                Text(KakaL("数字 PIN", "PIN")).tag(2)
            }.pickerStyle(.segmented)
            KakaPanel {
                VStack(spacing: 16) {
                    HStack {
                        Label(KakaL("示例密码", "Sample password"), systemImage: "wand.and.stars")
                            .font(.subheadline.weight(.medium)).foregroundColor(nav.theme.accent)
                        Spacer()
                        KakaCircleButton("arrow.clockwise", KakaL("重新生成", "Regenerate"), nav.theme.accent) {
                            offset += 1
                        }
                    }
                    coloredSample.font(.system(size: 27, weight: .semibold, design: .monospaced))
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.72)
                        .frame(maxWidth: .infinity, minHeight: 46).environment(\.layoutDirection, .leftToRight)
                    KakaAction(inEditor ? KakaL("填入登录项", "Use in login") : KakaL("复制密码", "Copy password"),
                               icon: inEditor ? "checkmark" : "doc.on.doc.fill") {
                        if inEditor {
                            nav.generated = sample
                            nav.back()
                        } else {
                            nav.toast(KakaL("复制演示，未写入剪贴板。", "Preview only. Clipboard unchanged."))
                        }
                    }
                }.padding(16)
            }
            rules
            KakaPanel {
                KakaRow(KakaL("复制历史", "Copy history"), icon: "clock.arrow.circlepath",
                        color: KakaTheme.mint) { nav.go(.generatorHistory) }
            }
            KakaHint(KakaL("这些固定示例仅用于预览，请勿作为真实密码使用。", "These are fixed examples. Never use them as real passwords."))
        }
    }

    private var rules: some View {
        let label = mode == 1 ? KakaL("单词数", "Words") : KakaL("长度", "Length")
        let ranges: [ClosedRange<Double>] = [8...32, 3...6, 4...10]
        return KakaPanel {
            VStack(spacing: 8) {
                HStack {
                    Text(label).font(.headline)
                    Spacer()
                    Text(String(Int(lengths[mode]))).font(.system(.title2, design: .rounded).bold())
                        .foregroundColor(nav.theme.accent)
                }
                Slider(value: $lengths[mode], in: ranges[mode], step: 1) { Text(label) }
                    .id(mode).labelsHidden().tint(nav.theme.accent)
                    .accessibilityValue(String(Int(lengths[mode])))
            }.padding(16)
            if mode == 0 {
                KakaDivider()
                KakaToggle(KakaL("大写字母", "Uppercase letters"), icon: "textformat",
                           color: nav.theme.accent, isOn: $uppercase)
                KakaDivider()
                KakaToggle(KakaL("数字", "Numbers"), icon: "number", color: KakaTheme.blue, isOn: $digits)
                KakaDivider()
                KakaToggle(KakaL("特殊符号", "Symbols"), icon: "asterisk", color: KakaTheme.amber, isOn: $symbols)
            } else if mode == 1 {
                KakaDivider()
                HStack {
                    Text(KakaL("分隔符", "Separator")).font(.headline)
                    Spacer()
                    Picker(KakaL("分隔符", "Separator"), selection: $separator) {
                        ForEach(["-", ".", "_"], id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 165)
                }.padding(16)
            }
        }
    }
}

private struct KakaExampleHistory: View {
    @EnvironmentObject private var nav: KakaNavigator
    @State private var keep = true
    @State private var cleared = false
    @State private var revealed: Int?
    private let samples = ["mK7!zB3@dW9+vR4*", "fern-dawn-tide", "248679"]

    var body: some View {
        VStack(spacing: 16) {
            KakaPanel {
                KakaToggle(KakaL("保留复制历史", "Keep copy history"), icon: "clock.fill",
                           color: KakaTheme.mint, isOn: $keep)
            }
            KakaHint(KakaL("只包含从生成器复制的密码。账号的历史密码可在登录项详情中查看。",
                           "Only samples copied from the generator appear here. Previous account passwords are in login details."))
            if cleared {
                KakaPanel {
                    KakaRow(KakaL("暂无记录", "No copied passwords"), icon: "clock", color: KakaTheme.muted, chevron: false)
                }
            } else {
                KakaSection(KakaL("今天", "Today")) {
                    ForEach(samples.indices, id: \.self) { i in
                        if i != 0 { KakaDivider() }
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(verbatim: revealed == i ? samples[i] : "••••••••")
                                    .font(.system(.body, design: .monospaced))
                                Text(["10:48", "09:32", "08:16"][i]).font(.caption).foregroundColor(KakaTheme.secondary)
                            }
                            Spacer()
                            KakaCircleButton(revealed == i ? "eye.slash" : "eye",
                                             revealed == i ? KakaL("隐藏", "Hide") : KakaL("显示", "Show")) {
                                revealed = revealed == i ? nil : i
                            }
                            KakaCircleButton("doc.on.doc", KakaL("复制", "Copy"), nav.theme.accent) {
                                nav.toast(KakaL("复制演示，未写入剪贴板。", "Preview only. Clipboard unchanged."))
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 10)
                    }
                }
                Button { cleared = true } label: {
                    Label(KakaL("清空示例记录", "Clear sample history"), systemImage: "trash")
                        .foregroundColor(KakaTheme.red).frame(minHeight: 44)
                }
            }
        }
    }
}
