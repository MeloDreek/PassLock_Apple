import SwiftUI

enum KakaImportSource: String, CaseIterable, Identifiable {
    case google, microsoft, apple, onePassword, csv
    var id: Self { self }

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
            return KakaL("在电脑版 1Password 中导出登录项，格式选 CSV。此预览只展示登录信息，不包含附件。",
                         "Export logins from the 1Password desktop app in CSV format. This preview shows logins only and excludes attachments.")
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

/// The toolbar and the full Add Item page use the same set of destinations.
struct KakaVaultActions: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Menu {
            Section(header: Text(KakaL("新建", "Create"))) {
                Button { nav.go(.newLogin) } label: { Label(KakaPage.newLogin.title, systemImage: "key.fill") }
                Button { nav.go(.newNote) } label: { Label(KakaPage.newNote.title, systemImage: "note.text") }
                Button { nav.go(.newPhotos) } label: { Label(KakaPage.newPhotos.title, systemImage: "photo.on.rectangle") }
            }
            #if os(iOS)
            Section {
                Button { nav.go(.generator) } label: {
                    Label(KakaPage.generator.title, systemImage: "dice.fill")
                }
                .accessibilityIdentifier("vault.generator")
            }
            #endif
            Section(header: Text(KakaPage.passwordImport.title)) {
                ForEach(KakaImportSource.allCases) { source in
                    Button { source.open(in: nav) } label: { Label(source.title, systemImage: source.symbol) }
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 18, weight: .semibold))
                .frame(minWidth: 28, minHeight: 30).contentShape(Rectangle())
        }
        #if os(macOS)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        #endif
        .accessibilityLabel(Text(KakaPage.add.title))
        .accessibilityIdentifier("vault.add")
        .help(KakaPage.add.title)
    }
}

/// This prototype deliberately has no access to the file picker or any passwords.
struct KakaPasswordImport: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reviewing = false
    private var source: KakaImportSource { nav.importSource }
    private var accent: Color { nav.theme.accent }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 17) {
                KakaGlyph(source.symbol, color: KakaTheme.blue, size: 64).id(source)
                Image(systemName: "arrow.forward").font(.title3.weight(.semibold))
                    .foregroundColor(KakaTheme.secondary)
                KakaGlyph("lock.shield.fill", color: accent, size: 64)
            }
            .padding(.vertical, 10).accessibilityHidden(true)
            KakaPanel {
                Picker(KakaL("密码来源", "Source"), selection: $nav.importSource) {
                    ForEach(KakaImportSource.allCases) { entry in
                        Text(entry.title).tag(entry)
                    }
                }
                .pickerStyle(.menu).tint(accent)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 4)
                .accessibilityIdentifier("import.source")
                KakaDivider()
                KakaRow(KakaL("导入到", "Destination"), icon: "lock.shield.fill",
                        color: accent, value: nav.vaultName, chevron: false)
            }
            if reviewing {
                example
            } else {
                KakaSection(KakaL("准备 CSV 文件", "Prepare a CSV file")) {
                    KakaRow(source.title, icon: "square.and.arrow.up", color: KakaTheme.blue,
                            detail: source.instructions)
                    KakaDivider()
                    KakaRow(KakaL("请保护导出文件", "Keep the export private"),
                            icon: "exclamationmark.triangle.fill", color: KakaTheme.amber,
                            detail: KakaL("CSV 中的密码是明文。不要分享文件，确认导入成功后请删除导出的副本。",
                                          "Passwords in a CSV are readable. Keep the file private and delete the exported copy after verifying the import."))
                }
            }
            KakaAction(reviewing ? KakaL("返回导出说明", "Back to instructions") :
                        KakaL("预览示例登录项", "Preview sample login"),
                       icon: reviewing ? "arrow.backward" : "doc.text.magnifyingglass", primary: !reviewing) {
                reviewing.toggle()
            }.accessibilityIdentifier("import.preview")
            KakaHint(KakaL("当前仅演示导入流程，不会读取文件或更改保险库。",
                           "This preview does not read files or change your vault."))
        }
        .onChange(of: source) { _ in reviewing = false }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: reviewing)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: source)
    }

    private var example: some View {
        KakaSection(KakaL("核对示例字段", "Review sample fields")) {
            KakaRow(KakaL("网址", "Website"), icon: "globe", color: KakaTheme.blue, value: "example.com")
            KakaDivider()
            KakaRow(KakaL("用户名", "Username"), icon: "person.fill", color: accent, value: "mia@example.com")
            KakaDivider()
            KakaRow(KakaL("密码", "Password"), icon: "key.fill", color: KakaTheme.mint, value: "••••••••••")
        }
    }
}
