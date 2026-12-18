import SwiftUI

/// Preview flows only. No files, credentials, notifications, or system settings are touched.
struct KakaTransferPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator
    @State private var copyHistory = false
    @State private var selectedVaults: Set<String> = []
    @State private var initializedSelection = false
    @State private var chooseItems = false
    @State private var selectedItems: Set<Int> = [0]
    @State private var query = ""
    @State private var retrying = false

    private var accent: Color { nav.theme.accent }
    private var vaults: [String] { nav.vaultNames }

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .migration: migration
            case .cloud: cloud
            case .migrationReview: migrationReview
            case .migrationResult: migrationResult
            case .backup: backup
            case .export: export.onAppear {
                if !initializedSelection { selectedVaults = Set(vaults); initializedSelection = true }
            }
            case .importFile: importFile
            case .conflict: conflict
            case .backupReminder: reminder
            case .autofill: autofill
            case .provider: provider
            case .providerLocked: providerLocked
            case .providerEmpty: providerEmpty
            default: EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: First launch and legacy data

    @ViewBuilder private var migration: some View {
        KakaPanel {
            transferHeader(from: "archivebox.fill", to: "lock.shield.fill",
                           title: KakaL("把旧资料带到新版本", "Bring your data with you"),
                           subtitle: KakaL("保留原件、历史密码和图片。新版本将更改保存在本机。", "Keep originals, password history and images. Future changes stay on this device."))
            KakaDivider()
            KakaRow(KakaL("本机旧版资料", "Local data"), icon: deviceIcon, color: KakaTheme.mint,
                    detail: KakaL("需先验证旧版应用锁", "Unlock the previous version first"), chevron: false)
            KakaAction(KakaL("验证并查看本机资料", "Unlock and review local data"), icon: "lock.open.fill") {
                nav.go(.migrationReview)
            }.padding(16)
        }
        KakaPanel {
            KakaRow(KakaL("从旧版 iCloud 导入", "Import from legacy iCloud"), icon: "icloud.and.arrow.down.fill", color: KakaTheme.blue,
                    detail: KakaL("未下载的资料可稍后补充", "Retrieve missing items later")) { nav.go(.cloud) }
        }
        KakaHint(KakaL("不用联网也能迁移本机资料。若有其他旧设备，请先核对只存于那些设备的记录。", "Local migration works offline. Check your other devices for any items stored only there."))
        KakaAction(KakaL("稍后处理", "Not now"), icon: "clock", primary: false) { nav.home() }
    }

    @ViewBuilder private var cloud: some View {
        KakaPanel {
            transferHeader(from: "icloud.fill", to: deviceIcon,
                           title: KakaL("只读取旧版 iCloud", "Read from legacy iCloud"),
                           subtitle: KakaL("确认后将读取当前 iCloud 账号中的旧版密码与附件，供你核对。", "Continue to review passwords and attachments in your current iCloud account."))
            KakaDivider()
            KakaRow(KakaL("保留云端原件", "Keep original files"), icon: "checkmark.shield.fill", color: KakaTheme.mint,
                    detail: KakaL("不修改或删除旧记录", "No changes or deletions in iCloud"), chevron: false)
            KakaDivider()
            KakaRow(KakaL("仅导入这一次", "One-time import"), icon: "arrow.down.circle.fill", color: accent,
                    detail: KakaL("此后的修改不会自动同步", "Later edits won’t sync automatically"), chevron: false)
        }
        KakaHint(KakaL("图片较多时建议连接 Wi-Fi。中途断网，可稍后继续。", "Wi-Fi is recommended for images. Resume later if the connection drops."))
        KakaAction(KakaL("同意并查看旧资料", "Allow and review data"), icon: "icloud.and.arrow.down.fill") { nav.go(.migrationReview) }
        KakaAction(KakaL("取消", "Cancel"), icon: "xmark", primary: false) { nav.back() }
    }

    @ViewBuilder private var migrationReview: some View {
        KakaPanel {
            KakaRow(KakaL("待迁移资料", "Ready to migrate"), icon: nav.previous == .cloud ? "icloud.fill" : deviceIcon,
                    color: accent, value: "18.6 MB", detail: KakaL("4 个保险库 · 含历史密码", "4 vaults · Password history included"), chevron: false)
            KakaDivider()
            metrics([("8", KakaL("登录项", "Logins")), ("2", KakaL("笔记", "Notes")), ("2", KakaL("图片组", "Albums"))])
        }
        KakaSection(KakaL("核对结果", "Review")) {
            KakaRow(KakaL("可直接导入", "Ready"), icon: "checkmark.circle.fill", color: KakaTheme.mint, value: "9", chevron: false)
            KakaDivider()
            KakaRow(KakaL("重复项将跳过", "Duplicates to skip"), icon: "square.on.square", color: KakaTheme.blue, value: "2", chevron: false)
            KakaDivider()
            KakaRow(KakaL("缺少附件", "Missing attachment"), icon: "exclamationmark.triangle.fill", color: KakaTheme.amber, value: "1",
                    detail: KakaL("此项稍后重试，保留原件", "Retry later. The original will be kept."), chevron: false)
        }
        KakaHint(KakaL("本机需预留 38 MB。已存在的项目会保留。", "Allow 38 MB of free space. Existing items will be kept."))
        KakaAction(KakaL("导入 9 项到本机", "Import 9 items"), icon: "arrow.down.to.line") { nav.go(.migrationResult) }
    }

    @ViewBuilder private var migrationResult: some View {
        KakaPanel {
            focus("checkmark.circle.fill", color: KakaTheme.mint,
                  title: retrying ? KakaL("迁移完成", "Migration complete") : KakaL("已导入 9 项", "9 items imported"),
                  subtitle: KakaL("旧版原件已保留。建议在其他设备上保存一份完整备份。", "Originals were kept. Store a full backup on another device."))
            KakaDivider()
            metrics([(retrying ? "10" : "9", KakaL("已导入", "Imported")), ("2", KakaL("已跳过", "Skipped")), (retrying ? "0" : "1", KakaL("待处理", "Pending"))])
        }
        if !retrying {
            KakaPanel {
                KakaRow(KakaL("重试缺失的附件", "Retry missing attachment"), icon: "arrow.clockwise", color: KakaTheme.amber,
                        detail: KakaL("家庭保险库 · 1 张图片", "Family · 1 image")) { retrying = true }
            }
        }
        KakaAction(KakaL("打开保险库", "Open vault"), icon: "lock.shield.fill") { nav.home() }
        KakaAction(KakaL("备份到文件", "Back up to a file"), icon: "square.and.arrow.up", primary: false) { exportAll() }
    }

    // MARK: Portable archives

    private func exportAll() {
        nav.exportSingle = false
        nav.go(.export)
    }

    @ViewBuilder private var backup: some View {
        KakaPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    KakaGlyph("externaldrive.fill", color: accent, size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(KakaL("上次完整备份", "Last full backup")).font(.subheadline).foregroundColor(KakaTheme.secondary)
                        Text(KakaL("12 天前", "12 days ago")).font(.system(.title, design: .rounded).bold())
                    }
                }
                Label(KakaL("有 3 项更改尚未备份", "3 changes since the last backup"), systemImage: "clock.fill")
                    .font(.subheadline).foregroundColor(KakaTheme.amber)
                KakaAction(KakaL("导出加密备份", "Export encrypted backup"), icon: "square.and.arrow.up") { exportAll() }
            }
            .padding(16)
            KakaDivider()
            KakaRow(KakaL("备份提醒", "Backup reminders"), icon: "bell.fill", color: KakaTheme.blue,
                    value: intervalTitle(nav.reminderInterval)) { nav.go(.backupReminder) }
        }
        KakaSection(KakaL("恢复资料", "Restore data")) {
            KakaRow(KakaL("从文件导入", "Import from file"), icon: "folder.fill", color: accent,
                    detail: KakaL("打开 .passlock 文件", "Open a .passlock file")) { nav.chooseVaultFile() }
            KakaDivider()
            KakaRow(KakaL("旧版迁移", "Legacy migration"), icon: "icloud.and.arrow.down.fill", color: KakaTheme.mint,
                    detail: KakaL("本机或旧版 iCloud", "This device or legacy iCloud")) { nav.go(.migration) }
        }
        KakaHint(KakaL("卸载应用会移除本机资料。换机前请将备份另存到其他设备或 iCloud 云盘，并确认文件已保存。", "Removing the app deletes local data. Before switching devices, save and verify a copy on another device or iCloud Drive."))
    }

    private var export: some View {
        let count = nav.exportSingle ? 1 : (chooseItems ? selectedItems.count : selectedVaults.count)
        let full = !nav.exportSingle && !chooseItems && count == vaults.count
        let partialTitle = chooseItems ? KakaL("所选项目", "Selected items") : KakaL("所选保险库", "Selected vaults")
        return Group {
            KakaPanel {
                transferHeader(from: "lock.shield.fill", to: "doc.fill",
                               title: nav.exportSingle ? nav.selected.title : (full ? KakaL("完整备份", "Full backup") : partialTitle),
                               subtitle: "PassLock-2026-12-17.passlock")
                KakaDivider()
                KakaRow(KakaL("包含备注、图片和历史", "Notes, images and history"), icon: "paperclip", color: KakaTheme.mint, chevron: false)
                if full {
                    KakaDivider()
                    KakaToggle(KakaL("包含生成器复制记录", "Include generator history"), icon: "doc.on.clipboard.fill", color: accent, isOn: $copyHistory)
                }
            }
            if !nav.exportSingle { exportOptions }
            KakaAction(KakaL("选择保存位置", "Choose save location"), icon: "folder.fill") {
                nav.toast(KakaL("已完成导出预览", "Export preview complete"))
            }
            .disabled(count == 0).opacity(count == 0 ? 0.45 : 1)
            KakaAction(KakaL("分享加密文件", "Share encrypted file"), icon: "square.and.arrow.up", primary: false) {
                nav.toast(KakaL("已完成分享预览", "Share preview complete"))
            }
            .disabled(count == 0).opacity(count == 0 ? 0.45 : 1)
            KakaHint(KakaL("若选择云盘，请确认文件已上传。后续修改不会自动写入已有备份。", "If saving to a cloud drive, verify the upload. Backups don’t update when you make changes."))
        }
    }

    private var exportOptions: some View {
        KakaPanel {
            Picker(KakaL("导出范围", "Export selection"), selection: $chooseItems) {
                Text(KakaL("按保险库", "By vault")).tag(false)
                Text(KakaL("按项目", "By item")).tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().padding(12)
            if chooseItems {
                ForEach(nav.items) { item in
                    KakaDivider()
                    option(item.title, selected: selectedItems.contains(item.id), multiple: true) {
                        if !selectedItems.insert(item.id).inserted { selectedItems.remove(item.id) }
                    }
                }
            } else {
                ForEach(vaults.indices, id: \.self) { i in
                    KakaDivider()
                    option(vaults[i], selected: selectedVaults.contains(vaults[i]), multiple: true) {
                        if !selectedVaults.insert(vaults[i]).inserted { selectedVaults.remove(vaults[i]) }
                    }
                }
            }
        }
    }


    private var choices: [String] {
        [KakaL("保留两份", "Keep both"), KakaL("保留本机版本", "Keep local"), KakaL("使用备份版本", "Use backup")]
    }

    @ViewBuilder private var importFile: some View {
        KakaPanel {
            transferHeader(from: "doc.fill", to: "lock.shield.fill", title: KakaL("备份可以打开", "Backup verified"),
                           subtitle: "PassLock-2026-12-17.passlock")
            KakaDivider()
            metrics([("9", KakaL("新增", "New")), ("2", KakaL("重复", "Duplicates")), ("1", KakaL("冲突", "Conflict"))])
        }
        KakaSection(KakaL("导入前核对", "Review before importing")) {
            KakaRow(KakaL("4 个保险库", "4 vaults"), icon: "archivebox.fill", color: KakaTheme.mint, value: "18.6 MB",
                    detail: KakaL("共 12 项，包含图片和历史密码", "12 items with images and password history"), chevron: false)
            KakaDivider()
            KakaRow(KakaL("解决冲突", "Resolve conflict"), icon: "arrow.triangle.branch", color: KakaTheme.amber,
                    value: choices[nav.conflictChoice], detail: "Apple") { nav.go(.conflict) }
        }
        KakaHint(nav.conflictChoice == 2
                 ? KakaL("确认后将替换 1 个本机版本。完全相同的记录会跳过，原备份保持不变。", "Importing will replace one local version. Duplicates are skipped and the backup stays intact.")
                 : KakaL("完全相同的记录会跳过。只在本机创建副本，原备份保持不变。", "Duplicates are skipped. Local copies are created and the original backup stays intact."))
        KakaAction(KakaL("确认导入", "Confirm import"), icon: "arrow.down.to.line") {
            nav.home()
            nav.toast(KakaL("已完成导入预览", "Import preview complete"))
        }
        KakaAction(KakaL("取消", "Cancel"), icon: "xmark", primary: false) { nav.back() }
    }

    @ViewBuilder private var conflict: some View {
        KakaPanel {
            HStack(spacing: 12) {
                KakaItemIcon(item: nav.items[0], size: 46)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: nav.items[0].title).font(.headline)
                    Text(verbatim: nav.items[0].account).font(.subheadline).foregroundColor(KakaTheme.secondary)
                }
            }.padding(16)
            KakaDivider()
            KakaRow(KakaL("本机版本", "Local copy"), icon: deviceIcon, color: accent,
                    detail: KakaL("12 月 16 日修改 · 2 张图片", "Edited Dec 16 · 2 images"), chevron: false)
            KakaDivider()
            KakaRow(KakaL("备份版本", "Backup copy"), icon: "doc.fill", color: KakaTheme.blue,
                    detail: KakaL("12 月 17 日修改 · 1 张图片", "Edited Dec 17 · 1 image"), chevron: false)
        }
        KakaSection(KakaL("两个版本的密码不同", "The passwords differ")) {
            ForEach(choices.indices, id: \.self) { i in
                if i > 0 { KakaDivider() }
                option(choices[i], selected: nav.conflictChoice == i) { nav.conflictChoice = i }
            }
        }
        KakaHint(KakaL("如果不确定哪个密码可用，请保留两份，登录确认后再删除旧版。", "If unsure, keep both and try signing in before removing the older version."))
        KakaAction(KakaL("返回核对", "Back to review"), icon: "checkmark") {
            if nav.previous == .importFile { nav.back() } else { nav.go(.importFile) }
        }
    }

    private func intervalTitle(_ days: Int) -> String {
        switch days {
        case 7: return KakaL("每 7 天", "Every 7 days")
        case 30: return KakaL("每 30 天", "Every 30 days")
        case 90: return KakaL("每 90 天", "Every 90 days")
        default: return KakaL("关闭", "Off")
        }
    }

    @ViewBuilder private var reminder: some View {
        KakaPanel {
            focus("bell.badge.fill", color: accent, title: KakaL("定期保存一份副本", "Keep a recent copy"),
                  subtitle: KakaL("自上次完整备份起计算。如果期间有修改，到期时提醒你手动导出。", "If your data changes after a full backup, you’ll be reminded when the next backup is due."))
        }
        KakaSection(KakaL("提醒频率", "Frequency")) {
            ForEach([7, 30, 90, 0], id: \.self) { days in
                if days != 7 { KakaDivider() }
                option(intervalTitle(days), selected: nav.reminderInterval == days) { nav.reminderInterval = days }
            }
        }
        KakaHint(KakaL("提醒不会包含账号信息，也不会自动上传文件。", "Reminders never include account details or upload your files."))
        KakaAction(KakaL("立即备份", "Back up now"), icon: "square.and.arrow.up") { exportAll() }
    }

    // MARK: AutoFill

    @ViewBuilder private var autofill: some View {
        KakaPanel {
            focus("key.fill", color: accent, title: KakaL("在登录时选择密码", "Choose a password at sign-in"),
                  subtitle: KakaL("在 App 或网站点按密码栏，验证身份后选择匹配的账号。", "Select the password field in an app or website, verify your identity and choose a matching account."))
            KakaAction(KakaL("体验自动填充", "Try AutoFill"), icon: "keyboard") { nav.go(.providerLocked) }
                .padding(.horizontal, 16).padding(.bottom, 16)
        }
        KakaSection(KakaL("如何开启", "How to enable")) {
            #if os(macOS)
            KakaRow(KakaL("打开系统设置", "Open System Settings"), icon: "1.circle.fill", color: accent,
                    detail: KakaL("搜索“自动填充”。较早的系统可前往“系统偏好设置”中的“扩展”。", "Search for AutoFill. On older systems, go to Extensions in System Preferences."), chevron: false)
            #else
            KakaRow(KakaL("打开“设置”", "Open Settings"), icon: "1.circle.fill", color: accent,
                    detail: KakaL("搜索“自动填充”，选择密码自动填充选项。", "Search for AutoFill and open the password AutoFill options."), chevron: false)
            #endif
            KakaDivider()
            KakaRow(KakaL("打开密码自动填充", "Enable password AutoFill"), icon: "2.circle.fill", color: accent,
                    detail: KakaL("在来源列表中选择 ", "Select the following provider · ") + KakaBrand.name, chevron: false)
        }
        KakaSection(KakaL("登录预览", "Sign-in previews")) {
            KakaRow(KakaL("选择匹配账号", "Matching accounts"), icon: "person.crop.circle.fill", color: KakaTheme.mint) { nav.go(.provider) }
            KakaDivider()
            KakaRow(KakaL("暂无可用密码", "No passwords available"), icon: "tray.fill", color: KakaTheme.blue) { nav.go(.providerEmpty) }
        }
    }

    @ViewBuilder private var providerLocked: some View {
        KakaPanel {
            focus("lock.fill", color: accent, title: KakaL("解锁后查看账号", "Unlock to see accounts"),
                  subtitle: KakaL("apple.com 正在请求登录。验证身份后可查看可用的密码。", "apple.com is requesting a login. Verify your identity to see available passwords."))
            KakaAction(KakaL("验证身份并继续", "Verify and continue"), icon: "lock.open.fill") { nav.go(.provider) }
                .padding(.horizontal, 16).padding(.bottom, 16)
        }
        cancelFill
    }

    private var provider: some View {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = nav.items.filter { item in
            guard item.kind == .login else { return false }
            if filter.isEmpty { return item.site == "apple.com" }
            return [item.title, item.site, item.account].contains { $0.localizedCaseInsensitiveContains(filter) }
        }
        return Group {
            KakaPanel {
                KakaRow("apple.com", icon: "globe", color: accent,
                        detail: KakaL("选择要填充的登录项", "Choose a login to fill"), chevron: false)
                KakaDivider()
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundColor(KakaTheme.muted)
                    TextField(KakaL("搜索所有登录项", "Search all logins"), text: $query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                        }.accessibilityLabel(KakaL("清除搜索", "Clear search"))
                    }
                }
                .frame(minHeight: 54).padding(.horizontal, 16)
            }
            KakaSection(filter.isEmpty ? KakaL("网站匹配", "Suggested for this site") : KakaL("搜索结果", "Search results")) {
                if results.isEmpty {
                    focus("magnifyingglass", color: KakaTheme.blue, title: KakaL("没有匹配的项目", "No matches"),
                          subtitle: KakaL("试试其他网站名或用户名。", "Try another website or username."))
                }
                ForEach(results) { item in
                    if item.id != results.first?.id { KakaDivider() }
                    Button {
                        if item.site == "apple.com" {
                            endFill()
                            nav.toast(KakaL("已完成填充预览", "AutoFill preview complete"))
                        } else {
                            nav.toast(KakaL("网站不匹配，请先核对登录地址。", "Site mismatch. Check the sign-in address first."))
                        }
                    } label: {
                        HStack(spacing: 12) {
                            KakaItemIcon(item: item, size: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: item.title).font(.headline)
                                Text(verbatim: item.account).font(.subheadline).foregroundColor(KakaTheme.secondary)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: item.site == "apple.com" ? "key.fill" : "exclamationmark.triangle")
                                .foregroundColor(item.site == "apple.com" ? accent : KakaTheme.amber)
                        }
                        .padding(16).contentShape(Rectangle())
                    }
                }
            }
            cancelFill
        }
    }

    @ViewBuilder private var providerEmpty: some View {
        KakaPanel {
            focus("tray.fill", color: KakaTheme.blue, title: KakaL("还没有可用的登录项", "No logins available yet"),
                  subtitle: KakaL("请先在主应用中解锁保险库，完成导入或添加登录项，再回来填充。", "Unlock the vault in the main app and finish importing or add a login, then return here to fill."))
        }
        KakaAction(KakaL("打开保险库", "Open vault"), icon: "lock.shield.fill") { nav.home() }
        cancelFill
    }

    private var cancelFill: some View {
        KakaAction(KakaL("取消填充", "Cancel AutoFill"), icon: "xmark", primary: false) { endFill() }
    }

    private func endFill() {
        if nav.previous == .providerLocked { nav.back() }
        nav.back()
    }

    // MARK: Shared presentation

    private var deviceIcon: String {
        #if os(macOS)
        return "desktopcomputer"
        #else
        return "iphone"
        #endif
    }

    private func option(_ title: String, selected: Bool, multiple: Bool = false,
                        action: @escaping () -> Void) -> some View {
        let symbol = multiple ? (selected ? "checkmark.square.fill" : "square")
                              : (selected ? "checkmark.circle.fill" : "circle")
        return Button(action: action) {
            HStack(spacing: 12) {
                Text(title).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: symbol).font(.title3)
                    .foregroundColor(selected ? accent : KakaTheme.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48).padding(.horizontal, 16).padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func metrics(_ values: [(String, String)]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(values.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(KakaTheme.line).frame(width: 1, height: 40).padding(.top, 8) }
                VStack(spacing: 4) {
                    Text(values[i].0).font(.system(.title, design: .rounded).bold()).foregroundColor(accent)
                    Text(values[i].1).font(.subheadline).foregroundColor(KakaTheme.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 18).padding(.horizontal, 6)
    }

    private func focus(_ icon: String, color: Color, title: String, subtitle: String) -> some View {
        header(title, subtitle: subtitle) {
            ZStack {
                Circle().stroke(color.opacity(0.17), lineWidth: 1).frame(width: 82, height: 82)
                Circle().fill(color.opacity(0.12)).frame(width: 68, height: 68)
                Image(systemName: icon).font(.system(size: 30, weight: .medium))
                    .foregroundColor(color).shadow(color: color.opacity(0.32), radius: 12)
            }
        }
    }

    private func transferHeader(from: String, to: String, title: String, subtitle: String) -> some View {
        header(title, subtitle: subtitle) {
            HStack(spacing: 10) {
                KakaGlyph(from, color: KakaTheme.blue, size: 56)
                HStack(spacing: 0) {
                    Capsule().fill(LinearGradient(colors: [KakaTheme.blue, accent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 64, height: 2)
                    Image(systemName: "chevron.forward").font(.caption.bold()).foregroundColor(accent)
                        .padding(.leading, -8)
                }
                KakaGlyph(to, color: accent, size: 56).shadow(color: nav.theme.glow.opacity(0.4), radius: 14)
            }
        }
    }

    private func header<Graphic: View>(_ title: String, subtitle: String, @ViewBuilder graphic: () -> Graphic) -> some View {
        VStack(spacing: 9) {
            graphic().padding(.bottom, 6).accessibilityHidden(true)
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.subheadline).foregroundColor(KakaTheme.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22).padding(.horizontal, 18)
    }
}
