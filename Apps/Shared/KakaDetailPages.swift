import SwiftUI
import PassLockKit
import ImageIO
import UniformTypeIdentifiers
import PhotosUI
#if os(iOS)
import UIKit
#else
import AppKit
import CoreTransferable
#endif

@MainActor enum KakaClipboard {
    @discardableResult static func copy(_ value: String) -> Bool {
        guard !value.isEmpty else { return false }
        let delay: TimeInterval?
        switch UserDefaults.standard.integer(forKey: "PassLock.v3.clipboardDelay") {
        case 1: delay = 60
        case 2: delay = 300
        case 3: delay = nil
        default: delay = 30
        }
        #if os(iOS)
        var options: [UIPasteboard.OptionsKey: Any] = [.localOnly: true]
        if let delay = delay { options[.expirationDate] = Date().addingTimeInterval(delay) }
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: value]], options: options)
        return true
        #else
        let board = NSPasteboard.general
        board.clearContents()
        let item = NSPasteboardItem()
        item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        guard item.setString(value, forType: .string), board.writeObjects([item]) else { return false }
        if let delay = delay {
            // Never clear a newer copy, even if its text happens to match.
            let change = board.changeCount
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if NSPasteboard.general.changeCount == change { NSPasteboard.general.clearContents() }
            }
        }
        return true
        #endif
    }
}

struct KakaDetailPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealed: String?
    @State private var deleting: UUID?
    @State private var restoring: UUID?
    @State private var importing = false

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .add: choices
            case .newItem, .editItem:
                VStack(spacing: 16) { editor }
                    #if os(iOS)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button(KakaL("保存", "Save"), action: nav.saveItem)
                                .disabled(!readyToSave)
                                .accessibilityIdentifier("item.save.toolbar")
                        }
                    }
                    #endif
            case .record:
                if let item = nav.selected {
                    detail(item)
                } else {
                    KakaGlyph("line.3.horizontal.decrease.circle", color: KakaTheme.tint, size: 54)
                    Text(KakaL("没有匹配的项目", "No matches")).font(.headline)
                }
            case .history:
                if let item = nav.selected { history(item) }
            default: EmptyView()
            }
        }
        .privacySensitive()
        .onAppear(perform: acceptGeneratedPassword)
        .onChange(of: nav.page) { _ in
            revealed = nil
            acceptGeneratedPassword()
        }
        .onChange(of: nav.selected?.id) { _ in
            revealed = nil
            deleting = nil
            restoring = nil
        }
        .onChange(of: scenePhase) { _ in revealed = nil }
        .onDisappear { revealed = nil }
    }

    // MARK: - Choose a template

    @ViewBuilder private var choices: some View {
        let common: [KakaKind] = [.login, .password, .note, .card, .wifi, .photos]
        let personal: [KakaKind] = [.identity, .passport, .bank, .membership]
        KakaPanel {
            KakaRow(KakaL("从 .passlock 导入", "Import from .passlock"), icon: "square.and.arrow.down.fill",
                    color: KakaTheme.tint, action: nav.chooseVaultFile)
                .accessibilityIdentifier("item.import.passlock")
        }
        kindGroup(KakaL("常用", "Essentials"), common)
        kindGroup(KakaL("身份与财务", "Identity & finances"), personal)
        kindGroup(KakaL("账户与技术", "Accounts & technology"),
                  KakaKind.allCases.filter { !common.contains($0) && !personal.contains($0) })
        KakaSection(KakaPage.passwordImport.title) {
            ForEach(KakaImportSource.allCases) { source in
                if source != KakaImportSource.allCases.first { KakaDivider() }
                KakaRow(source.title, icon: source.symbol, color: sourceTint(source)) { source.open(in: nav) }
                    .accessibilityIdentifier("item.import." + source.rawValue)
            }
        }
    }

    private func sourceTint(_ source: KakaImportSource) -> Color {
        switch source {
        case .google: return .blue
        case .microsoft: return .teal
        case .apple: return KakaTheme.primary
        case .onePassword: return .indigo
        case .csv: return .green
        }
    }

    private func badge(_ kind: KakaKind, size: CGFloat) -> some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundColor(kind.tint)
            .frame(width: size, height: size)
            .background(kind.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }

    private func kindGroup(_ title: String, _ kinds: [KakaKind]) -> some View {
        KakaSection(title) {
            ForEach(kinds) { kind in
                if kind != kinds.first { KakaDivider() }
                Button { nav.beginNew(kind) } label: {
                    HStack(spacing: 12) {
                        badge(kind, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(kind.title).font(.body.weight(.semibold))
                            Text(kind.summary).font(.subheadline).foregroundColor(KakaTheme.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.caption.bold()).foregroundColor(KakaTheme.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(KakaPressStyle(pressedScale: 0.99))
                .accessibilityIdentifier("item.new." + kind.rawValue)
            }
        }
    }

    // MARK: - Saved item

    private func label(_ field: KakaField, in kind: KakaKind) -> String {
        switch (field, kind) {
        case (.number, .card): return KakaL("卡号", "Card number")
        case (.number, .bank): return KakaL("银行账号", "Account number")
        case (.number, .passport): return KakaL("护照号码", "Passport number")
        case (.number, .membership): return KakaL("会员编号", "Membership number")
        case (.number, .identity): return KakaL("证件号码", "ID number")
        case (.holder, .card): return KakaL("持卡人", "Name on card")
        case (.holder, .bank): return KakaL("账户持有人", "Account holder")
        case (.holder, .membership): return KakaL("会员姓名", "Member name")
        case (.country, .passport): return KakaL("签发国家或地区", "Issuing country or region")
        case (.password, .wifi): return KakaL("无线网络密码", "Wi-Fi password")
        default: return field.title
        }
    }

    private func favoriteButton(_ selected: Bool, action: @escaping () -> Void) -> some View {
        KakaCircleButton(selected ? "star.fill" : "star",
                         selected ? KakaL("取消收藏", "Unfavorite") : KakaL("收藏", "Favorite"),
                         selected ? .orange : KakaTheme.tint, action: action)
            .accessibilityIdentifier("item.favorite")
    }

    private func detailHeader(_ item: KakaItem) -> some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                favoriteButton(item.favorite) { nav.toggleFavorite(item) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                if item.kind == .login {
                    KakaItemIcon(item: item, size: 62)
                } else {
                    badge(item.kind, size: 62)
                }
                Button(action: nav.beginEditing) {
                    Text(KakaL("编辑", "Edit"))
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 15).padding(.vertical, 9)
                        .foregroundColor(KakaTheme.onBrand)
                        .background(KakaTheme.brandGradient, in: Capsule())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("item.edit")
                .buttonStyle(KakaPressStyle())
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Text(verbatim: item.title).font(.title2.bold())
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(item.kind.title + "  ·  " + nav.vaultName)
                .font(.subheadline).foregroundColor(KakaTheme.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private func detail(_ item: KakaItem) -> some View {
        detailHeader(item)
        let fields = item.kind.fields.filter { !item[$0].isEmpty }
        if !fields.isEmpty || item.kind.hasPassword {
            KakaPanel {
                ForEach(fields) { field in
                    if field != fields.first { KakaDivider() }
                    valueRow(label(field, in: item.kind), item[field], secret: field.isSecret ? field.rawValue : nil)
                }
                if item.kind.hasPassword {
                    if !fields.isEmpty { KakaDivider() }
                    KakaRow(KakaPage.history.title, icon: "clock.arrow.circlepath",
                            color: item.kind.tint, value: item.history.count.formatted()) {
                        nav.go(.history)
                    }.accessibilityIdentifier("item.history")
                }
            }
        }
        if !item.note.isEmpty {
            KakaPanel {
                valueRow(item.kind == .note ? KakaL("正文", "Note text") : KakaL("备注", "Notes"), item.note)
            }
        }
        if !item.attachments.isEmpty {
            KakaPhotosPanel(owner: item.id, attachments: item.attachments, editable: false, importing: .constant(false))
        }
        VStack(spacing: 12) {
            Text(KakaL("最近修改", "Last modified") + "  " + item.updatedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.footnote).foregroundColor(KakaTheme.secondary).multilineTextAlignment(.center)
            Button(role: .destructive) { deleting = item.id } label: {
                Label(KakaL("删除项目", "Delete item"), systemImage: "trash")
                    .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.red)
                    .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(KakaPressStyle()).accessibilityIdentifier("item.delete")
        }
        .alert(KakaL("删除这个项目？", "Delete this item?"),
               isPresented: Binding(get: { deleting == item.id }, set: { if !$0 { deleting = nil } })) {
            Button(KakaL("删除", "Delete"), role: .destructive) {
                guard nav.selected?.id == item.id else { return }
                nav.deleteSelected()
            }
            Button(KakaL("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(KakaL("项目、历史密码和附件将从此保险库中永久删除。已导出的副本会保留。",
                       "The item, password history and attachments will be permanently deleted from this vault. Existing backups won’t change."))
        }
    }

    private func revealButton(_ key: String) -> some View {
        let visible = revealed == key
        return KakaCircleButton(visible ? "eye.slash" : "eye", visible ? KakaL("隐藏", "Hide") : KakaL("显示", "Reveal")) {
            revealed = visible ? nil : key
        }
    }

    private func valueRow(_ title: String, _ value: String, secret: String? = nil) -> some View {
        let masked = secret != nil && revealed != secret
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                Text(verbatim: masked ? "••••••••••••" : value)
                    .font(secret == nil ? .body : .system(.body, design: .monospaced))
                    .lineLimit(masked ? 1 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(masked)
            }
            Spacer(minLength: 0)
            if let key = secret { revealButton(key) }
            KakaCircleButton("doc.on.doc", KakaL("复制", "Copy") + " " + title) {
                nav.toast(KakaClipboard.copy(value) ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
            }
        }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 12)
    }

    // MARK: - Password revisions

    @ViewBuilder private func history(_ item: KakaItem) -> some View {
        if !item.password.isEmpty {
            KakaPanel {
                valueRow(KakaL("当前密码", "Current password"), item.password, secret: "current")
            }
        }
        if item.history.isEmpty {
            KakaHint(KakaL("更改密码并保存后，旧密码会出现在这里。", "When you save a new password, your previous password will appear here."))
        } else {
            KakaSection(KakaL("之前使用的密码", "Previous passwords")) {
                ForEach(item.history) { revision in
                    if revision.id != item.history.first?.id { KakaDivider() }
                    valueRow(revision.replacedAt.formatted(date: .abbreviated, time: .standard),
                             revision.password, secret: revision.id.uuidString)
                    if !revision.password.utf8.elementsEqual(item.password.utf8) {
                        Button { restoring = revision.id } label: {
                            Label(KakaL("恢复为当前密码", "Restore password"), systemImage: "arrow.uturn.backward")
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        }.padding(.horizontal, 16)
                    }
                }
            }
            .alert(KakaL("恢复这个密码？", "Restore this password?"),
                   isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
                   presenting: item.history.first(where: { $0.id == restoring })) { revision in
                Button(KakaL("恢复", "Restore")) {
                    guard nav.selected?.id == item.id else { return }
                    revealed = nil
                    nav.restorePassword(revision)
                }
                Button(KakaL("取消", "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(KakaL("当前密码会保留在历史记录中。此操作只更新保险库，不会更改网站或 App 的密码。",
                           "The current password will stay in your history. This only updates your vault. It won’t change the password on the website or in the app."))
            }
        }
    }

    // MARK: - Editor

    private func acceptGeneratedPassword() {
        guard page == nav.page, page == .newItem || page == .editItem,
              nav.draft.kind.hasPassword, !nav.generated.isEmpty else { return }
        nav.draft.password = nav.generated
        nav.generated = ""
    }

    private var readyToSave: Bool {
        let item = nav.draft
        guard !importing, !nav.saving, !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if item.kind == .photos { return !item.attachments.isEmpty }
        if item.kind == .password { return !item.password.isEmpty }
        return true
    }

    private var editorHeader: some View {
        HStack(spacing: 10) {
            badge(nav.draft.kind, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(nav.draft.kind.title).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Label(nav.vaultName, systemImage: "lock.fill").font(.subheadline)
                    .foregroundColor(KakaTheme.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            favoriteButton(nav.draft.favorite) { nav.draft.favorite.toggle() }
            #if os(macOS)
            Button(KakaL("保存", "Save"), action: nav.saveItem)
                .buttonStyle(.borderedProminent)
                .tint(KakaTheme.selection)
                .controlSize(.large)
                .disabled(!readyToSave)
                .keyboardShortcut("s", modifiers: .command)
                .accessibilityIdentifier("item.save")
            #endif
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var editor: some View {
        let kind = nav.draft.kind
        editorHeader
        KakaPanel {
            entry(KakaL("标题", "Title"), text: $nav.draft.title)
        }
        if !kind.fields.isEmpty {
            KakaPanel {
                ForEach(kind.fields) { field in
                    if field != kind.fields.first { KakaDivider() }
                    entry(label(field, in: kind),
                          text: Binding(get: { nav.draft[field] }, set: { nav.draft[field] = $0 }), field: field)
                }
            }
        }
        if kind == .photos { photoEditor }
        KakaPanel {
            VStack(alignment: .leading, spacing: 8) {
                let label = kind == .note ? KakaL("正文", "Note text") : KakaL("备注", "Notes")
                Text(label).font(.subheadline).foregroundColor(KakaTheme.secondary)
                Group {
                    if #available(iOS 16, macOS 13, *) {
                        TextEditor(text: $nav.draft.note).scrollContentBackground(.hidden)
                    } else { TextEditor(text: $nav.draft.note) }
                }
                .disableAutocorrection(true)
                .font(.body).frame(minHeight: kind == .note ? 160 : 76)
                .accessibilityLabel(Text(label)).accessibilityIdentifier("item.note")
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }.padding(16)
        }
        if kind != .photos { photoEditor }
    }

    private var photoEditor: some View {
        KakaPhotosPanel(owner: nav.draft.id, attachments: nav.draft.attachments, editable: true, importing: $importing)
            .id(nav.draft.id)
    }

    private func entry(_ label: String, text: Binding<String>, field: KakaField? = nil) -> some View {
        let secret = field?.isSecret == true
        let required = field == nil || (field == .password && nav.draft.kind == .password)
        let prompt = required ? KakaL("必填", "Required") : KakaL("选填", "Optional")
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                Group {
                    if secret && revealed != field?.rawValue {
                        SecureField(prompt, text: text)
                    } else {
                        TextField(prompt, text: text)
                    }
                }
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier(field.map { "item.field." + $0.rawValue } ?? "item.title")
                .textFieldStyle(.plain).disableAutocorrection(true).privacySensitive(secret)
                .font(field == nil ? .title3.weight(.semibold) : .body)
                #if os(iOS)
                .textInputAutocapitalization(field == nil ? .sentences : .never)
                .keyboardType(field == .email ? .emailAddress : field == .website ? .URL : .default)
                #endif
            }.frame(minHeight: 44)
            if field == .password {
                KakaCircleButton("wand.and.stars", KakaL("生成密码", "Generate password"), nav.draft.kind.tint) {
                    nav.go(.generator)
                }
                .accessibilityIdentifier("item.generatePassword")
            }
            if let field = field, secret { revealButton(field.rawValue) }
        }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 11)
    }
}

// MARK: - Encrypted item attachments

/// Decode only a bounded preview. Preserve the original file bytes in the vault.
private enum KakaPhotoReader {
    // Core image formats also work when the process cannot consult Launch Services.
    private static let formats: Set<UTType> = [.jpeg, .png, .heic, .heif, .tiff, .gif, .bmp, .webP]

    static func read(_ url: URL) throws -> KakaAttachment {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw KakaVaultError.invalidFile }
        guard (values.fileSize ?? 0) <= KakaAttachment.maxBytes else { throw KakaVaultError.tooLarge }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: KakaAttachment.maxBytes + 1), !data.isEmpty,
              values.fileSize == nil || values.fileSize == data.count else {
            throw KakaVaultError.invalidFile
        }
        guard data.count <= KakaAttachment.maxBytes else { throw KakaVaultError.tooLarge }
        guard thumbnail(data, size: 80) != nil else { throw KakaVaultError.invalidFile }
        return KakaAttachment(name: url.lastPathComponent, data: data)
    }

    static func thumbnail(_ data: Data, size: Int) -> CGImage? {
        let settings = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, settings),
              CGImageSourceGetCount(source) > 0,
              let identifier = CGImageSourceGetType(source), let type = UTType(identifier as String),
              formats.contains(type) || type.conforms(to: .image),
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, settings) as? [CFString: Any],
              let width = metadata[kCGImagePropertyPixelWidth] as? Int,
              let height = metadata[kCGImagePropertyPixelHeight] as? Int,
              (1...32768).contains(width), (1...32768).contains(height), width * height <= 64_000_000
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private struct KakaPhotosPanel: View {
    let owner: UUID
    let attachments: [KakaAttachment]
    let editable: Bool
    @Binding var importing: Bool
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.scenePhase) private var scene
    @State private var preview: KakaAttachment?
    @State private var pickingFiles = false
    @State private var pickingPhotos = false
    @State private var error: String?

    private var remaining: Int { KakaAttachment.maxCount - attachments.count }

    var body: some View {
        KakaPanel {
            if editable {
                addMenu
            } else {
                heading
            }
            if !attachments.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 12)], spacing: 12) {
                    ForEach(attachments) { photo in
                        VStack(spacing: 2) {
                            Button { preview = photo } label: {
                                KakaPhotoImage(photo: photo, large: false).frame(height: 108)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(KakaL("查看图片", "View photo") + " " + photo.name))
                            if editable { controls(photo) }
                        }
                    }
                }.padding(.horizontal, 14).padding(.bottom, 12)
            }
            if editable, let error = error {
                Text(error).font(.footnote).foregroundColor(KakaTheme.red)
                    .padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .sheet(item: $preview) { photo in
            KakaPhotoViewer(photos: attachments, selected: photo)
        }
        .onChange(of: scene) { if $0 != .active { preview = nil } }
    }

    private var heading: some View {
        HStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle").foregroundColor(KakaKind.photos.tint)
            Text(KakaL("图片附件", "Photos")).font(.body.weight(.medium))
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if importing { ProgressView().controlSize(.small) }
            let count = attachments.count.formatted()
            Text(verbatim: editable ? count + " / " + KakaAttachment.maxCount.formatted() : count)
                .font(.subheadline.monospacedDigit()).foregroundColor(KakaTheme.secondary)
                .fixedSize()
            if editable && remaining > 0 {
                Image(systemName: "plus.circle.fill").font(.title3)
                    .foregroundColor(nav.theme.accent)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 54)
        .contentShape(Rectangle())
    }

    private func controls(_ photo: KakaAttachment) -> some View {
        HStack(spacing: 0) {
            Button { move(photo.id, -1) } label: { Image(systemName: "arrow.backward").frame(width: 42, height: 44) }
                .disabled(photo.id == attachments.first?.id)
                .accessibilityLabel(Text(KakaL("前移", "Move earlier")))
            Button { move(photo.id, 1) } label: { Image(systemName: "arrow.forward").frame(width: 42, height: 44) }
                .disabled(photo.id == attachments.last?.id)
                .accessibilityLabel(Text(KakaL("后移", "Move later")))
            Button(role: .destructive) {
                nav.draft.attachments.removeAll { $0.id == photo.id }
            } label: {
                Image(systemName: "trash").foregroundColor(KakaTheme.red).frame(width: 42, height: 44)
            }
            .accessibilityLabel(Text(KakaL("移除图片", "Remove photo")))
        }.buttonStyle(.plain).disabled(importing)
    }

    private func move(_ id: UUID, _ offset: Int) {
        guard let current = nav.draft.attachments.firstIndex(where: { $0.id == id }),
              nav.draft.attachments.indices.contains(current + offset) else { return }
        nav.draft.attachments.swapAt(current, current + offset)
    }

    private var menu: some View {
        Menu {
            if #available(macOS 13, *) {
                Button { pickingPhotos = true } label: {
                    Label(KakaL("从照片中选取", "Choose from Photos"), systemImage: "photo.on.rectangle")
                }
                .accessibilityIdentifier("item.attachments.photos")
            }
            Button { pickingFiles = true } label: {
                Label(KakaL("从文件中选取", "Choose from Files"), systemImage: "folder")
            }
            .accessibilityIdentifier("item.attachments.files")
            Divider()
            Text(KakaL("最多 12 张，每张不超过 8 MB。", "Up to 12 photos, 8 MB each."))
        } label: {
            heading
        }
        .menuIndicator(.hidden)
        #if os(macOS)
        .menuStyle(.borderlessButton)
        #endif
        .disabled(importing || remaining <= 0)
        .accessibilityIdentifier("item.attachments.menu")
        .accessibilityHint(Text(KakaL("最多 12 张，每张不超过 8 MB。", "Up to 12 photos, 8 MB each.")))
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                load(count: urls.count) { index in
                    try await Task.detached(priority: .userInitiated) { try KakaPhotoReader.read(urls[index]) }.value
                }
            case .failure(let failure):
                if (failure as NSError).code != NSUserCancelledError { error = Self.readError }
            }
        }
    }

    @ViewBuilder private var addMenu: some View {
        #if os(iOS)
        menu
        .sheet(isPresented: $pickingPhotos) {
            KakaPhotoPicker(limit: max(1, remaining)) { results in
                pickingPhotos = false
                guard !results.isEmpty else { return }
                load(count: results.count) { index in
                    try await KakaPhotoPicker.read(results[index].itemProvider)
                }
            }.ignoresSafeArea()
        }
        #else
        if #available(macOS 13, *) {
            menu.modifier(KakaMacPhotoPicker(presented: $pickingPhotos, limit: max(1, remaining)) { selection in
                load(count: selection.count) { index in
                    guard let image = try await selection[index].loadTransferable(type: KakaPhotoTransfer.self)
                    else { throw KakaVaultError.invalidFile }
                    return image.photo
                }
            })
        } else {
            menu
        }
        #endif
    }

    private static var readError: String {
        KakaL("无法读取所选图片。请检查文件格式并重新选择。", "Couldn’t read the selected images. Check their format and try again.")
    }

    private func load(count: Int, imageAt: @escaping (Int) async throws -> KakaAttachment) {
        guard count <= remaining else {
            error = KakaL("每个项目最多可添加 12 张图片。", "Each item can have up to 12 photos.")
            return
        }
        error = nil
        importing = true
        Task { @MainActor in
            defer { importing = false }
            do {
                var images: [KakaAttachment] = []
                var bytes = attachments.reduce(0) { $0 + $1.data.count }
                for index in 0..<count {
                    guard nav.draft.id == owner else { return }
                    let image = try await imageAt(index)
                    bytes += image.data.count
                    guard bytes <= KakaVaultArchive.maxBytes else { throw KakaVaultError.tooLarge }
                    images.append(image)
                }
                // A picker can complete after a vault or window has changed.
                guard nav.draft.id == owner, nav.page == .editItem || nav.page == .newItem else { return }
                nav.draft.attachments.append(contentsOf: images)
            } catch KakaVaultError.tooLarge {
                self.error = KakaL("图片过大，请压缩或减少图片后重试。", "These photos are too large. Try smaller or fewer photos.")
            } catch {
                self.error = Self.readError
            }
        }
    }
}

#if os(iOS)
/// PHPicker grants access only to photos the user selects, including on iOS 15.
private struct KakaPhotoPicker: UIViewControllerRepresentable {
    let limit: Int
    let finish: ([PHPickerResult]) -> Void

    func makeCoordinator() -> KakaCoordinator { KakaCoordinator(finish: finish) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selection = .ordered
        config.selectionLimit = limit
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    final class KakaCoordinator: NSObject, PHPickerViewControllerDelegate {
        let finish: ([PHPickerResult]) -> Void
        init(finish: @escaping ([PHPickerResult]) -> Void) { self.finish = finish }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) { finish(results) }
    }

    static func read(_ provider: NSItemProvider) async throws -> KakaAttachment {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, failure in
                // The system discards this temporary file as soon as the callback returns.
                guard let url = url else {
                    continuation.resume(throwing: failure ?? KakaVaultError.invalidFile)
                    return
                }
                continuation.resume(with: Result { try KakaPhotoReader.read(url) })
            }
        }
    }
}
#else
@available(macOS 13, *)
private struct KakaMacPhotoPicker: ViewModifier {
    @Binding var presented: Bool
    let limit: Int
    let finish: ([PhotosPickerItem]) -> Void
    @State private var selection: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content.photosPicker(isPresented: $presented, selection: $selection, maxSelectionCount: limit,
                             selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
            .onChange(of: selection) { items in
                guard !items.isEmpty else { return }
                selection = []
                finish(items)
            }
    }
}

@available(macOS 13, *)
private struct KakaPhotoTransfer: Transferable {
    let photo: KakaAttachment

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            Self(photo: try KakaPhotoReader.read(file.file))
        }
    }
}
#endif

private struct KakaPhotoImage: View {
    let photo: KakaAttachment
    let large: Bool
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image = image {
                    Image(decorative: image, scale: 1).resizable()
                        .aspectRatio(contentMode: large ? .fit : .fill)
                } else if failed {
                    Image(systemName: "exclamationmark.triangle")
                } else {
                    ProgressView()
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(KakaTheme.subtle).clipped()
        }
        .task(id: photo.id) {
            image = nil
            failed = false
            let result = await Task.detached(priority: .userInitiated) { [photo, large] in
                KakaPhotoReader.thumbnail(photo.data, size: large ? 2800 : 450)
            }.value
            guard !Task.isCancelled else { return }
            failed = result == nil
            image = result
        }
    }
}

private struct KakaPhotoViewer: View {
    let photos: [KakaAttachment]
    @State var selected: KakaAttachment
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(verbatim: selected.name).lineLimit(1).truncationMode(.middle)
                Spacer()
                KakaCircleButton("xmark", KakaL("关闭", "Close")) { dismiss() }
            }
            KakaPhotoImage(photo: selected, large: true)
                .clipShape(RoundedRectangle(cornerRadius: 15))
            if photos.count > 1, let index = photos.firstIndex(where: { $0.id == selected.id }) {
                HStack(spacing: 24) {
                    KakaCircleButton("chevron.backward", KakaL("上一张", "Previous photo")) {
                        selected = photos[(index + photos.count - 1) % photos.count]
                    }
                    Text(verbatim: "\(index + 1) / \(photos.count)").font(.headline.monospacedDigit())
                    KakaCircleButton("chevron.forward", KakaL("下一张", "Next photo")) {
                        selected = photos[(index + 1) % photos.count]
                    }
                }
            }
        }
        .padding(18)
        .privacySensitive()
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 760, minHeight: 360, idealHeight: 620)
        #endif
    }
}
