import SwiftUI
import PassLockKit

/// The real lock is rendered instead of the workspace. It isn't a sheet that
/// can be dismissed by a gesture or by closing a secondary window.
struct KakaLockScreen: View {
    @ObservedObject var session: KakaLockSession
    @EnvironmentObject private var nav: KakaNavigator
    @State private var first = ""
    @State private var digits = ""
    @State private var mismatch = false
    @FocusState private var focused: Bool

    private var entering: Bool {
        switch session.screen {
        case .verify, .setup, .reset: return true
        default: return false
        }
    }
    private var verifying: Bool {
        if case .verify = session.screen { return true }
        return false
    }
    private var title: String {
        if !first.isEmpty { return KakaL("再次输入密码", "Confirm your passcode") }
        switch session.screen {
        case .setup: return KakaL("设置六位数字密码", "Set a 6-digit passcode")
        case .reset: return KakaL("设置新密码", "Set a new passcode")
        case .verify(.unlock): return KakaL("输入应用密码", "Enter your passcode")
        case .verify(.disable): return KakaL("输入密码以关闭应用锁", "Enter your passcode to turn off App Lock.")
        case .verify: return KakaL("输入当前密码", "Enter your current passcode")
        case .offerBiometrics: return String(format: KakaL("使用 %@ 解锁", "Unlock with %@"), session.method)
        default: return KakaL("应用锁", "App Lock")
        }
    }
    private var prompt: String {
        if mismatch { return KakaL("两次输入的密码不一致，请重试。", "Passcodes don’t match. Try again.") }
        if let error = session.error { return error }
        if session.screen == .offerBiometrics {
            return String(format: KakaL("用 %@ 快速解锁，忘记密码时也能验证身份并重设密码。", "Use %@ to unlock the app and reset a forgotten passcode."), session.method)
        }
        if session.screen == .setup && first.isEmpty {
            return KakaL("一个密码锁定本机应用和所有保险库。复制出去的文件不受应用锁保护。", "This passcode locks the app and all vaults on this device. It doesn’t protect copies of your files.")
        }
        if (session.screen == .setup || session.screen == .reset) && session.biometricType == .none {
            return KakaL("未启用生物识别时，忘记密码将无法重设。", "Without biometrics, a forgotten passcode can’t be reset.")
        }
        return ""
    }

    var body: some View {
        GeometryReader { size in
            let compact = size.size.height < 560
            ScrollView {
                VStack(spacing: compact ? 14 : 22) {
                    if session.screen == .checking {
                        ProgressView()
                    } else {
                        emblem.frame(height: compact ? 72 : 125)
                        Text(title)
                            .font(.system(.title, design: .rounded).bold())
                            .accessibilityAddTraits(.isHeader)
                        if !prompt.isEmpty {
                            Text(prompt)
                                .font(.body)
                                .foregroundColor(mismatch || session.error != nil ? KakaTheme.red : KakaTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("appLock.message")
                        }
                        if entering { input }
                        if session.busy { ProgressView() }
                        controls.disabled(session.busy)
                    }
                }
                .multilineTextAlignment(.center).frame(maxWidth: 385)
                .padding(.horizontal, 24).padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: size.size.height)
            }
        }
        .foregroundColor(KakaTheme.primary)
        .buttonStyle(.plain)
        .background(KakaBackdrop(theme: nav.theme))
        .onAppear { focused = entering }
        .onChange(of: session.busy) { busy in if !busy { focused = entering } }
        .onChange(of: session.hidden) { hidden in
            digits = ""
            first = ""
            mismatch = false
            focused = !hidden && entering
        }
    }

    private var emblem: some View {
        let bio = session.screen == .offerBiometrics
        return ZStack {
            Circle().fill(nav.theme.glow.opacity(0.25)).blur(radius: 24)
            Circle().fill(nav.theme.accent.opacity(0.09))
            Circle().strokeBorder(nav.theme.accent.opacity(0.32), lineWidth: 1)
            Image(systemName: bio ? session.symbol : "lock.shield.fill")
                .resizable().scaledToFit().padding(16)
                .foregroundStyle(nav.theme.action)
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    private var input: some View {
        let length = verifying ? session.length : 6
        return SecureField(KakaL("屏幕密码", "Passcode"), text: $digits)
            .focused($focused)
            .textFieldStyle(.plain)
            .font(.title)
            .frame(maxWidth: 310, minHeight: 62)
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .foregroundColor(.clear).tint(.clear)
            .overlay {
                HStack(spacing: 12) {
                    ForEach(0..<length, id: \.self) { index in
                        Circle().fill(index < digits.count ? nav.theme.accent : Color.clear)
                            .overlay(Circle().strokeBorder(index < digits.count ? nav.theme.accent : KakaTheme.muted, lineWidth: 1.5))
                            .frame(width: 16, height: 16)
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(KakaTheme.base, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(nav.theme.accent.opacity(focused ? 0.65 : 0.2)))
                .allowsHitTesting(false).accessibilityHidden(true)
            }
            .accessibilityIdentifier("appLock.pin")
            .disabled(session.busy)
            .onChange(of: digits) { value in
                guard !session.busy else { return }
                let pin = String(value.compactMap { digit -> Character? in
                    guard digit.unicodeScalars.count == 1, digit.unicodeScalars.first?.properties.numericType == .decimal,
                          let number = digit.wholeNumberValue else { return nil }
                    return Character(String(number))
                })
                if value != pin || pin.count > length {
                    digits = String(pin.prefix(length))
                    return
                }
                guard pin.count == length else { return }
                digits = ""
                mismatch = false
                if verifying { session.verify(pin) }
                else if first.isEmpty { first = pin }
                else {
                    if first == pin { session.savePIN(pin) }
                    else { mismatch = true }
                    first = ""
                }
            }
    }

    @ViewBuilder private var controls: some View {
        switch session.screen {
        case .verify(.unlock):
            if session.biometrics {
                KakaAction(String(format: KakaL("使用 %@ 解锁", "Unlock with %@"), session.method),
                           icon: session.symbol) { session.useBiometrics(reset: false) }
                    .accessibilityIdentifier("appLock.biometry")
                Button(KakaL("忘记密码？", "Forgot your passcode?")) { session.useBiometrics(reset: true) }
                    .frame(minHeight: 44).accessibilityIdentifier("appLock.recover")
            }
        case .unavailable:
            KakaAction(KakaL("重试", "Try again"), icon: "arrow.clockwise") { session.start() }
        case .offerBiometrics:
            KakaAction(String(format: KakaL("启用 %@", "Use %@"), session.method), icon: session.symbol) {
                session.acceptBiometrics()
            }.accessibilityIdentifier("appLock.enableBiometry")
            later
        case .setup:
            later
        case .verify, .reset:
            Button(KakaL("取消", "Cancel")) { session.cancel() }.frame(minHeight: 44)
        default: EmptyView()
        }
    }

    private var later: some View {
        Button(KakaL("稍后再说", "Not now")) { session.cancel() }
            .foregroundColor(KakaTheme.secondary).frame(minHeight: 44)
            .accessibilityIdentifier("appLock.later")
    }
}

extension KakaLockDelay {
    var title: String {
        switch self {
        case .immediately: return KakaL("立即", "Immediately")
        case .oneMinute: return KakaL("1 分钟", "1 minute")
        case .fiveMinutes: return KakaL("5 分钟", "5 minutes")
        case .tenMinutes: return KakaL("10 分钟", "10 minutes")
        case .fifteenMinutes: return KakaL("15 分钟", "15 minutes")
        case .thirtyMinutes: return KakaL("30 分钟", "30 minutes")
        case .oneHour: return KakaL("1 小时", "1 hour")
        case .never: return KakaL("永不", "Never")
        }
    }
}

struct KakaLockOptions: View {
    @ObservedObject private var session = KakaLockSession.shared
    @EnvironmentObject private var nav: KakaNavigator
    var body: some View {
        KakaSection(KakaL("应用锁", "App Lock")) {
            if session.enabled {
                KakaRow(KakaL("更改密码", "Change passcode"), icon: "number", color: nav.theme.accent) {
                    session.request(.change)
                }
                if session.biometrics || session.biometricType != .none {
                    KakaDivider()
                    let action = session.biometrics ? KakaL("停用 %@", "Turn off %@") : KakaL("启用 %@", "Use %@")
                    KakaRow(String(format: action, session.method), icon: session.symbol, color: KakaTheme.mint) {
                        session.request(.biometrics(!session.biometrics))
                    }
                }
                KakaDivider()
                HStack(spacing: 12) {
                    KakaGlyph("lock.fill", color: nav.theme.accent, size: 31)
                    VStack(alignment: .leading) {
                        Text(KakaL("自动锁定", "Auto-lock")).font(.body.weight(.medium))
                        Text(KakaL("离开应用后", "After leaving the app")).font(.footnote).foregroundColor(KakaTheme.secondary)
                    }
                    Spacer()
                    Picker(KakaL("自动锁定", "Auto-lock"), selection: Binding(get: { session.delay }, set: {
                        session.request(.delay($0))
                    })) {
                        ForEach(session.delay.options, id: \.self) { delay in
                            Text(delay.title).tag(delay)
                        }
                    }.labelsHidden().pickerStyle(.menu).fixedSize()
                }.padding(.horizontal, 16).padding(.vertical, 11)
                KakaDivider()
                KakaRow(KakaL("关闭应用锁", "Turn off App Lock"), icon: "lock.open.fill", color: KakaTheme.red) {
                    session.request(.disable)
                }
            } else {
                KakaRow(KakaL("设置应用锁", "Set up App Lock"), icon: "lock.shield.fill", color: nav.theme.accent) {
                    session.beginSetup()
                }
            }
        }
    }
}
