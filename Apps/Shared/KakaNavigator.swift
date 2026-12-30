import SwiftUI
import Combine
import PassLockKit

enum KakaPage: String, CaseIterable, Identifiable {
    case vault
    case search
    case manageVaults
    case createVault
    case renameVault
    case record, newItem, editItem
    case history
    case add
    case passwordImport
    case authenticator
    case generator
    case health
    case weak
    case reused
    case settings
    #if os(macOS)
    case downloadIOS
    #endif
    case privacy
    case lock
    case premium
    case help
    case about
    case welcome
    case introFill
    case introBackup
    case introOffer
    case transparency
    case dataPrivacy
    case terms
    case backup
    case autofill
    var id: String { rawValue }
    var title: String {
        switch self {
        case .vault: return KakaL("保险库", "Vault")
        case .search: return KakaL("搜索", "Search")
        case .manageVaults: return KakaL("管理保险库", "Manage Vaults")
        case .createVault: return KakaL("新建保险库", "New Vault")
        case .renameVault: return KakaL("编辑保险库", "Edit Vault")
        case .record: return KakaL("项目详情", "Item details")
        case .newItem: return KakaL("新建项目", "New item")
        case .editItem: return KakaL("编辑项目", "Edit item")
        case .history: return KakaL("历史密码", "Password History")
        case .passwordImport: return KakaL("导入密码", "Import Passwords")
        case .add: return KakaL("添加项目", "Add Item")
        case .authenticator: return KakaL("身份验证器", "Authenticator")
        case .generator: return KakaL("密码生成器", "Password Generator")
        case .health: return KakaL("安全检查", "Security Check")
        case .weak: return KakaL("弱密码", "Weak Passwords")
        case .reused: return KakaL("重复密码", "Reused Passwords")
        case .settings: return KakaL("设置", "Settings")
        #if os(macOS)
        case .downloadIOS: return KakaL("下载 iOS", "Download for iOS")
        #endif
        case .privacy: return KakaL("安全与隐私", "Security & Privacy")
        case .lock: return KakaL("解锁", "Unlock")
        case .premium: return KakaL("升级专业版", "Upgrade to Pro")
        case .help: return KakaL("帮助与反馈", "Help & Feedback")
        case .about: return KakaL("关于", "About")
        case .welcome: return KakaL("欢迎使用", "Welcome")
        case .introFill: return KakaL("体验自动填充", "Try AutoFill")
        case .introBackup: return KakaL("备份与换机", "Backups & New Devices")
        case .introOffer: return KakaPage.premium.title
        case .transparency: return KakaL("透明度", "Transparency")
        case .dataPrivacy: return KakaL("隐私说明", "Privacy Notice")
        case .terms: return KakaL("使用条款", "Terms of Use")
        case .backup: return KakaL("备份与恢复", "Backup & Restore")
        case .autofill: return KakaL("密码自动填充", "Password AutoFill")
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
    var isRecord: Bool { self == .record }
    var isEditor: Bool { self == .newItem || self == .editItem }
    var isStandalone: Bool { isIntroduction || self == .premium }
}

final class KakaNavigator: ObservableObject {
    #if os(iOS)
    weak var hostWindow: UIWindow?
    #endif
    // Send nil when a new interaction should cancel a pending request.
    let reviewMilestone = PassthroughSubject<KakaReviewPolicy.Milestone?, Never>()

    var readyForAppReview: Bool {
        !saving && !hasEditor && !inFlow && !creatingFromWelcome && !presentingReview &&
            addPath.isEmpty && documents.isEmpty && message == nil &&
            [.vault, .record, .manageVaults, .backup, .settings, .authenticator].contains(page)
    }

    private static let introPreference = "PassLock.preview.v3.completedIntroduction"
    private let endModal: (() -> Void)?
    private var firstRun = false
    @Published var importSource: KakaImportSource = .google
    // Onboarding pages share one root. Help and legal details push above it.
    @Published var introductionPage: KakaPage = .welcome
    @Published var presentedFlow: KakaPage?
    @Published private(set) var hasProAccess = false
    @Published private(set) var hasResolvedEntitlements = false
    var inFlow: Bool { section == .welcome || section == .premium || section == .createVault }
    @Published var pickingVault = false
    @Published var showingAdd = false
    @Published var showingLegacy = false

    func showLegacy() {
        guard canReplaceDraft(), !showingAdd, reviewing == nil else { return }
        showingLegacy = true
    }
    // Include the root until onDismiss so a closing sheet cannot race another presentation.
    @Published private(set) var addPath: [KakaPage] = []
    @Published var reviewing: KakaPendingDocument?
    @Published private var documents: [KakaPendingDocument] = []
    @Published private var presentingReview = false
    private var pickerDestination = ""
    private(set) var pickerCSVFormat: KakaCSVImport.Source?
    private var offerLockAfterReview = false
    private var completedImport: KakaReviewPolicy.Milestone?
    @Published var fileError: String?
    @Published var showingWelcome = false
    @Published var creatingFromWelcome = false
    var requiresName: Bool { section == .createVault }
    @Published private(set) var path: [KakaPage] = [.vault]
    private var savedPaths: [KakaPage: [KakaPage]] = [:]
    var section: KakaPage { path.first ?? .vault }
    var tab: KakaPage { KakaPage.tabs.contains(section) ? section : .vault }
    private var hasEditor: Bool {
        addPath.contains(where: \.isEditor) || path.contains(where: \.isEditor)
            || savedPaths.values.contains { $0.contains(where: \.isEditor) }
    }

    /// A window owns one draft. Switching iPhone tabs may hide its stack without closing it.
    private func canReplaceDraft() -> Bool {
        guard !saving else { return false }
        if hasEditor {
            toast(KakaL("请先保存项目，或返回以放弃编辑。", "Save the item first, or go back to discard your changes."))
            return false
        }
        return true
    }
    /// System stacks own Back, interactive pop and split-view restoration.
    /// An inactive tab must never write its pop event into the visible tab.
    func stack(for target: KakaPage, skipping count: Int = 1) -> Binding<[KakaPage]> {
        Binding(get: {
            let current = target == self.section ? self.path : self.savedPaths[target] ?? []
            return Array(current.dropFirst(count))
        }, set: { screens in
            guard !self.saving, target == self.section, count <= self.path.count else { return }
            let updated = Array(self.path.prefix(count)) + screens
            if updated != self.path {
                let leavingEditor = self.path.contains(where: \.isEditor) && !updated.contains(where: \.isEditor)
                self.message = nil
                self.path = updated.isEmpty ? [.vault] : updated
                if leavingEditor { self.clearDraft() }
            }
        })
    }

    /// The sheet owns the chooser, import instructions, draft and password generator.
    /// Keep the presenting window's navigation, filters and selection independent.
    var addStack: Binding<[KakaPage]> {
        Binding(get: { Array(self.addPath.dropFirst()) }, set: { pages in
            guard self.showingAdd, !self.saving else { return }
            let updated = [KakaPage.add] + pages
            guard updated != self.addPath else { return }
            let discarded = self.addPath.contains(.newItem) && !updated.contains(.newItem)
            self.addPath = updated
            if discarded { self.clearDraft() }
        })
    }

    func activateTab(_ target: KakaPage) {
        guard !saving, target != section else { return }
        savedPaths[section] = path
        message = nil
        path = savedPaths.removeValue(forKey: target) ?? [target]
    }

    var page: KakaPage { addPath.last ?? path.last ?? .vault }
    var previous: KakaPage? { (addPath.isEmpty ? path : addPath).dropLast().last }
    let theme = KakaTheme()
    let library = KakaVaultLibrary.shared
    private var libraryChange: AnyCancellable?
    private var toastTask: Task<Void, Never>?
    @Published var message: String?
    @Published var query = ""
    @Published var recentSearches: [String] = []
    @Published var searchFocusRequest: UUID?

    func clearVaultSearch() {
        query = ""
        recentSearches.removeAll()
        searchFocusRequest = nil
    }
    @Published var filter: KakaKind?
    @Published var favoritesOnly = false
    @Published var draft = KakaItem(kind: .login)
    // A picker may finish after its editor has closed, including after reopening the same item.
    @Published var attachmentImportID: UUID?
    @Published var generated = ""
    @Published var editingVault = ""
    @Published private(set) var vaultName = ""
    @Published private(set) var saving = false
    // Rebuild the index only when a committed vault snapshot changes.
    private(set) var passwordCheck = KakaPasswordCheck([])
    @Published private(set) var passwordFilter: KakaPasswordCheck.Filter?

    func applyPasswordFilter(_ next: KakaPasswordCheck.Filter?) {
        // A pie selection always starts from the full vault, including other categories.
        filter = nil
        favoritesOnly = false
        passwordFilter = next == passwordFilter ? nil : next
    }

    @Published private var archive: KakaVaultArchive? {
        didSet {
            passwordCheck = KakaPasswordCheck(items)
            if passwordCheck.checked.isEmpty || (passwordFilter == .both && passwordCheck[.both].isEmpty) {
                passwordFilter = nil
            }
        }
    }
    @Published private var selectedID: UUID?
    private var originalMarker: Data?
    private var closeAfterSave = false
    var vaultNames: [String] { library.names }
    var recentVaults: [String] { library.recent }
    var items: [KakaItem] { archive?.document.items ?? [] }
    var selected: KakaItem? { items.first { $0.id == selectedID } }
    var weakItems: [KakaItem] { items.filter { passwordCheck[.weak].contains($0.id) } }
    var reusedItems: [KakaItem] { items.filter { passwordCheck[.reused].contains($0.id) } }
    var windowAppearance: KakaAppearance? {
        let annualOffer = page == .welcome && introductionPage == .introOffer
        return showingWelcome || page == .premium || annualOffer ? .dark : nil
    }

    @MainActor init(start: KakaPage? = nil, endModal: (() -> Void)? = nil) {
        self.endModal = endModal
        KakaStore.shared.$hasProAccess.removeDuplicates().assign(to: &$hasProAccess)
        KakaStore.shared.$entitlementsReady.removeDuplicates().assign(to: &$hasResolvedEntitlements)
        if let start = start {
            if start.isIntroduction { introductionPage = start; path = [.welcome] }
            else { path = [start] }
            return
        }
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
                if self.vaultName == name { self.returnToWelcome() }
            case .update: break
            }
            self.objectWillChange.send()
        }
        firstRun = !UserDefaults.standard.bool(forKey: Self.introPreference)
        if firstRun && recentVaults.isEmpty && KakaLegacyImport.hasLocalHistory {
            completeIntro()
            showingLegacy = true
        }
        if firstRun { path = [.welcome]; return }
        #if os(macOS)
        showingWelcome = true
        #else
        if recentVaults.isEmpty { path = [.createVault] }
        #endif
    }

    // Only new additions are metered. Never restrict imported vaults or trim
    // existing data while StoreKit resolves a purchase or after a subscription ends.
    private var onFreePlan: Bool { hasResolvedEntitlements && !hasProAccess }
    private var requiresProForNewVault: Bool { onFreePlan && !vaultNames.isEmpty }

    func requiresProToCreate(_ kind: KakaKind) -> Bool {
        !hasProAccess && kind != .login && kind != .note
    }

    func beginVaultCreation() {
        guard !requiresProForNewVault else { presentedFlow = .premium; return }
        if showingWelcome { creatingFromWelcome = true }
        else { go(.createVault) }
    }

    @MainActor func refreshVaults() {
        library.refresh()
        guard library.loadError == nil else {
            fileError = KakaVaultLibrary.explanation(KakaVaultError.unavailable)
            return
        }
        guard !inFlow, !showingWelcome, !saving, reviewing == nil else { return }
        if !vaultNames.contains(vaultName) {
            if hasEditor {
                fileError = KakaVaultLibrary.explanation(KakaVaultError.conflict)
                return
            }
            resetVault()
            #if os(macOS)
            returnToWelcome()
            #else
            if let name = recentVaults.first { openVault(name) }
            else { switchTab(.createVault) }
            #endif
        }
    }

    func chooseVaultFile() {
        chooseFile(csvFormat: nil)
    }

    func chooseCSVFile(_ format: KakaCSVImport.Source) {
        guard showingAdd, page == .passwordImport, !vaultName.isEmpty else { return }
        chooseFile(csvFormat: format)
    }

    private func chooseFile(csvFormat: KakaCSVImport.Source?) {
        guard canReplaceDraft() else { return }
        // Only the explicit import command proposes writing to the active vault.
        // Finder, Files and Open should also work when opening the active file.
        pickerDestination = showingAdd ? vaultName : ""
        pickerCSVFormat = csvFormat
        pickingVault = true
    }

    func didCloseAdd() {
        guard !showingAdd else { return }
        if addPath.contains(.newItem) { clearDraft() }
        addPath.removeAll()
    }

    @MainActor func didCloseReview() {
        guard reviewing == nil else { return }
        refreshVaults()
        if offerLockAfterReview { KakaLockSession.shared.beginSetup() }
        offerLockAfterReview = false
        presentingReview = false
        if let milestone = completedImport {
            completedImport = nil
            reviewMilestone.send(milestone)
        }
    }

    func exportCurrentVault() throws -> Data {
        guard !saving, let archive = archive else { throw KakaVaultError.unavailable }
        let expected = originalMarker ?? archive.bytes
        guard try library.exportData(for: vaultName) == expected else { throw KakaVaultError.conflict }
        return expected
    }

    func handleFile(_ result: Result<URL, Error>) {
        do {
            enqueue(KakaPendingDocument(try result.get(), destination: pickerDestination, csvFormat: pickerCSVFormat))
            if showingAdd { showingAdd = false }
        } catch where (error as NSError).code == NSUserCancelledError {
            return
        } catch { fileError = KakaVaultLibrary.explanation(error) }
    }

    // Keep grants alive until the window is unlocked and the previous sheet
    // has finished closing. A second Open event must not replace a live review.
    var nextDocument: KakaPendingDocument? {
        guard !saving, !presentingReview, !pickingVault, !showingAdd, !showingLegacy, addPath.isEmpty,
              !creatingFromWelcome, presentedFlow == nil, fileError == nil else { return nil }
        return documents.first
    }

    func enqueue(_ file: KakaPendingDocument) {
        documents.append(file)
    }

    @MainActor func present(_ file: KakaPendingDocument) {
        guard nextDocument === file else { return }
        documents.removeFirst()
        guard canReplaceDraft() else { return }
        refreshVaults()
        presentingReview = true
        reviewing = file
    }

    @MainActor func accept(_ review: KakaVaultReview, decisions: [UUID: KakaImportAction]) async throws {
        guard !saving, reviewing === review.file, !hasEditor else { throw KakaVaultError.conflict }
        saving = true
        defer { finishSaving() }
        if let destination = review.destination, let plan = review.plan {
            let next = try await review.merging(decisions, into: destination, plan: plan)
            guard reviewing === review.file else { throw KakaVaultError.conflict }
            try library.save(next, for: destination.name, replacing: destination.bytes)
            try displayVault(destination.name, archive: next, original: next.bytes)
            toast(KakaL("已导入所选项目", "Selected items imported"))
            if plan.rows.contains(where: { (decisions[$0.id] ?? $0.defaultAction) != .skip }) {
                // Wait for the document sheet to finish dismissing before scheduling StoreKit.
                completedImport = review.file.csvFormat == nil ? .routine : .passwordImport
            }
        } else {
            guard case .vault(let source) = review.source else { throw KakaVaultError.unavailable }
            let knownVaults = vaultNames
            let name = try library.openFile(review.file.url, matching: source.bytes)
            try displayVault(name, archive: source.archive, original: source.bytes)
            offerLockAfterReview = !knownVaults.contains(name)
        }
        reviewing = nil
    }

    @MainActor func openVault(_ name: String) {
        guard canReplaceDraft() else { return }
        do { try activateVault(name) }
        catch {
            if archive == nil && !showingWelcome { path = [.createVault] }
            fileError = KakaVaultLibrary.explanation(error)
        }
    }

    @MainActor private func activateVault(_ name: String) throws {
        guard !saving else { throw KakaVaultError.conflict }
        let snapshot = try KakaVaultSnapshot(name: name, bytes: library.exportData(for: name))
        try displayVault(name, archive: snapshot.archive, original: snapshot.bytes)
    }

    @MainActor private func displayVault(_ name: String, archive opened: KakaVaultArchive, original: Data) throws {
        try library.recordOpen(name)
        resetVault()
        vaultName = name
        archive = opened
        KakaFillPublisher.shared.select(name, bytes: original)
        originalMarker = KakaVaultArchive.emptyID(in: original) == nil ? nil : original
        selectedID = items.max { $0.updatedAt < $1.updatedAt }?.id
        creatingFromWelcome = false
        showingWelcome = false
        completeIntro()
        message = nil
        path = [.vault]
    }

    @MainActor func saveVault(_ raw: String, editing: Bool, pinned: Bool) throws {
        if editing {
            try library.rename(editingVault, to: raw, pin: pinned)
            back()
        } else {
            // Another window may have created the first vault with this form open.
            guard !requiresProForNewVault else { presentedFlow = .premium; return }
            let initial = try KakaVaultArchive.create(keyData: KakaVaultKey.load())
            let name = try library.create(raw, archive: initial)
            try activateVault(name)
            KakaLockSession.shared.beginSetup()
        }
    }

    private func clearDraft() {
        attachmentImportID = nil
        draft = KakaItem(kind: .login)
        generated = ""
    }

    private func resetVault() {
        archive = nil
        originalMarker = nil
        selectedID = nil
        vaultName = ""
        presentedFlow = nil
        addPath.removeAll()
        showingAdd = false
        savedPaths.removeAll()
        clearVaultSearch()
        filter = nil
        favoritesOnly = false
        clearDraft()
    }

    func returnToWelcome() {
        guard !inFlow else { return }
        if saving { closeAfterSave = true; return }
        resetVault()
        reviewing = nil
        presentingReview = false
        completedImport = nil
        message = nil
        path = [.vault]
        showingWelcome = true
    }

    func go(_ next: KakaPage) {
        if [.add, .search, .createVault, .manageVaults].contains(next), !canReplaceDraft() { return }
        if next == .add {
            guard addPath.isEmpty else { return }
            addPath = [.add]
            showingAdd = true
            return
        }
        if showingAdd {
            guard !saving, next != page,
                  [.newItem, .generator, .passwordImport].contains(next) else { return }
            addPath.append(next)
            return
        }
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
        if next == .lock {
            query = ""
            Task { @MainActor in KakaLockSession.shared.request(.unlock) }
            return
        }
        if next == .search { query = "" }
        path.append(next)
        message = nil
    }

    func select(_ item: KakaItem) {
        guard canReplaceDraft() else { return }
        selectedID = item.id
        go(.record)
    }

    // Do not replace a visible editor or a password history page while filtering.
    func alignColumnSelection(with ids: [UUID]) {
        guard section == .vault, page == .vault || page == .record, !hasEditor, !saving else { return }
        if let selectedID, ids.contains(selectedID) { return }
        if selectedID != ids.first { selectedID = ids.first }
    }

    func selectInColumn(_ item: KakaItem) {
        guard canReplaceDraft() else { return }
        clearDraft()
        selectedID = item.id
        path = [.vault, .record]
    }

    func beginNew(_ kind: KakaKind) {
        guard canReplaceDraft() else { return }
        if !showingAdd { go(.add) }
        guard showingAdd, page == .add else { return }
        guard !requiresProToCreate(kind) else { presentedFlow = .premium; return }
        draft = KakaItem(kind: kind)
        generated = ""
        go(.newItem)
    }

    func beginEditing() {
        guard let selected = selected, canReplaceDraft() else { return }
        draft = selected
        generated = ""
        go(.editItem)
    }

    private func finishSaving() {
        saving = false
        if closeAfterSave {
            closeAfterSave = false
            if fileError == nil { returnToWelcome() }
        }
    }

    /// Publish only a successfully committed snapshot. Keep the draft intact on failure.
    private func commit(_ change: (inout KakaVaultDocument) throws -> Void,
                        then completion: @MainActor @escaping () -> Void = {}) {
        guard !saving, let source = archive else { return }
        var document = source.document
        do { try change(&document) }
        catch { fileError = KakaVaultLibrary.explanation(error); return }
        let pending = document
        let expected = originalMarker ?? source.bytes
        saving = true
        Task { @MainActor in
            defer { self.finishSaving() }
            do {
                let next = try await Task.detached(priority: .userInitiated) {
                    try source.updating(pending)
                }.value
                guard self.archive?.document.id == pending.id else { throw KakaVaultError.conflict }
                try self.library.save(next, for: self.vaultName, replacing: expected)
                self.originalMarker = nil
                self.archive = next
                completion()
            } catch { self.fileError = KakaVaultLibrary.explanation(error) }
        }
    }

    var canSaveItem: Bool {
        guard page.isEditor, (page != .newItem || showingAdd), !saving, attachmentImportID == nil,
              !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        switch draft.kind {
        case .photos: return !draft.attachments.isEmpty
        case .password: return !draft.password.isEmpty
        default: return true
        }
    }

    func saveItem() {
        guard canSaveItem else { return }
        let item = draft
        let editing = page == .editItem
        guard !editing || selected?.id == item.id else { return }
        // Check again in case a subscription changed while the editor was open.
        // Existing photos can still be viewed, reordered or removed after expiry.
        if !hasProAccess {
            let existing = editing ? selected?.attachments ?? [] : []
            guard (editing || !requiresProToCreate(item.kind)),
                  item.attachments.allSatisfy({ existing.contains($0) }) else {
                presentedFlow = .premium
                return
            }
        }
        let recordPasswordChange = !onFreePlan
        let changed = !editing || selected != item
        commit({ try $0.save(item, recordPasswordChange: recordPasswordChange) }) { [weak self] in
            guard let self = self else { return }
            if editing {
                self.clearDraft()
                self.back()
            } else {
                self.showingAdd = false
            }
            if changed { self.reviewMilestone.send(.routine) }
        }
    }

    func toggleFavorite(_ item: KakaItem) {
        guard var updated = items.first(where: { $0.id == item.id }) else { return }
        if hasEditor && draft.id == item.id {
            toast(KakaL("请先保存项目，或返回以放弃编辑。", "Save the item first, or go back to discard your changes."))
            return
        }
        updated.favorite.toggle()
        commit { try $0.save(updated) }
    }

    func restorePassword(_ revision: KakaPassword) {
        guard let id = selectedID else { return }
        commit({ try $0.restore(revision.id, for: id) }) { [weak self] in
            self?.toast(KakaL("已恢复密码", "Password restored"))
        }
    }

    func deleteSelected() {
        guard let id = selectedID else { return }
        commit({ try $0.remove(id) }) { [weak self] in
            guard let self = self else { return }
            self.selectedID = self.items.max { $0.updatedAt < $1.updatedAt }?.id
            self.clearDraft()
            self.savedPaths.removeAll()
            self.path = [.vault]
        }
    }

    func switchTab(_ target: KakaPage) {
        guard canReplaceDraft() else { return }
        message = nil
        query = ""
        savedPaths.removeValue(forKey: target)
        path = [target]
    }

    private func completeIntro() {
        guard firstRun else { return }
        UserDefaults.standard.set(true, forKey: Self.introPreference)
        firstRun = false
    }

    @MainActor func home() {
        if let endModal = endModal { endModal(); return }
        completeIntro()
        #if os(macOS)
        returnToWelcomeAfterIntro()
        #else
        if let name = recentVaults.first { openVault(name) }
        else { path = [.createVault] }
        #endif
    }

    #if os(macOS)
    private func returnToWelcomeAfterIntro() {
        switchTab(.vault)
        showingWelcome = true
        creatingFromWelcome = vaultNames.isEmpty
    }
    #endif

    @MainActor func back() {
        message = nil
        if showingAdd {
            guard !saving else { return }
            if addPath.count > 1 { addStack.wrappedValue.removeLast() }
            else { showingAdd = false }
            return
        }
        if path.count > 1 { path.removeLast() } else { home() }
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
