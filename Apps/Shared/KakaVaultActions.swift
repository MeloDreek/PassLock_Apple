import PassLockKit
import SwiftUI

/// Open the generator in the detail stack and present the add/import sheet from the plus.
struct KakaVaultToolbar: ViewModifier {
    @EnvironmentObject private var nav: KakaNavigator
    var visible = true

    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { nav.go(.generator) } label: {
                    Label(KakaL("强密码生成器", "Strong Password Generator"), systemImage: "dice.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(KakaTheme.tint)
                }
                .accessibilityIdentifier("vault.generator")
            }
            ToolbarItem(placement: .principal) { KakaVaultSwitch() }
            ToolbarItem(placement: .navigationBarTrailing) { KakaVaultActions() }
        }
        #else
        // Keep the host's identity stable while pushing or popping a detail page.
        if #available(macOS 26, *) {
            content.toolbar {
                ToolbarItem(placement: .principal) { if visible { KakaVaultSwitch() } }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) { if visible { KakaVaultActions() } }
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .principal) { if visible { KakaVaultSwitch() } }
                ToolbarItem(placement: .primaryAction) { if visible { KakaVaultActions() } }
            }
        }
        #endif
    }
}

private struct KakaVaultSwitch: View {
    @EnvironmentObject private var nav: KakaNavigator
    var body: some View {
        let file = nav.vaultName.isEmpty ? KakaPage.vault.title : nav.vaultName + KakaVaultStore.suffix
        Button {
            nav.go(.manageVaults)
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: file).font(.headline).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(KakaTheme.primary)
                Image(systemName: "chevron.forward").font(.caption2.bold())
                    .foregroundStyle(KakaTheme.secondary)
            }
            .frame(maxWidth: 212, minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: file))
        .accessibilityHint(Text(KakaPage.manageVaults.title))
        .accessibilityIdentifier("vault.switch")
        .help(Text(verbatim: file))
    }
}

enum KakaImportSource: String, CaseIterable, Identifiable {
    case google, microsoft, apple, onePassword, bitwarden
    var id: Self { self }
    var logoID: String { self == .onePassword ? "1password" : rawValue }

    var csvFormat: KakaCSVImport.Source {
        switch self {
        case .google: return .chrome
        case .microsoft: return .edge
        case .apple: return .apple
        case .onePassword: return .onePassword
        case .bitwarden: return .bitwarden
        }
    }

    var title: String {
        switch self {
        case .google: return KakaL("Google 密码管理工具", "Google Password Manager")
        case .microsoft: return "Microsoft Edge"
        case .apple: return KakaL("Apple 密码", "Apple Passwords")
        case .onePassword: return "1Password"
        case .bitwarden: return "Bitwarden"
        }
    }

    var guide: URL {
        switch self {
        case .google: return URL(string: "https://support.google.com/chrome/answer/13068232")!
        case .microsoft: return URL(string: "https://support.microsoft.com/en-us/edge/export-passwords-in-microsoft-edge")!
        case .apple: return URL(string: "https://support.apple.com/guide/passwords/mchl35b12625/mac")!
        case .onePassword: return URL(string: "https://support.1password.com/export/")!
        case .bitwarden: return URL(string: "https://bitwarden.com/help/export-your-data/")!
        }
    }

    var instructions: String {
        switch self {
        case .google:
            return KakaL("在电脑上打开 Chrome，进入 Google 密码管理工具的设置，在「导出密码」下下载 CSV 文件。",
                         "In Chrome on your computer, open Google Password Manager settings and download the CSV under Export passwords.")
        case .microsoft:
            return KakaL("在电脑上打开 Edge，进入「密码」，在菜单中选择「导出密码」。",
                         "In Edge on your computer, open Passwords and choose Export passwords from the menu.")
        case .apple:
            return KakaL("在 Mac 的「密码」App 中打开「文件」菜单，将所选密码或全部密码导出为 CSV 文件。",
                         "In Passwords on your Mac, use the File menu to export selected passwords or all passwords as a CSV file.")
        case .onePassword:
            return KakaL("在 Mac 上打开 1Password，选择「文件」→「导出」，再选择账户和 CSV 格式。",
                         "On your Mac, open 1Password and choose File → Export. Select your account and choose CSV.")
        case .bitwarden:
            return KakaL("在 Bitwarden 网页版打开「设置」→「导出」，选择密码库和 .csv 格式。",
                         "In the Bitwarden web app, go to Settings → Export, select a vault and choose .csv.")
        }
    }

    func open(in nav: KakaNavigator) {
        nav.importSource = self
        nav.go(.passwordImport)
    }
}

struct KakaVaultActions: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Button { nav.go(.add) } label: {
            Label(KakaPage.add.title, systemImage: "plus")
                .labelStyle(.iconOnly)
                .foregroundStyle(KakaTheme.tint)
        }
        .accessibilityIdentifier("vault.add")
        .help(KakaPage.add.title)
    }
}

struct KakaPasswordImport: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var source: KakaImportSource { nav.importSource }
    private var sourceLabel: String { KakaL("密码来源", "Source") }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: 18)
                        transferArt
                        sourcePicker.padding(.top, 10)
                        destination
                        Spacer(minLength: 26)
                        instructions
                        privacyReminder.padding(.top, 15)
                        Spacer(minLength: 14)
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: viewport.size.height)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: source)
                }
            }

            KakaAction(KakaL("选择 CSV 文件", "Choose CSV file"), icon: "folder.fill") {
                nav.chooseCSVFile(source.csvFormat)
            }
            .accessibilityIdentifier("import.csv.choose")
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 16)
        }
        .foregroundColor(KakaTheme.primary)
        .tint(KakaTheme.tint)
    }

    private var transferArt: some View {
        HStack(spacing: 12) {
            KakaServiceLogo(id: source.logoID, size: 62)
                .id(source).transition(.opacity)
            HStack(spacing: 5) {
                ForEach(1...3, id: \.self) { index in
                    Circle().fill(KakaTheme.tint.opacity(Double(index) / 4)).frame(width: 4, height: 4)
                }
                Image(systemName: "arrow.forward").font(.title3.bold())
                    .foregroundColor(KakaTheme.tint)
            }
            KakaMark(size: 62)
        }
        .padding(.vertical, 9)
        .shadow(color: .black.opacity(0.16), radius: 8, y: 5)
        .background {
            RadialGradient(colors: [KakaTheme.tint.opacity(0.21), .clear],
                           center: .center, startRadius: 8, endRadius: 100)
                .frame(width: 210, height: 200).scaleEffect(x: 1.55, y: 0.7)
        }
        .accessibilityHidden(true)
    }

    private var sourceName: some View {
        HStack(spacing: 8) {
            Text(source.title).font(.title2.bold()).foregroundColor(KakaTheme.primary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down.circle.fill").font(.title3)
                .foregroundColor(KakaTheme.tint)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
    }

    @ViewBuilder private var sourcePicker: some View {
        #if os(macOS)
        let sources = KakaImportSource.allCases
        sourceName.accessibilityHidden(true).overlay {
            KakaMenuPopUp(identifier: "import.source", title: sourceLabel, detail: "",
                          items: sources.map(\.title), selectedIndex: sources.firstIndex(of: source)) {
                guard sources.indices.contains($0) else { return }
                nav.importSource = sources[$0]
            }
        }
        #else
        Menu {
            Picker(sourceLabel, selection: $nav.importSource) {
                ForEach(KakaImportSource.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
        } label: { sourceName }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel(Text(sourceLabel))
        .accessibilityValue(Text(source.title))
        .accessibilityIdentifier("import.source")
        #endif
    }

    private var destination: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.shield.fill").foregroundColor(KakaTheme.tint)
            Text(KakaL("导入到", "Destination"))
            Text(verbatim: nav.vaultName + KakaVaultStore.suffix)
                .fontWeight(.medium).lineLimit(1).truncationMode(.middle)
        }
        .font(.subheadline).foregroundColor(KakaTheme.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import.destination")
    }

    private var instructions: some View {
        KakaPanel {
            Link(destination: source.guide) {
                HStack(alignment: .top, spacing: 12) {
                    KakaGlyph("square.and.arrow.up", color: KakaTheme.tint, size: 34)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(KakaL("CSV 导出说明", "CSV export instructions"))
                                .font(.headline).foregroundColor(KakaTheme.primary)
                            Spacer(minLength: 2)
                            Image(systemName: "arrow.up.right").font(.subheadline.bold())
                                .foregroundColor(KakaTheme.tint)
                        }
                        Text(source.instructions)
                            .font(.subheadline).foregroundColor(KakaTheme.secondary).lineSpacing(3)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("import.exportGuide")
            Divider().padding(.leading, 62).padding(.trailing, 16)
            HStack(alignment: .top, spacing: 12) {
                KakaGlyph("checklist", color: KakaTheme.tint, size: 34)
                VStack(alignment: .leading, spacing: 5) {
                    Text(KakaL("先预览，再导入", "Review before importing")).font(.headline)
                    Text(KakaL("系统会自动选中新增登录项，冲突项由你决定如何处理。",
                               "New logins are selected automatically. You decide how to handle conflicts."))
                        .font(.subheadline).foregroundColor(KakaTheme.secondary).lineSpacing(3)
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
        }
    }

    private var privacyReminder: some View {
        VStack(alignment: .leading, spacing: 8) {
            if source == .onePassword || source == .bitwarden || source == .apple {
                Label(KakaL("仅导入登录项，验证码需另行迁移。", "Only logins are imported. Transfer verification codes separately."),
                      systemImage: "info.circle")
            }
            Label(KakaL("CSV 文件中的密码是明文。请妥善保管，用完后删除。",
                        "CSV files contain readable passwords. Keep them private and delete them when you’re done."),
                  systemImage: "exclamationmark.shield")
        }
        .font(.footnote).foregroundColor(KakaTheme.secondary)
        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 5)
    }
}
