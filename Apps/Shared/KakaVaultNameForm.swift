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
    private var feedback: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.18) }

    var body: some View {
        VStack(spacing: 23) {
            VStack(spacing: 9) {
                symbol
                Text(editing ? KakaL("修改保险库名称", "Rename your vault") :
                        KakaL("给保险库取个名字", "Name your vault"))
                    .font(.system(.title, design: .rounded).bold()).accessibilityAddTraits(.isHeader)
                Text(KakaL("名称也是本机文件名，之后可以更改。", "This is also the local filename. You can change it later."))
                    .font(.subheadline).foregroundColor(KakaTheme.secondary)
            }.multilineTextAlignment(.center)
            nameField
            VStack(alignment: .leading, spacing: 10) {
                suggestionHeader
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9),
                                          count: typeSize.isAccessibilitySize ? 2 : 3), spacing: 10) {
                    ForEach(suggestions.indices, id: \.self) { i in suggestion(i) }
                }
            }
            if editing {
                KakaToggle(KakaL("置顶保险库", "Pin vault"), icon: "pin.fill", color: accent,
                           isOn: $pinned).kakaGlass(16)
            }
            VStack(spacing: 10) {
                KakaAction(editing ? KakaL("保存", "Save") : KakaL("创建保险库", "Create vault"),
                           icon: editing ? "checkmark" : "plus", primary: valid) { save() }
                    .disabled(!valid).accessibilityIdentifier("vault.save")
                    .animation(feedback, value: valid)
                    #if os(macOS)
                    .keyboardShortcut(.defaultAction)
                    #endif
                if nav.requiresName {
                    Button { nav.chooseVaultFile() } label: {
                        Label(KakaL("打开已有保险库", "Open existing vault"), systemImage: "folder")
                            .frame(minHeight: 44)
                    }.foregroundColor(accent)
                }
            }
        }
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity)
        .onAppear {
            if editing {
                raw = nav.editingVault
                pinned = nav.library.pinned == nav.editingVault
            }
        }
        .onChange(of: raw) { _ in saveError = nil }
    }

    private var symbol: some View {
        ZStack {
            Circle().fill(accent.opacity(0.10)).frame(width: 112, height: 112).blur(radius: 18)
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(accent.opacity(0.16)).frame(width: 74, height: 83)
                .rotationEffect(.degrees(-13)).offset(x: -8, y: -3)
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(nav.theme.action).frame(width: 74, height: 83)
                .overlay(Image(systemName: "lock.shield.fill").font(.system(size: 36, weight: .medium))
                    .foregroundColor(nav.theme.onAccent))
                .rotationEffect(.degrees(7)).offset(x: 5, y: 1)
            Image(systemName: "sparkle").font(.title3).foregroundColor(accent).offset(x: 52, y: -35)
        }.frame(height: 105).accessibilityHidden(true)
    }

    private var nameField: some View {
        let hasError = validation != nil || saveError != nil
        return HStack(spacing: 5) {
            Image(systemName: "doc.fill").foregroundColor(accent).padding(.trailing, 5)
            TextField(KakaL("保险库名称", "Vault name"), text: $raw)
                .focused($typing).textFieldStyle(.plain)
                .disableAutocorrection(true).onSubmit(save)
                .accessibilityIdentifier("vault.name")
                #if os(iOS)
                .submitLabel(.done).textInputAutocapitalization(.never)
                #endif
            if !clean.lowercased().hasSuffix(".passlock") {
                Text(verbatim: ".passlock").foregroundColor(KakaTheme.secondary).fixedSize()
            }
        }
        .padding(.horizontal, 17).frame(minHeight: 58).kakaGlass(17)
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous)
            .strokeBorder(hasError ? KakaTheme.red : accent.opacity(typing ? 0.92 : 0.35), lineWidth: 1.25)
            .animation(feedback, value: hasError)
            .animation(feedback, value: typing)
            .allowsHitTesting(false))
    }

    private var suggestionHeader: some View {
        let issue = validation ?? saveError
        return ZStack(alignment: .leading) {
            // Reserve the localized duplicate warning's height, including at large type sizes.
            warning(KakaVaultLibrary.explanation(KakaVaultError.duplicate)).hidden().accessibilityHidden(true)
            if let text = issue {
                warning(text).transition(.opacity)
            } else {
                Text(KakaL("推荐名称", "Suggested names")).font(.subheadline.weight(.medium))
                    .foregroundColor(KakaTheme.secondary).transition(.opacity)
            }
        }
        .padding(.horizontal, 4)
        .animation(feedback, value: issue)
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle.fill")
            .font(.subheadline).foregroundColor(KakaTheme.red)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func suggestion(_ index: Int) -> some View {
        let (name, icon) = suggestions[index]
        let selected = clean == name
        return Button {
            raw = name
            typing = false
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundColor(accent)
                    .scaleEffect(selected && !reduceMotion ? 1.12 : 1)
                    .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.7), value: selected)
                Text(name).minimumScaleFactor(0.8)
            }.font(.subheadline.weight(.medium))
                .padding(.horizontal, 3).frame(maxWidth: .infinity, minHeight: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? accent.opacity(0.18) : Color.white.opacity(0.065)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? accent : KakaTheme.line))
                .contentShape(Rectangle())
                .animation(feedback, value: selected)
        }.buttonStyle(KakaPressStyle()).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        guard valid else { return }
        do { try nav.saveVault(raw, editing: editing, pinned: pinned) }
        catch { saveError = KakaVaultLibrary.explanation(error) }
    }
}
