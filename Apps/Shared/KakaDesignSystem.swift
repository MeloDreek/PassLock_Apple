import SwiftUI

/// Keys also identify the English source in the shared string catalog.
func KakaL(_ chinese: String, _ english: String) -> String {
    let fallback = Bundle.main.preferredLocalizations.first == "zh-Hans" ? chinese : english
    return Bundle.main.localizedString(forKey: english, value: fallback, table: nil)
}

private extension Color {
    init(_ hex: Int) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255,
                  green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum KakaTheme: String, CaseIterable, Identifiable {
    case aurora, iris, rose, gold, jade, apricot, ocean, citrus, silver

    // The brand mark stays fixed. Change this one value to retint every scene.
    static let defaultTheme: Self = .aurora
    var id: String { rawValue }
    var name: String {
        switch self {
        case .aurora: return KakaL("冰川青", "Glacier")
        case .gold: return KakaL("钛黑金", "Titanium gold")
        case .jade: return KakaL("松石绿", "Jade")
        case .iris: return KakaL("黑莓紫", "Blackberry")
        case .rose: return KakaL("酒红", "Merlot")
        case .ocean: return KakaL("深海蓝", "Ocean")
        case .citrus: return KakaL("青柠绿", "Lime")
        case .silver: return KakaL("月光银", "Moonlight")
        case .apricot: return KakaL("琥珀橙", "Amber")
        }
    }

    private var colors: (accent: Int, start: Int, end: Int, glow: Int) {
        switch self {
        case .aurora: return (0x66E5DF, 0x46CFDC, 0x8BE8C3, 0x008B9B)
        case .gold: return (0xF3CB80, 0xE1AA55, 0xFFE1A0, 0xB87C2E)
        case .jade: return (0x71E4C6, 0x40CDA9, 0x97EBC9, 0x107D67)
        case .iris: return (0xCEB1FF, 0xB598FA, 0xE5BFFF, 0x8241BD)
        case .rose: return (0xFFA9B5, 0xFB8998, 0xFFC9BC, 0x9F234C)
        case .ocean: return (0x82BDFF, 0x619FFB, 0x86DBFF, 0x195CC6)
        case .citrus: return (0xCAEE81, 0x9CDF74, 0xEBF891, 0x5D8D23)
        case .silver: return (0xE3E8F4, 0xA8B5CF, 0xF6F9FF, 0x77839E)
        case .apricot: return (0xFFB476, 0xFA955D, 0xFFCF88, 0xBC591F)
        }
    }
    var accent: Color { Color(colors.accent) }
    var glow: Color { Color(colors.glow) }
    var onAccent: Color { self == .aurora ? Color(0x06232A) : Color(0x201B15) }
    var action: LinearGradient {
        LinearGradient(colors: [Color(colors.start), Color(colors.end)], startPoint: .leading, endPoint: .trailing)
    }

    static let primary = Color(0xFAF9F7)
    static let secondary = Color(0xC3C1C4)
    static let muted = Color(0xABA9AF)
    static let base = Color(0x0E0F13)
    static let line = Color.white.opacity(0.105)
    static let mint = Color(0x5AE1BC)
    static let blue = Color(0x77C1FC)
    static let amber = Color(0xFFB275)
    static let red = Color(0xFF8984)
}

struct KakaBackdrop: View {
    let theme: KakaTheme
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(0x24242A), Color(0x17171C), KakaTheme.base],
                           startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [theme.glow.opacity(0.13), .clear],
                           startPoint: .top, endPoint: .center)
            RadialGradient(colors: [theme.glow.opacity(0.27), .clear],
                           center: UnitPoint(x: 0.88, y: -0.07), startRadius: 0, endRadius: 470)
            RadialGradient(colors: [theme.glow.opacity(0.065), .clear],
                           center: UnitPoint(x: 0.0, y: 0.48), startRadius: 0, endRadius: 410)
        }.ignoresSafeArea().accessibilityHidden(true)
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

struct KakaGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    let radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content.background {
            if opaque { shape.fill(Color(0x29292E)) }
            else {
                shape.fill(LinearGradient(colors: [.white.opacity(0.083), .white.opacity(0.033)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }.overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.19), .white.opacity(0.052)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            .allowsHitTesting(false))
    }
}
extension View {
    func kakaGlass(_ radius: CGFloat = 22) -> some View { modifier(KakaGlass(radius: radius)) }
}

struct KakaPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading).kakaGlass()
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
            .background(color.opacity(0.126), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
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
            .brightness(pressed ? -0.12 : 0)
            .opacity(enabled ? 1 : 0.58)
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
        Button(action: action) {
            HStack(spacing: 8) {
                if !icon.isEmpty { Image(systemName: icon) }
                Text(title).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.font(.body.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundColor(primary ? nav.theme.onAccent : nav.theme.accent)
                .background {
                    if primary { Capsule().fill(nav.theme.action) }
                    else { Capsule().fill(nav.theme.accent.opacity(0.10)) }
                }
                .overlay(Capsule().strokeBorder(nav.theme.accent.opacity(0.32), lineWidth: 1))
                .contentShape(Capsule())
        }.buttonStyle(KakaPressStyle())
    }
}

struct KakaToggle: View {
    @EnvironmentObject private var nav: KakaNavigator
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
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(nav.theme.accent)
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
                .background(Circle().fill(color.opacity(0.09)))
                .overlay(Circle().strokeBorder(color.opacity(0.15), lineWidth: 1))
                .frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(KakaPressStyle(pressedScale: 0.91)).accessibilityLabel(Text(name)).help(name)
    }
}
