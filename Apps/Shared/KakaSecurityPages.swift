import SwiftUI
import PassLockKit

struct KakaSecurityPages: View {
    let page: KakaPage
    @AppStorage(KakaAppearance.key) private var mode: KakaAppearance = .defaultMode
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .health: health
            case .weak, .reused: risks
            case .settings: settings
            case .privacy: KakaPrivacyOptions()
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
                KakaMenuRow(identifier: "settings.appearance",
                            title: KakaL("外观", "Appearance"), icon: "circle.lefthalf.filled",
                            selection: $mode, options: KakaAppearance.allCases, label: { $0.title })
            }
            KakaPanel {
                KakaRow(KakaPage.manageVaults.title, icon: "folder",
                        color: nav.theme.accent) { nav.go(.manageVaults) }
                KakaDivider()
                let affected = nav.passwordCheck.flagged.count
                KakaRow(KakaPage.health.title, icon: "checkmark.shield", color: nav.theme.accent,
                        value: affected > 0 ? affected.formatted() : "") { nav.go(.health) }
                    .accessibilityIdentifier("settings.health")
                KakaDivider()
                KakaRow(KakaPage.generator.title, icon: "dice",
                        color: nav.theme.accent) { nav.go(.generator) }
                    .accessibilityIdentifier("settings.generator")
            }
            KakaPanel {
                KakaRow(KakaPage.help.title, icon: "questionmark.circle",
                        color: nav.theme.accent) { nav.go(.help) }
                KakaDivider()
                KakaRow(KakaPage.about.title, icon: "info.circle",
                        color: nav.theme.accent, value: KakaBrand.version) { nav.go(.about) }
                    .accessibilityIdentifier("settings.about")
            }
            KakaAction(KakaL("立即锁定", "Lock now"), icon: "lock.fill", primary: false) { nav.go(.lock) }
                .accessibilityIdentifier("lock.now")
        }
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
                detail: KakaBrand.supportEmail)
    }

    private var about: some View {
        VStack(spacing: 18) {
            KakaMark(size: 84).padding(.top, 14)
            Text(KakaBrand.name).font(.title.bold())
            Text(KakaL("版本", "Version") + " " + KakaBrand.version).foregroundColor(KakaTheme.secondary)
            KakaPanel {
                aboutLink(KakaL("隐私政策", "Privacy Policy"), icon: "hand.raised",
                          url: KakaBrand.legalLinks.privacy, id: "about.privacy")
                KakaDivider()
                aboutLink(KakaL("用户协议", "User Agreement"), icon: "doc.text",
                          url: KakaBrand.legalLinks.terms, id: "about.agreement")
            }
            KakaPanel {
                aboutLink(KakaL("技术支持", "Technical Support"), icon: "envelope",
                          url: KakaBrand.supportURL, id: "about.support")
                KakaDivider()
                aboutLink("App Store", icon: "applelogo", url: KakaBrand.iOSStoreURL, id: "about.store")
            }
        }
    }

    @ViewBuilder private func aboutLink(_ title: String, icon: String, url: URL?, id: String) -> some View {
        if let url {
            Link(destination: url) {
                KakaRow(title, icon: icon, color: nav.theme.accent, indicator: "arrow.up.right")
                    .foregroundColor(KakaTheme.primary)
            }
            .buttonStyle(KakaPressStyle(pressedScale: 0.99))
            .accessibilityIdentifier(id)
        }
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
        let intervals = [KakaL("30 秒", "30 seconds"), KakaL("1 分钟", "1 minute"),
                         KakaL("5 分钟", "5 minutes"), KakaL("永不", "Never")]
        VStack(spacing: 16) {
            KakaLockOptions()
            KakaSection(KakaL("隐私保护", "Privacy")) {
                #if os(iOS)
                KakaToggle(KakaL("在后台隐藏内容", "Hide content in background"), icon: "eye.slash",
                           color: nav.theme.accent, isOn: session.enabled ? .constant(true) : $cover)
                    .disabled(session.enabled)
                KakaDivider()
                #endif
                KakaMenuRow(identifier: "privacy.clipboard",
                            title: KakaL("清理剪贴板", "Clear clipboard"), icon: "doc.on.clipboard",
                            selection: $clear, options: Array(intervals.indices), label: { intervals[$0] })
            }
            KakaPanel {
                KakaRow(KakaPage.health.title, icon: "checkmark.shield",
                        color: nav.theme.accent) { nav.go(.health) }
            }
            KakaHint(KakaL("仅清理本应用复制且未被改写的内容。", "Only unchanged clipboard items copied from this app are cleared."))
        }
    }
}
