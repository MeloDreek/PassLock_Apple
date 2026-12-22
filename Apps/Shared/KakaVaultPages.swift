import SwiftUI
#if os(iOS)
import UniformTypeIdentifiers
#endif

struct KakaVaultPages: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let page: KakaPage
    var column = false
    @State private var across = true
    @State private var alphabetical = false
    @State private var letter = ""
    @FocusState private var searching: Bool
    private var accent: Color { nav.theme.accent }
    private var colors: [Color] { [accent, KakaTheme.mint, KakaTheme.blue, KakaTheme.amber] }
    private var labels: [String] {
        [KakaL("全部项目","All Items"), KakaL("登录项","Logins"), KakaL("笔记","Notes"), KakaL("图片","Photos"), KakaL("收藏","Favorites")]
    }
    private var results: [KakaItem] {
        var items = nav.items
        if !nav.showsSamples && !(page == .search && across && nav.isPreview) { return [] }
        if page == .search {
            let term = nav.query.trimmingCharacters(in: .whitespaces)
            if !term.isEmpty {
                items = items.filter { record in
                    [record.title,record.account,record.site,record.note].contains { $0.localizedCaseInsensitiveContains(term) }
                }
            }
        } else {
            switch nav.filter {
            case 1: items = items.filter { $0.kind == .login }
            case 2: items = items.filter { $0.kind == .note }
            case 3: items = items.filter { $0.kind == .photos }
            case 4: items = items.filter(\.favorite)
            default: break
            }
        }
        if alphabetical {
            if !letter.isEmpty { items = items.filter { String($0.title.prefix(1)).uppercased() == letter } }
            items.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
        return items
    }

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .vault:
                if nav.showsSamples {
                    Button { nav.go(.search) } label: { searchBox }
                    summary
                    filters
                    list
                } else { empty }
            case .search:
                searchBox
                Picker(KakaPage.search.title, selection: $across) {
                    Text(KakaL("当前保险库","Current vault")).tag(false)
                    Text(KakaL("全部保险库","All vaults")).tag(true)
                }.pickerStyle(.segmented).labelsHidden()
                HStack {
                    Text(nav.query.isEmpty ? KakaL("最近使用","Recent") : KakaL("搜索结果","Results"))
                        .font(.headline)
                    Spacer()
                    Text(String(results.count)).foregroundColor(KakaTheme.secondary).monospacedDigit()
                }.padding(.horizontal, 4)
                list
            case .vaults, .manageVaults: vaults
            case .createVault, .renameVault: KakaVaultNameForm(editing: page == .renameVault)
            case .review: gallery
            default: empty
            }
        }
    }

    private var searchBox: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.medium))
            let label = KakaL("搜索名称、账号或网站","Search names, accounts or websites")
            if page == .search {
                TextField(label, text: $nav.query).textFieldStyle(.plain).focused($searching)
                    .foregroundColor(KakaTheme.primary).disableAutocorrection(true)
                if !nav.query.isEmpty {
                    Button { nav.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel(Text(KakaL("清除搜索","Clear search")))
                }
            } else {
                Text(label).lineLimit(1).minimumScaleFactor(0.82)
                Spacer(minLength: 0)
            }
        }.foregroundColor(KakaTheme.secondary).font(.subheadline)
            .padding(.horizontal, 15).frame(minHeight: 46).kakaGlass(16).contentShape(Rectangle())
    }

    private var summary: some View {
        KakaPanel {
            HStack(spacing: 0) {
                ForEach(1...3, id: \.self) { index in
                    if index > 1 { Rectangle().fill(KakaTheme.line).frame(width: 1, height: 38) }
                    Button { changeFilter(nav.filter == index ? 0 : index) } label: {
                        VStack(spacing: 5) {
                            HStack(spacing: 6) {
                                Image(systemName: ["key.fill", "note.text", "photo.on.rectangle.angled"][index-1])
                                    .foregroundColor(colors[index-1]).font(.system(size: 16, weight: .medium))
                                Text(labels[index]).lineLimit(1).minimumScaleFactor(0.76).font(.subheadline)
                                    .foregroundColor(nav.filter == index ? accent : KakaTheme.secondary)
                            }
                            let kind: KakaKind = [.login, .note, .photos][index-1]
                            Text(String(nav.items.filter { $0.kind == kind }.count))
                                .font(.system(size: 26, weight: .semibold, design: .rounded))
                        }.frame(maxWidth: .infinity, minHeight: 62).contentShape(Rectangle())
                    }
                }
            }.padding(.vertical, 12)
            KakaDivider()
            Button { nav.go(.health) } label: {
                HStack(spacing: 9) {
                    Image(systemName: "checkmark.shield.fill").foregroundColor(accent)
                    Text(KakaPage.health.title).font(.subheadline.weight(.medium))
                    Spacer(minLength: 0)
                    Text(KakaL("4 个账号需关注","4 accounts to review")).font(.footnote).foregroundColor(KakaTheme.secondary)
                    Image(systemName: "chevron.forward").font(.caption.bold()).foregroundColor(KakaTheme.muted)
                }.padding(.horizontal, 17).frame(minHeight: 46).contentShape(Rectangle())
            }
        }
    }

    private func changeFilter(_ index: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            nav.filter = index
            letter = ""
        }
    }

    private var filters: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Text(labels[nav.filter]).font(.title3.bold())
                Text(String(results.count)).font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                Spacer(minLength: 0)
                Button { changeFilter(nav.filter == 4 ? 0 : 4) } label: {
                    Image(systemName: nav.filter == 4 ? "star.fill" : "star")
                        .foregroundColor(nav.filter == 4 ? accent : KakaTheme.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(Text(labels[4]))
                Button { alphabetical.toggle(); letter = "" } label: {
                    Image(systemName: "arrow.up.arrow.down").foregroundColor(alphabetical ? accent : KakaTheme.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(Text(KakaL("按名称排序","Sort by name")))
            }.padding(.leading, 3).padding(.bottom, -7)
            if alphabetical {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        let letters = Set(nav.items.map { String($0.title.prefix(1)).uppercased() }).sorted()
                        ForEach([""] + letters, id: \.self) { value in
                            Button { letter = value } label: {
                                Text(value.isEmpty ? "#" : value).font(.subheadline.bold())
                                    .frame(width: 44, height: 44)
                                    .background(Circle().fill(letter == value ? accent.opacity(0.2) : KakaTheme.line))
                            }
                        }
                    }
                }
            }
        }.padding(.vertical, -7)
    }
    @ViewBuilder private var list: some View {
        let rows = results
        if rows.isEmpty {
            VStack(spacing: 14) {
                KakaGlyph("magnifyingglass", color: accent, size: 56)
                Text(KakaL("没有匹配的项目","No matches")).font(.headline)
                Text(KakaL("试试其他关键词或筛选条件。","Try another search or filter."))
                    .font(.subheadline).foregroundColor(KakaTheme.secondary)
            }.frame(maxWidth: .infinity).padding(.vertical, 48)
        } else {
            KakaPanel {
                ForEach(rows) { item in
                    if item.id != rows.first?.id { KakaDivider() }
                    row(item)
                }
            }
        }
    }

    private func row(_ item: KakaItem) -> some View {
        HStack(spacing: 4) {
            Button {
                if page == .search && across, let demo = nav.library.demoName { nav.openVault(demo) }
                if column { nav.selectInColumn(item) } else { nav.select(item) }
            } label: {
                HStack(spacing: 12) {
                    KakaItemIcon(item: item, size: 41)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.title).font(.body.weight(.semibold)).lineLimit(1)
                            if item.favorite { Image(systemName: "star.fill").font(.caption2).foregroundColor(accent) }
                            if item.images > 0 { Image(systemName: "paperclip").font(.caption2).foregroundColor(KakaTheme.muted) }
                        }
                        Text(item.account).font(.subheadline).foregroundColor(KakaTheme.secondary).lineLimit(1)
                        if page == .search && across { Text(nav.library.demoName ?? "").font(.caption).foregroundColor(accent) }
                    }
                    Spacer(minLength: 0)
                }.frame(minHeight: 50).contentShape(Rectangle())
            }
            if item.kind == .login {
                Button { nav.toast(KakaL("复制预览 · 未写入剪贴板", "Preview · Clipboard unchanged")) } label: {
                    Image(systemName: "doc.on.doc").font(.body).foregroundColor(KakaTheme.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(Text(KakaL("复制密码","Copy password") + " " + item.title))
            } else {
                KakaCircleButton("chevron.forward", item.title) {
                    if column { nav.selectInColumn(item) } else { nav.select(item) }
                }
            }
        }.padding(.leading, 15).padding(.trailing, 7).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 18).fill(
                column && nav.selected.id == item.id ? accent.opacity(0.13) : .clear))
    }

    private var empty: some View {
        VStack(spacing: 17) {
            KakaGlyph("lock.shield", color: accent, size: 88)
            Text(KakaL("还没有项目","No items yet")).font(.title2.bold())
            Text(KakaL("添加登录项、私密笔记或图片，也可以导入之前的备份。","Add a login, note or photos, or import an existing backup."))
                .foregroundColor(KakaTheme.secondary).multilineTextAlignment(.center)
            KakaAction(KakaPage.add.title, icon: "plus") { nav.go(.add) }
            KakaAction(KakaL("打开已有保险库", "Open existing vault"), icon: "folder", primary: false) { nav.chooseVaultFile() }
            if !nav.isPreview {
                KakaHint(KakaL("此版本可管理空保险库。登录项和图片仍是界面预览，请勿输入真实密码。",
                               "This build manages empty vaults. Login and photo screens are previews. Do not enter real passwords."))
            }
        }.padding(.horizontal, 13).padding(.top, 65)
    }

    private var vaults: some View {
        let names = nav.library.pinned.map { pin in [pin] + nav.vaultNames.filter { $0 != pin } } ?? nav.vaultNames
        return VStack(spacing: 16) {
            KakaPanel {
                ForEach(names, id: \.self) { name in
                    if name != names.first { KakaDivider() }
                    let active = nav.vaultName == name
                    KakaRow(name, icon: name == nav.library.pinned ? "pin.fill" : "lock.shield.fill",
                            color: active ? accent : KakaTheme.secondary,
                            value: active ? KakaL("当前使用","Current") : "",
                            detail: nav.library.location(name), chevron: page == .manageVaults) {
                        if page == .vaults { nav.openVault(name) }
                        else {
                            nav.editingVault = name
                            nav.go(.renameVault)
                        }
                    }
                }
            }
            KakaAction(KakaPage.createVault.title, icon: "plus") { nav.beginVaultCreation() }
            if page == .vaults {
                KakaAction(KakaPage.manageVaults.title, icon: "slider.horizontal.3", primary: false) { nav.go(.manageVaults) }
                KakaAction(KakaL("打开已有保险库", "Open existing vault"), icon: "folder", primary: false) { nav.chooseVaultFile() }
                #if os(macOS)
                KakaAction(KakaL("欢迎窗口", "Welcome Window"), icon: "macwindow", primary: false) {
                    nav.returnToWelcome()
                }
                #else
                if !nav.isPreview && names.contains(nav.vaultName) {
                    KakaExportVaultButton()
                }
                #endif
            } else { KakaHint(KakaL("选择一个保险库以更改名称或置顶。","Select a vault to rename or pin it.")) }
        }
    }

    private var gallery: some View {
        VStack(spacing: 17) {
            KakaHint(KakaL("仅使用示例数据。请勿在预览中输入真实密码。","Sample data only. Do not enter real passwords in this preview."))
            ForEach(KakaPage.sections.indices, id: \.self) { section in
                let group = KakaPage.sections[section]
                KakaSection(group.0) {
                    ForEach(group.1) { route in
                        if route != group.1.first { KakaDivider() }
                        KakaRow(route.title, icon: "rectangle.on.rectangle", color: accent) { nav.openFromGallery(route) }
                    }
                }
            }
        }
    }
}

#if os(iOS)
/// A one-time snapshot. The picker owns the destination and the original stays in Documents.
private struct KakaVaultCopy: FileDocument {
    static let type = UTType(exportedAs: "com.kakainc.passlock.vault", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct KakaExportVaultButton: View {
    @EnvironmentObject private var nav: KakaNavigator
    @State private var copy: KakaVaultCopy?
    @State private var filename = ""
    @State private var presenting = false

    var body: some View {
        KakaAction(KakaL("将副本存储到“文件”…", "Save a Copy to Files…"), icon: "square.and.arrow.up", primary: false) {
            do {
                filename = nav.vaultName
                copy = KakaVaultCopy(data: try nav.library.exportData(for: filename))
                presenting = true
            } catch {
                nav.fileError = KakaVaultLibrary.explanation(error)
            }
        }
        .accessibilityIdentifier("vault.saveCopy")
        .fileExporter(isPresented: $presenting, document: copy, contentType: KakaVaultCopy.type,
                      defaultFilename: filename) { result in
            if case .failure(let error) = result, (error as NSError).code != NSUserCancelledError {
                nav.toast(error.localizedDescription)
            }
        }
        .onChange(of: presenting) { visible in
            if !visible { copy = nil }
        }
    }
}
#endif
