import SwiftUI
import PassLockKit

enum KakaAuthenticatorText {
    static var add: String { KakaL("添加账号", "Add account") }
    static var storage: String {
        KakaL("仅保存在本机，导出的保险库不包含这些账号。请妥善保管恢复码。",
              "Saved on this device only. Vault exports don’t include these accounts. Keep your recovery codes.")
    }
    static var keychain: String {
        KakaL("无法访问本机钥匙串。请解锁设备后重试。",
              "Couldn’t access the device keychain. Try again after unlocking your device.")
    }
}

struct KakaAuthenticator: View {
    private struct Editor: Identifiable {
        let id = UUID()
        var account: KakaTOTP?
    }

    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var accounts: [KakaTOTP]?
    @State private var editor: Editor?
    @State private var removal: KakaTOTP?
    @State private var query = ""
    @State private var failed = false
    @State private var revision = 0

    private var matches: [KakaTOTP] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return (accounts ?? []).filter {
            term.isEmpty || $0.issuer.localizedCaseInsensitiveContains(term) ||
                $0.account.localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                Group {
                    if failed {
                        VStack(spacing: 20) {
                            Image(systemName: "lock.shield").font(.largeTitle).foregroundColor(KakaTheme.tint)
                            Text(KakaAuthenticatorText.keychain).multilineTextAlignment(.center)
                            Button(KakaL("重试", "Try again")) { reload() }.buttonStyle(.bordered)
                        }
                    } else if let accounts {
                        if accounts.isEmpty {
                            empty
                        } else {
                            list(width: viewport.size.width)
                        }
                    } else {
                        ProgressView()
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, minHeight: viewport.size.height,
                       alignment: accounts?.isEmpty == false ? .top : .center)
            }
        }
        .foregroundColor(KakaTheme.primary)
        .buttonStyle(.plain)
        .privacySensitive()
        .task(id: revision) {
            guard nav.section == .authenticator else { return }
            do {
                let values = try await KakaAuthenticatorStore.shared.accounts()
                guard !Task.isCancelled else { return }
                if values.isEmpty { query = "" }
                accounts = values
                failed = false
            } catch {
                guard !Task.isCancelled else { return }
                accounts = nil
                failed = true
            }
        }
        .onChange(of: phase) { state in
            if state == .active { reload() }
            if state == .background { accounts = nil }
        }
        .onChange(of: nav.section) { section in
            if section == .authenticator { reload() } else { accounts = nil; query = "" }
        }
        .onReceive(NotificationCenter.default.publisher(for: KakaAuthenticatorStore.changed)) { _ in reload() }
        .sheet(item: $editor) { draft in
            KakaAuthenticatorEditor(existing: draft.account) {
                query = ""
                editor = nil
                notifyChanges()
            }
        }
        .alert(KakaL("移除账号？", "Remove account?"),
               isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
               presenting: removal) { target in
            Button(KakaL("删除", "Delete"), role: .destructive) {
                Task {
                    do {
                        try await KakaAuthenticatorStore.shared.remove(target)
                        notifyChanges()
                    } catch { failed = true; accounts = nil }
                }
            }
            Button(KakaL("取消", "Cancel"), role: .cancel) {}
        } message: { target in
            Text(verbatim: [target.issuer, target.account].filter { !$0.isEmpty }.joined(separator: " · ")
                 + "\n\n" + KakaL("移除前，请确认还有其他方式登录此账号。",
                                 "Make sure you have another way to sign in before removing this account."))
        }
    }

    private func reload() {
        revision &+= 1
    }

    private func notifyChanges() {
        NotificationCenter.default.post(name: KakaAuthenticatorStore.changed, object: nil)
    }

    private var empty: some View {
        VStack(spacing: 15) {
            KakaCodeDial()
            Text(KakaL("验证码", "Verification codes"))
                .font(.system(.title, design: .rounded).bold())
                .accessibilityAddTraits(.isHeader)
            Text(KakaL("无需联网即可生成动态验证码。请扫描账号安全设置中的二维码，或输入设置密钥。",
                       "Time-based codes work offline. Scan a QR code or enter the setup key from your account’s security settings."))
                .foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            KakaAction(KakaAuthenticatorText.add, icon: "plus") { editor = Editor() }
                .frame(maxWidth: 310).padding(.top, 9)
                .accessibilityIdentifier("totp.add")
            Text(KakaAuthenticatorText.storage).font(.footnote).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 400)
    }

    private func list(width: CGFloat) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(KakaTheme.secondary)
                    TextField(KakaL("搜索", "Search"), text: $query)
                        .textFieldStyle(.plain).disableAutocorrection(true)
                        .accessibilityIdentifier("totp.search")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel(KakaL("清除搜索", "Clear search"))
                    }
                }
                .padding(.horizontal, 12).frame(minHeight: 44).kakaSurface(13)
                Button { editor = Editor() } label: {
                    HStack {
                        Image(systemName: "plus")
                        if width >= 580 && !typeSize.isAccessibilitySize { Text(KakaAuthenticatorText.add) }
                    }
                    .font(.headline).padding(.horizontal, 14).frame(minWidth: 44, minHeight: 44)
                    .background(KakaTheme.brandGradient, in: RoundedRectangle(cornerRadius: 13))
                    .foregroundColor(.white)
                }
                .accessibilityLabel(KakaAuthenticatorText.add).accessibilityIdentifier("totp.add")
            }
            if matches.isEmpty {
                Text(KakaL("没有匹配项", "No matches")).foregroundColor(KakaTheme.secondary).padding(.top, 24)
            } else {
                let columns = typeSize.isAccessibilitySize ? [GridItem(.flexible())] :
                    [GridItem(.adaptive(minimum: min(320, max(1, width - 36))), spacing: 14)]
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(matches) { token in
                        KakaCodeCard(token: token, edit: { editor = Editor(account: token) },
                                     remove: { removal = token })
                    }
                }
                KakaHint(KakaAuthenticatorText.storage)
            }
        }
    }
}

private struct KakaCodeCard: View {
    let token: KakaTOTP
    let edit: () -> Void
    let remove: () -> Void
    @EnvironmentObject private var nav: KakaNavigator
    @ScaledMetric(relativeTo: .title) private var fontSize: CGFloat = 32

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 11) {
                let name = token.issuer.isEmpty ? token.account : token.issuer
                Text(verbatim: String(name.prefix(1)).uppercased())
                    .font(.system(.title3, design: .rounded).bold())
                    .foregroundColor(KakaTheme.tint)
                    .frame(width: 40, height: 40)
                    .background(KakaTheme.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name).font(.headline)
                    if !token.issuer.isEmpty {
                        Text(verbatim: token.account).font(.subheadline).foregroundColor(KakaTheme.secondary)
                    }
                }.lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Menu {
                    Button(KakaL("编辑", "Edit"), action: edit)
                        .accessibilityIdentifier("totp.edit")
                    Button(KakaL("删除", "Delete"), role: .destructive, action: remove)
                        .accessibilityIdentifier("totp.delete")
                } label: {
                    Image(systemName: "ellipsis").font(.headline).foregroundColor(KakaTheme.secondary)
                        .frame(width: 40, height: 40).contentShape(Rectangle())
                }
                .menuIndicator(.hidden)
                #if os(macOS)
                .menuStyle(.borderlessButton).fixedSize()
                #endif
                .accessibilityLabel(Text(verbatim: token.account))
                .accessibilityIdentifier("totp.options")
            }
            Rectangle().fill(KakaTheme.line).frame(height: 1)
            TimelineView(.periodic(from: Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970)), by: 1)) { time in
                let date = time.date
                let code = token.code(at: date)
                let seconds = token.remaining(at: date)
                Button(action: copy) {
                    HStack(spacing: 12) {
                        let half = code.count / 2
                        Text(verbatim: String(code.prefix(half)) + " " + String(code.suffix(half)))
                            .font(.system(size: fontSize, weight: .semibold, design: .rounded).monospacedDigit())
                            .tracking(1.2).lineLimit(1).minimumScaleFactor(0.42)
                            .environment(\.layoutDirection, .leftToRight)
                        Image(systemName: "doc.on.doc").foregroundColor(KakaTheme.tint).font(.body)
                        Spacer(minLength: 0)
                        ZStack {
                            Circle().stroke(KakaTheme.line, lineWidth: 3)
                            Circle().trim(from: 0, to: CGFloat(seconds) / CGFloat(token.period))
                                .stroke(seconds <= 5 ? Color.orange : KakaTheme.tint,
                                        style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text(verbatim: String(seconds)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .minimumScaleFactor(0.7).padding(4)
                        }.frame(width: 38, height: 38)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(KakaPressStyle())
                .accessibilityLabel(KakaL("复制验证码", "Copy code"))
                .accessibilityValue(Text(verbatim: code.map(String.init).joined(separator: " ")))
                .accessibilityIdentifier("totp.copy")
            }
        }
        .padding(16).kakaSurface()
    }

    private func copy() {
        let now = Date()
        let expiry = Double(token.remaining(at: now)) - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
        let success = KakaClipboard.copy(token.code(at: now), expiresIn: expiry)
        nav.toast(success ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
    }
}

private struct KakaCodeDial: View {
    var body: some View {
        ZStack {
            Circle().fill(KakaTheme.tint.opacity(0.09)).frame(width: 156, height: 156)
            ForEach(0..<60, id: \.self) { n in
                Capsule().fill(KakaTheme.tint.opacity(n % 5 == 0 ? 0.85 : 0.35))
                    .frame(width: n % 5 == 0 ? 2 : 1, height: n % 5 == 0 ? 9 : 4)
                    .offset(y: -70).rotationEffect(.degrees(Double(n) * 6))
            }
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 78, weight: .medium))
                .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0xBBA3FF), KakaTheme.selection],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: KakaTheme.selection.opacity(0.38), radius: 12, y: 7)
            HStack(spacing: 7) {
                ForEach(0..<6, id: \.self) { _ in Circle().frame(width: 6, height: 6) }
            }
            .foregroundColor(.white).padding(12)
            .background(KakaTheme.brandGradient, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.3)))
            .shadow(color: KakaTheme.selection.opacity(0.28), radius: 8, y: 4)
            .offset(y: 62)
        }
        .frame(width: 166, height: 166).accessibilityHidden(true)
    }
}
