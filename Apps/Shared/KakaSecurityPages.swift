import SwiftUI
import PassLockKit

struct KakaSecurityPages: View {
    let page: KakaPage
    @AppStorage(KakaAppearance.key) private var mode: KakaAppearance = .system
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .generator: KakaGenerator()
            case .health: health
            case .weak, .reused: risks
            case .settings: settings
            case .privacy: KakaPrivacyOptions()
            case .appearance: appearance
            case .help: help
            case .about: about
            default: EmptyView()
            }
        }
    }

    private var health: some View {
        let check = nav.passwordCheck
        let checked = check.checked.count
        let weak = check[.weak]
        let reused = check[.reused]
        let affected = check.flagged.count

        return VStack(spacing: 18) {
            if checked > 0 {
                KakaHealthDial(theme: nav.theme, checked: checked, affected: affected)
                KakaPanel {
                    KakaRow(KakaPage.weak.title, icon: "exclamationmark.triangle.fill",
                            color: weak.isEmpty ? nav.theme.accent : KakaTheme.red,
                            value: weak.count.formatted()) { nav.go(.weak) }
                    KakaDivider()
                    KakaRow(KakaPage.reused.title, icon: "square.on.square.fill",
                            color: nav.theme.accent, value: reused.count.formatted()) { nav.go(.reused) }
                }
                KakaHint(KakaL("少于 12 个字符，或不同字符少于 4 种，会被标为弱密码。重复使用只在当前保险库内检查。「未见异常」表示这两项检查均未发现问题。",
                               "We flag passwords with fewer than 12 characters or fewer than 4 distinct characters. We also check for reuse within this vault. No flags means neither check found a problem."))
                KakaHint(KakaL("仅在本机检查当前保险库中的现用密码。一个项目即使有多个问题，也只计入总数一次。",
                               "Only current passwords in this vault are checked, on this device. An item with multiple issues counts once in the total."))
            } else {
                KakaPanel {
                    KakaIntro(icon: "checkmark.shield",
                              title: KakaL("暂无可检查的密码", "No passwords to check"),
                              detail: KakaL("保存密码后，可在这里检查弱密码和重复使用的密码。",
                                            "Save a password to check for weak or reused passwords here."))
                }
            }
            KakaPanel {
                KakaRow(KakaPage.generator.title, icon: "wand.and.stars",
                        color: nav.theme.accent) { nav.go(.generator) }
            }
        }
    }

    private var risks: some View {
        let weak = page == .weak
        let items = weak ? nav.weakItems : nav.reusedItems
        return VStack(spacing: 16) {
            if items.isEmpty {
                KakaPanel {
                    KakaRow(KakaL("没有需要处理的项目", "No items to review"), icon: "checkmark.circle",
                            color: nav.theme.accent)
                }
            } else {
                KakaHint(KakaL("请先在对应服务中更改密码，再更新保险库中的记录。每个账号都应使用不同的密码。",
                               "Change the password with the service first, then update the saved item. Use a different password for each account."))
                KakaSection(KakaL("受影响的项目", "Affected items") + " · " + items.count.formatted()) {
                    ForEach(items) { item in
                        if item.id != items.first?.id { KakaDivider() }
                        Button { nav.select(item) } label: {
                            HStack(spacing: 12) {
                                KakaItemIcon(item: item, size: 42)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: item.title).font(.headline)
                                    if !item.subtitle.isEmpty {
                                        Text(verbatim: item.subtitle).font(.subheadline)
                                            .foregroundColor(KakaTheme.secondary).lineLimit(1)
                                    }
                                }
                                .multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "chevron.forward").font(.subheadline).foregroundColor(KakaTheme.muted)
                            }.padding(16).contentShape(Rectangle())
                        }
                    }
                }
            }
            KakaAction(KakaL("生成新密码", "Generate a password"), icon: "wand.and.stars") { nav.go(.generator) }
        }
    }

    private var settings: some View {
        VStack(spacing: 16) {
            if !nav.hasProAccess {
                KakaPanel {
                    KakaIntro(icon: "crown.fill", title: KakaBrand.name + " Pro",
                              detail: KakaPaywall.summary)
                    KakaAction(KakaL("查看专业版", "Explore Pro"), icon: "sparkles") { nav.go(.premium) }
                        .accessibilityIdentifier("settings.pro")
                        .padding([.horizontal, .bottom], 16)
                }
            }
            KakaPanel {
                KakaRow(KakaPage.privacy.title, icon: "lock.shield",
                        color: nav.theme.accent) { nav.go(.privacy) }
                KakaDivider()
                KakaRow(KakaPage.autofill.title, icon: "key",
                        color: nav.theme.accent) { nav.go(.autofill) }
                KakaDivider()
                KakaRow(KakaPage.appearance.title, icon: "circle.lefthalf.filled",
                        color: nav.theme.accent, value: mode.title) { nav.go(.appearance) }
                    .accessibilityIdentifier("settings.appearance")
            }
            KakaPanel {
                KakaRow(KakaPage.manageVaults.title, icon: "folder",
                        color: nav.theme.accent) { nav.go(.manageVaults) }
                KakaDivider()
                KakaRow(KakaPage.backup.title, icon: "externaldrive",
                        color: nav.theme.accent) { nav.go(.backup) }
                KakaDivider()
                KakaRow(KakaPage.migration.title, icon: "icloud.and.arrow.down",
                        color: nav.theme.accent) { nav.go(.migration) }
            }
            KakaPanel {
                KakaRow(KakaL("重看新手引导", "Replay onboarding"), icon: "sparkles",
                        color: nav.theme.accent) { nav.go(.welcome) }
                KakaDivider()
                KakaRow(KakaPage.help.title, icon: "questionmark.circle",
                        color: nav.theme.accent) { nav.go(.help) }
                KakaDivider()
                KakaRow(KakaPage.about.title, icon: "info.circle",
                        color: nav.theme.accent, value: "3.0.0") { nav.go(.about) }
            }
            KakaAction(KakaL("立即锁定", "Lock now"), icon: "lock.fill", primary: false) { nav.go(.lock) }
                .accessibilityIdentifier("lock.now")
        }
    }

    private var appearance: some View {
        KakaPanel {
            ForEach(KakaAppearance.allCases) { option in
                if option != .system { KakaDivider() }
                Button {
                    mode = option
                } label: {
                    HStack(spacing: 18) {
                        KakaModePreview(mode: option)
                        Text(option.title).font(.headline)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: option == mode ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundColor(option == mode ? nav.theme.accent : KakaTheme.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(16).contentShape(Rectangle())
                }
                .buttonStyle(KakaPressStyle(pressedScale: 0.99))
                .accessibilityAddTraits(option == mode ? .isSelected : [])
                .accessibilityIdentifier("appearance." + option.rawValue)
            }
        }
        .frame(maxWidth: 500).frame(maxWidth: .infinity)
    }

    private var help: some View {
        VStack(spacing: 16) {
            KakaSection(KakaL("常见问题", "Common questions")) {
                KakaAnswer(title: KakaL("如何在新设备上恢复？", "How do I move to a new device?"),
                           answer: KakaL("在原设备保存一份 .passlock 文件副本，传到新设备后选择“打开已有保险库”，再核对内容。",
                                         "Save a copy of your .passlock file and transfer it to the new device. Choose Open Existing Vault, then check your items."))
                KakaDivider()
                KakaAnswer(title: KakaL("卸载后能找回数据吗？", "Can I reinstall without losing data?"),
                           answer: KakaL("卸载可能移除本机数据。请先把备份存到应用外，并确认可以恢复。",
                                         "Uninstalling can remove local data. First save a backup outside the app and verify that you can restore it."))
                KakaDivider()
                KakaAnswer(title: KakaL("旧版 iCloud 数据在哪里？", "Where is my old iCloud data?"),
                           answer: KakaL("旧版数据迁移尚未开放，请保留原件。新版数据保存在本机，不再自动同步到 iCloud。",
                                         "Keep the originals until legacy import is available. New data stays on this device and no longer syncs automatically to iCloud."))
            }
            KakaPanel {
                KakaRow(KakaPage.autofill.title, icon: "key", color: nav.theme.accent) { nav.go(.autofill) }
                KakaDivider()
                contact
            }
            KakaHint(KakaL("请勿在反馈中附上密码、私密图片或备份文件。",
                           "Keep passwords, private photos, and backups out of support requests."))
        }
    }

    private var contact: some View {
        KakaRow(KakaL("联系支持", "Contact support"), icon: "envelope", color: nav.theme.accent,
                detail: KakaBrand.supportEmail, chevron: false)
    }

    private var about: some View {
        VStack(spacing: 18) {
            KakaMark(size: 84).padding(.top, 14)
            Text(KakaBrand.name).font(.title.bold())
            Text(KakaL("版本", "Version") + " 3.0.0").foregroundColor(KakaTheme.secondary)
            KakaPanel {
                KakaIntro(icon: "internaldrive.fill", title: KakaL("本地离线", "Local & offline"),
                          detail: KakaL("项目、图片附件和历史密码保存在本机。请定期备份保险库。",
                                        "Items, photos and password history stay on your device. Back up your vault regularly."))
                KakaDivider()
                KakaRow(KakaPage.privacy.title, icon: "hand.raised",
                        color: nav.theme.accent) { nav.go(.privacy) }
                KakaDivider()
                KakaRow(KakaPage.transparency.title, icon: "eye", color: nav.theme.accent) { nav.go(.transparency) }
                KakaDivider()
                KakaRow(KakaPage.thirdParty.title, icon: "shippingbox", color: nav.theme.accent) { nav.go(.thirdParty) }
                KakaDivider()
                KakaRow(KakaPage.terms.title, icon: "doc.text", color: nav.theme.accent) { nav.go(.terms) }
                KakaDivider()
                contact
            }
        }
    }
}

/// Miniature vault windows show both values even when the system is in one mode.
private struct KakaModePreview: View {
    let mode: KakaAppearance
    var body: some View {
        let outline = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return ZStack {
            window(dark: mode == .dark)
            if mode == .system {
                window(dark: true).mask {
                    GeometryReader { geometry in
                        Path { path in
                            path.move(to: CGPoint(x: geometry.size.width * 0.66, y: 0))
                            path.addLine(to: CGPoint(x: geometry.size.width, y: 0))
                            path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                            path.addLine(to: CGPoint(x: geometry.size.width * 0.34, y: geometry.size.height))
                            path.closeSubpath()
                        }
                    }
                }
            }
        }
        .frame(width: 80, height: 58).clipShape(outline)
        .overlay(outline.strokeBorder(KakaTheme.line))
        .accessibilityHidden(true)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func window(dark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 3, height: 3) }
                Spacer()
                Capsule().fill(KakaTheme.brandGradient).frame(width: 14, height: 4)
            }
            ForEach(0..<2, id: \.self) { index in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(KakaTheme.tint).frame(width: 9, height: 9)
                    Capsule().frame(width: index == 0 ? 30 : 23, height: 3)
                    Spacer(minLength: 0)
                }
                .padding(3).kakaSurface(4)
            }
        }
        .padding(.horizontal, 7).frame(maxHeight: .infinity)
        .foregroundColor(KakaTheme.primary)
        .background(KakaBackdrop())
        .environment(\.colorScheme, dark ? .dark : .light)
    }
}

private struct KakaIntro: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.title2).foregroundColor(KakaTheme.onBrand)
                .frame(width: 54, height: 54)
                .background(KakaTheme.brandGradient, in: Circle())
                .shadow(color: KakaTheme.selection.opacity(0.25), radius: 9, y: 3)
                .accessibilityHidden(true)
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
    let checked: Int
    let affected: Int

    private var result: String {
        KakaL("需关注", "To review") + " · " + affected.formatted() + " / " + checked.formatted()
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let center = CGPoint(x: width / 2, y: width / 2)
            let radius = width * 0.423
            let value = Double(affected) / Double(max(1, checked))
            let stroke = StrokeStyle(lineWidth: width * 0.032, lineCap: .round)
            ZStack {
                ForEach(0...80, id: \.self) { index in
                    let t = Double(index) / 80
                    let major = index.isMultiple(of: 10)
                    Path { line in
                        line.move(to: point(t, center, width * 0.463))
                        line.addLine(to: point(t, center, width * (major ? 0.5 : 0.481)))
                    }.stroke(theme.accent.opacity(major ? 0.85 : 0.36),
                             style: StrokeStyle(lineWidth: major ? 2.2 : 1.2, lineCap: .round))
                }
                arc(1, center, radius).stroke(theme.accent.opacity(0.22), style: stroke)
                arc(value, center, radius).stroke(
                    LinearGradient(colors: [KakaTheme.selection, theme.accent],
                                   startPoint: .leading, endPoint: .trailing),
                    style: stroke
                )
                Circle().fill(KakaTheme.onBrand)
                    .overlay(Circle().stroke(theme.accent, lineWidth: 2))
                    .frame(width: width * 0.058, height: width * 0.058)
                    .shadow(color: theme.accent.opacity(0.55), radius: 6)
                    .position(point(value, center, radius))
                VStack(spacing: 4) {
                    Image(systemName: affected == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: width * 0.078))
                        .foregroundColor(theme.accent)
                    Text(affected.formatted()).font(.system(size: width * 0.19, weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(KakaL("需关注", "To review")).font(.headline).foregroundColor(KakaTheme.secondary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }.frame(maxWidth: width * 0.60).position(center)
                Text(KakaL("已检查", "Checked") + " · " + checked.formatted()).font(.subheadline.weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .padding(.horizontal, 16).padding(.vertical, 9).kakaSurface(24)
                    .position(x: center.x, y: width * 0.795)
            }
        }
        .aspectRatio(1.14, contentMode: .fit).frame(maxWidth: 390)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(result))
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

// MARK: - Device protection

private struct KakaPrivacyOptions: View {
    @EnvironmentObject private var nav: KakaNavigator
    #if os(iOS)
    @ObservedObject private var session = KakaLockSession.shared
    @AppStorage("PassLock.v3.privacyCover") private var cover = true
    #endif
    @AppStorage("PassLock.v3.clipboardDelay") private var clear = 0

    var body: some View {
        let minute = KakaL("1 分钟", "1 minute")
        let five = KakaL("5 分钟", "5 minutes")
        VStack(spacing: 16) {
            KakaLockOptions()
            KakaSection(KakaL("隐私保护", "Privacy")) {
                #if os(iOS)
                KakaToggle(KakaL("在后台隐藏内容", "Hide content in background"), icon: "eye.slash",
                           color: nav.theme.accent, isOn: session.enabled ? .constant(true) : $cover)
                    .disabled(session.enabled)
                KakaDivider()
                #endif
                selection(KakaL("清理剪贴板", "Clear clipboard"), "doc.on.clipboard", $clear,
                          [KakaL("30 秒", "30 seconds"), minute, five, KakaL("永不", "Never")])
            }
            KakaPanel {
                KakaRow(KakaPage.health.title, icon: "checkmark.shield",
                        color: nav.theme.accent) { nav.go(.health) }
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

// MARK: - Password generator

private struct KakaGeneratorOptions: Equatable {
    enum Kind: Int { case random, memorable, pin }
    var kind: Kind = .random
    var lengths: [Double] = [20, 7, 6]
    var uppercase = true
    var digits = true
    var symbols = true
    var separator = "-"

    var range: ClosedRange<Double> {
        switch kind {
        case .random: return 8...64
        case .memorable: return 5...10
        case .pin: return 4...12
        }
    }

    func generate() -> String {
        let length = Int(lengths[kind.rawValue])
        let numbers = Array("0123456789")
        // All alphabets below are nonempty. Use the system RNG for every draw.
        func draw(_ alphabet: [Character]) -> Character {
            alphabet[Int.random(in: alphabet.indices)]
        }
        switch kind {
        case .random:
            var groups = [Array("abcdefghijklmnopqrstuvwxyz")]
            if uppercase { groups.append(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")) }
            if digits { groups.append(numbers) }
            if symbols { groups.append(Array("!@#$%^&*-_=+?")) }
            let alphabet = groups.flatMap { $0 }
            // Include every enabled group without fixing its position.
            var value = groups.map(draw)
            for _ in value.count..<length { value.append(draw(alphabet)) }
            return String(value.shuffled())
        case .memorable:
            let consonants = Array("bcdfghjklmnpqrstvwxyz")
            let vowels = Array("aeiou")
            return (0..<length).map { _ in
                String([draw(consonants), draw(vowels), draw(consonants), draw(vowels)])
            }.joined(separator: separator)
        case .pin:
            return String((0..<length).map { _ in draw(numbers) })
        }
    }
}

private struct KakaGenerator: View {
    @EnvironmentObject private var nav: KakaNavigator
    @State private var options = KakaGeneratorOptions()
    @State private var password = ""

    private var inEditor: Bool { nav.previous == .editItem || nav.previous == .newItem }

    var body: some View {
        VStack(spacing: 16) {
            Picker(KakaL("密码类型", "Password type"), selection: $options.kind) {
                Text(KakaL("随机", "Random")).tag(KakaGeneratorOptions.Kind.random)
                Text(KakaL("易记", "Memorable")).tag(KakaGeneratorOptions.Kind.memorable)
                Text(KakaL("数字 PIN", "PIN")).tag(KakaGeneratorOptions.Kind.pin)
            }.pickerStyle(.segmented)
            KakaPanel {
                VStack(spacing: 16) {
                    HStack {
                        Label(KakaPage.generator.title, systemImage: "wand.and.stars")
                            .font(.subheadline.weight(.medium)).foregroundColor(nav.theme.accent)
                        Spacer()
                        KakaCircleButton("arrow.clockwise", KakaL("重新生成", "Regenerate"), nav.theme.accent) {
                            password = options.generate()
                        }
                    }
                    Text(verbatim: password).font(.system(size: 25, weight: .semibold, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 46).environment(\.layoutDirection, .leftToRight)
                        .privacySensitive()
                    KakaAction(inEditor ? KakaL("使用此密码", "Use this password") : KakaL("复制密码", "Copy password"),
                               icon: inEditor ? "checkmark" : "doc.on.doc.fill") {
                        if inEditor {
                            nav.generated = password
                            nav.back()
                        } else {
                            nav.toast(KakaClipboard.copy(password) ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
                        }
                    }
                    .disabled(password.isEmpty)
                }.padding(16)
            }
            rules
        }
        .onAppear { if password.isEmpty { password = options.generate() } }
        .onChange(of: options) { password = $0.generate() }
    }

    private var rules: some View {
        let label = options.kind == .memorable ? KakaL("音节组数", "Groups") : KakaL("长度", "Length")
        let index = options.kind.rawValue
        return KakaPanel {
            VStack(spacing: 8) {
                HStack {
                    Text(label).font(.headline)
                    Spacer()
                    Text(String(Int(options.lengths[index]))).font(.system(.title2, design: .rounded).bold())
                        .foregroundColor(nav.theme.accent)
                }
                Slider(value: $options.lengths[index], in: options.range, step: 1) { Text(label) }
                    .id(options.kind).labelsHidden().tint(nav.theme.accent)
                    .accessibilityValue(String(Int(options.lengths[index])))
            }.padding(16)
            if options.kind == .random {
                KakaDivider()
                KakaToggle(KakaL("大写字母", "Uppercase letters"), icon: "textformat",
                           color: nav.theme.accent, isOn: $options.uppercase)
                KakaDivider()
                KakaToggle(KakaL("数字", "Numbers"), icon: "number", color: nav.theme.accent, isOn: $options.digits)
                KakaDivider()
                KakaToggle(KakaL("特殊符号", "Symbols"), icon: "asterisk", color: nav.theme.accent, isOn: $options.symbols)
            } else if options.kind == .memorable {
                KakaDivider()
                HStack {
                    Text(KakaL("分隔符", "Separator")).font(.headline)
                    Spacer()
                    Picker(KakaL("分隔符", "Separator"), selection: $options.separator) {
                        ForEach(["-", ".", "_"], id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 165)
                }.padding(16)
            }
        }
    }
}
