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
    #if os(macOS)
    private static var expiringChange: Int?

    static func clearExpiringCopy() {
        guard let change = expiringChange else { return }
        expiringChange = nil
        let board = NSPasteboard.general
        if board.changeCount == change { board.clearContents() }
    }
    #endif

    @discardableResult static func copy(_ value: String, expiresIn: TimeInterval? = nil) -> Bool {
        guard !value.isEmpty else { return false }
        var delay: TimeInterval?
        switch UserDefaults.standard.integer(forKey: "PassLock.v3.clipboardDelay") {
        case 1: delay = 60
        case 2: delay = 300
        case 3: delay = nil
        default: delay = 30
        }
        if let expiresIn { delay = min(delay ?? expiresIn, expiresIn) }
        #if os(iOS)
        var options: [UIPasteboard.OptionsKey: Any] = [.localOnly: true]
        if let delay = delay { options[.expirationDate] = Date().addingTimeInterval(delay) }
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: value]], options: options)
        return true
        #else
        let board = NSPasteboard.general
        expiringChange = nil
        board.clearContents()
        let item = NSPasteboardItem()
        item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        guard item.setString(value, forType: .string), board.writeObjects([item]) else { return false }
        if let delay = delay {
            // Never clear a newer copy, even if its text happens to match.
            let change = board.changeCount
            expiringChange = change
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if expiringChange == change { clearExpiringCopy() }
            }
        }
        return true
        #endif
    }
}

struct KakaSaveItemButton: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Button(KakaL("保存", "Save"), action: nav.saveItem)
            .disabled(!nav.canSaveItem)
            .accessibilityIdentifier("item.save")
    }
}

struct KakaAddItemList: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        List {
            // Older password-only items remain editable. New logins can omit the username.
            templates(KakaL("常用", "Essentials"), [.login, .note, .card, .wifi, .photos])
            templates(KakaL("身份与财务", "Identity & finances"), [.identity, .passport, .bank, .membership])
            templates(KakaL("账户与技术", "Accounts & technology"), [.email, .license, .server, .api])
            group(KakaPage.passwordImport.title) {
                KakaRow(KakaL("从 .passlock 导入", "Import from .passlock"),
                        leading: KakaMark(size: 31), action: nav.chooseVaultFile)
                    .listRow()
                    .accessibilityIdentifier("item.import.passlock")
                ForEach(KakaImportSource.allCases) { source in
                    KakaRow(source.title, leading: KakaServiceLogo(id: source.logoID, size: 31)) {
                        source.open(in: nav)
                    }
                    .listRow(divider: true)
                    .accessibilityIdentifier("item.import." + source.rawValue)
                }
            }
        }
        .kakaInsetGroupedList()
        .tint(KakaTheme.tint)
    }

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: @escaping () -> Rows) -> some View {
        Section(title) {
            #if os(macOS)
            KakaPanel(content: rows)
                .foregroundColor(KakaTheme.primary)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 10, trailing: 12))
                .kakaPlainListRow()
            #else
            rows()
            #endif
        }
    }

    private func templates(_ title: String, _ kinds: [KakaKind]) -> some View {
        group(title) {
            ForEach(kinds) { kind in
                KakaRow(kind.title, icon: kind.symbol, color: kind.tint,
                        value: nav.requiresProToCreate(kind) ? "Pro" : "", detail: kind.summary) {
                    nav.beginNew(kind)
                }
                .listRow(divider: kind != kinds.first)
                .accessibilityIdentifier("item.new." + kind.rawValue)
            }
        }
    }
}

private extension View {
    // Value rows provide their own padding around the label and action buttons.
    func kakaDetailRow(first: Bool = true, last: Bool = true) -> some View {
        listRowInsets(EdgeInsets())
            .kakaGroupedRow(first: first, last: last)
    }
}

private struct KakaPasswordHistoryArt: View {
    var body: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [KakaTheme.tint.opacity(0.26), .clear],
                                     center: .center, startRadius: 8, endRadius: 86))
                .frame(width: 220, height: 158)
            ForEach([2, 1, 0], id: \.self) { layer in
                let card = RoundedRectangle(cornerRadius: 17, style: .continuous)
                card.fill(KakaTheme.brandGradient)
                    .overlay(card.strokeBorder(.white.opacity(0.38), lineWidth: 1))
                    .overlay {
                        if layer == 0 {
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: "key.fill").font(.system(size: 21))
                                HStack(spacing: 6) {
                                    ForEach(0..<6, id: \.self) { _ in Circle().frame(width: 5, height: 5) }
                                }
                            }
                            .foregroundColor(.white)
                            .offset(x: -17)
                        }
                    }
                    .frame(width: 128, height: 81)
                    .opacity(1 - Double(layer) * 0.32)
                    .rotationEffect(.degrees(-Double(layer) * 8))
                    .offset(x: -CGFloat(layer) * 7, y: 11 - CGFloat(layer) * 10)
            }
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(KakaTheme.rgb(0x5833BF))
                .frame(width: 56, height: 56)
                .background(LinearGradient(colors: [.white, KakaTheme.rgb(0xD7C9FF)],
                                           startPoint: .top, endPoint: .bottom), in: Circle())
                .shadow(color: .black.opacity(0.22), radius: 6, y: 4)
                .offset(x: 59, y: 32)
            Image(systemName: "sparkles").font(.title2).foregroundColor(KakaTheme.tint)
                .offset(x: 83, y: -39)
            Image(systemName: "sparkle").font(.body).foregroundColor(KakaTheme.tint)
                .offset(x: -90, y: 28)
        }
        .frame(height: 140)
        .accessibilityHidden(true)
    }
}

private struct KakaEditorLabel: View {
    let title: String
    let required: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(title)
            if required {
                Text(verbatim: "*").fontWeight(.bold).foregroundColor(KakaTheme.red)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct KakaDetailPages: View {
    @Environment(\.kakaSpacious) private var spacious
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealed: String?
    @State private var deleting: UUID?
    @State private var restoring: UUID?

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .newItem, .editItem:
                VStack(spacing: 10) { editor }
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

    // MARK: - Saved item

    private func badge(_ kind: KakaKind, size: CGFloat) -> some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundColor(kind.tint)
            .frame(width: size, height: size)
            .background(kind.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }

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

    private func detailHeader(_ item: KakaItem) -> some View {
        let size: CGFloat = spacious ? 84 : 62
        return VStack(spacing: spacious ? 13 : 9) {
            if item.kind == .login || !item.websiteHosts.isEmpty {
                KakaItemIcon(item: item, size: size)
            } else {
                badge(item.kind, size: size)
            }
            Text(verbatim: item.title).font(spacious ? .title.bold() : .title2.bold())
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(item.kind.title + "  ·  " + nav.vaultName + KakaVaultStore.suffix)
                .font(.subheadline).foregroundColor(KakaTheme.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, spacious ? 18 : 6)
    }

    private func detail(_ item: KakaItem) -> some View {
        let fields = item.kind.fields.filter { $0 != .website && !item[$0].isEmpty }
        return List {
            detailHeader(item).kakaPlainListRow()
            if !fields.isEmpty || item.kind.hasPassword {
                Section {
                    ForEach(fields) { field in
                        valueRow(label(field, in: item.kind), item[field], secret: field.isSecret ? field.rawValue : nil)
                            .kakaDetailRow(first: field == fields.first,
                                           last: field == fields.last && !item.kind.hasPassword)
                    }
                    if item.kind.hasPassword {
                        KakaRow(KakaPage.history.title, icon: "clock.arrow.circlepath",
                                color: item.kind.tint, value: item.history.count.formatted()) {
                            nav.go(.history)
                        }
                        .kakaDetailRow(first: fields.isEmpty)
                        .accessibilityIdentifier("item.history")
                    }
                }
            }
            if !item.websites.isEmpty {
                Section {
                    ForEach(Array(item.websites.enumerated()), id: \.element.id) { index, website in
                        let suffix = item.websites.count == 1 ? "" : " " + (index + 1).formatted()
                        valueRow(KakaField.website.title + suffix, website.url, link: website.browserURL)
                            .kakaDetailRow(first: index == 0, last: index == item.websites.count - 1)
                            .accessibilityIdentifier("item.website.value." + String(index))
                    }
                }
            }
            if !item.note.isEmpty {
                Section {
                    valueRow(item.kind == .note ? KakaL("正文", "Note text") : KakaL("备注", "Notes"), item.note)
                        .kakaDetailRow()
                }
            }
            if !item.attachments.isEmpty {
                Section {
                    KakaPhotosPanel(owner: item.id, attachments: item.attachments, editable: false)
                        .listRowInsets(EdgeInsets()).kakaPlainListRow()
                }
            }
            detailFooter(item)
                .frame(maxWidth: .infinity)
                #if os(macOS)
                .padding(.top, 14)
                #endif
                .kakaPlainListRow()
        }
        .kakaInsetGroupedList()
        .accessibilityIdentifier("item.detail.list")
    }

    private func detailFooter(_ item: KakaItem) -> some View {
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

    private func valueRow(_ title: String, _ value: String, secret: String? = nil, link: URL? = nil) -> some View {
        let masked = secret != nil && revealed != secret
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                if let link {
                    Link(destination: link) {
                        HStack(spacing: 6) {
                            Text(verbatim: value)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "arrow.up.right").font(.caption.bold())
                        }
                        .foregroundColor(KakaTheme.tint)
                        .contentShape(Rectangle())
                    }
                } else {
                    Text(verbatim: masked ? "••••••••••••" : value)
                        .font(secret == nil ? .body : .system(.body, design: .monospaced))
                        .lineLimit(masked ? 1 : nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(masked)
                }
            }
            Spacer(minLength: 0)
            if let key = secret { revealButton(key) }
            KakaCircleButton("doc.on.doc", KakaL("复制", "Copy") + " " + title) {
                nav.toast(KakaClipboard.copy(value) ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
            }
        }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 12)
    }

    // MARK: - Password revisions

    private func lifetime(_ version: KakaPassword) -> String {
        guard let end = version.replacedAt else { return "" }
        guard !version.createdAtIsEstimated, version.createdAt <= end else {
            return end.formatted(date: .abbreviated, time: .standard)
        }
        let sameDay = Calendar.autoupdatingCurrent.isDate(version.createdAt, inSameDayAs: end)
        let start = version.createdAt.formatted(date: .abbreviated, time: .standard)
        return start + " – " + end.formatted(date: sameDay ? .omitted : .abbreviated, time: .standard)
    }

    private func history(_ item: KakaItem) -> some View {
        let previous = item.history
        return List {
            KakaPasswordHistoryArt()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .kakaPlainListRow()
            if let current = item.currentPassword {
                let date = current.createdAtIsEstimated ? "" : " · " + current.createdAt.formatted(date: .abbreviated, time: .standard)
                Section {
                    valueRow(KakaL("当前密码", "Current password") + date, current.password, secret: current.id.uuidString)
                        .kakaDetailRow()
                }
            }
            if nav.hasResolvedEntitlements && !nav.hasProAccess {
                Section {
                    historyUpgrade.kakaDetailRow()
                }
            }
            if previous.isEmpty && nav.hasProAccess {
                KakaHint(KakaL("更改密码并保存后，旧密码会出现在这里。", "When you save a new password, your previous password will appear here."))
                    .kakaPlainListRow()
            } else if !previous.isEmpty {
                Section(KakaL("之前使用的密码", "Previous passwords")) {
                    ForEach(previous) { revision in
                        VStack(alignment: .leading, spacing: 0) {
                            valueRow(lifetime(revision), revision.password, secret: revision.id.uuidString)
                            if !revision.password.utf8.elementsEqual(item.password.utf8) {
                                Button { restoring = revision.id } label: {
                                    Label(KakaL("恢复为当前密码", "Restore password"), systemImage: "arrow.uturn.backward")
                                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                        .foregroundColor(KakaTheme.tint)
                                }.padding(.horizontal, 16)
                            }
                        }
                        .kakaDetailRow(first: revision.id == previous.first?.id, last: revision.id == previous.last?.id)
                    }
                }
            }
        }
        .kakaInsetGroupedList()
        .foregroundColor(KakaTheme.primary)
        .buttonStyle(.plain)
        .accessibilityIdentifier("item.history.list")
        .alert(KakaL("恢复这个密码？", "Restore this password?"),
               isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
               presenting: previous.first(where: { $0.id == restoring })) { revision in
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

    // MARK: - Editor

    private func acceptGeneratedPassword() {
        guard page == nav.page, page == .newItem || page == .editItem,
              nav.draft.kind.hasPassword, !nav.generated.isEmpty else { return }
        nav.draft.password = nav.generated
        nav.generated = ""
    }

    private var historyUpgrade: some View {
        KakaRow(KakaL("查看专业版", "Explore Pro"), icon: "crown.fill", color: nav.theme.accent,
                detail: KakaL("更改密码时，只有专业版会自动保留旧密码。",
                              "Only Pro keeps your previous password when you save a new one.")) {
            nav.presentedFlow = .premium
        }
        .accessibilityIdentifier("item.history.upgrade")
    }

    private var editorHeader: some View {
        let kind = nav.draft.kind
        let tile = RoundedRectangle(cornerRadius: 21, style: .continuous)
        return VStack(spacing: 6) {
            Image(systemName: kind.symbol)
                .font(.system(size: 33, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(tile.fill(kind.tint).overlay(tile.fill(
                    LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.25)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))))
                .overlay(tile.strokeBorder(.white.opacity(0.22)))
                .shadow(color: kind.tint.opacity(0.24), radius: 12, y: 5)
                .padding(.bottom, 5).accessibilityHidden(true)
            Text(kind.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Label(nav.vaultName + KakaVaultStore.suffix, systemImage: "lock.fill")
                .font(.subheadline).foregroundColor(KakaTheme.secondary)
                .lineLimit(1).truncationMode(.middle)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        #if os(macOS)
        .padding(.vertical, 5)
        #endif
    }

    @ViewBuilder private var editor: some View {
        let kind = nav.draft.kind
        editorHeader
        KakaPanel {
            entry(KakaL("标题", "Title"), text: $nav.draft.title)
            ForEach(kind.fields.filter { $0 != .website }) { field in
                KakaDivider()
                entry(label(field, in: kind),
                      text: Binding(get: { nav.draft[field] }, set: { nav.draft[field] = $0 }), field: field)
                    .id(field)
                if field == .password, page == .editItem, nav.hasResolvedEntitlements, !nav.hasProAccess,
                   let original = nav.selected?.currentPassword,
                   !nav.draft.password.utf8.elementsEqual(original.password.utf8) {
                    historyUpgrade
                }
            }
        }
        if kind.fields.contains(.website) {
            VStack(alignment: .leading, spacing: 6) {
                KakaWebsiteEditor(websites: $nav.draft.websites)
                if kind.supportsPasswordAutoFill {
                    Text(KakaL("建议填写网址。密码自动填充需要网址来匹配登录项。",
                               "Add a website so Password AutoFill can match this login."))
                        .font(.footnote).foregroundColor(KakaTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .accessibilityIdentifier("item.website.footer")
                }
            }
        }
        if kind == .photos { photoEditor }
        KakaPanel {
            VStack(alignment: .leading, spacing: 8) {
                let label = kind == .note ? KakaL("正文", "Note text") : KakaL("备注", "Notes")
                KakaEditorLabel(title: label, required: kind == .note)
                    .font(.subheadline).foregroundColor(KakaTheme.secondary)
                Group {
                    if #available(iOS 16, macOS 13, *) {
                        TextEditor(text: $nav.draft.note).scrollContentBackground(.hidden)
                    } else { TextEditor(text: $nav.draft.note) }
                }
                .disableAutocorrection(true)
                .font(.body).frame(minHeight: kind == .note ? 160 : 44)
                .accessibilityLabel(Text(label)).accessibilityIdentifier("item.note")
                .accessibilityHint(Text(kind == .note ? KakaL("必填", "Required") : ""))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
        if kind != .photos { photoEditor }
    }

    private var photoEditor: some View {
        KakaPhotosPanel(owner: nav.draft.id, attachments: nav.draft.attachments, editable: true)
            .id(nav.draft.id)
    }

    private func entry(_ label: String, text: Binding<String>, field: KakaField? = nil) -> some View {
        let secret = field?.isSecret == true
        let required = field.map { nav.draft.kind.requiredEditorFields.contains($0) } ?? true
        let prompt = required ? KakaL("必填", "Required") : KakaL("选填", "Optional")
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                KakaEditorLabel(title: label, required: required)
                    .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
                Group {
                    if let field, field == .username || field == .email {
                        KakaAccountField(source: field, prompt: prompt, text: text)
                            .id(nav.draft.id)
                    } else {
                        Group {
                            if secret && revealed != field?.rawValue {
                                SecureField(prompt, text: text)
                            } else {
                                TextField(prompt, text: text)
                            }
                        }
                        .accessibilityLabel(Text(label))
                        .accessibilityHint(Text(prompt))
                        .accessibilityIdentifier(field.map { "item.field." + $0.rawValue } ?? "item.title")
                    }
                }
                .textFieldStyle(.plain).disableAutocorrection(true)
                .privacySensitive(secret || field == .username || field == .email)
                .font(field == nil ? .title3.weight(.semibold) : .body)
                #if os(iOS)
                .textInputAutocapitalization(field == nil ? .sentences : .never)
                .keyboardType(field == .email ? .emailAddress : .default)
                #endif
            }.frame(minHeight: 44)
            if field == .password {
                KakaCircleButton("wand.and.stars", KakaL("生成密码", "Generate password"), nav.draft.kind.tint) {
                    #if os(iOS)
                    // A field restored during the pop can reopen the keyboard over Save.
                    // End editing before pushing, including for nested website and note fields.
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                    to: nil, from: nil, for: nil)
                    #endif
                    nav.go(.generator)
                }
                .accessibilityIdentifier("item.generatePassword")
            }
            if let field = field, secret { revealButton(field.rawValue) }
        }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 8)
    }
}

#if os(iOS)
// Keep the field and its suggestions above the keyboard and the pinned Save button.
struct KakaSuggestionAnchor: PreferenceKey {
    static let defaultValue: KakaField? = nil
    static func reduce(value: inout KakaField?, nextValue: () -> KakaField?) { value = value ?? nextValue() }
}
#endif

private struct KakaAccountField: View {
    let source: KakaField
    let prompt: String
    @Binding var text: String
    @EnvironmentObject private var nav: KakaNavigator
    @FocusState private var focused: Bool
    @State private var suggestions: KakaUsernameSuggestions?

    private var field: some View {
        TextField(prompt, text: $text)
            .accessibilityLabel(Text(source.title))
            .accessibilityHint(Text(prompt))
            .accessibilityIdentifier("item.field." + source.rawValue)
    }

    var body: some View {
        let matches = suggestions?.matches(text, limit: 3) ?? []
        Group {
            #if os(macOS)
            if #available(macOS 15, *) {
                field
                    .textInputSuggestions(matches.indices, id: \.self) { index in
                        Text(verbatim: matches[index]).textInputCompletion(matches[index])
                    }
            } else {
                inlineField(matches)
            }
            #else
            inlineField(matches)
                .preference(key: KakaSuggestionAnchor.self, value: focused && !matches.isEmpty ? source : nil)
            #endif
        }
        .onAppear {
            suggestions = KakaUsernameSuggestions(items: nav.items, excluding: nav.draft.id,
                                                   emailOnly: source == .email)
        }
        .onDisappear { suggestions = nil }
    }

    @ViewBuilder private func inlineField(_ matches: [String]) -> some View {
        field.focused($focused)
        if focused && !matches.isEmpty {
            VStack(spacing: 0) {
                ForEach(matches.indices, id: \.self) { index in
                    let name = matches[index]
                    if index > 0 { Divider() }
                    Button {
                        text = name
                        focused = false
                    } label: {
                        HStack {
                            Image(systemName: source == .email ? "envelope" : "person.crop.circle")
                                .foregroundColor(KakaTheme.tint).accessibilityHidden(true)
                            Text(verbatim: name).lineLimit(1).truncationMode(.middle)
                        }
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: name))
                    .accessibilityIdentifier("item.\(source.rawValue).suggestion.\(index)")
                }
            }
            .background(KakaTheme.subtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .privacySensitive()
        }
    }
}

/// Stable row identities keep focus on the right address when removing a sibling.
/// Values live in the window's draft, including while visiting the password generator.
private struct KakaWebsiteEditor: View {
    @Binding var websites: [KakaWebsite]
    @State private var placeholder = KakaWebsite(url: "")
    @FocusState private var focused: UUID?

    var body: some View {
        let rows = websites.isEmpty ? [placeholder] : websites
        KakaPanel {
            HStack {
                Text(KakaL("网址", "Websites")).font(.subheadline.weight(.medium))
                    .foregroundColor(KakaTheme.secondary)
                Spacer()
                Button {
                    let newSite = KakaWebsite(url: "")
                    websites = rows + [newSite]
                    focused = newSite.id
                } label: {
                    Label(KakaL("添加网址", "Add website"), systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(KakaTheme.tint).frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("item.website.add")
            }
            .padding(.horizontal, 16)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let id = row.id
                if index > 0 { KakaDivider() }
                HStack(spacing: 10) {
                    Image(systemName: "globe").foregroundColor(KakaTheme.muted).accessibilityHidden(true)
                    TextField("", text: address(id), prompt: Text(verbatim: "example.com"))
                        .textFieldStyle(.plain)
                        .disableAutocorrection(true)
                        #if os(iOS)
                        .textInputAutocapitalization(.never).keyboardType(.URL)
                        #endif
                        .focused($focused, equals: id)
                        .accessibilityLabel(Text(KakaField.website.title + " " + (index + 1).formatted()))
                        .accessibilityIdentifier(index == 0 ? "item.field.website" : "item.field.website." + String(index))
                    if rows.count > 1 {
                        Button(role: .destructive) {
                            if focused == id { focused = nil }
                            websites.removeAll { $0.id == id }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundColor(KakaTheme.red)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text(KakaL("移除网址", "Remove website") + " " + (index + 1).formatted()))
                        .accessibilityIdentifier("item.website.remove." + String(index))
                    }
                }
                .padding(.leading, 16).padding(.trailing, rows.count > 1 ? 6 : 16)
                .frame(minHeight: 44)
            }
        }
    }

    private func address(_ id: UUID) -> Binding<String> {
        Binding(get: {
            websites.first { $0.id == id }?.url ?? ""
        }, set: { value in
            if websites.isEmpty, id == placeholder.id { websites = [placeholder] }
            guard let index = websites.firstIndex(where: { $0.id == id }) else { return }
            websites[index].url = value
        })
    }
}

// MARK: - Encrypted item attachments

/// Decode only a bounded preview. Preserve the original file bytes in the vault.
enum KakaPhotoReader {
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

private struct KakaPhotoFrames: PreferenceKey {
    static var defaultValue: [UUID: CGRect] { [:] }

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

#if os(iOS)
// A single recognizer fails on a quick swipe, leaving the editor free to scroll.
// Track movement in the window because the thumbnail itself follows the finger.
private struct KakaPhotoHold: UIViewRepresentable {
    let update: (UIGestureRecognizer.State, CGPoint, CGSize) -> Void

    final class TouchView: UIView {
        var update: ((UIGestureRecognizer.State, CGPoint, CGSize) -> Void)?
        private var start = CGPoint.zero
        private var anchor = CGPoint.zero

        @objc func hold(_ gesture: UILongPressGestureRecognizer) {
            let point = gesture.location(in: window)
            if gesture.state == .began {
                start = point
                anchor = gesture.location(in: self)
            }
            update?(gesture.state, anchor, CGSize(width: point.x - start.x, height: point.y - start.y))
        }
    }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        let press = UILongPressGestureRecognizer(target: view, action: #selector(TouchView.hold(_:)))
        press.minimumPressDuration = 0.35
        view.addGestureRecognizer(press)
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.update = update
    }
}
#endif

private struct KakaPhotosPanel: View {
    let owner: UUID
    let attachments: [KakaAttachment]
    let editable: Bool
    private var importing: Bool { editable && nav.attachmentImportID != nil }
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.scenePhase) private var scene
    @State private var preview: KakaAttachment?
    @State private var pickingFiles = false
    @State private var pickingPhotos = false
    @State private var error: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [UUID: CGRect] = [:]
    #if os(iOS)
    @State private var lift: Lift?
    #else
    @GestureState private var lift: Lift?
    #endif

    private struct Lift {
        let id: UUID
        let location: CGPoint?
        let translation: CGSize
    }

    private let gap: CGFloat = 10
    private var canEdit: Bool {
        editable && !importing && !nav.saving && nav.page.isEditor && nav.draft.id == owner
    }

    private let limit = KakaAttachment.maxCount
    private var remaining: Int { limit - attachments.count }
    private var offerMorePhotos: Bool { editable && !nav.hasProAccess }

    var body: some View {
        KakaPanel {
            if offerMorePhotos && !importing {
                Button { nav.presentedFlow = .premium } label: { heading }
                    .buttonStyle(.plain)
                    .disabled(!canEdit)
                    .accessibilityHint(Text(KakaL("查看专业版", "Explore Pro")))
                    .accessibilityIdentifier("item.attachments.upgrade")
            } else if editable {
                addMenu
            } else {
                heading
            }
            if !attachments.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: gap)], spacing: gap) {
                    ForEach(Array(attachments.enumerated()), id: \.element.id) { index, photo in
                        tile(photo, at: index)
                    }
                }
                .coordinateSpace(name: owner)
                .onPreferenceChange(KakaPhotoFrames.self) { frames = $0 }
                .padding(.horizontal, 14).padding(.bottom, 14)
            }
            if editable, let error = error {
                Text(error).font(.footnote).foregroundColor(KakaTheme.red)
                    .padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .sheet(item: $preview) { photo in
            KakaPhotoViewer(photos: attachments, selected: photo)
                #if os(iOS)
                .overlay { KakaPrivacyCover() }
                #endif
        }
        .onChange(of: scene) { phase in
            #if os(iOS)
            if phase == .background { preview = nil }
            if phase != .active { lift = nil }
            #else
            if phase != .active { preview = nil }
            #endif
        }
    }

    private var photosRequired: Bool { editable && nav.draft.kind == .photos }

    private var heading: some View {
        HStack(spacing: 10) {
            KakaGlyph("photo.on.rectangle", color: KakaKind.photos.tint, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                KakaEditorLabel(title: KakaL("图片附件", "Photos"), required: photosRequired)
                    .font(.body.weight(.medium))
                if editable {
                    Text(limitHint).font(.footnote).foregroundColor(KakaTheme.secondary)
                }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if importing { ProgressView().controlSize(.small) }
            let count = attachments.count.formatted()
            if !offerMorePhotos || !attachments.isEmpty {
                Text(verbatim: editable && !offerMorePhotos ? count + " / " + limit.formatted() : count)
                    .font(.subheadline.monospacedDigit()).foregroundColor(KakaTheme.secondary)
                    .fixedSize()
            }
            if editable && (remaining > 0 || offerMorePhotos) {
                Image(systemName: offerMorePhotos ? "crown.fill" : "plus.circle.fill").font(.title3)
                    .foregroundColor(nav.theme.accent)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 54)
        .contentShape(Rectangle())
    }

    private func tile(_ photo: KakaAttachment, at index: Int) -> some View {
        let lifted = lift?.id == photo.id
        let offset = displacement(at: index)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        // A button moving with the pointer can activate on drop. Only a tap opens the preview.
        let thumbnail = KakaPhotoImage(photo: photo, large: false)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(shape)
            .overlay(shape.strokeBorder(lifted ? nav.theme.accent : KakaTheme.line, lineWidth: lifted ? 2 : 1))
            #if os(iOS)
            .overlay {
                if canEdit && attachments.count > 1 { reorder(photo.id) }
            }
            #endif
            .contentShape(shape)
            .onTapGesture { preview = photo }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { preview = photo }
            .accessibilityLabel(Text(KakaL("查看图片", "View photo") + " " + photo.name))
            .accessibilityIdentifier("item.attachments.photo." + String(index))

        return ZStack(alignment: .topTrailing) {
            if canEdit && attachments.count > 1 {
                thumbnail
                    #if os(macOS)
                    .simultaneousGesture(reorder(photo.id))
                    #endif
                    .accessibilityAction(named: Text(KakaL("前移", "Move earlier"))) { move(photo.id, to: index - 1) }
                    .accessibilityAction(named: Text(KakaL("后移", "Move later"))) { move(photo.id, to: index + 1) }
            } else {
                thumbnail
            }
            if editable {
                Button(role: .destructive) {
                    guard canEdit else { return }
                    nav.draft.attachments.removeAll { $0.id == photo.id }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold)).foregroundColor(.white)
                        .frame(width: 21, height: 21)
                        .background(.black.opacity(0.60), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.24)))
                        .padding([.top, .trailing], 6)
                        .frame(width: 44, height: 44, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canEdit || lift != nil)
                .opacity(lifted ? 0 : 1)
                .accessibilityLabel(Text(KakaL("移除图片", "Remove photo") + " " + photo.name))
                .accessibilityIdentifier("item.attachments.remove." + String(index))
            }
        }
        .scaleEffect(lifted && !reduceMotion ? 1.04 : 1)
        .shadow(color: .black.opacity(lifted ? 0.26 : 0), radius: 8, y: 3)
        .offset(offset)
        .animation(reduceMotion || lifted || lift == nil ? nil : .easeOut(duration: 0.16), value: offset)
        // Measure the stationary grid slots, not the moving thumbnails.
        .background {
            if editable && attachments.count > 1 {
                GeometryReader { slot in
                    Color.clear.preference(key: KakaPhotoFrames.self, value: [photo.id: slot.frame(in: .named(owner))])
                }
            }
        }
        .zIndex(lifted ? 1 : 0)
    }

    // A local gesture keeps private photos out of system drag sessions. Preview
    // the insertion using offsets, so cancellation leaves the draft untouched.
    #if os(iOS)
    private func reorder(_ id: UUID) -> some View {
        KakaPhotoHold { state, anchor, translation in
            guard canEdit, let frame = frames[id],
                  state == .began ? lift == nil : lift?.id == id else { return }
            let point = CGPoint(x: frame.minX + anchor.x + translation.width,
                                y: frame.minY + anchor.y + translation.height)
            switch state {
            case .began, .changed:
                lift = Lift(id: id, location: point, translation: translation)
            case .ended:
                lift = nil
                if let target = destination(at: point) { move(id, to: target) }
            default:
                lift = nil
            }
        }
        .onDisappear { if lift?.id == id { lift = nil } }
    }
    #else
    private func reorder(_ id: UUID) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(owner)))
            .updating($lift) { value, state, _ in
                if case .second(true, let drag) = value {
                    state = Lift(id: id, location: drag?.location, translation: drag?.translation ?? .zero)
                }
            }
            .onEnded { value in
                guard case .second(true, let drag?) = value, let target = destination(at: drag.location) else { return }
                move(id, to: target)
            }
    }
    #endif

    private func destination(at point: CGPoint) -> Int? {
        attachments.firstIndex { photo in
            frames[photo.id]?.insetBy(dx: -gap / 2, dy: -gap / 2).contains(point) == true
        }
    }

    private func displacement(at index: Int) -> CGSize {
        guard let lift = lift, let location = lift.location else { return .zero }
        if attachments[index].id == lift.id { return lift.translation }
        guard let from = attachments.firstIndex(where: { $0.id == lift.id }),
              let to = destination(at: location),
              (min(from, to)...max(from, to)).contains(index),
              let slot = frames[attachments[index].id],
              let next = frames[attachments[index + (from < to ? -1 : 1)].id] else { return .zero }
        return CGSize(width: next.midX - slot.midX, height: next.midY - slot.midY)
    }

    private func move(_ id: UUID, to target: Int) {
        guard canEdit, scene == .active, attachments.indices.contains(target),
              let source = attachments.firstIndex(where: { $0.id == id }), source != target,
              nav.draft.attachments.map(\.id) == attachments.map(\.id) else { return }
        nav.draft.attachments.move(fromOffsets: IndexSet(integer: source), toOffset: target > source ? target + 1 : target)
    }

    private var limitHint: String {
        if offerMorePhotos {
            return "Pro · " + KakaL("每条记录可附多张图片", "Attach multiple photos per item")
        }
        return KakaL("最多 12 张，每张不超过 8 MB。", "Up to 12 photos, 8 MB each.")
    }

    private var attachmentHint: String {
        photosRequired ? KakaL("必填", "Required") + ". " + limitHint : limitHint
    }

    @ViewBuilder private var pickerMenu: some View {
        #if os(macOS)
        // A native menu label would collapse the entire attachment row to one line.
        heading.accessibilityHidden(true).overlay {
            KakaAttachmentMenu(count: attachments.count, maximum: limit, limit: attachmentHint,
                               photos: { pickingPhotos = true }, files: { pickingFiles = true })
        }
        #else
        Menu {
            Button { pickingPhotos = true } label: {
                Label(KakaL("从照片中选取", "Choose from Photos"), systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("item.attachments.photos")
            Button { pickingFiles = true } label: {
                Label(KakaL("从文件中选取", "Choose from Files"), systemImage: "folder")
            }
            .accessibilityIdentifier("item.attachments.files")
        } label: {
            heading
        }
        .menuIndicator(.hidden)
        .accessibilityIdentifier("item.attachments.menu")
        #endif
    }

    private var menu: some View {
        pickerMenu
        .disabled(importing || remaining <= 0)
        .accessibilityHint(Text(attachmentHint))
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.image], allowsMultipleSelection: remaining > 1) { result in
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
        guard nav.hasProAccess else { nav.presentedFlow = .premium; return }
        guard count <= remaining else {
            error = KakaL("每个项目最多可添加 12 张图片。", "Each item can have up to 12 photos.")
            return
        }
        error = nil
        let request = UUID()
        nav.attachmentImportID = request
        Task { @MainActor in
            defer {
                if nav.attachmentImportID == request { nav.attachmentImportID = nil }
            }
            do {
                var images: [KakaAttachment] = []
                var bytes = attachments.reduce(0) { $0 + $1.data.count }
                for index in 0..<count {
                    guard nav.attachmentImportID == request, nav.draft.id == owner else { return }
                    let image = try await imageAt(index)
                    bytes += image.data.count
                    guard bytes <= KakaVaultArchive.maxBytes else { throw KakaVaultError.tooLarge }
                    images.append(image)
                }
                // A picker can complete after a vault or window has changed.
                guard nav.attachmentImportID == request, nav.draft.id == owner, nav.page.isEditor else { return }
                guard nav.hasProAccess else { nav.presentedFlow = .premium; return }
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
struct KakaPhotoPicker: UIViewControllerRepresentable {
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
/// Match the SwiftUI header's bounds while keeping native menu tracking and keyboard access.
private struct KakaAttachmentMenu: NSViewRepresentable {
    let count: Int
    let maximum: Int
    let limit: String
    let photos: () -> Void
    let files: () -> Void

    final class KakaButton: NSPopUpButton {
        var photos: (() -> Void)?
        var files: (() -> Void)?
        @objc func choosePhotos() { photos?() }
        @objc func chooseFiles() { files?() }

        override var intrinsicContentSize: NSSize {
            NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
        }
    }

    func makeNSView(context: Context) -> KakaButton {
        let button = KakaButton(frame: .zero, pullsDown: true)
        button.isTransparent = true
        button.setAccessibilityIdentifier("item.attachments.menu")
        button.setAccessibilityLabel(KakaL("图片附件", "Photos"))
        button.addItem(withTitle: "")
        func add(_ title: String, _ symbol: String, _ id: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = button
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.setAccessibilityIdentifier(id)
            button.menu?.addItem(item)
        }
        if #available(macOS 13, *) {
            add(KakaL("从照片中选取", "Choose from Photos"), "photo.on.rectangle",
                "item.attachments.photos", #selector(KakaButton.choosePhotos))
        }
        add(KakaL("从文件中选取", "Choose from Files"), "folder",
            "item.attachments.files", #selector(KakaButton.chooseFiles))
        return button
    }

    func updateNSView(_ button: KakaButton, context: Context) {
        button.photos = photos
        button.files = files
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityHelp(limit)
        button.setAccessibilityValue(count.formatted() + " / " + maximum.formatted())
    }
}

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
