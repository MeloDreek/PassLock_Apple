import SwiftUI
import Combine
import PassLockKit

enum KakaPage: String, CaseIterable, Identifiable {
    case vault
    case search
    case vaults
    case manageVaults
    case createVault
    case renameVault
    case empty
    case review
    case login
    case history
    case add
    case passwordImport
    case editLogin
    case newLogin
    case note
    case editNote
    case newNote
    case photos
    case editPhotos
    case newPhotos
    case photoPreview
    case photoSource
    case delete
    case websites
    case usernames
    case authenticator
    case generator
    case generatorHistory
    case health
    case weak
    case reused
    case settings
    case privacy
    case lock
    case pin
    case appearance
    case premium
    case help
    case about
    case reminders
    case welcome
    case introFill
    case introBackup
    case introOffer
    case transparency
    case sourceCode
    case thirdParty
    case encryption
    case dataPrivacy
    case terms
    case migration
    case cloud
    case migrationReview
    case migrationResult
    case backup
    case export
    case importFile
    case conflict
    case backupReminder
    case autofill
    case provider
    case providerLocked
    case providerEmpty
    var id: String { rawValue }
    var title: String {
        switch self {
        case .vault: return KakaL("保险库", "Vault")
        case .search: return KakaL("搜索", "Search")
        case .vaults: return KakaL("切换保险库", "Switch Vault")
        case .manageVaults: return KakaL("管理保险库", "Manage Vaults")
        case .createVault: return KakaL("新建保险库", "New Vault")
        case .renameVault: return KakaL("编辑保险库", "Edit Vault")
        case .empty: return KakaL("空保险库", "Empty Vault")
        case .review: return KakaL("页面预览", "Page Gallery")
        case .login: return KakaL("登录详情", "Login Details")
        case .history: return KakaL("历史密码", "Password History")
        case .passwordImport: return KakaL("导入密码", "Import Passwords")
        case .add: return KakaL("添加项目", "Add Item")
        case .editLogin: return KakaL("编辑登录项", "Edit Login")
        case .newLogin: return KakaL("新建登录项", "New Login")
        case .note: return KakaL("私密笔记", "Secure Note")
        case .editNote: return KakaL("编辑笔记", "Edit Note")
        case .newNote: return KakaL("新建笔记", "New Note")
        case .photos: return KakaL("私密图片", "Private Photos")
        case .editPhotos: return KakaL("编辑图片组", "Edit Photos")
        case .newPhotos: return KakaL("新建图片组", "New Photo Set")
        case .photoPreview: return KakaL("查看图片", "Photo Viewer")
        case .photoSource: return KakaL("添加图片", "Add Photos")
        case .delete: return KakaL("删除项目", "Delete Item")
        case .websites: return KakaL("收藏的网站", "Saved Websites")
        case .usernames: return KakaL("常用用户名", "Saved Usernames")
        case .authenticator: return KakaL("身份验证器", "Authenticator")
        case .generator: return KakaL("密码生成器", "Password Generator")
        case .generatorHistory: return KakaL("生成记录", "Generated Passwords")
        case .health: return KakaL("安全检查", "Security Check")
        case .weak: return KakaL("弱密码", "Weak Passwords")
        case .reused: return KakaL("重复密码", "Reused Passwords")
        case .settings: return KakaL("设置", "Settings")
        case .privacy: return KakaL("安全与隐私", "Security & Privacy")
        case .lock: return KakaL("解锁", "Unlock")
        case .pin: return KakaL("屏幕密码", "Passcode")
        case .appearance: return KakaL("外观", "Appearance")
        case .premium: return KakaL("升级专业版", "Upgrade to Pro")
        case .help: return KakaL("帮助与反馈", "Help & Feedback")
        case .about: return KakaL("关于", "About")
        case .reminders: return KakaL("安全提醒", "Security Reminders")
        case .welcome: return KakaL("欢迎使用", "Welcome")
        case .introFill: return KakaL("体验自动填充", "Try AutoFill")
        case .introBackup: return KakaL("备份与换机", "Backups & New Devices")
        case .introOffer: return KakaPage.premium.title
        case .transparency: return KakaL("透明度", "Transparency")
        case .sourceCode: return KakaL("开源代码", "Source Code")
        case .thirdParty: return KakaL("第三方组件", "Third-Party Components")
        case .encryption: return KakaL("加密与密钥", "Encryption & Keys")
        case .dataPrivacy: return KakaL("隐私说明", "Privacy Notice")
        case .terms: return KakaL("使用条款", "Terms of Use")
        case .migration: return KakaL("旧版数据迁移", "Move from PassLock 2")
        case .cloud: return KakaL("从旧版 iCloud 导入", "Import from iCloud")
        case .migrationReview: return KakaL("核对数据", "Review Import")
        case .migrationResult: return KakaL("迁移结果", "Migration Summary")
        case .backup: return KakaL("备份与恢复", "Backup & Restore")
        case .export: return KakaL("导出文件", "Export")
        case .importFile: return KakaL("导入备份", "Import Backup")
        case .conflict: return KakaL("解决冲突", "Resolve Conflicts")
        case .backupReminder: return KakaL("备份提醒", "Backup Reminders")
        case .autofill: return KakaL("密码自动填充", "Password AutoFill")
        case .provider: return KakaL("选择登录项", "Choose a Login")
        case .providerLocked: return KakaL("验证身份", "Verify Identity")
        case .providerEmpty: return KakaL("未找到登录项", "No Matching Logins")
        }
    }

    static let tabs: [Self] = [.vault, .authenticator, .transparency, .settings]
    static let introduction: [Self] = [.welcome, .introFill, .introBackup, .introOffer]
    var isIntroduction: Bool { Self.introduction.contains(self) }
    var tabIcon: String {
        switch self {
        case .vault: return "lock.shield.fill"
        case .authenticator: return "checkmark.shield.fill"
        case .transparency: return "eye.fill"
        default: return "gearshape.fill"
        }
    }
    var isRecord: Bool { [.login, .note, .photos].contains(self) }
    var isStandalone: Bool { isIntroduction || [.premium,.lock,.provider,.providerLocked,.providerEmpty].contains(self) }
    static let sections: [(String, [KakaPage])] = [
        (KakaL("保险库", "Vault"), [.vault, .search, .empty, .vaults, .createVault, .manageVaults, .renameVault]),
        (KakaL("登录与附件", "Logins & Attachments"), [.add, .passwordImport, .login, .history, .editLogin, .newLogin, .websites, .usernames, .note, .editNote, .newNote, .photos, .editPhotos, .newPhotos, .photoSource, .photoPreview, .delete]),
        (KakaL("安全工具", "Security Tools"), [.authenticator, .generator, .generatorHistory, .health, .weak, .reused, .reminders, .privacy, .lock, .pin]),
        (KakaL("新手引导与专业版", "Onboarding & Pro"), [.welcome, .introFill, .introBackup, .introOffer, .premium, .terms]),
        (KakaL("透明度", "Transparency"), [.transparency, .sourceCode, .encryption, .dataPrivacy, .thirdParty]),
        (KakaL("旧版迁移", "Legacy Migration"), [.migration, .cloud, .migrationReview, .migrationResult]),
        (KakaL("文件与备份", "Files & Backups"), [.backup, .export, .importFile, .conflict, .backupReminder]),
        (KakaL("自动填充", "AutoFill"), [.autofill, .provider, .providerLocked, .providerEmpty]),
        (KakaL("设置与支持", "Preferences"), [.settings, .appearance, .help, .about])
    ]
}

/// Theme is shared by windows. Navigation, drafts and filters stay local to each window.
private final class KakaPalette {
    static let shared = KakaPalette()
    static let key = "PassLock.v3.theme"
    @Published var value = UserDefaults.standard.string(forKey: KakaPalette.key)
        .flatMap(KakaTheme.init(rawValue:)) ?? KakaTheme.defaultTheme
}

enum KakaKind { case login, note, photos }

struct KakaItem: Identifiable {
    let id: Int
    let title: String
    let account: String
    let site: String
    let password: String
    let note: String
    let images: Int
    var favorite: Bool
    let kind: KakaKind
    let color: Color

    init(_ id: Int, _ title: String, _ account: String, _ site: String, _ color: Color,
         images: Int = 0, favorite: Bool = false, kind: KakaKind = .login, note: String = "") {
        self.id = id
        self.title = title
        self.account = account
        self.site = site
        self.color = color
        self.images = images
        self.favorite = favorite
        self.kind = kind
        let examples = [3: "Example_2026", 5: "Example_2026", 4: "123456", 7: "welcome"]
        self.password = kind == .login ? (examples[id] ?? "Example-\(id)K!7z-M8") : ""
        self.note = note
    }

    static let samples: [Self] = [
        .init(0, "Apple", "mia@example.com", "apple.com", .white, images: 2, favorite: true, note: KakaL("个人设备和 App Store 使用的账号。", "Personal devices and App Store purchases.")),
        .init(1, "GitHub", "mia-studio", "github.com", .white, favorite: true),
        .init(2, "Notion", "studio@example.com", "notion.so", .white),
        .init(3, "Figma", "mia@example.com", "figma.com", KakaTheme.red, images: 1),
        .init(4, "Netflix", "home@example.com", "netflix.com", .red),
        .init(5, "Dropbox", "studio@example.com", "dropbox.com", KakaTheme.blue),
        .init(6, "Gmail", "mia@example.com", "mail.google.com", KakaTheme.red, favorite: true),
        .init(7, "Airbnb", "travel@example.com", "airbnb.com", KakaTheme.red),
        .init(8, KakaL("家庭 Wi-Fi", "Home Wi-Fi"), "Studio_5G", "", KakaTheme.mint, favorite: true, kind: .note,
              note: KakaL("客厅路由器的访客网络\n\n网络名称  Studio_Guest\n管理地址  router.example.com\n\n访客网络每晚自动关闭。", "Living room guest network\n\nNetwork  Studio_Guest\nAdmin  router.example.com\n\nThe guest Wi-Fi shuts off every night.")),
        .init(9, KakaL("旅行备忘", "Travel notes"), KakaL("东京行程", "Tokyo trip"), "", KakaTheme.amber, kind: .note, note: KakaL("出发前检查签证、保险和行程单。", "Check visas, insurance and the itinerary before leaving.")),
        .init(10, KakaL("旅行档案", "Travel album"), KakaL("3 张图片", "3 photos"), "", KakaTheme.blue, images: 3, kind: .photos, note: KakaL("在山里度过的周末。", "A weekend in the mountains.")),
        .init(11, KakaL("个人收藏", "My collection"), KakaL("2 张图片", "2 photos"), "", KakaTheme.mint, images: 2, kind: .photos)
    ]
}

final class KakaNavigator: ObservableObject {
    private static let introPreference = "PassLock.preview.v3.completedIntroduction"
    private let endModal: (() -> Void)?
    private var firstRun = false
    @Published var importSource: KakaImportSource = .google
    // Onboarding pages share one root. Help and legal details push above it.
    @Published var introductionPage: KakaPage = .welcome
    @Published var presentedFlow: KakaPage?
    // The store is not connected yet. A preview can simulate an existing purchase.
    @Published private(set) var hasProAccess = false
    var inFlow: Bool { section == .welcome || section == .premium || section == .createVault }
    @Published var previewRoute: KakaPage?
    @Published var pickingVault = false
    @Published var fileError: String?
    @Published var showingWelcome = false
    @Published var creatingFromWelcome = false
    var requiresName: Bool { section == .createVault && !library.isPreview }
    @Published private(set) var path: [KakaPage] = [.vault]
    private var savedPaths: [KakaPage: [KakaPage]] = [:]
    var section: KakaPage { path.first ?? .vault }
    var tab: KakaPage { KakaPage.tabs.contains(section) ? section : .vault }
    var selectedRecord: KakaPage {
        switch selected.kind {
        case .login: return .login
        case .note: return .note
        case .photos: return .photos
        }
    }

    /// System stacks own Back, interactive pop and split-view restoration.
    /// An inactive tab must never write its pop event into the visible tab.
    func stack(for target: KakaPage, skipping count: Int = 1) -> Binding<[KakaPage]> {
        Binding(get: {
            let current = target == self.section ? self.path : self.savedPaths[target] ?? []
            return Array(current.dropFirst(count))
        }, set: { screens in
            guard target == self.section, count <= self.path.count else { return }
            let updated = Array(self.path.prefix(count)) + screens
            if updated != self.path {
                self.message = nil
                self.path = updated.isEmpty ? [.vault] : updated
            }
        })
    }

    func activateTab(_ target: KakaPage) {
        guard target != section else { return }
        savedPaths[section] = path
        message = nil
        path = savedPaths[target] ?? [target]
    }

    func selectInColumn(_ item: KakaItem) {
        selected = item
        path = [.vault, selectedRecord]
    }
    var page: KakaPage { path.last ?? .vault }
    var previous: KakaPage? { path.dropLast().last }
    @Published var items = KakaItem.samples
    @Published var selected = KakaItem.samples[0]
    @Published var draft = KakaDetailDraft()
    @Published var generated = ""
    @Published var conflictChoice = 0
    @Published var reminderInterval = 30
    @Published var exportSingle = false
    @Published var query = ""
    @Published var filter = 0
    private(set) var library: KakaVaultLibrary
    private var libraryChange: AnyCancellable?
    @Published private(set) var vaultName = ""
    @Published var editingVault = ""
    var vaultNames: [String] { library.names }
    var recentVaults: [String] { library.recent }
    var showsSamples: Bool { library.demoName == vaultName }
    var isPreview: Bool { library.isPreview }

    func beginVaultCreation() {
        if showingWelcome { creatingFromWelcome = true }
        else { go(.createVault) }
    }

    func refreshVaults() {
        guard !isPreview else { return }
        library.refresh()
        guard library.loadError == nil else {
            fileError = KakaVaultLibrary.explanation(KakaVaultError.unavailable)
            return
        }
        if !vaultNames.contains(vaultName) {
            vaultName = recentVaults.first ?? ""
            guard !inFlow && !showingWelcome else { return }
            savedPaths.removeAll()
            #if os(macOS)
            returnToWelcome()
            #else
            switchTab(vaultName.isEmpty ? .createVault : .vault)
            #endif
        }
    }

    func chooseVaultFile() {
        if isPreview { go(.importFile) }
        else { pickingVault = true }
    }

    func handleFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let knownVaults = vaultNames
            let name = try library.openFile(url)
            try activateVault(name)
            if !isPreview && !knownVaults.contains(name) {
                Task { @MainActor in KakaLockSession.shared.beginSetup() }
            }
        } catch where (error as NSError).code == NSUserCancelledError {
            return
        } catch { fileError = KakaVaultLibrary.explanation(error) }
    }

    func openVault(_ name: String) {
        do { try activateVault(name) }
        catch { fileError = KakaVaultLibrary.explanation(error) }
    }

    private func activateVault(_ name: String) throws {
        try library.recordOpen(name)
        vaultName = name
        creatingFromWelcome = false
        showingWelcome = false
        savedPaths.removeAll()
        filter = 0
        draft = KakaDetailDraft()
        generated = ""
        if !isPreview && firstRun {
            firstRun = false
            UserDefaults.standard.set(true, forKey: Self.introPreference)
        }
        switchTab(.vault)
    }

    @MainActor func saveVault(_ raw: String, editing: Bool, pinned: Bool) throws {
        if editing {
            try library.rename(editingVault, to: raw, pin: pinned)
            back()
        } else {
            let name = try library.create(raw)
            try activateVault(name)
            if !isPreview { KakaLockSession.shared.beginSetup() }
        }
    }

    func returnToWelcome() {
        guard !inFlow else { return }
        savedPaths.removeAll()
        switchTab(.vault)
        showingWelcome = true
    }

    @Published var message: String?
    private var toastTask: Task<Void, Never>?
    private var paletteChange: AnyCancellable?
    var theme: KakaTheme {
        get { KakaPalette.shared.value }
        set {
            KakaPalette.shared.value = newValue
            if !isPreview { UserDefaults.standard.set(newValue.rawValue, forKey: KakaPalette.key) }
        }
    }

    init(start: KakaPage? = nil, endModal: (() -> Void)? = nil) {
        self.endModal = endModal
        var preview = start
        #if DEBUG
        let args = CommandLine.arguments
        if preview == nil, let i = args.firstIndex(of: "--page"), i+1 < args.count {
            preview = KakaPage(rawValue: args[i+1])
        }
        hasProAccess = preview != nil && args.contains("--preview-pro")
        #endif
        library = preview == nil ? KakaVaultLibrary.shared : KakaVaultLibrary(preview: true)
        libraryChange = library.changes.sink { [weak self] change in
            guard let self = self else { return }
            switch change {
            case .rename(let old, let new):
                if self.vaultName == old { self.vaultName = new }
                if self.editingVault == old { self.editingVault = new }
            case .trashed(let name):
                if self.editingVault == name {
                    self.editingVault = ""
                    if self.page == .renameVault { self.back() }
                }
                if self.vaultName == name {
                    self.vaultName = ""
                    self.draft = KakaDetailDraft()
                    self.generated = ""
                    self.presentedFlow = nil
                    self.previewRoute = nil
                    self.returnToWelcome()
                }
            case .update: break
            }
            self.objectWillChange.send()
        }
        paletteChange = KakaPalette.shared.$value.dropFirst().sink { [weak self] _ in self?.objectWillChange.send() }
        if let preview = preview {
            showPreview(preview)
            #if DEBUG && os(macOS)
            if args.contains("--preview-vault-welcome") { showingWelcome = true }
            #endif
            return
        }
        vaultName = recentVaults.first ?? ""
        firstRun = !UserDefaults.standard.bool(forKey: Self.introPreference)
        if firstRun { path = [.welcome]; return }
        #if os(macOS)
        showingWelcome = true
        #else
        if vaultName.isEmpty { path = [.createVault] }
        #endif
    }

    func go(_ next: KakaPage) {
        if section == .welcome && next.isIntroduction {
            introductionPage = next
            path = [.welcome]
            return
        }
        if next == page { return }
        if !inFlow && (next == .premium || next.isIntroduction) {
            presentedFlow = next
            return
        }
        if [.editNote,.editPhotos,.editLogin,.newNote,.newPhotos,.newLogin].contains(next) {
            draft = KakaDetailDraft()
            generated = ""
        }
        if next == .lock {
            query = ""
            if !isPreview {
                Task { @MainActor in KakaLockSession.shared.request(.unlock) }
                return
            }
        }
        if next == .search { query = "" }
        if next == .note && selected.kind != .note { selected = items[8] }
        if next == .photos && selected.kind != .photos { selected = items[10] }
        if next == .login && selected.kind != .login { selected = items[0] }
        if next.isRecord && page.isRecord { path = Array(path.dropLast()) + [next] }
        else { path.append(next) }
        message = nil
    }

    func select(_ item: KakaItem) {
        selected = item
        go(item.kind == .login ? .login : item.kind == .note ? .note : .photos)
    }

    func toggleFavorite(_ item: KakaItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i].favorite.toggle()
        if selected.id == item.id { selected = items[i] }
    }

    func switchTab(_ target: KakaPage) {
        message = nil
        query = ""
        savedPaths.removeValue(forKey: target)
        path = [target]
    }

    func home() {
        if let endModal = endModal { endModal(); return }
        if firstRun && inFlow {
            UserDefaults.standard.set(true, forKey: Self.introPreference)
            firstRun = false
            #if os(macOS)
            if section == .welcome {
                switchTab(.vault)
                showingWelcome = true
                creatingFromWelcome = vaultName.isEmpty
                return
            }
            #endif
        }
        if vaultName.isEmpty || (isPreview && section == .welcome) {
            path = [.createVault]
            return
        }
        switchTab(.vault)
    }
    func back() {
        message = nil
        if path.count > 1 { path.removeLast() } else { home() }
    }

    func openFromGallery(_ next: KakaPage) {
        if !isPreview && !next.isIntroduction && next != .premium {
            previewRoute = next
            return
        }
        preparePreview(next)
        go(next)
    }

    func showPreview(_ next: KakaPage) {
        showingWelcome = false
        preparePreview(next)
        savedPaths.removeAll()
        #if os(macOS)
        // Gallery deep links should select the same sidebar section as normal navigation.
        switch next {
        case .generator: path = [next]; return
        case .generatorHistory: path = [.generator, next]; return
        case .weak, .reused: path = [.vault, .health, next]; return
        case .manageVaults: path = [.settings, next]; return
        default: break
        }
        #endif
        if next.isIntroduction {
            introductionPage = next
            path = [.welcome]
        }
        else if next == .createVault || next == .premium || KakaPage.tabs.contains(next) { path = [next] }
        else if next == .terms { path = [.premium, next] }
        else if [.sourceCode, .thirdParty, .dataPrivacy, .encryption].contains(next) { path = [.transparency, next] }
        else if next == .generatorHistory { path = [.vault, .generator, next] }
        else if [.privacy, .pin, .appearance, .help, .about, .review, .lock,
                 .migration, .cloud, .migrationReview, .migrationResult,
                 .backup, .export, .importFile, .conflict, .backupReminder,
                 .autofill, .provider, .providerLocked, .providerEmpty].contains(next) { path = [.settings, next] }
        else { path = [.vault, next] }
    }

    private func preparePreview(_ next: KakaPage) {
        if isPreview {
            vaultName = vaultNames.first ?? ""
            editingVault = vaultName
        }
        selected = items[0]
        if [.note, .editNote].contains(next) { selected = items[8] }
        if [.photos,.editPhotos,.photoPreview].contains(next) { selected = items[10] }
        draft = KakaDetailDraft()
        generated = ""
        exportSingle = false
        query = ""
        filter = 0
        message = nil
    }

    func toast(_ text: String) {
        toastTask?.cancel()
        message = text
        toastTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 1_600_000_000) } catch { return }
            self?.message = nil
        }
    }
}
