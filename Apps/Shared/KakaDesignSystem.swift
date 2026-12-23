import SwiftUI
#if os(macOS)
import AppKit
import Combine
#endif

/// Keys also identify the English source in the shared string catalog.
func KakaL(_ chinese: String, _ english: String) -> String {
    let fallback = Bundle.main.preferredLocalizations.first == "zh-Hans" ? chinese : english
    return Bundle.main.localizedString(forKey: english, value: fallback, table: nil)
}

/// Each scene inherits the system appearance until the user makes a choice.
/// AppStorage propagates that choice to other windows and presented sheets.
enum KakaAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "PassLock.v3.appearance"
    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
    var title: String {
        switch self {
        case .system: return KakaL("跟随系统", "System default")
        case .light: return KakaL("浅色模式", "Light mode")
        case .dark: return KakaL("深色模式", "Dark mode")
        }
    }
}

#if os(macOS)
// AppKit-backed split columns can retain the old color scheme during a window
// transition. Carry the requested scheme independently across those boundaries.
private struct KakaWindowSchemeKey: EnvironmentKey {
    static let defaultValue: ColorScheme = .light
}

extension EnvironmentValues {
    var kakaWindowScheme: ColorScheme {
        get { self[KakaWindowSchemeKey.self] }
        set { self[KakaWindowSchemeKey.self] = newValue }
    }
}
#endif

private struct KakaAppearancePreference: ViewModifier {
    let overrideMode: KakaAppearance?
    @AppStorage(KakaAppearance.key) private var mode: KakaAppearance = .system

    #if os(macOS)
    @State private var systemScheme: ColorScheme?

    private func scheme(for appearance: NSAppearance) -> ColorScheme {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
    }
    #endif

    func body(content: Content) -> some View {
        #if os(macOS)
        // The previous window may still be dark when the split view is created.
        // Resolve System from the app so the new content never inherits that override.
        let resolved = (overrideMode ?? mode).scheme ?? systemScheme ?? scheme(for: NSApp.effectiveAppearance)
        content.environment(\.kakaWindowScheme, resolved)
            .preferredColorScheme(resolved)
            .onReceive(NSApp.publisher(for: \.effectiveAppearance).map(scheme(for:)).removeDuplicates()) {
                if systemScheme != $0 { systemScheme = $0 }
            }
        #else
        content.preferredColorScheme((overrideMode ?? mode).scheme)
        #endif
    }
}

extension View {
    func kakaAppearance(_ overrideMode: KakaAppearance? = nil) -> some View {
        modifier(KakaAppearancePreference(overrideMode: overrideMode))
    }
}

/// Semantic assets resolve against the host window, including system appearance changes.
struct KakaTheme {
    static let primary = Color("TextPrimary")
    static let secondary = Color("TextSecondary")
    static let muted = Color("TextMuted")
    static let base = Color("Canvas")
    static let surface = Color("Surface")
    static let subtle = Color("Inset")
    static let line = Color("AccentColor").opacity(0.13)
    static let red = Color.red
    // The two fixed dark surfaces use the original Glacier accent.
    static let glacier = Color(red: 0.40, green: 0.898, blue: 0.875)
    let accent = Color("AccentColor")
    let onAccent = Color("OnAccent")
    var action: Color { accent }
}

struct KakaBackdrop: View {
    let theme: KakaTheme
    var body: some View {
        KakaTheme.base.ignoresSafeArea().accessibilityHidden(true)
    }
}

struct KakaMark: View {
    let size: CGFloat
    var body: some View {
        Image("BrandMark").resizable().frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.235, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
                .strokeBorder(KakaTheme.line, lineWidth: 0.8))
            .accessibilityHidden(true)
    }
}

private struct KakaSurface: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background(shape.fill(KakaTheme.surface))
            .overlay(shape.strokeBorder(KakaTheme.line, lineWidth: 0.75).allowsHitTesting(false))
    }
}

extension View {
    func kakaSurface(_ radius: CGFloat = 16) -> some View { modifier(KakaSurface(radius: radius)) }
}

struct KakaPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading).kakaSurface()
    }
}
struct KakaSection<Content: View>: View {
    let title: String
    let content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                .padding(.horizontal, 6).accessibilityAddTraits(.isHeader)
            KakaPanel(content: content)
        }
    }
}

struct KakaDivider: View {
    var body: some View {
        Rectangle().fill(KakaTheme.line).frame(height: 0.65).padding(.horizontal, 16)
    }
}

struct KakaGlyph: View {
    let symbol: String
    let color: Color
    let size: CGFloat
    init(_ symbol: String, color: Color, size: CGFloat = 36) {
        self.symbol = symbol
        self.color = color
        self.size = size
    }
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.5, weight: .medium))
            .foregroundColor(color).frame(width: size, height: size)
            .background(KakaTheme.subtle, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Keep focus, keyboard activation, scrolling and cancellation with SwiftUI's Button.
struct KakaPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    var pressedScale: CGFloat = 0.975

    func makeBody(configuration: Configuration) -> some View {
        let pressed = enabled && configuration.isPressed
        return configuration.label
            .scaleEffect(pressed && !reduceMotion ? pressedScale : 1)
            .opacity(enabled ? (pressed ? 0.72 : 1) : 0.50)
            .animation(reduceMotion ? nil : (pressed ? .easeOut(duration: 0.09)
                                                   : .spring(response: 0.25, dampingFraction: 0.79)),
                       value: pressed)
    }
}

struct KakaRow: View {
    let title: String
    let icon: String
    let color: Color
    let value: String
    let detail: String
    let chevron: Bool
    let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicType
    init(_ title: String, icon: String, color: Color, value: String = "", detail: String = "",
         chevron: Bool = true, action: (() -> Void)? = nil) {
        self.title = title
        self.icon = icon
        self.color = color
        self.value = value
        self.detail = detail
        self.chevron = chevron
        self.action = action
    }
    var body: some View {
        if let action = action {
            Button(action: action) { label }.buttonStyle(KakaPressStyle(pressedScale: 0.99))
        } else { label }
    }
    private var label: some View {
        HStack(spacing: 12) {
            KakaGlyph(icon, color: color, size: 31)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium))
                if !detail.isEmpty { Text(detail).font(.subheadline).foregroundColor(KakaTheme.secondary) }
                if !value.isEmpty && dynamicType.isAccessibilitySize { Text(value).foregroundColor(KakaTheme.secondary) }
            }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !value.isEmpty && !dynamicType.isAccessibilitySize {
                Text(value).font(.subheadline).foregroundColor(KakaTheme.secondary)
                    .multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.8)
            }
            if chevron && action != nil {
                Image(systemName: "chevron.forward").font(.caption.weight(.bold))
                    .foregroundColor(KakaTheme.muted).accessibilityHidden(true)
            }
        }.padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 56).contentShape(Rectangle())
    }
}

struct KakaAction: View {
    @EnvironmentObject private var nav: KakaNavigator
    let title: String
    let icon: String
    let primary: Bool
    let action: () -> Void
    init(_ title: String, icon: String, primary: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.primary = primary
        self.action = action
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                if !icon.isEmpty { Image(systemName: icon) }
                Text(title).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.font(.body.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundColor(primary ? nav.theme.onAccent : nav.theme.accent)
                .background(primary ? nav.theme.accent : KakaTheme.surface, in: shape)
                .overlay(shape.strokeBorder(primary ? .clear : KakaTheme.line, lineWidth: 1))
                .contentShape(shape)
        }.buttonStyle(KakaPressStyle())
    }
}

struct KakaToggle: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.colorScheme) private var scheme
    private var track: Color {
        #if os(iOS)
        // UISwitch keeps a white thumb even when the surrounding controls invert.
        if scheme == .dark { return Color(white: 0.56) }
        #endif
        return nav.theme.accent
    }
    let title: String
    let icon: String
    let color: Color
    @Binding var isOn: Bool
    init(_ title: String, icon: String, color: Color, isOn: Binding<Bool>) {
        self.title = title
        self.icon = icon
        self.color = color
        _isOn = isOn
    }
    var body: some View {
        HStack(spacing: 12) {
            KakaGlyph(icon, color: color, size: 31)
            Text(title).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(track)
        }.accessibilityElement(children: .combine)
            .padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 56)
    }
}

struct KakaHint: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.footnote).foregroundColor(KakaTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 5)
    }
}

struct KakaCircleButton: View {
    let symbol: String
    let name: String
    let color: Color
    let action: () -> Void
    init(_ symbol: String, _ name: String, _ color: Color = KakaTheme.primary, action: @escaping () -> Void) {
        self.symbol = symbol
        self.name = name
        self.color = color
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundColor(color).frame(width: 38, height: 38)
                .background(Circle().fill(KakaTheme.subtle))
                .frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(KakaPressStyle(pressedScale: 0.91)).accessibilityLabel(Text(name)).help(name)
    }
}
