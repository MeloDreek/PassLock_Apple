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

/// Start in dark mode until the user explicitly selects an appearance.
/// AppStorage propagates that choice to other windows and presented sheets.
enum KakaAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "PassLock.v3.appearance"
    static let defaultMode: Self = .dark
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
    static let defaultValue: ColorScheme = .dark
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
    @AppStorage(KakaAppearance.key) private var mode: KakaAppearance = .defaultMode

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
    static func rgb(_ value: Int) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 255) / 255,
              green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    static let primary = Color("TextPrimary")
    static let secondary = Color("TextSecondary")
    static let muted = Color("TextMuted")
    static let base = Color("Canvas")
    static let surface = Color("Surface")
    static let subtle = Color("Inset")
    static let line = primary.opacity(0.115)
    static let red = Color.red
    // Use the adaptive accent for icons and selection. Decorative gradients use a deeper stop.
    static let tint = Color("AccentColor")
    static let selection = rgb(0x6942ED)
    static let onBrand = Color("OnAccent")
    static let brandGradient = LinearGradient(colors: [rgb(0x6832F8), rgb(0x8944ED)],
                                              startPoint: .leading, endPoint: .trailing)
    let accent = Self.tint
}

struct KakaBackdrop: View {
    var column = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            KakaTheme.base
            #if os(macOS)
            if column {
                // The middle pane picks up only the faint edge of the light from the right.
                LinearGradient(colors: [KakaTheme.tint.opacity(dark ? 0.055 : 0.025), .clear],
                               startPoint: .top, endPoint: .bottom)
            } else {
                LinearGradient(colors: [dark ? KakaTheme.rgb(0x21184D) : KakaTheme.tint.opacity(0.075), .clear],
                               startPoint: .topTrailing, endPoint: UnitPoint(x: 0.40, y: 0.66))
            }
            #else
            LinearGradient(colors: dark
                           ? [KakaTheme.rgb(0x21194A), KakaTheme.rgb(0x181433), KakaTheme.base]
                           : [KakaTheme.tint.opacity(0.055), .clear, .clear],
                           startPoint: .top, endPoint: UnitPoint(x: 0.49, y: 0.80))
            #endif
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let translucent = scheme == .dark && !opaque && contrast == .standard
        let edge = contrast == .increased ? KakaTheme.primary.opacity(0.35) : KakaTheme.line
        return content.background {
            if translucent {
                shape.fill(LinearGradient(colors: [.white.opacity(0.073), .white.opacity(0.05)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                shape.fill(KakaTheme.surface)
            }
        }
        .overlay(shape.strokeBorder(edge, lineWidth: 0.9).allowsHitTesting(false))
    }
}

extension View {
    func kakaSurface(_ radius: CGFloat = 16) -> some View { modifier(KakaSurface(radius: radius)) }

    @ViewBuilder func kakaInsetGroupedList() -> some View {
        #if os(iOS)
        let list = listStyle(.insetGrouped)
        #else
        let list = listStyle(.inset)
        #endif
        if #available(iOS 16, macOS 13, *) {
            list.scrollContentBackground(.hidden)
        } else {
            list
        }
    }

    @ViewBuilder func kakaGroupedRow(first: Bool = true, last: Bool = true) -> some View {
        #if os(macOS)
        // InsetListStyle on Mac paints a custom background edge to edge.
        let inset = listRowBackground(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(KakaTheme.surface)
                .padding(.top, first ? 0 : -14)
                .padding(.bottom, last ? 0 : -14)
                .clipped()
                .padding(.horizontal, 16)
        )
        if #available(macOS 13, *) {
            inset.listRowSeparator(first ? .hidden : .automatic, edges: .top)
                .listRowSeparator(last ? .hidden : .automatic, edges: .bottom)
        } else {
            inset
        }
        #else
        listRowBackground(KakaTheme.surface)
        #endif
    }

    @ViewBuilder func kakaPlainListRow() -> some View {
        if #available(macOS 13, *) {
            listRowBackground(Color.clear).listRowSeparator(.hidden)
        } else {
            listRowBackground(Color.clear)
        }
    }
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
            Text(title).font(.headline).foregroundColor(KakaTheme.primary)
                .padding(.horizontal, 2).accessibilityAddTraits(.isHeader)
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
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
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

struct KakaRow<Leading: View>: View {
    let title: String
    let leading: Leading
    let value: String
    let detail: String
    let indicator: String?
    let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicType
    init(_ title: String, icon: String, color: Color, value: String = "", detail: String = "",
         indicator: String? = nil, action: (() -> Void)? = nil) where Leading == KakaGlyph {
        self.init(title, leading: KakaGlyph(icon, color: color, size: 31), value: value,
                  detail: detail, indicator: indicator, action: action)
    }

    init(_ title: String, leading: Leading, value: String = "", detail: String = "",
         indicator: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.leading = leading
        self.value = value
        self.detail = detail
        self.indicator = indicator ?? (action == nil ? nil : "chevron.forward")
        self.action = action
    }
    var body: some View {
        let label = content.padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 56).contentShape(Rectangle())
        if let action = action {
            Button(action: action) { label }.buttonStyle(KakaPressStyle(pressedScale: 0.99))
        } else { label }
    }
    @ViewBuilder func listRow(first: Bool = false, last: Bool = false) -> some View {
        let row = Button(action: { action?() }) {
            content.foregroundColor(KakaTheme.primary)
                #if os(macOS)
                .padding(8)
                #endif
                .contentShape(Rectangle())
        }
        row.kakaGroupedRow(first: first, last: last)
    }
    private var content: some View {
        HStack(spacing: 12) {
            leading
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
            if let indicator = indicator {
                Image(systemName: indicator).font(.caption.weight(.bold))
                    .foregroundColor(KakaTheme.muted).accessibilityHidden(true)
            }
        }
    }
}

/// A single menu hit target, including the icon, title and space before the value.
struct KakaMenuRow<Value: Hashable>: View {
    let identifier: String
    let title: String
    let icon: String
    var detail: String = ""
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        let value = options.contains(selection) ? label(selection) : ""
        let row = KakaRow(title, icon: icon, color: nav.theme.accent, value: value,
                          detail: detail, indicator: "chevron.up.chevron.down")
            .foregroundColor(KakaTheme.primary)
        #if os(macOS)
        // A macOS Menu reduces its label to a single control line. Let the row
        // determine the size and give the native pop-up the entire hit area.
        row.accessibilityHidden(true).overlay {
            KakaMenuPopUp(identifier: identifier, title: title, detail: detail,
                          items: options.map(label), selectedIndex: options.firstIndex(of: selection)) { index in
                if options.indices.contains(index) { selection = options[index] }
            }
        }
        #else
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(verbatim: label(option)).tag(option)
                }
            }
        } label: { row }
        .menuIndicator(.hidden)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
        .accessibilityIdentifier(identifier)
        #endif
    }
}

#if os(macOS)
struct KakaMenuPopUp: NSViewRepresentable {
    let identifier: String
    let title: String
    let detail: String
    let items: [String]
    let selectedIndex: Int?
    let choose: (Int) -> Void

    final class KakaButton: NSPopUpButton {
        var choose: ((Int) -> Void)?

        override var intrinsicContentSize: NSSize {
            NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
        }

        @objc func didChoose() { choose?(indexOfSelectedItem) }
    }

    func makeNSView(context: Context) -> KakaButton {
        let button = KakaButton(frame: .zero, pullsDown: false)
        button.isTransparent = true
        button.target = button
        button.action = #selector(KakaButton.didChoose)
        return button
    }

    func updateNSView(_ button: KakaButton, context: Context) {
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityIdentifier(identifier)
        button.setAccessibilityLabel(title)
        button.setAccessibilityHelp(detail.isEmpty ? nil : detail)
        if button.itemTitles != items {
            button.removeAllItems()
            button.addItems(withTitles: items)
        }
        button.selectItem(at: selectedIndex ?? -1)
        button.choose = choose
    }
}
#endif

struct KakaAction: View {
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
                .foregroundColor(primary ? KakaTheme.onBrand : KakaTheme.tint)
                .background {
                    if primary { shape.fill(KakaTheme.brandGradient) }
                    else { shape.fill(KakaTheme.subtle) }
                }
                .overlay(shape.strokeBorder(primary ? .white.opacity(0.18) : KakaTheme.line, lineWidth: 1))
                .contentShape(shape)
        }.buttonStyle(KakaPressStyle())
    }
}

struct KakaToggle: View {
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
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(KakaTheme.tint)
        }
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
    init(_ symbol: String, _ name: String, _ color: Color = KakaTheme.tint, action: @escaping () -> Void) {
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
