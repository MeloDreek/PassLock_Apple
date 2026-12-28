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
            nav.go(.vaults)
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
        .accessibilityHint(Text(KakaPage.vaults.title))
        .accessibilityIdentifier("vault.switch")
        .help(Text(verbatim: file))
    }
}

enum KakaImportSource: String, CaseIterable, Identifiable {
    case google, microsoft, apple, onePassword, csv
    var id: Self { self }

    var csvFormat: KakaCSVImport.Source? {
        switch self {
        case .google: return .chrome
        case .apple: return .apple
        case .microsoft, .onePassword, .csv: return nil
        }
    }

    var title: String {
        switch self {
        case .google: return KakaL("Google 密码管理工具", "Google Password Manager")
        case .microsoft: return "Microsoft Edge"
        case .apple: return KakaL("Apple 密码", "Apple Passwords")
        case .onePassword: return "1Password"
        case .csv: return KakaL("其他 CSV 文件", "Other CSV file")
        }
    }

    var symbol: String {
        switch self {
        case .google: return "globe"
        case .microsoft: return "rectangle.split.2x2"
        case .apple: return "applelogo"
        case .onePassword: return "lock.circle"
        case .csv: return "tablecells"
        }
    }

    var instructions: String {
        switch self {
        case .google:
            return KakaL("在电脑上打开 Chrome，进入 Google 密码管理工具的设置，在「导出密码」下下载 CSV 文件。",
                         "In Chrome on your computer, open Google Password Manager settings and download the CSV under Export passwords.")
        case .microsoft:
            return KakaL("在电脑版 Microsoft Edge 中打开「密码」，选择「导出密码」，将 CSV 文件保存在本机。",
                         "In Microsoft Edge on your computer, open Passwords and choose Export passwords to save a local CSV file.")
        case .apple:
            return KakaL("在 Mac 的「密码」App 中打开「文件」菜单，将所选密码或全部密码导出为 CSV 文件。",
                         "In Passwords on your Mac, use the File menu to export selected passwords or all passwords as a CSV file.")
        case .onePassword:
            return KakaL("在电脑版 1Password 中导出登录项，格式选 CSV。附件需另行保存。",
                         "Export your logins as CSV in the 1Password desktop app. Save attachments separately.")
        case .csv:
            return KakaL("从密码管理器导出 CSV 文件。每行对应一个登录项，首行应标明网址、用户名和密码等列名。",
                         "Export a CSV file from your password manager. Use one login per row and include column names for website, username and password.")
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
    private var accent: Color { nav.theme.accent }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 17) {
                KakaGlyph(source.symbol, color: KakaTheme.primary, size: 64).id(source)
                Image(systemName: "arrow.forward").font(.title3.weight(.semibold))
                    .foregroundColor(KakaTheme.secondary)
                KakaGlyph("lock.shield.fill", color: accent, size: 64)
            }
            .padding(.vertical, 10).accessibilityHidden(true)
            KakaPanel {
                KakaMenuRow(identifier: "import.source",
                            title: KakaL("密码来源", "Source"), icon: source.symbol,
                            selection: $nav.importSource, options: KakaImportSource.allCases, label: { $0.title })
                KakaDivider()
                KakaRow(KakaL("导入到", "Destination"), icon: "lock.shield.fill",
                        color: accent, value: nav.vaultName)
            }
            if let format = source.csvFormat {
                KakaAction(KakaL("选择 CSV 文件", "Choose CSV file"), icon: "doc.badge.plus") {
                    nav.chooseCSVFile(format)
                }
                .accessibilityIdentifier("import.csv.choose")
            } else {
                KakaHint(KakaL("暂不支持批量导入。你可以先手动添加登录项。",
                               "Bulk import isn’t available yet. You can add logins manually."))
                KakaAction(KakaL("手动添加登录项", "Add a Login Manually"), icon: "plus") { nav.beginNew(.login) }
            }
            KakaSection(KakaL("CSV 导出说明", "CSV export instructions")) {
                KakaRow(source.title, icon: "square.and.arrow.up", color: accent,
                        detail: source.instructions)
                KakaDivider()
                KakaRow(KakaL("请保护导出文件", "Keep the export private"),
                        icon: "exclamationmark.triangle.fill", color: KakaTheme.primary,
                        detail: KakaL("CSV 文件中的密码是明文。请妥善保管，用完后删除。",
                                      "CSV files contain readable passwords. Keep them private and delete them when you’re done."))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: source)
    }
}
