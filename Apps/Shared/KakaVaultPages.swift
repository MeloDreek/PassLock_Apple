import SwiftUI
import PassLockKit
import UniformTypeIdentifiers
#if os(macOS)
import AppKit

struct KakaVaultPath: View {
    @EnvironmentObject private var nav: KakaNavigator
    let name: String
    @State private var hovered = false

    var body: some View {
        let path = nav.library.location(name)
        let reveal = KakaL("在访达中显示", "Show in Finder")
        Button {
            do { try nav.library.showInFinder(name) }
            catch { nav.fileError = KakaVaultLibrary.explanation(error) }
        } label: {
            Text(verbatim: path)
                .underline(hovered)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .leftToRight)
                .foregroundColor(hovered ? KakaTheme.tint : KakaTheme.secondary)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(reveal)
        .accessibilityLabel(Text(verbatim: reveal + " · " + path))
        .accessibilityIdentifier("vault.showInFinder")
    }
}
#endif

struct KakaVaultPages: View {
    @EnvironmentObject private var nav: KakaNavigator
    let page: KakaPage
    var column = false
    #if os(macOS)
    @FocusState private var searchFocused: Bool
    #else
    @State private var showingSearch = false
    #endif

    @ViewBuilder var body: some View {
        switch page {
        case .vault where nav.items.isEmpty:
            empty
        case .search where nav.items.isEmpty:
            ScrollView { empty.padding(.horizontal, 18) }
        case .vault, .search:
            searchableList
                .onSubmit(of: .search) { nav.rememberVaultSearch() }
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .disableAutocorrection(true)
        case .manageVaults:
            KakaVaultDirectory()
        case .createVault, .renameVault:
            KakaVaultNameForm(editing: page == .renameVault)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var searchableList: some View {
        let prompt = Text(KakaL("搜索名称、类型或网站", "Search titles, categories or sites"))
        let list = KakaVaultList(page: page, column: column)
        #if os(macOS)
        let searchable = list.searchable(text: $nav.query, placement: .toolbar, prompt: prompt)
        if #available(macOS 15, *) {
            searchable.searchFocused($searchFocused)
                .task(id: nav.searchFocusRequest) {
                    guard nav.searchFocusRequest != nil, nav.page == .vault else { return }
                    searchFocused = true
                    nav.searchFocusRequest = nil
                }
        } else {
            searchable.task(id: nav.searchFocusRequest) {
                guard nav.searchFocusRequest != nil, nav.page == .vault else { return }
                let items = KakaMenuAnchor.activeWindow(for: nav)?.toolbar?.items ?? []
                items.compactMap { $0 as? NSSearchToolbarItem }.first?.beginSearchInteraction()
                nav.searchFocusRequest = nil
            }
        }
        #else
        let placement = SearchFieldPlacement.navigationBarDrawer(displayMode: .always)
        if #available(iOS 17, *), page == .search {
            // The iPad sidebar also provides a direct entry into search.
            list.searchable(text: $nav.query, isPresented: $showingSearch, placement: placement, prompt: prompt)
                .onAppear { if nav.query.isEmpty { showingSearch = true } }
        } else {
            list.searchable(text: $nav.query, placement: placement, prompt: prompt)
        }
        #endif
    }

    private var empty: some View {
        VStack(spacing: 0) {
            KakaEmptyVaultArt()
            Text(KakaL("还没有项目", "No items yet"))
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text(KakaL("从登录项开始，或添加银行卡、证件、私密笔记和图片。",
                       "Start with a login, or add a card, identity document, secure note or photos."))
                .foregroundColor(KakaTheme.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 350)
                .padding(.top, 10)
            Button { nav.go(.add) } label: {
                Label(KakaPage.add.title, systemImage: "plus")
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundColor(KakaTheme.onBrand)
                    .background(KakaTheme.brandGradient, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
                    .shadow(color: KakaTheme.selection.opacity(0.26), radius: 14, y: 6)
                    .contentShape(Capsule())
            }
            .buttonStyle(KakaPressStyle())
            .accessibilityIdentifier("vault.empty.add")
            .padding(.top, 30)
            KakaLegacyLink().padding(.top, 10)
            #if os(macOS)
            if !nav.vaultName.isEmpty { KakaVaultPath(name: nav.vaultName).padding(.top, 12) }
            #endif
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 20)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
    }
}

private extension KakaNavigator {
    // Keep explicit submissions and searches used to open an item, never every keystroke.
    func rememberVaultSearch() {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, term.count <= 128 else { return }
        let older = recentSearches.filter { $0.localizedCaseInsensitiveCompare(term) != .orderedSame }
        recentSearches = [term] + older.prefix(7)
    }
}

// isSearching is available only below the system search field.
private struct KakaVaultList: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isSearching) private var isSearching
    let page: KakaPage
    let column: Bool
    @State private var sorting: KakaVaultOrder = .updated

    private var accent: Color { nav.theme.accent }
    private var favorites: String { KakaL("收藏", "Favorites") }
    private var allItems: String { KakaL("全部项目", "All Items") }
    private var categoryTitle: String {
        nav.filter?.title ?? (nav.favoritesOnly ? favorites : allItems)
    }
    private var query: String { nav.query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searching: Bool { page == .search || isSearching || !query.isEmpty }

    // Search the visible metadata of the whole vault independently of the list filters.
    // Never match passwords, previous values, notes, private fields or attachments.
    private var rows: [KakaItem] {
        let term = query
        let search = searching
        let matches = nav.passwordFilter.map { nav.passwordCheck[$0] }
        return nav.items.filter { item in
            if search {
                return term.isEmpty || item.title.localizedStandardContains(term)
                    || item.kind.title.localizedStandardContains(term)
                    || item.subtitle.localizedStandardContains(term)
                    || item.websiteHosts.contains { $0.localizedStandardContains(term) }
            }
            return (nav.filter == nil || nav.filter == item.kind) && (!nav.favoritesOnly || item.favorite)
                && (matches?.contains(item.id) ?? true)
        }.sorted(by: sorting.precedes)
    }

    var body: some View {
        let items = rows
        return List {
            if searching {
                if query.isEmpty && !nav.recentSearches.isEmpty { recentSearches }
            } else if !nav.passwordCheck.checked.isEmpty {
                KakaSecurityFilters()
                    .listRowInsets(EdgeInsets())
                    .kakaPlainListRow()
            }
            Section {
                if items.isEmpty {
                    noMatches.kakaPlainListRow()
                } else {
                    ForEach(items) { item in
                        row(item)
                            .kakaGroupedRow(first: item.id == items.first?.id, last: item.id == items.last?.id)
                    }
                }
            } header: {
                controls(count: items.count)
            }
            if !searching {
                #if os(macOS)
                if !nav.vaultName.isEmpty {
                    KakaVaultPath(name: nav.vaultName)
                        .frame(maxWidth: .infinity)
                        .kakaPlainListRow()
                }
                #endif
                KakaLegacyLink()
                    .frame(maxWidth: .infinity)
                    .background(clearFilterArea)
                    .kakaPlainListRow()
            }
        }
        .kakaInsetGroupedList()
        .buttonStyle(.plain)
        .foregroundColor(KakaTheme.primary)
        .tint(accent)
        .background(clearFilterArea)
        .onChange(of: column ? items.map(\.id) : []) { ids in
            if column { nav.alignColumnSelection(with: ids) }
        }
        .onChange(of: nav.addPath.isEmpty) { closed in
            if column && closed { nav.alignColumnSelection(with: items.map(\.id)) }
        }
        .onAppear {
            if column { nav.alignColumnSelection(with: items.map(\.id)) }
        }
    }

    private var recentSearches: some View {
        Section {
            ForEach(nav.recentSearches, id: \.self) { term in
                Button {
                    nav.query = term
                    nav.rememberVaultSearch()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath").foregroundColor(accent)
                        Text(verbatim: term).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.backward").foregroundColor(KakaTheme.secondary)
                    }
                    .frame(minHeight: 40)
                    #if os(macOS)
                    .padding(.horizontal, 8)
                    #endif
                    .contentShape(Rectangle())
                }
                .privacySensitive()
                .kakaGroupedRow(first: term == nav.recentSearches.first, last: term == nav.recentSearches.last)
            }
        } header: {
            HStack {
                Text(KakaL("最近搜索", "Recent searches")).font(.headline)
                Spacer()
                Button(KakaL("清空记录", "Clear history")) { nav.recentSearches.removeAll() }
                    .foregroundColor(accent)
                    .accessibilityIdentifier("vault.search.clearHistory")
            }.textCase(nil)
        }
    }

    @ViewBuilder private var clearFilterArea: some View {
        if !searching && nav.passwordFilter != nil {
            Color.clear.contentShape(Rectangle()).onTapGesture(perform: clearFilter)
        }
    }

    private func clearFilter() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            nav.applyPasswordFilter(nil)
        }
    }

    private func controls(count: Int) -> some View {
        HStack(spacing: 6) {
            if searching {
                Text(query.isEmpty ? allItems : KakaL("搜索结果", "Results"))
                    .font(.headline).lineLimit(1).truncationMode(.middle)
            } else if let filter = nav.passwordFilter {
                Button(action: clearFilter) {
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
            Text(count.formatted()).font(.subheadline.monospacedDigit())
                .foregroundColor(KakaTheme.secondary)
            Spacer(minLength: 0)
            if !searching {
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
        .textCase(nil)
        .background(clearFilterArea)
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
            KakaGlyph(searching ? "magnifyingglass" : "line.3.horizontal.decrease.circle",
                      color: accent, size: 56)
            Text(KakaL("没有匹配的项目", "No matches")).font(.headline)
            if searching {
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
        let favorite = item.favorite ? KakaL("取消收藏", "Remove from Favorites") : KakaL("添加到收藏", "Add to Favorites")
        return Button {
            nav.rememberVaultSearch()
            if column { nav.selectInColumn(item) } else { nav.select(item) }
        } label: {
            HStack(spacing: 12) {
                KakaItemIcon(item: item, size: 41)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(verbatim: item.title).font(.body.weight(.semibold)).lineLimit(1)
                        if item.favorite {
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
                HStack(spacing: 5) {
                    if nav.passwordCheck[.weak].contains(item.id) { warning(.weak) }
                    if nav.passwordCheck[.reused].contains(item.id) { warning(.reused) }
                }
                Image(systemName: "chevron.forward").font(.caption.weight(.bold))
                    .foregroundColor(KakaTheme.muted).accessibilityHidden(true)
            }
            .frame(minHeight: 50)
            #if os(macOS)
            .padding(.horizontal, 8).padding(.vertical, 6)
            #endif
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? accent.opacity(0.18) : .clear))
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("vault.item." + item.id.uuidString)
        .contextMenu {
            if !item.password.isEmpty {
                Button { copyPassword(item) } label: { Label(KakaL("复制密码", "Copy password"), systemImage: "doc.on.doc") }
            }
            Button { nav.toggleFavorite(item) } label: {
                Label(favorite, systemImage: item.favorite ? "star.slash" : "star")
            }
        }
    }

    private func warning(_ issue: KakaPasswordCheck.Filter) -> some View {
        Image(systemName: issue.symbol)
            .font(.system(size: 11, weight: .semibold)).foregroundColor(.white)
            .frame(width: 22, height: 22)
            .background(issue.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityLabel(Text(issue.label))
            .help(issue.title)
    }

    private func copyPassword(_ item: KakaItem) {
        nav.toast(KakaClipboard.copy(item.password)
                  ? KakaL("已复制", "Copied")
                  : KakaL("复制失败", "Couldn’t copy"))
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
    private let card = RoundedRectangle(cornerRadius: 16, style: .continuous)
    private let highlight = LinearGradient(colors: [.white.opacity(0.58), .white.opacity(0.06), .white.opacity(0.24)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        ZStack {
            card.fill(LinearGradient(colors: [KakaTheme.tint, KakaTheme.selection], startPoint: .top, endPoint: .bottom))
                .overlay(card.strokeBorder(highlight)).rotationEffect(.degrees(-14)).offset(x: -34, y: -12)
            card.fill(LinearGradient(colors: [Color(white: 0.97), Color(white: 0.56)], startPoint: .top, endPoint: .bottom))
                .overlay(card.strokeBorder(highlight))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "photo.fill").font(.system(size: 26))
                        .foregroundColor(KakaTheme.tint).padding(10)
                }
                .rotationEffect(.degrees(13)).offset(x: 42, y: -25)
            card.fill(LinearGradient(colors: [Color(white: 0.29), Color(white: 0.105), Color(white: 0.16)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(card.strokeBorder(highlight, lineWidth: 1.2))
                .shadow(color: .black.opacity(0.3), radius: 9, y: 6)
                .overlay {
                    VStack(alignment: .leading) {
                        HStack {
                            Image(systemName: "key.fill").font(.system(size: 27))
                            Spacer()
                            Image(systemName: "lock.fill").font(.system(size: 14)).foregroundColor(KakaTheme.tint)
                        }
                        Spacer()
                        HStack(spacing: 7) {
                            ForEach(0..<8, id: \.self) { _ in Circle().frame(width: 6, height: 6) }
                        }
                    }.foregroundColor(.white).padding(18)
                }
                .offset(y: 12)
        }
        .frame(width: 152, height: 98)
        .padding(.top, 52).padding(.bottom, 46)
        .accessibilityHidden(true)
    }
}

/// A small file wallet identifies the vault directory, even before a file is selected.
private struct KakaDirectoryArt: View {
    var body: some View {
        let face = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack {
            face.fill(KakaTheme.rgb(0x5531BE))
                .frame(width: 108, height: 68)
            card(color: KakaTheme.rgb(0xAC91FF)).rotationEffect(.degrees(-12)).offset(x: -14, y: -10)
            card(color: KakaTheme.rgb(0xF2EFFF)).rotationEffect(.degrees(10)).offset(x: 14, y: -8)
            face.fill(LinearGradient(colors: [KakaTheme.rgb(0xAB85FF), KakaTheme.selection, KakaTheme.rgb(0x5227C5)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(face.strokeBorder(.white.opacity(0.28)))
                .overlay(Image(systemName: "lock.fill").font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white))
                .frame(width: 112, height: 60)
                .offset(y: 10)
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(KakaTheme.tint)
                .frame(width: 34, height: 34)
                .background(.white, in: Circle())
                .shadow(color: .black.opacity(0.17), radius: 4, y: 2)
                .offset(x: 47, y: 30)
        }
        .frame(width: 144, height: 110)
        .shadow(color: KakaTheme.selection.opacity(0.23), radius: 13, y: 6)
        .accessibilityHidden(true)
    }

    private func card(color: Color) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(color)
            .frame(width: 62, height: 66)
            .overlay(alignment: .topLeading) {
                Capsule().fill(KakaTheme.selection.opacity(0.28))
                    .frame(width: 30, height: 4).padding(10)
            }
    }
}

struct KakaNewVaultButton: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Button { nav.beginVaultCreation() } label: {
            Label(KakaPage.createVault.title, systemImage: "plus")
                .labelStyle(.iconOnly)
                .foregroundStyle(KakaTheme.tint)
        }
        .help(KakaPage.createVault.title)
        .accessibilityIdentifier("vault.create")
    }
}
private struct KakaVaultDirectory: View {
    @EnvironmentObject private var nav: KakaNavigator
    @State private var exportSelection: String?

    private var names: [String] {
        let all = nav.vaultNames
        guard let pin = nav.library.pinned, all.contains(pin) else { return all }
        return [pin] + all.filter { $0 != pin }
    }

    var body: some View {
        let files = names
        VStack(spacing: 22) {
            KakaDirectoryArt()
            if files.isEmpty {
                KakaHint(KakaL("新建或打开的保险库会显示在这里。", "Vaults you create or open will appear here."))
            } else {
                KakaPanel {
                    ForEach(files, id: \.self) { name in
                        if name != files.first { KakaDivider() }
                        fileRow(name)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                backup(files)
            }
        }
    }

    private func fileRow(_ name: String) -> some View {
        let active = nav.vaultName == name
        let filename = name + KakaVaultStore.suffix
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Button { nav.openVault(name) } label: {
                    HStack(spacing: 12) {
                        KakaGlyph(active ? "lock.shield.fill" : "lock.shield", color: KakaTheme.tint)
                            .accessibilityHidden(true)
                        HStack(spacing: 6) {
                            Text(verbatim: filename)
                                .font(.body.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                            if nav.library.pinned == name {
                                Image(systemName: "pin.fill").font(.caption).foregroundColor(KakaTheme.tint)
                                    .accessibilityLabel(Text(KakaL("置顶保险库", "Pin vault")))
                            }
                        }
                        Spacer(minLength: 0)
                        if active {
                            Image(systemName: "checkmark.circle.fill").font(.title3)
                                .foregroundColor(KakaTheme.tint).accessibilityLabel(Text(KakaL("当前使用", "Current")))
                        }
                    }
                    .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
                    #if os(iOS)
                    .padding(.vertical, 6)
                    #endif
                    .contentShape(Rectangle())
                }
                .buttonStyle(KakaPressStyle(pressedScale: 0.99))
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityHint(Text(KakaL("切换保险库", "Switch Vault")))
                .help(Text(verbatim: nav.library.location(name)))
                #if os(macOS)
                KakaVaultPath(name: name)
                    .padding(.leading, 64).padding(.bottom, 12)
                #endif
            }
            Button {
                nav.editingVault = name
                nav.go(.renameVault)
            } label: {
                Image(systemName: "pencil").font(.body.weight(.semibold))
                    .foregroundColor(KakaTheme.tint)
                    .frame(width: 32, height: 32)
                    .background(KakaTheme.tint.opacity(0.12), in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .padding(.trailing, 8)
            .accessibilityLabel(Text(verbatim: KakaPage.renameVault.title + " · " + filename))
            .help(KakaPage.renameVault.title)
            .accessibilityIdentifier("vault.edit")
        }
        .background(active ? KakaTheme.tint.opacity(0.08) : .clear)
    }

    private func backup(_ files: [String]) -> some View {
        let source = Binding<String>(
            get: {
                if let exportSelection, files.contains(exportSelection) { return exportSelection }
                if files.contains(nav.vaultName) { return nav.vaultName }
                return files.first ?? ""
            },
            set: { exportSelection = $0 }
        )
        return VStack(spacing: 10) {
            KakaSection(KakaPage.introBackup.title) {
                if files.count > 1 {
                    KakaMenuRow(identifier: "vault.export.source", title: KakaPage.vault.title, icon: "lock.shield",
                                selection: source, options: files, label: { $0 + KakaVaultStore.suffix })
                    KakaDivider()
                }
                KakaCloudBackupHint().padding(16)
                KakaExportVaultButton(vault: source.wrappedValue)
                    .id(source.wrappedValue)
                    .padding([.horizontal, .bottom], 16)
            }
            KakaHint(KakaL("请妥善保管副本。拿到文件的人可以在另一台设备上用本应用打开它。",
                           "Keep your backup private. Anyone with the file can open it in the app on another device."))
        }
    }
}

/// The file exporter writes an immutable snapshot of the verified vault.
struct KakaVaultCopy: FileDocument {
    static let type = UTType(exportedAs: "com.kakainc.passlock.vault", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type] }
    let data: Data

    @MainActor init(named name: String, in nav: KakaNavigator) async throws {
        if name == nav.vaultName {
            data = try nav.exportCurrentVault()
        } else {
            // Validate an unopened vault without changing the active vault or recents.
            let bytes = try nav.library.exportData(for: name)
            data = try await Task.detached(priority: .userInitiated) {
                try KakaVaultSnapshot(name: name, bytes: bytes).bytes
            }.value
        }
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct KakaCloudBackupHint: View {
    var body: some View {
        Text(KakaL("建议在保存窗口中选择 iCloud 云盘。内容更改后，请重新备份。",
                   "Choose iCloud Drive in the save dialog. Back up again after making changes."))
            .font(.subheadline).foregroundColor(KakaTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KakaExportVaultButton: View {
    @EnvironmentObject private var nav: KakaNavigator
    var vault: String?
    @State private var preparing: String?
    @State private var copy: KakaVaultCopy?
    @State private var filename = ""
    @State private var presenting = false
    private var label: String { KakaL("备份副本到 iCloud", "Back Up a Copy to iCloud") }

    var body: some View {
        Group {
            if let vault {
                KakaAction(label, icon: "icloud.and.arrow.up") { preparing = vault }
            } else {
                Button { preparing = nav.vaultName } label: {
                    Label(label, systemImage: "icloud.and.arrow.up")
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44).contentShape(Rectangle())
                }
                .foregroundColor(KakaTheme.tint)
            }
        }
        .disabled(preparing != nil || presenting)
        .accessibilityIdentifier("vault.saveCopy")
        .task(id: preparing) {
            guard let name = preparing else { return }
            defer { preparing = nil }
            do {
                let document = try await KakaVaultCopy(named: name, in: nav)
                guard !Task.isCancelled, name == (vault ?? nav.vaultName) else { return }
                filename = try KakaVaultStore.backupName(for: name)
                copy = document
                presenting = true
            } catch {
                if !Task.isCancelled { nav.fileError = KakaVaultLibrary.explanation(error) }
            }
        }
        .fileExporter(isPresented: $presenting, document: copy, contentType: KakaVaultCopy.type,
                      defaultFilename: filename) { result in
            switch result {
            case .success:
                nav.reviewMilestone.send(.routine)
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { nav.toast(error.localizedDescription) }
            }
        }
        .onChange(of: presenting) { visible in
            if !visible { copy = nil }
        }
    }
}
