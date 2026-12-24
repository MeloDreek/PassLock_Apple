import SwiftUI
import PassLockKit
import UniformTypeIdentifiers

struct KakaVaultPages: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let page: KakaPage
    var column = false
    @State private var sorting: KakaVaultOrder = .updated
    @FocusState private var searching: Bool

    private var accent: Color { nav.theme.accent }
    private var favorites: String { KakaL("收藏", "Favorites") }
    private var allItems: String { KakaL("全部项目", "All Items") }
    private var categoryTitle: String {
        nav.filter?.title ?? (nav.favoritesOnly ? favorites : allItems)
    }

    // Only search the unlocked document's visible metadata. Notes, passwords,
    // historical values, private fields and attachments stay out of the index.
    private var scopedItems: [KakaItem] {
        let query = nav.query.trimmingCharacters(in: .whitespacesAndNewlines)
        return nav.items.filter { item in
            if page == .search {
                if query.isEmpty { return true }
                return item.title.localizedStandardContains(query)
                    || item.kind.title.localizedStandardContains(query)
                    || item.subtitle.localizedStandardContains(query)
                    || websiteHost(item.site).localizedStandardContains(query)
            }
            return (nav.filter == nil || nav.filter == item.kind) && (!nav.favoritesOnly || item.favorite)
        }
    }

    private func websiteHost(_ website: String) -> String {
        guard !website.isEmpty else { return "" }
        let address = website.contains("://") ? website : "https://" + website
        return URLComponents(string: address)?.host ?? ""
    }

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .vault:
                if nav.items.isEmpty {
                    empty
                } else {
                    let scope = scopedItems
                    Button { nav.go(.search) } label: { searchBox }
                        .accessibilityIdentifier("vault.search")
                    if !nav.passwordCheck.checked.isEmpty {
                        KakaSecurityFilters()
                    }
                    itemList(scope, filter: nav.passwordFilter)
                }
            case .search:
                searchBox.onAppear { searching = true }
                itemList(scopedItems, filter: nil)
            case .vaults, .manageVaults:
                KakaVaultDirectory(managing: page == .manageVaults)
            case .createVault, .renameVault:
                KakaVaultNameForm(editing: page == .renameVault)
            default:
                EmptyView()
            }
        }
    }

    private var searchBox: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.medium))
            let label = KakaL("搜索名称、类型或网站", "Search titles, categories or sites")
            if page == .search {
                TextField(label, text: $nav.query)
                    .textFieldStyle(.plain).focused($searching)
                    .foregroundColor(KakaTheme.primary).disableAutocorrection(true)
                    .accessibilityIdentifier("vault.query")
                if !nav.query.isEmpty {
                    Button {
                        nav.query = ""
                        searching = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel(Text(KakaL("清除搜索", "Clear search")))
                }
            } else {
                Text(label).lineLimit(1).minimumScaleFactor(0.82)
                Spacer(minLength: 0)
            }
        }
        .foregroundColor(KakaTheme.secondary).font(.subheadline)
        .padding(.horizontal, 15).frame(minHeight: 46).kakaSurface(16).contentShape(Rectangle())
    }

    private func itemList(_ scope: [KakaItem], filter: KakaPasswordCheck.Filter?) -> some View {
        let matches = filter.map { nav.passwordCheck[$0] }
        let filtered = matches.map { ids in scope.filter { ids.contains($0.id) } } ?? scope
        let rows = filtered.sorted(by: sorting.precedes)
        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                if page == .search {
                    Text(nav.query.isEmpty ? nav.vaultName : KakaL("搜索结果", "Results"))
                        .font(.headline).lineLimit(1).truncationMode(.middle)
                } else if let filter {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                            nav.applyPasswordFilter(nil)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.title).font(.headline).lineLimit(2)
                            Image(systemName: "xmark").font(.caption2.bold())
                        }
                        .foregroundColor(accent).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("vault.security.results")
                    .accessibilityHint(Text(KakaL("清除筛选条件", "Clear filters")))
                } else {
                    categories
                }
                Text(String(rows.count)).font(.subheadline.monospacedDigit())
                    .foregroundColor(KakaTheme.secondary)
                Spacer(minLength: 0)
                if page == .vault {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                            nav.favoritesOnly.toggle()
                        }
                    } label: {
                        Image(systemName: nav.favoritesOnly ? "star.fill" : "star")
                            .foregroundColor(nav.favoritesOnly ? accent : KakaTheme.secondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text(favorites))
                    .accessibilityAddTraits(nav.favoritesOnly ? .isSelected : [])
                    .accessibilityIdentifier("vault.favorites")
                    .help(favorites)
                }
                orderMenu
            }
            .padding(.leading, 4)
            if rows.isEmpty {
                noMatches
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { item in
                        row(item)
                        if item.id != rows.last?.id { KakaDivider() }
                    }
                }
                .kakaSurface()
            }
        }
        .onChange(of: column ? rows.map(\.id) : []) { ids in
            if column { nav.alignColumnSelection(with: ids) }
        }
    }

    private var categories: some View {
        let counts = nav.items.reduce(into: [KakaKind: Int]()) { $0[$1.kind, default: 0] += 1 }
        let kinds = KakaKind.allCases.filter { counts[$0] != nil || $0 == nav.filter }
        return Menu {
            Picker(KakaL("项目类型", "Category"), selection: $nav.filter) {
                Text(allItems).tag(Optional<KakaKind>.none)
                ForEach(kinds) { kind in
                    Label(kind.title + " · \(counts[kind, default: 0])", systemImage: kind.symbol)
                        .tag(Optional(kind))
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(categoryTitle).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .foregroundColor(accent)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .menuIndicator(.hidden)
        #if os(macOS)
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: false, vertical: true)
        #endif
        .accessibilityIdentifier("vault.category")
        .help(KakaL("按类型筛选", "Filter by category"))
    }

    private var orderMenu: some View {
        let label = KakaL("排序", "Sort")
        return Menu {
            Picker(label, selection: $sorting) {
                ForEach(KakaVaultOrder.allCases, id: \.self) { order in
                    Text(order.title).tag(order)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down").foregroundColor(accent)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .menuIndicator(.hidden)
        #if os(macOS)
        .menuStyle(.borderlessButton)
        .frame(width: 44)
        #endif
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(sorting.title))
        .accessibilityIdentifier("vault.sort")
        .help(label)
    }

    private var noMatches: some View {
        VStack(spacing: 14) {
            KakaGlyph(page == .search ? "magnifyingglass" : "line.3.horizontal.decrease.circle",
                      color: accent, size: 56)
            Text(KakaL("没有匹配的项目", "No matches")).font(.headline)
            if page == .search {
                Text(KakaL("请在当前保险库中尝试其他关键词。", "Try another search in this vault."))
                    .font(.subheadline).foregroundColor(KakaTheme.secondary)
            } else {
                Button(KakaL("清除筛选条件", "Clear filters")) {
                    nav.applyPasswordFilter(nil)
                }
                .frame(minHeight: 44).foregroundColor(accent)
                .accessibilityIdentifier("vault.clearAll")
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 42)
    }

    private func row(_ item: KakaItem) -> some View {
        let selected = column && nav.selected?.id == item.id
        let copy = KakaL("复制密码", "Copy password")
        let favorite = item.favorite ? KakaL("取消收藏", "Remove from Favorites") : KakaL("添加到收藏", "Add to Favorites")
        return HStack(spacing: 4) {
            Button {
                if column { nav.selectInColumn(item) } else { nav.select(item) }
            } label: {
                HStack(spacing: 12) {
                    KakaItemIcon(item: item, size: 41)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(verbatim: item.title).font(.body.weight(.semibold)).lineLimit(1)
                            if item.favorite && !item.password.isEmpty {
                                Image(systemName: "star.fill").font(.caption2).foregroundColor(accent)
                                    .accessibilityLabel(Text(favorites))
                            }
                            if !item.attachments.isEmpty {
                                Image(systemName: "paperclip").font(.caption2).foregroundColor(KakaTheme.secondary)
                                    .accessibilityLabel(Text(KakaL("含附件", "Has attachments")))
                            }
                        }
                        Text(verbatim: item.subtitle.isEmpty ? item.kind.title : item.subtitle)
                            .font(.subheadline).foregroundColor(KakaTheme.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 50).contentShape(Rectangle())
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("vault.item." + item.id.uuidString)
            if !item.password.isEmpty {
                Button { copyPassword(item) } label: {
                    Image(systemName: "doc.on.doc").font(.body).foregroundColor(accent)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(copy + " · " + item.title))
                .help(copy)
            } else {
                Button { nav.toggleFavorite(item) } label: {
                    Image(systemName: item.favorite ? "star.fill" : "star")
                        .foregroundColor(item.favorite ? accent : KakaTheme.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(favorite + " · " + item.title))
                .help(favorite)
            }
        }
        .padding(.leading, 15).padding(.trailing, 7).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? accent.opacity(0.18) : .clear))
        .contextMenu {
            if !item.password.isEmpty {
                Button { copyPassword(item) } label: { Label(copy, systemImage: "doc.on.doc") }
            }
            Button { nav.toggleFavorite(item) } label: {
                Label(favorite, systemImage: item.favorite ? "star.slash" : "star")
            }
        }
    }

    private func copyPassword(_ item: KakaItem) {
        nav.toast(KakaClipboard.copy(item.password)
                  ? KakaL("已复制", "Copied")
                  : KakaL("复制失败", "Couldn’t copy"))
    }

    private var empty: some View {
        VStack(spacing: 14) {
            KakaEmptyVaultArt()
            Text(KakaL("还没有项目", "No items yet")).font(.title2.bold())
            Text(KakaL("从登录项开始，或添加银行卡、证件、私密笔记和图片。",
                       "Start with a login, or add a card, identity document, secure note or photos."))
                .foregroundColor(KakaTheme.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            KakaAction(KakaPage.add.title, icon: "plus") { nav.go(.add) }
                .frame(maxWidth: 240).padding(.top, 10)
            Button { nav.chooseVaultFile() } label: {
                Label(KakaL("打开已有保险库", "Open existing vault"), systemImage: "folder")
                    .font(.body.weight(.medium)).frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 20)
        .frame(maxWidth: 376)
        .frame(maxWidth: .infinity)
    }
}

private enum KakaVaultOrder: CaseIterable {
    case updated, created, name

    var title: String {
        switch self {
        case .updated: return KakaL("最近修改", "Last modified")
        case .created: return KakaL("最近添加", "Recently added")
        case .name: return KakaL("名称", "Name")
        }
    }

    func precedes(_ lhs: KakaItem, _ rhs: KakaItem) -> Bool {
        switch self {
        case .updated where lhs.updatedAt != rhs.updatedAt: return lhs.updatedAt > rhs.updatedAt
        case .created where lhs.createdAt != rhs.createdAt: return lhs.createdAt > rhs.createdAt
        default: return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }
}

private struct KakaEmptyVaultArt: View {
    private let card = RoundedRectangle(cornerRadius: 13, style: .continuous)
    private let highlight = LinearGradient(colors: [.white.opacity(0.58), .white.opacity(0.06), .white.opacity(0.24)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
    var body: some View {
        ZStack {
            card.fill(LinearGradient(colors: [KakaTheme.violet, KakaTheme.selection], startPoint: .top, endPoint: .bottom))
                .overlay(card.strokeBorder(highlight)).rotationEffect(.degrees(-14)).offset(x: -23, y: -10)
            card.fill(LinearGradient(colors: [Color(white: 0.87), Color(white: 0.43)], startPoint: .top, endPoint: .bottom))
                .overlay(card.strokeBorder(highlight)).rotationEffect(.degrees(13)).offset(x: 22, y: -11)
            card.fill(LinearGradient(colors: [Color(white: 0.29), Color(white: 0.105), Color(white: 0.16)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(card.strokeBorder(highlight, lineWidth: 1.2))
                .shadow(color: .black.opacity(0.3), radius: 9, y: 6)
                .overlay {
                    VStack(alignment: .leading) {
                        HStack {
                            Image(systemName: "key.fill").font(.system(size: 22))
                            Spacer()
                            Image(systemName: "lock.fill").font(.system(size: 12)).foregroundColor(KakaTheme.violet)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(0..<8, id: \.self) { _ in Circle().frame(width: 5, height: 5) }
                        }
                    }.foregroundColor(.white).padding(15)
                }
                .offset(y: 7)
        }
        .frame(width: 125, height: 80)
        .padding(.vertical, 24)
        .accessibilityHidden(true)
    }
}

/// The switcher and the management screen share a file list and its ordering.
private struct KakaVaultDirectory: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.dynamicTypeSize) private var typeSize
    let managing: Bool

    private var names: [String] {
        let all = nav.vaultNames
        guard let pin = nav.library.pinned, all.contains(pin) else { return all }
        return [pin] + all.filter { $0 != pin }
    }

    var body: some View {
        let files = names
        VStack(spacing: 16) {
            KakaSafeIllustration()
                .frame(height: 112)
                .padding(.top, 14)
            #if os(macOS)
            Text(managing ? KakaPage.manageVaults.title : KakaPage.vaults.title)
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
            #endif
            VStack(spacing: 4) {
                HStack {
                    Text(KakaPage.vault.title).font(.headline)
                    Text(String(files.count)).font(.subheadline.monospacedDigit()).foregroundColor(KakaTheme.secondary)
                    Spacer(minLength: 8)
                    if !managing {
                        Button { nav.go(.manageVaults) } label: {
                            Label(KakaPage.manageVaults.title, systemImage: "slider.horizontal.3")
                                .font(.subheadline.weight(.medium))
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("vault.manage")
                    }
                }
                .padding(.horizontal, 5)
                if !files.isEmpty {
                    KakaPanel {
                        ForEach(files, id: \.self) { name in
                            if name != files.first { KakaDivider() }
                            fileRow(name)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            if managing {
                KakaHint(KakaL("选择一个保险库以更改名称或置顶。","Select a vault to rename or pin it."))
            }
            let oneColumn = typeSize.isAccessibilitySize || managing
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: oneColumn ? 1 : 2), spacing: 10) {
                KakaAction(KakaPage.createVault.title, icon: "plus") { nav.beginVaultCreation() }
                    .accessibilityIdentifier("vault.create")
                if !managing {
                    KakaAction(KakaL("打开已有保险库", "Open existing vault"), icon: "folder", primary: false) {
                        nav.chooseVaultFile()
                    }.accessibilityIdentifier("vault.open")
                }
            }
            if !managing {
                #if os(macOS)
                Button { nav.returnToWelcome() } label: {
                    Label(KakaL("欢迎窗口", "Welcome Window"), systemImage: "macwindow")
                        .frame(minHeight: 34).contentShape(Rectangle())
                }.foregroundColor(KakaTheme.secondary)
                #endif
                if files.contains(nav.vaultName) { KakaExportVaultButton() }
            }
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    private func fileRow(_ name: String) -> some View {
        let active = nav.vaultName == name
        let pinned = nav.library.pinned == name
        let location = nav.library.location(name)
        let folder = (location as NSString).deletingLastPathComponent
        let filename = name + KakaVaultStore.suffix
        return Button {
            if managing {
                nav.editingVault = name
                nav.go(.renameVault)
            } else {
                nav.openVault(name)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "doc.fill").font(.system(size: 36))
                    .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.9)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                    .overlay(KakaMark(size: 17).offset(y: 3))
                    .frame(width: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(verbatim: filename).font(.body.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                        if pinned {
                            Image(systemName: "pin.fill").font(.caption).foregroundColor(KakaTheme.secondary)
                                .accessibilityLabel(Text(KakaL("置顶保险库", "Pin vault")))
                        }
                    }
                    if !folder.isEmpty {
                        Text(verbatim: folder).font(.subheadline).lineLimit(1).truncationMode(.middle)
                            .foregroundColor(KakaTheme.secondary)
                    }
                }
                Spacer(minLength: 0)
                if active {
                    Image(systemName: "checkmark.circle.fill").font(.title3)
                        .foregroundColor(KakaTheme.tint).accessibilityLabel(Text(KakaL("当前使用","Current")))
                }
                if managing {
                    Image(systemName: "chevron.forward").font(.caption.bold())
                        .foregroundColor(KakaTheme.muted).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 64)
            .background(active ? KakaTheme.tint.opacity(0.10) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.99))
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(Text(verbatim: location))
    }
}

/// The file exporter writes an immutable snapshot of the verified vault.
struct KakaVaultCopy: FileDocument {
    static let type = UTType(exportedAs: "com.kakainc.passlock.vault", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type] }
    let data: Data

    init(current nav: KakaNavigator) throws { data = try nav.exportCurrentVault() }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct KakaExportVaultButton: View {
    @EnvironmentObject private var nav: KakaNavigator
    @State private var copy: KakaVaultCopy?
    @State private var filename = ""
    @State private var presenting = false
    private var label: String {
        #if os(macOS)
        return KakaL("导出保险库副本…", "Export Vault Copy…")
        #else
        return KakaL("将副本存储到“文件”…", "Save a Copy to Files…")
        #endif
    }

    var body: some View {
        Button {
            do {
                filename = nav.vaultName
                copy = try KakaVaultCopy(current: nav)
                presenting = true
            } catch {
                nav.fileError = KakaVaultLibrary.explanation(error)
            }
        } label: {
            Label(label, systemImage: "square.and.arrow.up")
                .font(.subheadline.weight(.medium)).frame(minHeight: 44).contentShape(Rectangle())
        }
        .foregroundColor(KakaTheme.tint)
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
