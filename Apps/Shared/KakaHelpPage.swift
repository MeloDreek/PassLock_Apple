import SwiftUI

struct KakaHelpPage: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(macOS)
    @State private var expanded = Set(Topic.allCases)
    #else
    @State private var expanded = Set<Topic>()
    #endif
    @State private var mailUnavailable = false

    private var copyLabel: String { KakaL("复制邮箱地址", "Copy email address") }

    var body: some View {
        Group {
            #if os(macOS)
            helpList
                .listStyle(.inset)
                .foregroundColor(KakaTheme.primary)
                .tint(KakaTheme.tint)
                .buttonStyle(.plain)
            #else
            if #available(iOS 16, *), !typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 26) {
                        VStack(spacing: 22) {
                            introduction
                            contact
                        }
                        .frame(minWidth: 276, idealWidth: 300, maxWidth: .infinity)
                        questions.frame(minWidth: 356, idealWidth: 390, maxWidth: .infinity)
                    }
                    .frame(minWidth: 684, idealWidth: 716, maxWidth: .infinity)
                    compact
                }
            } else {
                compact
            }
            #endif
        }
        .alert(KakaL("无法打开邮件应用。", "Couldn’t open your email app."), isPresented: $mailUnavailable) {
            Button(copyLabel, action: copyEmail)
            Button(KakaL("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(verbatim: KakaBrand.supportEmail)
        }
    }

    #if os(macOS)
    @ViewBuilder private var helpList: some View {
        if #available(macOS 13, *) {
            List { rows.listRowSeparator(.hidden) }
                .scrollContentBackground(.hidden)
        } else {
            List { rows }
        }
    }

    @ViewBuilder private var rows: some View {
        introduction.padding(.vertical, 12)
        contact.padding(.bottom, 12)
        Section(KakaL("常见问题", "Common questions")) {
            ForEach(Topic.allCases, id: \.self) { topic in
                KakaPanel { question(topic) }
                    .padding(.vertical, 4)
            }
        }
    }
    #else
    private var compact: some View {
        VStack(spacing: 22) {
            introduction
            contact
            questions
        }
    }

    private var questions: some View {
        KakaSection(KakaL("常见问题", "Common questions")) {
            ForEach(Topic.allCases, id: \.self) { topic in
                if topic != Topic.allCases.first { KakaDivider() }
                question(topic)
            }
        }
    }
    #endif

    private var introduction: some View {
        VStack(spacing: 8) {
            KakaHelpArtwork()
            Text(KakaL("需要什么帮助？", "How can we help?"))
                .font(.title.bold()).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("help.heading")
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func question(_ topic: Topic) -> some View {
        let selected = expanded.contains(topic)
        KakaRow(topic.question, icon: topic.icon, color: KakaTheme.tint,
                indicator: selected ? "chevron.up" : "chevron.down") {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                #if os(macOS)
                expanded.formSymmetricDifference([topic])
                #else
                expanded = selected ? [] : [topic]
                #endif
            }
        }
        .accessibilityIdentifier("help.topic." + topic.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        if selected {
            answer(topic)
        }
    }

    private func answer(_ topic: Topic) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(topic.answer)
                .font(.body).lineSpacing(3)
                .foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let page = topic.destination {
                Button { nav.go(page) } label: {
                    HStack(spacing: 6) {
                        Text(page.title).font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                    .foregroundColor(KakaTheme.tint)
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("help.open." + topic.rawValue)
            } else if topic == .cloud {
                KakaLegacyLink()
            }
        }
        .padding(.leading, typeSize.isAccessibilitySize ? 16 : 59)
        .padding(.trailing, 16)
        .padding(.bottom, topic.destination == nil ? 18 : 6)
        .transition(reduceMotion ? .identity : .opacity)
    }

    private var contact: some View {
        KakaSection(KakaL("联系支持", "Contact support")) {
            VStack(spacing: 12) {
                Text(KakaL("欢迎提出建议。反馈问题时，请说明操作步骤和实际结果。",
                           "Share an idea, or tell us what you tried and what went wrong."))
                    .font(.body).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                KakaAction(KakaL("写邮件", "Email support"), icon: "paperplane.fill", action: compose)
                    .accessibilityIdentifier("help.email")
                Button(action: copyEmail) {
                    HStack(spacing: 8) {
                        Text(verbatim: KakaBrand.supportEmail)
                            .font(.subheadline.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "doc.on.doc").font(.subheadline)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .foregroundColor(KakaTheme.tint)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .padding(.vertical, -8)
                .accessibilityLabel(Text(copyLabel))
                .accessibilityValue(Text(verbatim: KakaBrand.supportEmail))
                .accessibilityIdentifier("help.copy")
                .help(copyLabel)
                Divider()
                Label(KakaL("请勿发送密码、验证码、设置密钥、私密照片或保险库文件。",
                            "Don’t send passwords, verification codes, setup keys, private photos or vault files."),
                      systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundColor(KakaTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
    }

    private func copyEmail() {
        nav.toast(KakaClipboard.copy(KakaBrand.supportEmail)
                  ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
    }

    // Leave the message body and attachments entirely under the user's control.
    private func compose() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = KakaBrand.supportEmail
        let subject = "\(KakaBrand.name) \(KakaBrand.version) · \(KakaPage.help.title)"
        components.queryItems = [URLQueryItem(name: "subject", value: subject)]
        guard let url = components.url else { mailUnavailable = true; return }
        openURL(url) { accepted in
            if !accepted { mailUnavailable = true }
        }
    }

    private enum Topic: String, CaseIterable {
        case autofill, lock, transfer, authenticator, reinstall, cloud

        var icon: String {
            switch self {
            case .autofill: return "key"
            case .lock: return "lock.shield"
            case .transfer: return "arrow.left.arrow.right"
            case .authenticator: return "checkmark.shield"
            case .reinstall: return "arrow.down.app"
            case .cloud: return "icloud"
            }
        }

        var question: String {
            switch self {
            case .autofill: return KakaL("为什么自动填充找不到我的账号？", "Why isn’t my login suggested?")
            case .lock: return KakaL("忘了应用密码怎么办？", "What if I forget my app passcode?")
            case .transfer: return KakaL("如何在新设备上恢复？", "How do I move to a new device?")
            case .authenticator:
                return KakaL("保险库备份包含验证器账号吗？", "Does a vault backup include my authenticator accounts?")
            case .reinstall: return KakaL("卸载后能找回数据吗？", "Can I reinstall without losing data?")
            case .cloud: return KakaL("旧版 iCloud 数据在哪里？", "Where is my old iCloud data?")
            }
        }

        var answer: String {
            switch self {
            case .autofill:
                return KakaL("在自动填充设置中选中「密码卫士」。检查当前保险库中的登录项，确认已填好用户名和密码，且域名与登录网站完全一致。",
                             "Select PassLock in AutoFill settings. Check that the login in your current vault includes a username, a password and the exact domain of the site.")
            case .lock:
                return String(format: KakaL("如果已开启生物识别解锁，请在锁屏上选择「%@」，验证身份后重设密码。未开启时无法重设。",
                                            "If you enabled biometric unlock, choose “%@” on the lock screen and verify your identity. Otherwise, you can’t reset the passcode."),
                              KakaL("忘记密码？", "Forgot your passcode?"))
            case .transfer:
                return KakaL("在原设备保存一份 .passlock 文件副本，传到新设备后选择“打开已有保险库”，再核对内容。",
                             "Save a copy of your .passlock file and transfer it to the new device. Choose Open Existing Vault, then check your items.")
            case .authenticator:
                return KakaL("验证器账号仅保存在本机。请先在新设备上逐个设置账号，确认验证码可用后再清除旧设备上的数据。",
                             "Authenticator accounts stay on this device. Before erasing it, set up each account on the new device and check that the codes work.")
            case .reinstall:
                return KakaL("卸载可能移除本机数据。请先把备份存到应用外，并确认可以恢复。",
                             "Uninstalling can remove local data. First save a backup outside the app and verify that you can restore it.")
            case .cloud:
                return KakaL("打开「迁移旧版数据」并选择 iCloud，预览后即可导入。新版的修改不会自动同步。",
                             "Open Import from PassLock 2 and select iCloud. Preview your items before importing. New changes won’t sync automatically.")
            }
        }

        var destination: KakaPage? {
            switch self {
            case .autofill: return .autofill
            case .lock: return .privacy
            case .transfer: return .manageVaults
            case .reinstall: return .backup
            case .authenticator, .cloud: return nil
            }
        }
    }
}

private struct KakaHelpArtwork: View {
    var body: some View {
        ZStack {
            Ellipse()
                .fill(KakaTheme.selection.opacity(0.22))
                .frame(width: 145, height: 70).blur(radius: 25)
            ForEach(0..<2) { i in
                Ellipse()
                    .stroke(KakaTheme.tint.opacity(i == 0 ? 0.24 : 0.12), lineWidth: 1)
                    .frame(width: CGFloat(176 + 44 * i), height: CGFloat(62 + 20 * i))
                    .rotationEffect(.degrees(-15))
            }
            Image(systemName: "bubble.left.fill").font(.system(size: 74))
                .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0xB399FF), KakaTheme.rgb(0x6632E8)],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    Image(systemName: "questionmark").font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundColor(.white).offset(y: -6)
                }
                .rotationEffect(.degrees(-9)).offset(x: -17, y: -3)
                .shadow(color: KakaTheme.selection.opacity(0.26), radius: 10, y: 6)
            Image(systemName: "bubble.right.fill").font(.system(size: 48))
                .foregroundStyle(LinearGradient(colors: [.white, KakaTheme.rgb(0xC7B7FF)],
                                                startPoint: .top, endPoint: .bottom))
                .overlay {
                    Image(systemName: "ellipsis").font(.title2.bold())
                        .foregroundColor(KakaTheme.selection).offset(y: -4)
                }
                .rotationEffect(.degrees(8)).offset(x: 35, y: 16)
                .shadow(color: KakaTheme.selection.opacity(0.35), radius: 9, y: 3)
            Image(systemName: "sparkle").font(.headline).offset(x: 58, y: -34)
            Image(systemName: "sparkle").font(.caption).offset(x: -77, y: 14)
        }
        .foregroundColor(KakaTheme.tint)
        .frame(height: 110)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
