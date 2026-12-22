import SwiftUI

/// Ephemeral draft shared only by the editor and its pickers.
struct KakaDetailDraft {
    var owner: KakaPage?
    var title = ""
    var account = ""
    var password = ""
    var site = ""
    var note = ""
    var photos: [Int] = []
    var favorite = false
    var preview = 0
}

struct KakaDetailPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.scenePhase) private var scenePhase
    @State private var showing: Int?
    @State private var query = ""

    private var item: KakaItem { nav.selected }
    private var accent: Color { nav.theme.accent }
    private var editPage: KakaPage {
        switch item.kind {
        case .login: return .editLogin
        case .note: return .editNote
        case .photos: return .editPhotos
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .login, .note, .photos: detail
            case .history: history
            case .add: choices
            case .newLogin, .newNote, .newPhotos, .editLogin, .editNote, .editPhotos: editor
            case .photoPreview: preview
            case .photoSource: photoSource
            case .delete: deletePrompt
            case .websites, .usernames: suggestions
            default: EmptyView()
            }
        }
        .onChange(of: scenePhase) { _ in showing = nil }
        .onChange(of: item.id) { _ in showing = nil }
        .onChange(of: page) { _ in showing = nil }
    }

    // MARK: - Item

    @ViewBuilder private var detail: some View {
        HStack(spacing: 12) {
            KakaItemIcon(item: item, size: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(nav.vaultName).font(.subheadline).foregroundColor(KakaTheme.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                KakaCircleButton(item.favorite ? "star.fill" : "star",
                                 item.favorite ? KakaL("取消收藏", "Unfavorite") : KakaL("收藏", "Favorite"),
                                 item.favorite ? accent : KakaTheme.secondary) {
                    nav.toggleFavorite(item)
                }
                KakaCircleButton("pencil", KakaL("编辑", "Edit"), accent) { nav.go(editPage) }
            }
        }.padding(.horizontal, 4).padding(.vertical, 4)

        if page == .login {
            KakaPanel {
                valueRow(KakaL("用户名", "Username"), value: item.account)
                KakaDivider()
                valueRow(KakaL("密码", "Password"), value: item.password, secret: 0)
                if !item.site.isEmpty {
                    KakaDivider()
                    valueRow(KakaL("网址", "Website"), value: item.site)
                }
                KakaDivider()
                KakaRow(KakaL("历史密码", "Password history"), icon: "clock.arrow.circlepath",
                        color: KakaTheme.blue, value: "2") { nav.go(.history) }
            }
        }
        if page == .photos { pictureGrid }
        if !item.note.isEmpty {
            KakaPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(page == .note ? KakaL("私密笔记", "Private note") : KakaL("备注", "Additional notes"),
                              systemImage: "note.text")
                            .font(.subheadline.weight(.semibold)).foregroundColor(accent)
                        Spacer()
                        copyButton()
                    }
                    Text(item.note).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 7)
                }.padding(.horizontal, 16).padding(.vertical, 8)
            }
        }
        if page != .photos && item.images > 0 { pictureGrid }
        KakaPanel {
            KakaRow(KakaL("导出此项目", "Export item"), icon: "square.and.arrow.up",
                    color: accent, value: ".passlock") {
                nav.exportSingle = true
                nav.go(.export)
            }
            KakaDivider()
            KakaRow(KakaL("删除项目", "Delete item"), icon: "trash", color: KakaTheme.red) {
                nav.go(.delete)
            }
        }
    }

    private func iconButton(_ icon: String, _ title: String, tint: Color? = nil,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .medium))
                .foregroundColor(tint ?? accent).frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(Text(title)).help(title)
    }

    private func copyButton() -> some View {
        iconButton("doc.on.doc", KakaL("复制", "Copy")) {
            nav.toast(KakaL("复制演示，未写入剪贴板。", "Preview only. Clipboard unchanged."))
        }
    }

    private func eye(_ key: Int) -> some View {
        let visible = showing == key
        return iconButton(visible ? "eye.slash" : "eye",
                          visible ? KakaL("隐藏密码", "Hide password") : KakaL("显示密码", "Show password"),
                          tint: KakaTheme.secondary) {
            showing = visible ? nil : key
        }
    }

    private func valueRow(_ title: String, value: String, secret: Int? = nil) -> some View {
        let masked = secret != nil && showing != secret
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline).foregroundColor(KakaTheme.secondary)
                Text(verbatim: masked ? "••••••••••••" : value)
                    .font(secret == nil ? .body.weight(.medium) : .system(.body, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitive(secret != nil)
                    .accessibilityHidden(secret != nil)
            }
            Spacer(minLength: 4)
            if let key = secret { eye(key) }
            copyButton()
        }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 12)
    }

    private var history: some View {
        VStack(spacing: 16) {
            KakaPanel {
                valueRow(KakaL("当前密码", "Current password"), value: item.password, secret: 0)
            }
            KakaSection(KakaL("之前使用的密码", "Previous passwords")) {
                valueRow("2026-11-16  ·  iPhone", value: "Demo-Tide-39", secret: 1)
                KakaDivider()
                valueRow("2026-08-21  ·  Mac", value: "Demo-Field-28", secret: 2)
            }
            KakaHint(KakaL("自动填充只使用当前密码。", "AutoFill only uses the current password."))
        }
    }

    @ViewBuilder private var choices: some View {
        KakaSection(KakaL("新建", "Create")) {
            KakaRow(KakaL("登录密码", "Login"), icon: "key.fill", color: accent,
                    detail: KakaL("账号、密码、网址和图片", "Account, password, website and photos")) { nav.go(.newLogin) }
            KakaDivider()
            KakaRow(KakaL("私密笔记", "Private note"), icon: "note.text", color: KakaTheme.mint,
                    detail: KakaL("保存重要文字和备忘", "Keep important notes together")) { nav.go(.newNote) }
            KakaDivider()
            KakaRow(KakaL("私密图片", "Private photos"), icon: "photo.on.rectangle", color: KakaTheme.blue,
                    detail: KakaL("将多张图片存为一组", "Group related photos")) { nav.go(.newPhotos) }
        }
        #if os(iOS)
        KakaPanel {
            KakaRow(KakaPage.generator.title, icon: "dice.fill", color: accent) { nav.go(.generator) }
        }
        #endif
        KakaSection(KakaPage.passwordImport.title) {
            ForEach(KakaImportSource.allCases) { source in
                if source != KakaImportSource.allCases.first { KakaDivider() }
                KakaRow(source.title, icon: source.symbol, color: accent) { source.open(in: nav) }
            }
        }
    }

    // MARK: - Editor

    private var isLogin: Bool { page == .newLogin || page == .editLogin }
    private var isNote: Bool { page == .newNote || page == .editNote }
    private var isEditor: Bool { isLogin || isNote || page == .newPhotos || page == .editPhotos }

    private func prepareEditor() {
        if nav.draft.owner != page {
            switch page {
            case .editLogin, .editNote, .editPhotos:
                nav.draft = KakaDetailDraft(owner: page, title: item.title, account: item.account,
                                            password: item.password, site: item.site, note: item.note,
                                            photos: Array(0..<item.images), favorite: item.favorite)
            default:
                nav.draft = KakaDetailDraft(owner: page)
            }
        }
        if isLogin && !nav.generated.isEmpty {
            nav.draft.password = nav.generated
            nav.generated = ""
        }
    }

    private var editor: some View {
        VStack(spacing: 16) {
            KakaPanel {
                entry(KakaL("标题", "Title"), text: $nav.draft.title)
                if isLogin {
                    KakaDivider()
                    entry(KakaL("用户名", "Username"), text: $nav.draft.account, picker: .usernames)
                    KakaDivider()
                    entry(KakaL("密码", "Password"), text: $nav.draft.password, secret: true)
                    KakaDivider()
                    entry(KakaL("网址", "Website"), text: $nav.draft.site, picker: .websites)
                    KakaDivider()
                    KakaRow(KakaL("生成密码", "Generate password"), icon: "wand.and.stars", color: accent) {
                        nav.go(.generator)
                    }
                }
            }
            if !isLogin && !isNote { pictureGrid }
            KakaPanel {
                VStack(alignment: .leading, spacing: 8) {
                    let label = isNote ? KakaL("正文", "Note text") : KakaL("备注", "Additional notes")
                    Text(label).font(.subheadline).foregroundColor(KakaTheme.secondary)
                    Group {
                        if #available(iOS 16, macOS 13, *) {
                            TextEditor(text: $nav.draft.note).scrollContentBackground(.hidden)
                        } else { TextEditor(text: $nav.draft.note) }
                    }
                        .font(.body).frame(minHeight: isNote ? 150 : 70)
                        .accessibilityLabel(Text(label))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }.padding(16)
            }
            if isLogin || isNote { pictureGrid }
            KakaPanel {
                KakaToggle(KakaL("收藏", "Favorite"), icon: "star.fill", color: accent, isOn: $nav.draft.favorite)
                KakaDivider()
                KakaRow(KakaL("保险库", "Vault"), icon: "lock.fill", color: KakaTheme.mint,
                        value: nav.vaultName, chevron: false)
            }
            KakaAction(KakaL("保存", "Save"), icon: "checkmark") {
                nav.back()
                nav.toast(KakaL("仅预览，未保存更改", "Preview only. Changes were not saved."))
            }
        }.onAppear(perform: prepareEditor)
    }

    private func entry(_ label: String, text: Binding<String>, picker: KakaPage? = nil,
                       secret: Bool = false) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(label).font(.subheadline).foregroundColor(KakaTheme.secondary)
                Group {
                    if secret && showing != 0 {
                        SecureField(label, text: text)
                    } else {
                        TextField(label, text: text)
                    }
                }.textFieldStyle(.plain).disableAutocorrection(true).privacySensitive(secret)
            }.frame(minHeight: 44)
            if secret { eye(0) }
            if let picker = picker {
                let sites = picker == .websites
                iconButton(sites ? "bookmark" : "person.crop.circle",
                           sites ? KakaL("收藏的网站", "Favorite websites") : KakaL("常用用户名", "Saved usernames")) {
                    nav.go(picker)
                }
            }
        }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 11)
    }

    private var suggestions: some View {
        let sites = page == .websites
        let values = nav.items.filter { $0.kind == .login }.map { sites ? $0.site : $0.account }
        let matches = Set(values.filter { !$0.isEmpty && (query.isEmpty || $0.localizedCaseInsensitiveContains(query)) }).sorted()
        return VStack(spacing: 16) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(KakaTheme.secondary)
                TextField(KakaL("搜索", "Search"), text: $query)
                    .textFieldStyle(.plain).disableAutocorrection(true)
                if !query.isEmpty {
                    iconButton("xmark.circle.fill", KakaL("清除", "Clear")) { query = "" }
                }
            }.padding(.horizontal, 16).frame(minHeight: 48).kakaGlass()
            if matches.isEmpty {
                KakaHint(KakaL("找不到匹配的项目", "No matching items"))
            } else {
                KakaPanel {
                    ForEach(matches, id: \.self) { value in
                        if value != matches.first { KakaDivider() }
                        KakaRow(value, icon: sites ? "globe" : "person.fill", color: sites ? KakaTheme.blue : accent) {
                            if sites { nav.draft.site = value }
                            else { nav.draft.account = value }
                            nav.back()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Photos

    private var pictureGrid: some View {
        let ids = isEditor ? nav.draft.photos : Array(0..<item.images)
        return KakaPanel {
            if !ids.isEmpty {
                HStack {
                    Label(KakaL("图片", "Photos"), systemImage: "photo.on.rectangle")
                        .font(.subheadline.weight(.semibold)).foregroundColor(accent)
                    Spacer()
                    Text(String(ids.count)).font(.subheadline).foregroundColor(KakaTheme.secondary)
                }.padding(.horizontal, 16).padding(.top, 15)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(ids, id: \.self) { id in
                        VStack(spacing: 0) {
                            Button {
                                if !isEditor { nav.draft = KakaDetailDraft(photos: ids) }
                                nav.draft.preview = id
                                nav.go(.photoPreview)
                            } label: {
                                KakaArtwork(index: id).frame(height: 98)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .accessibilityLabel(Text(KakaL("查看图片", "View photo") + " \(id + 1)"))
                            if isEditor {
                                HStack(spacing: 0) {
                                    iconButton("arrow.backward", KakaL("前移", "Move earlier")) {
                                        movePhoto(id, by: -1)
                                    }.disabled(id == ids.first).opacity(id == ids.first ? 0.3 : 1)
                                    iconButton("arrow.forward", KakaL("后移", "Move later")) {
                                        movePhoto(id, by: 1)
                                    }.disabled(id == ids.last).opacity(id == ids.last ? 0.3 : 1)
                                    iconButton("trash", KakaL("移除图片", "Remove photo"), tint: KakaTheme.red) {
                                        nav.draft.photos.removeAll { $0 == id }
                                    }
                                }
                            }
                        }
                    }
                }.padding(14)
            }
            if isEditor {
                if !ids.isEmpty { KakaDivider() }
                KakaRow(KakaL("添加图片", "Add photo"), icon: "plus", color: accent) {
                    nav.go(.photoSource)
                }
            }
        }
    }

    private func movePhoto(_ id: Int, by offset: Int) {
        guard let i = nav.draft.photos.firstIndex(of: id),
              nav.draft.photos.indices.contains(i + offset) else { return }
        nav.draft.photos.swapAt(i, i + offset)
    }

    private var preview: some View {
        let ids = nav.draft.photos.isEmpty ? Array(0..<max(1, item.images)) : nav.draft.photos
        let current = ids.firstIndex(of: nav.draft.preview) ?? 0
        return VStack(spacing: 16) {
            KakaArtwork(index: ids[current]).frame(height: 294)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            HStack(spacing: 26) {
                KakaCircleButton("chevron.backward", KakaL("上一张", "Previous photo")) {
                    nav.draft.preview = ids[(current + ids.count - 1) % ids.count]
                }
                Text(verbatim: "\(current + 1) / \(ids.count)").font(.headline.monospacedDigit())
                KakaCircleButton("chevron.forward", KakaL("下一张", "Next photo")) {
                    nav.draft.preview = ids[(current + 1) % ids.count]
                }
            }.disabled(ids.count == 1)
        }
    }

    private func addPhoto() {
        nav.draft.photos.append((nav.draft.photos.max() ?? -1) + 1)
        nav.back()
        nav.toast(KakaL("已添加示例图片", "Sample photo added"))
    }

    private var photoSource: some View {
        KakaPanel {
            KakaRow(KakaL("从照片中选取", "Choose from Photos"), icon: "photo", color: KakaTheme.blue, action: addPhoto)
            #if os(iOS)
            KakaDivider()
            KakaRow(KakaL("拍照", "Take photo"), icon: "camera.fill", color: accent, action: addPhoto)
            KakaDivider()
            KakaRow(KakaL("扫描文稿", "Scan documents"), icon: "doc.viewfinder", color: KakaTheme.mint, action: addPhoto)
            #endif
            KakaDivider()
            KakaRow(KakaL("从文件中选取", "Choose from Files"), icon: "folder.fill", color: KakaTheme.mint, action: addPhoto)
        }
    }

    private var deletePrompt: some View {
        KakaPanel {
            VStack(spacing: 16) {
                KakaItemIcon(item: item, size: 66)
                Text(item.title).font(.title2.weight(.bold))
                Text(KakaL("项目及其附件将从本机保险库移除。已导出的副本会保留。", "This item and its attachments will be removed from the local vault. Exported copies will remain."))
                    .foregroundColor(KakaTheme.secondary).fixedSize(horizontal: false, vertical: true)
                Button(role: .destructive) {
                    nav.home()
                    nav.toast(KakaL("仅预览，未删除项目", "Preview only. No items were deleted."))
                } label: {
                    Label(KakaL("删除项目", "Delete item"), systemImage: "trash")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundColor(KakaTheme.red).background(KakaTheme.red.opacity(0.13), in: Capsule())
                }
                KakaAction(KakaL("取消", "Cancel"), icon: "", primary: false) { nav.back() }
            }.multilineTextAlignment(.center).padding(20)
        }
    }
}
