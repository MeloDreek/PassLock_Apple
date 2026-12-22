import SwiftUI
import PassLockKit

struct KakaVaultNameForm: View {
    @EnvironmentObject private var nav: KakaNavigator
    var editing = false
    @State private var raw = ""
    @State private var pinned = false
    @State private var saveError: String?
    @FocusState private var typing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if os(macOS)
    private let compact = true
    #else
    private let compact = false
    #endif

    private var suggestions: [(String, String)] {
        [(KakaL("个人", "Personal"), "person.fill"),
         (KakaL("家庭", "Family"), "house.fill"),
         (KakaL("工作", "Work"), "briefcase.fill"),
         (KakaL("旅行", "Travel"), "airplane"),
         (KakaL("学习", "Study"), "book.fill"),
         (KakaL("财务", "Finance"), "creditcard.fill")]
    }

    private var clean: String { raw.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validation: String? {
        guard !clean.isEmpty else { return nil }
        do { _ = try nav.library.validated(raw, editing: editing ? nav.editingVault : nil) }
        catch { return KakaVaultLibrary.explanation(error) }
        return nil
    }
    private var valid: Bool { !clean.isEmpty && validation == nil }
    private var accent: Color { nav.theme.accent }
    private var feedback: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.2) }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 10).frame(maxHeight: 80)
            KakaSafeIllustration(theme: nav.theme, ready: valid)
                .frame(height: compact ? (editing ? 94 : 118) : (editing ? 144 : 184))
            Text(editing ? KakaL("修改保险库名称", "Rename your vault") :
                    KakaL("给保险库取个名字", "Name your vault"))
                .font(.system(.title, design: .rounded).bold())
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, compact ? 13 : 21)
            nameField.padding(.top, compact ? 16 : 24)
            feedbackLine.padding(.vertical, compact ? 3 : 8)
            let count = typeSize.isAccessibilitySize ? 1 : (typeSize >= .xLarge ? 2 : 3)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: count), spacing: 10) {
                ForEach(suggestions.indices, id: \.self) { i in suggestion(i) }
            }
            if editing {
                KakaToggle(KakaL("置顶保险库", "Pin vault"), icon: "pin.fill", color: accent,
                           isOn: $pinned).kakaGlass(16).padding(.top, compact ? 13 : 22)
            }
            Spacer(minLength: compact ? 18 : 34).frame(maxHeight: 82)
            KakaAction(editing ? KakaL("保存", "Save") : KakaL("创建保险库", "Create vault"),
                       icon: "") { save() }
                .disabled(!valid).accessibilityIdentifier("vault.save")
                .shadow(color: nav.theme.glow.opacity(valid ? 0.33 : 0), radius: 16, y: 6)
                .animation(feedback, value: valid)
                #if os(macOS)
                .keyboardShortcut(.defaultAction)
                #endif
            if nav.requiresName {
                Button { nav.chooseVaultFile() } label: {
                    Label(KakaL("打开已有保险库", "Open existing vault"), systemImage: "folder")
                        .frame(minHeight: 44)
                }.foregroundColor(accent).padding(.top, 6)
            }
        }
        .frame(maxWidth: 410)
        .frame(maxWidth: .infinity)
        .onAppear {
            if editing {
                raw = nav.editingVault
                pinned = nav.library.pinned == nav.editingVault
            }
        }
        .onChange(of: raw) { _ in saveError = nil }
    }

    private var nameField: some View {
        let hasError = validation != nil || saveError != nil
        let outline = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return TextField(KakaL("保险库名称", "Vault name"), text: $raw)
            .focused($typing).textFieldStyle(.plain).disableAutocorrection(true)
            .onSubmit(save).accessibilityIdentifier("vault.name")
            #if os(iOS)
            .submitLabel(.done).textInputAutocapitalization(.never)
            #endif
            .font(.system(.title3, design: .rounded).weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 15).padding(.vertical, 12)
            .frame(minHeight: compact ? 48 : 62)
            .background(outline.fill(.black.opacity(0.22)))
            .overlay(outline.strokeBorder(hasError ? KakaTheme.red : accent.opacity(typing ? 1 : 0.43),
                                          lineWidth: typing ? 1.7 : 1)
                .animation(feedback, value: hasError)
                .animation(feedback, value: typing)
                .allowsHitTesting(false))
            .contentShape(outline).onTapGesture { typing = true }
    }

    private var feedbackLine: some View {
        let issue = validation ?? saveError
        return Group {
            if let issue = issue {
                Label(issue, systemImage: "exclamationmark.circle.fill")
                    .foregroundColor(KakaTheme.red).fixedSize(horizontal: false, vertical: true)
            } else if let name = try? KakaVaultStore.displayName(raw) {
                Label {
                    Text(verbatim: name + ".passlock").lineLimit(1).truncationMode(.middle)
                } icon: { Image(systemName: "doc") }
                .foregroundColor(KakaTheme.secondary)
            } else {
                Text(KakaL("推荐名称", "Suggested names")).foregroundColor(KakaTheme.secondary)
            }
        }
        .font(.subheadline).multilineTextAlignment(.center)
        .frame(minHeight: 30).animation(feedback, value: issue)
    }

    private func suggestion(_ index: Int) -> some View {
        let (name, icon) = suggestions[index]
        let selected = clean == name
        return Button {
            raw = name
            typing = false
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark" : icon)
                    .font(.subheadline.weight(.semibold)).foregroundColor(selected ? nav.theme.onAccent : accent)
                    .accessibilityHidden(true)
                Text(name).font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(selected ? nav.theme.onAccent : KakaTheme.primary)
            .padding(.horizontal, 7).padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: compact ? 36 : 44)
            .background(Capsule().fill(selected ? accent : .white.opacity(0.073)))
            .contentShape(Capsule())
            .animation(feedback, value: selected)
        }
        .buttonStyle(KakaPressStyle()).accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("vault.suggestion.\(index)")
    }

    private func save() {
        guard valid else { return }
        do { try nav.saveVault(raw, editing: editing, pinned: pinned) }
        catch { saveError = KakaVaultLibrary.explanation(error) }
    }
}

/// The combination dial responds to a valid name. No password or document is read here.
private struct KakaSafeIllustration: View {
    let theme: KakaTheme
    let ready: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 270, proxy.size.height / 184)
            ZStack {
                Circle().fill(theme.glow.opacity(0.38)).frame(width: 180, height: 180).blur(radius: 38)
                ForEach([208, 248], id: \.self) { width in
                    Circle().stroke(theme.accent.opacity(0.12), lineWidth: 0.8)
                        .frame(width: CGFloat(width), height: CGFloat(width))
                }
                cabinet
                    .rotation3DEffect(.degrees(-14), axis: (x: 0, y: 1, z: 0), perspective: 0.46)
                    .rotationEffect(.degrees(-5))
                    .shadow(color: .black.opacity(0.34), radius: 14, y: 13)
                Image(systemName: "sparkles").font(.system(size: 26)).offset(x: 101, y: -66)
                Image(systemName: "sparkle").font(.system(size: 15)).offset(x: -111, y: 38)
            }
            .foregroundColor(theme.accent)
            .frame(width: 270, height: 184)
            .scaleEffect(scale)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            .onAppear { appeared = true }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }

    private var cabinet: some View {
        let outline = RoundedRectangle(cornerRadius: 32, style: .continuous)
        let door = RoundedRectangle(cornerRadius: 23, style: .continuous)
        let rim = LinearGradient(colors: [.white, theme.accent, theme.glow, theme.accent],
                                 startPoint: .topLeading, endPoint: .bottomTrailing)
        return ZStack {
            outline.fill(theme.glow).brightness(-0.16).offset(x: 7, y: 5)
            outline.fill(rim).overlay(outline.strokeBorder(.white.opacity(0.55), lineWidth: 1))
            door.fill(KakaTheme.base).padding(10)
            door.fill(LinearGradient(colors: [theme.glow.opacity(0.6), theme.accent.opacity(0.09)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(door.strokeBorder(theme.accent.opacity(0.45), lineWidth: 1)).padding(14)
            ForEach([-29, 29], id: \.self) { y in
                RoundedRectangle(cornerRadius: 5).fill(rim).frame(width: 14, height: 31)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 3).offset(x: -70, y: CGFloat(y))
            }
            dial
        }.frame(width: 166, height: 150)
    }

    private var dial: some View {
        ZStack {
            Circle().fill(KakaTheme.base).shadow(color: .black.opacity(0.5), radius: 6, y: 4)
            Circle().strokeBorder(theme.accent.opacity(0.6), lineWidth: 1)
            ForEach(0..<36, id: \.self) { step in
                let major = step.isMultiple(of: 3)
                Capsule().fill(major ? .white : theme.accent.opacity(0.5))
                    .frame(width: major ? 2.1 : 1.2, height: major ? 7 : 3)
                    .offset(y: major ? -39 : -41)
                    .rotationEffect(.degrees(Double(step) * 10))
            }
            Circle().fill(AngularGradient(colors: [.white, theme.glow, theme.accent, .white, theme.glow, .white],
                                           center: .center)).padding(14)
            Circle().fill(theme.onAccent).padding(18)
            ForEach(0..<3, id: \.self) { spoke in
                Capsule().fill(theme.action).frame(width: 11, height: 26)
                    .offset(y: -13).rotationEffect(.degrees(Double(spoke) * 120))
            }
            Circle().fill(theme.accent).frame(width: 18, height: 18)
                .overlay(Circle().fill(.white.opacity(0.8)).padding(4))
        }
        .frame(width: 94, height: 94)
        .rotationEffect(.degrees(reduceMotion ? 0 : (appeared ? (ready ? 118 : 22) : -68)))
        .animation(reduceMotion ? nil : .spring(response: 0.58, dampingFraction: 0.78), value: appeared)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.77), value: ready)
    }
}
