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
        if session.screen == .migrate {
            return KakaL("继续后，应用锁将从钥匙串迁移到本机设置。系统可能会要求你授权一次。",
                         "Continue to move App Lock from the keychain to this device’s settings. You may be asked for permission once.")
        }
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

    private var biometricKey: KakaBiometricKey? {
        guard session.screen == .verify(.unlock), session.biometrics else { return nil }
        return KakaBiometricKey(symbol: session.symbol, method: session.method) {
            session.useBiometrics(reset: false)
        }
    }

    var body: some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 675
            let landscape = viewport.size.height < 420 && viewport.size.width > 530
            ScrollView {
                VStack(spacing: compact ? 8 : 18) {
                    if entering {
                        KakaPINPanel(title: title, message: prompt, problem: mismatch || session.error != nil,
                                     count: digits.count, length: verifying ? session.length : 6,
                                     compact: compact, landscape: landscape, busy: session.busy,
                                     biometry: biometricKey, append: append, delete: delete)
                    } else if session.screen != .checking {
                        emblem.frame(height: compact ? 72 : 112)
                        Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                        Text(prompt)
                            .foregroundColor(session.error == nil ? KakaTheme.secondary : KakaTheme.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("appLock.message")
                    }
                    if !entering && (session.busy || session.screen == .checking) { ProgressView() }
                    controls
                }
                .disabled(session.busy || session.hidden)
                .multilineTextAlignment(.center)
                .frame(maxWidth: landscape ? 700 : 385)
                .padding(.horizontal, 20).padding(.vertical, viewport.size.height < 710 ? 10 : 20)
                .frame(maxWidth: .infinity, minHeight: viewport.size.height)
            }
        }
        .foregroundColor(KakaTheme.primary)
        .buttonStyle(.plain)
        .background(KakaLockBackdrop())
        .environment(\.colorScheme, .dark)
        .onChange(of: session.hidden) { _ in clearInput() }
        .onChange(of: session.busy) { busy in if busy { clearInput() } }
        .onDisappear { clearInput() }
    }

    private var emblem: some View {
        ZStack {
            Circle().fill(nav.theme.accent.opacity(0.09))
            Circle().strokeBorder(nav.theme.accent.opacity(0.32), lineWidth: 1)
            Image(systemName: session.screen == .offerBiometrics ? session.symbol : "lock.shield.fill")
                .resizable().scaledToFit().padding(16)
                .foregroundStyle(nav.theme.action)
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    private func clearInput() {
        digits = ""
        first = ""
        mismatch = false
    }

    private func delete() {
        guard !session.busy, !session.hidden, !digits.isEmpty else { return }
        digits.removeLast()
    }

    private func append(_ digit: Int) {
        guard entering, !session.busy, !session.hidden else { return }
        mismatch = false
        digits.append(String(digit))
        // Existing four-digit PINs are still valid for verification.
        guard digits.count == (verifying ? session.length : 6) else { return }
        let pin = digits
        digits = ""
        if verifying {
            session.verify(pin)
        } else if first.isEmpty {
            first = pin
        } else {
            mismatch = first != pin
            first = ""
            if !mismatch { session.savePIN(pin) }
        }
    }

    @ViewBuilder private var controls: some View {
        switch session.screen {
        case .verify(.unlock):
            if session.biometrics {
                Button(KakaL("忘记密码？", "Forgot your passcode?")) { session.useBiometrics(reset: true) }
                    .foregroundColor(KakaTheme.glacier).frame(minHeight: 44)
                    .accessibilityIdentifier("appLock.recover")
            }
        case .unavailable:
            KakaAction(KakaL("重试", "Try again"), icon: "arrow.clockwise") { session.start() }
        case .migrate:
            KakaAction(KakaL("继续", "Continue"), icon: "") { session.migrate() }
                .accessibilityIdentifier("appLock.migrate")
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
                    KakaRow(String(format: action, session.method), icon: session.symbol, color: KakaTheme.primary) {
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

// MARK: - Shared passcode pad

/// Kept independent of the workspace so light mode never exposes a white lock surface.
struct KakaLockBackdrop: View {
    var body: some View {
        GeometryReader { viewport in
            let radius = max(340, min(720, viewport.size.width * 0.76))
            ZStack {
                LinearGradient(colors: [Color(red: 0.065, green: 0.135, blue: 0.16),
                                        Color(red: 0.045, green: 0.079, blue: 0.104),
                                        Color(red: 0.032, green: 0.043, blue: 0.067)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(red: 0.03, green: 0.49, blue: 0.46).opacity(0.41), .clear],
                               center: UnitPoint(x: 0.5, y: 0.1), startRadius: 0, endRadius: radius)
                RadialGradient(colors: [Color(red: 0.08, green: 0.26, blue: 0.37).opacity(0.24), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: radius)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Engraved dial centred on the mark, even when the keypad moves beside it.
private struct KakaLockDial: View {
    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 16
            let ink = KakaTheme.glacier
            for ring in [1.0, 1.24, 1.69, 2.37, 3.25, 4.33, 5.61, 7.09] {
                let r = radius * CGFloat(ring)
                let circle = Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
                context.stroke(circle, with: .color(ink.opacity(ring == 1 ? 0.33 : 0.12)), lineWidth: 0.7)
            }
            for index in 0..<120 {
                let major = index.isMultiple(of: 5)
                var tick = Path()
                tick.move(to: CGPoint(x: 0, y: -radius * 1.06))
                tick.addLine(to: CGPoint(x: 0, y: -radius * (major ? 1.18 : 1.11)))
                context.stroke(tick, with: .color(ink.opacity(major ? 0.52 : 0.26)), lineWidth: major ? 1.2 : 0.7)
                context.rotate(by: .degrees(3))
            }
        }
        .mask(LinearGradient(colors: [.white, .white, .clear],
                             startPoint: UnitPoint(x: 0.5, y: 0.41), endPoint: UnitPoint(x: 0.5, y: 0.585)))
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct KakaBiometricKey {
    let symbol: String
    let method: String
    let action: () -> Void
}

private struct KakaPINPanel: View {
    let title: String
    let message: String
    let problem: Bool
    let count: Int
    let length: Int
    let compact: Bool
    let landscape: Bool
    let busy: Bool
    let biometry: KakaBiometricKey?
    let append: (Int) -> Void
    let delete: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: KakaAnnouncement?
    private enum KakaAnnouncement { case title, error }

    private var diameter: CGFloat { compact ? 50 : 72 }
    private var spacing: CGFloat { compact ? 24 : 29 }

    var body: some View {
        if landscape {
            HStack(spacing: 24) {
                heading.frame(maxWidth: .infinity)
                keypad
            }
        } else {
            VStack(spacing: compact ? 10 : 18) {
                heading
                keypad
            }
        }
    }

    private var heading: some View {
        VStack(spacing: compact ? 9 : 15) {
            KakaMark(size: compact ? 46 : 68)
                .shadow(color: .black.opacity(0.32), radius: 9, y: 5)
                .overlay(alignment: .bottomTrailing) {
                    let side: CGFloat = compact ? 19 : 26
                    Image(systemName: "lock.fill")
                        .font(.system(size: side * 0.47, weight: .semibold))
                        .foregroundColor(Color(red: 0.02, green: 0.13, blue: 0.14))
                        .frame(width: side, height: side)
                        .background(KakaTheme.glacier, in: Circle())
                        .overlay(Circle().strokeBorder(KakaTheme.base, lineWidth: 2))
                        .offset(x: side * 0.22, y: side * 0.16)
                }
                .frame(width: compact ? 72 : 110, height: compact ? 72 : 110)
                .background {
                    KakaLockDial()
                        .frame(width: compact ? 560 : 880, height: compact ? 560 : 880)
                }
                .accessibilityHidden(true)

            Text(title)
                .font(.system(compact ? .title3 : .title, design: .rounded).bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: .title)

            indicator
            Text(message).font(.subheadline)
                .foregroundColor(problem ? KakaTheme.red : KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: compact ? 18 : 24, alignment: .top)
                .accessibilityIdentifier("appLock.message")
                .accessibilityHidden(message.isEmpty)
                .accessibilityFocused($focus, equals: .error)
        }
        .onChange(of: title) { _ in if !problem { focus = .title } }
        .onChange(of: message) { _ in if problem { focus = .error } }
    }

    private var indicator: some View {
        ZStack {
            HStack(spacing: compact ? 13 : 17) {
                ForEach(0..<length, id: \.self) { index in
                    let filled = index < count
                    let ink = problem ? KakaTheme.red : KakaTheme.glacier
                    Circle()
                        .fill(filled ? ink : Color.clear)
                        .overlay(Circle().strokeBorder(problem || filled ? ink : .white.opacity(0.64), lineWidth: 1.5))
                        .frame(width: 12, height: 12)
                        .scaleEffect(filled ? 1.09 : 1)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.75), value: count)
            .opacity(busy ? 0 : 1)
            if busy { ProgressView().controlSize(.small) }
        }
        .frame(height: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(KakaL("屏幕密码", "Passcode")))
        .accessibilityValue(Text(verbatim: "\(count) / \(length)"))
        .accessibilityIdentifier("appLock.pin")
    }

    private var keypad: some View {
        VStack(spacing: compact ? 8 : 14) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(1...3, id: \.self) { column in
                        digit(row * 3 + column)
                    }
                }
            }
            HStack(spacing: spacing) {
                if let key = biometry {
                    Button(action: key.action) {
                        Image(systemName: key.symbol).font(.system(size: diameter * 0.48))
                            .foregroundColor(KakaTheme.glacier)
                            .frame(width: diameter, height: diameter).contentShape(Circle())
                    }
                    .buttonStyle(KakaPressStyle(pressedScale: 0.9))
                    .accessibilityLabel(Text(String(format: KakaL("使用 %@ 解锁", "Unlock with %@"), key.method)))
                    .accessibilityIdentifier("appLock.biometry")
                } else {
                    Color.clear.frame(width: diameter, height: diameter).accessibilityHidden(true)
                }
                digit(0)
                Button(action: delete) {
                    Image(systemName: "delete.left").font(.system(size: diameter * 0.35, weight: .medium))
                        .frame(width: diameter, height: diameter).contentShape(Circle())
                }
                .buttonStyle(KakaPressStyle(pressedScale: 0.9))
                #if os(macOS)
                // The Mac backspace key emits DEL (127), not KeyEquivalent.delete (8).
                .keyboardShortcut("\u{7F}", modifiers: [])
                #else
                .keyboardShortcut(.delete, modifiers: [])
                #endif
                .disabled(count == 0)
                .accessibilityLabel(Text(KakaL("删除一位", "Delete digit")))
                .accessibilityIdentifier("appLock.delete")
            }
        }
        // Number-pad positions are fixed even in a right-to-left interface.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func digit(_ value: Int) -> some View {
        Button { append(value) } label: {
            Text(verbatim: String(value))
                .font(.system(size: diameter * 0.42, weight: .medium, design: .rounded))
                .frame(width: diameter, height: diameter)
                .foregroundColor(.white)
                .background {
                    Circle().fill(LinearGradient(
                        colors: opaque ? [Color(white: 0.21), Color(white: 0.16)] :
                            [.white.opacity(0.15), .white.opacity(0.065)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.08)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 0.9)
                }
                .contentShape(Circle())
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.9))
        .keyboardShortcut(KeyEquivalent(Character(String(value))), modifiers: [])
        .accessibilityIdentifier("appLock.digit.\(value)")
    }
}
