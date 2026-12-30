import SwiftUI
import PassLockKit
#if os(iOS)
import UIKit
#endif

// MARK: - Password generator

private extension KakaGeneratorHistory.Kind {
    var title: String {
        switch self {
        case .random: return KakaL("随机", "Random")
        case .memorable: return KakaL("易记", "Memorable")
        case .pin: return KakaL("数字 PIN", "PIN")
        }
    }
}

private struct KakaGeneratorOptions: Equatable {
    typealias Kind = KakaGeneratorHistory.Kind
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

struct KakaGenerator: View {
    @Environment(\.kakaSpacious) private var spacious
    @EnvironmentObject private var nav: KakaNavigator
    @ObservedObject private var lock = KakaLockSession.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title2) private var pointSize: CGFloat = 26
    @State private var options = KakaGeneratorOptions()
    @State private var password = ""
    @State private var recent: [KakaGeneratorHistory.Entry] = []
    @State private var revealed: UUID?
    @State private var revision = 0
    @State private var historyUnavailable = false
    @State private var rolls = 0

    private var inEditor: Bool { nav.previous == .editItem || nav.previous == .newItem }
    private var digits: Color { KakaTheme.rgb(scheme == .dark ? 0x62E5C4 : 0x007464) }
    private var symbols: Color { KakaTheme.rgb(scheme == .dark ? 0xFF98AB : 0xBA2956) }
    private var regenerate: String { KakaL("重新生成", "Regenerate") }

    var body: some View {
        GeometryReader { viewport in
            let margin: CGFloat = spacious ? 32 : 18
            let width = max(1, viewport.size.width - 2 * margin)
            let compact = viewport.size.height < (width < 500 ? 840 : 650)
            let artworkHeight = min(spacious ? 240 : 190, width * 0.57, max(110, viewport.size.height * (compact ? 0.18 : 0.24)))
            ScrollView {
                VStack(spacing: compact ? 14 : 22) {
                    VStack(spacing: compact ? 10 : 16) {
                        KakaDieArtwork(rolls: rolls)
                            .frame(maxWidth: spacious ? 440 : 350)
                            .frame(height: artworkHeight)
                        output(width: width)
                        actions
                    }
                    .padding(.bottom, compact ? 2 : 8)
                    rules(width: width)
                        #if os(macOS)
                        .tint(KakaTheme.tint)
                        #endif
                    recentPasswords
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, margin).padding(.top, compact ? 6 : 14).padding(.bottom, 22)
            }
        }
        .buttonStyle(.plain)
        .foregroundColor(KakaTheme.primary)
        .onAppear { if password.isEmpty { password = options.generate() } }
        .onChange(of: options) { password = $0.generate(); revealed = nil }
        .task(id: revision) {
            guard nav.page == .generator, lock.screen == .open else { return }
            do {
                let entries = try await KakaGeneratorHistory.shared.recent()
                guard !Task.isCancelled, nav.page == .generator, lock.screen == .open else { return }
                recent = entries
                historyUnavailable = false
            } catch {
                guard !Task.isCancelled else { return }
                recent = []
                historyUnavailable = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: KakaGeneratorHistory.changed)) { _ in
            revealed = nil
            revision += 1
        }
        .onChange(of: lock.hidden) { hidden in
            if hidden { revealed = nil } else { revision += 1 }
        }
        .onChange(of: lock.screen) { screen in
            if screen != .open { hideHistory() } else { revision += 1 }
        }
        .onChange(of: nav.page) { page in
            if page != .generator { hideHistory() } else { revision += 1 }
        }
        .onDisappear { hideHistory(); password = "" }
    }

    private func hideHistory() {
        revealed = nil
        recent = []
    }

    /// Layout breaks are separate views. Copy, VoiceOver and editor insertion all
    /// receive the original string, including its case, punctuation and separators.
    private func output(width: CGFloat) -> some View {
        let size = min(65, pointSize * (width > 600 ? 1.30 : 1.0) * (options.kind == .pin ? 1.22 : 1))
        let capacity = max(5, Int(width / (size * 0.64)))
        let count = max(1, Int(ceil(Double(password.count) / Double(capacity))))
        let perLine = max(1, Int(ceil(Double(password.count) / Double(count))))
        let stride = options.kind == .memorable ? max(5, (capacity / 5) * 5) : perLine
        let lines = Swift.stride(from: 0, to: password.count, by: stride).map {
            String(password.dropFirst($0).prefix(stride))
        }
        return VStack(spacing: 4) {
            ForEach(lines.indices, id: \.self) { index in
                Text(highlighted(lines[index]))
                    .font(.system(size: size, weight: .semibold, design: .monospaced))
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: size * 1.22)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: password).speechSpellsOutCharacters())
        .accessibilityIdentifier("generator.output")
        .privacySensitive()
    }

    private func highlighted(_ line: String) -> AttributedString {
        var result = AttributedString()
        for ch in line {
            var segment = AttributedString(String(ch))
            segment.foregroundColor = ch.isNumber ? digits : (ch.isLetter ? KakaTheme.primary : symbols)
            result.append(segment)
        }
        return result
    }

    private var applyTitle: String {
        inEditor ? KakaL("使用此密码", "Use this password") : KakaL("复制密码", "Copy password")
    }

    private func apply(_ value: String, kind: KakaGeneratorHistory.Kind) {
        guard !value.isEmpty, lock.screen == .open else { return }
        if inEditor {
            nav.generated = value
            nav.back()
        } else {
            guard KakaClipboard.copy(value) else {
                nav.toast(KakaL("复制失败", "Couldn’t copy"))
                return
            }
            nav.toast(KakaL("已复制", "Copied"))
        }
        // An editor insertion dismisses this page before the keychain write completes.
        Task { [nav] in
            do { try await KakaGeneratorHistory.shared.record(value, kind: kind) }
            catch { nav.toast(KakaAuthenticatorText.keychain) }
        }
    }

    private func clearHistory() {
        revealed = nil
        Task {
            do { try await KakaGeneratorHistory.shared.clear() }
            catch { nav.toast(KakaAuthenticatorText.keychain) }
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                apply(password, kind: options.kind)
            } label: {
                Label(applyTitle, systemImage: inEditor ? "checkmark" : "doc.on.doc.fill")
                    .font(.headline)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.85)
                    .multilineTextAlignment(.center)
                    .foregroundColor(KakaTheme.onBrand)
                    .padding(.vertical, 10).padding(.horizontal, 12)
                    .frame(minWidth: 130, maxWidth: .infinity, minHeight: 50)
                    .background(KakaTheme.brandGradient, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
                    .shadow(color: KakaTheme.selection.opacity(0.28), radius: 12, y: 5)
                    .contentShape(Capsule())
            }
            .buttonStyle(KakaPressStyle())
            .accessibilityIdentifier("generator.apply")
            .disabled(password.isEmpty)
            Button {
                password = options.generate()
                revealed = nil
                rolls += 1
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 21, weight: .semibold))
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(rolls) * 360))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.42), value: rolls)
                    .frame(width: 50, height: 50)
                    .foregroundColor(KakaTheme.tint)
                    .background(KakaTheme.tint.opacity(0.14), in: Circle())
                    .overlay(Circle().strokeBorder(KakaTheme.tint.opacity(0.24)))
                    .contentShape(Circle())
            }
            .accessibilityLabel(Text(regenerate)).help(regenerate)
            .accessibilityIdentifier("generator.refresh")
            .buttonStyle(KakaPressStyle(pressedScale: 0.9))
        }.frame(maxWidth: spacious ? 380 : 300)
    }

    private var recentPasswords: some View {
        KakaPanel {
            HStack(spacing: 12) {
                KakaGlyph("clock.arrow.circlepath", color: KakaTheme.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(KakaL("最近生成", "Recently generated"))
                        .font(.headline).accessibilityAddTraits(.isHeader)
                    Text(KakaL("仅将复制或使用过的密码保存在本机，最长保留一个月。",
                               "Only passwords you copy or use are kept on this device for up to one month."))
                        .font(.subheadline).foregroundColor(KakaTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !recent.isEmpty || historyUnavailable {
                    KakaCircleButton("trash", KakaL("清空记录", "Clear history"), KakaTheme.red) {
                        clearHistory()
                    }
                    .accessibilityIdentifier("generator.history.clear")
                }
            }
            .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 12)
            if historyUnavailable {
                KakaDivider()
                Text(KakaAuthenticatorText.keychain)
                    .font(.subheadline).foregroundColor(KakaTheme.secondary).padding(16)
            }
            ForEach(recent) { entry in
                KakaDivider()
                recentPassword(entry)
            }
        }
    }

    private func recentPassword(_ entry: KakaGeneratorHistory.Entry) -> some View {
        let visible = revealed == entry.id
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.kind.title + " · " + entry.usedAt.formatted(date: .abbreviated, time: .standard))
                    .font(.subheadline.monospacedDigit()).foregroundColor(KakaTheme.secondary)
                if visible {
                    Text(highlighted(entry.value))
                        .font(.system(.body, design: .monospaced).weight(.medium))
                        .environment(\.layoutDirection, .leftToRight)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Text(verbatim: entry.value).speechSpellsOutCharacters())
                        .privacySensitive()
                } else {
                    Text(verbatim: "••••••••••").tracking(2).accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
            KakaCircleButton(visible ? "eye.slash" : "eye", visible ? KakaL("隐藏", "Hide") : KakaL("显示", "Reveal")) {
                revealed = visible ? nil : entry.id
            }
            .accessibilityIdentifier("generator.history.reveal")
            KakaCircleButton(inEditor ? "checkmark" : "doc.on.doc", applyTitle) {
                apply(entry.value, kind: entry.kind)
            }
            .accessibilityIdentifier("generator.history.apply")
        }
        .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }

    private func needsMenu(width: CGFloat) -> Bool {
        if typeSize.isAccessibilitySize { return true }
        #if os(iOS)
        // The native segmented control divides its width equally. Allow both
        // sides of the longest localized title to clear the segment boundary.
        let font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let modes = KakaGeneratorOptions.Kind.allCases
        let available = width / CGFloat(modes.count) - 12
        return modes.contains { ($0.title as NSString).size(withAttributes: [.font: font]).width > available }
        #else
        return false
        #endif
    }

    @ViewBuilder private func typePicker(width: CGFloat) -> some View {
        let title = KakaL("密码类型", "Password type")
        let modes = KakaGeneratorOptions.Kind.allCases
        if needsMenu(width: width) {
            KakaMenuRow(identifier: "generator.mode", title: title, icon: "dice",
                        selection: $options.kind, options: modes, label: { $0.title })
            KakaDivider()
        } else {
            Picker(title, selection: $options.kind) {
                ForEach(modes, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .accessibilityIdentifier("generator.mode")
            #if os(macOS)
            .controlSize(.large)
            #endif
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16).padding(.top, 16)
        }
    }

    private func rules(width: CGFloat) -> some View {
        let label = options.kind == .memorable ? KakaL("音节组数", "Groups") : KakaL("长度", "Length")
        let index = options.kind.rawValue
        let length = Int(options.lengths[index])
        return KakaPanel {
            typePicker(width: width - 32)
            VStack(spacing: 6) {
                HStack {
                    Text(label).font(.headline)
                    Spacer()
                    Text(length.formatted()).font(.system(.title2, design: .rounded).bold().monospacedDigit())
                        .foregroundColor(KakaTheme.tint)
                }
                Slider(value: $options.lengths[index], in: options.range, step: 1) {
                    Text(label)
                }
                    .id(options.kind).labelsHidden().tint(KakaTheme.tint)
                    .accessibilityValue(length.formatted())
                    .accessibilityIdentifier("generator.length")
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 16)
            if options.kind == .random {
                KakaDivider()
                uppercaseToggle
                KakaDivider()
                digitToggle
                KakaDivider()
                symbolToggle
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

    private var uppercaseToggle: some View {
        KakaToggle(KakaL("大写字母", "Uppercase letters"), icon: "capslock.fill",
                   color: KakaTheme.tint, isOn: $options.uppercase)
    }

    private var digitToggle: some View {
        KakaToggle(KakaL("数字", "Numbers"), icon: "number", color: digits, isOn: $options.digits)
    }

    private var symbolToggle: some View {
        KakaToggle(KakaL("特殊符号", "Symbols"), icon: "asterisk", color: symbols, isOn: $options.symbols)
    }
}
