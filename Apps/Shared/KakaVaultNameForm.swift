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

    private var saveLabel: String {
        if editing { return KakaL("保存", "Save") }
        #if os(macOS)
        return KakaL("选择保存位置…", "Choose Save Location…")
        #else
        return KakaL("创建保险库", "Create vault")
        #endif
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
            KakaSafeIllustration(ready: valid)
                .frame(height: compact ? (editing ? 108 : 138) : (editing ? 158 : 208))
            Text(editing ? KakaL("修改保险库名称", "Rename your vault") :
                    KakaL("给保险库取个名字", "Name your vault"))
                .font(.title.bold())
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
                           isOn: $pinned).kakaSurface(16).padding(.top, compact ? 13 : 22)
            }
            Spacer(minLength: compact ? 18 : 34).frame(maxHeight: 82)
            KakaAction(saveLabel,
                       icon: "") { save() }
                .disabled(!valid).accessibilityIdentifier("vault.save")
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
        .onChange(of: raw) { value in
            saveError = nil
            // Keep the field editable while accepting a complete, pasted filename.
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased().hasSuffix(KakaVaultStore.suffix),
               let base = try? KakaVaultStore.displayName(trimmed) {
                raw = base
            }
        }
    }

    private var nameField: some View {
        let hasError = validation != nil || saveError != nil
        let outline = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return HStack(spacing: 10) {
            TextField(KakaL("保险库名称", "Vault name"), text: $raw)
                .focused($typing).textFieldStyle(.plain).disableAutocorrection(true)
                .onSubmit(save).accessibilityIdentifier("vault.name")
                #if os(iOS)
                .submitLabel(.done).textInputAutocapitalization(.never)
                #endif
                .font(.title3.weight(.medium))
                .frame(maxWidth: .infinity)
            Text(verbatim: KakaVaultStore.suffix)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(KakaTheme.secondary)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .fixedSize()
                .accessibilityIdentifier("vault.suffix")
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 15).padding(.vertical, 12)
        .frame(minHeight: compact ? 48 : 62)
        .background(outline.fill(KakaTheme.surface))
        .overlay(outline.strokeBorder(hasError ? KakaTheme.red : accent.opacity(typing ? 1 : 0.28),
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
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            raw = name
            typing = false
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark" : icon)
                    .font(.subheadline.weight(.semibold)).foregroundColor(selected ? KakaTheme.onBrand : accent)
                    .accessibilityHidden(true)
                Text(name).font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(selected ? KakaTheme.onBrand : KakaTheme.primary)
            .padding(.horizontal, 7).padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: compact ? 36 : 44)
            .background(shape.fill(selected ? KakaTheme.selection : KakaTheme.surface))
            .overlay(shape.strokeBorder(KakaTheme.line))
            .contentShape(shape)
            .animation(feedback, value: selected)
        }
        .buttonStyle(KakaPressStyle()).accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("vault.suggestion.\(index)")
    }

    @MainActor private func save() {
        guard valid else { return }
        do { try nav.saveVault(raw, editing: editing, pinned: pinned) }
        catch CocoaError.userCancelled { return }
        catch { saveError = KakaVaultLibrary.explanation(error) }
    }
}

/// The same steel safe represents a vault in the name form and the switcher.
struct KakaSafeIllustration: View {
    var ready = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        Image("SteelVault")
            .resizable().interpolation(.high).scaledToFit()
            .shadow(color: .black.opacity(scheme == .dark ? 0.46 : 0.18), radius: 10, y: 8)
            .background(Circle().fill(KakaTheme.selection.opacity(ready ? 0.25 : 0.12)).blur(radius: 24))
            .scaleEffect(appeared || reduceMotion ? 1 : 0.93)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: appeared)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: ready)
            .onAppear { appeared = true }
            .accessibilityHidden(true)
    }
}
