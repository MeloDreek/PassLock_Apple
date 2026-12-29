import AppKit
import Combine
import SwiftUI

/// The restoration fallback uses a hosting controller without a SwiftUI scene. Bind
/// both window types to AppKit's key window and never retain a closed vault.
@MainActor
private final class KakaMenuFocus: ObservableObject {
    static let shared = KakaMenuFocus()
    private weak var anchor: KakaMenuAnchor.KakaWindowView?
    private var navigationChanges: AnyCancellable?
    private var lockChanges: AnyCancellable?
    private let session = KakaLockSession.shared
    private var pending = false

    private struct KakaAvailability: Equatable {
        let canLock, canBrowse, hasVault, canSearch, canSave, canGoBack, hasPIN: Bool
    }
    @Published private var availability: KakaAvailability?

    private init() {
        lockChanges = session.objectWillChange.sink { [weak self] _ in self?.scheduleUpdate() }
    }

    var current: KakaNavigator? {
        guard let window = anchor?.window, window.isKeyWindow, !window.isSheet,
              window.attachedSheet == nil, NSApp.modalWindow == nil else { return nil }
        return anchor?.navigator
    }

    // Recheck live state on invocation too. A menu can outlive a sheet, lock
    // transition or window change. Never capture a particular window's draft.
    var unlocked: KakaNavigator? {
        guard session.screen == .open, !session.hidden, !session.busy,
              let nav = current, !nav.inFlow, !nav.saving,
              !nav.showingAdd, !nav.showingLegacy, !nav.creatingFromWelcome, !nav.pickingVault,
              nav.reviewing == nil, nav.presentedFlow == nil, nav.fileError == nil else { return nil }
        return nav
    }

    var browsing: KakaNavigator? {
        guard let nav = unlocked,
              !nav.path.contains(where: { $0.isEditor || $0 == .createVault || $0 == .renameVault }) else { return nil }
        return nav
    }

    var vault: KakaNavigator? {
        guard let nav = browsing, !nav.showingWelcome, !nav.vaultName.isEmpty else { return nil }
        return nav
    }

    // Save and Back can act in an Add Item sheet. Never target its parent or
    // another window while a file chooser, error alert or photo viewer is open.
    private var activeStack: KakaNavigator? {
        if let nav = unlocked { return nav }
        guard session.screen == .open, !session.hidden, !session.busy,
              let window = anchor?.window, window.isKeyWindow, window.isSheet,
              window.attachedSheet == nil, NSApp.modalWindow == nil || NSApp.modalWindow === window,
              let nav = anchor?.navigator, nav.showingAdd, nav.fileError == nil,
              !nav.pickingVault, !nav.saving else { return nil }
        return nav
    }

    var saveTarget: KakaNavigator? {
        guard let nav = activeStack, nav.canSaveItem else { return nil }
        return nav
    }

    var backPath: Binding<[KakaPage]>? {
        guard let nav = activeStack else { return nil }
        let path = nav.showingAdd ? nav.addStack : nav.stack(for: nav.section)
        return path.wrappedValue.isEmpty ? nil : path
    }

    func update(_ view: KakaMenuAnchor.KakaWindowView) {
        guard view.window?.isKeyWindow == true || anchor === view else { return }
        anchor = view.window?.isKeyWindow == true ? view : nil
        navigationChanges = anchor?.navigator?.objectWillChange.sink { [weak self] _ in
            self?.scheduleUpdate()
        }
        scheduleUpdate()
    }

    // SwiftUI can defer validation until a submenu is opened. Keep shortcuts
    // available before the first click, without rebuilding menus as users type.
    private func scheduleUpdate() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async {
            self.pending = false
            let next = KakaAvailability(canLock: self.unlocked != nil, canBrowse: self.browsing != nil,
                                    hasVault: self.vault != nil, canSearch: self.vault?.items.isEmpty == false,
                                    canSave: self.saveTarget != nil,
                                    canGoBack: self.backPath != nil,
                                    hasPIN: self.session.enabled)
            guard self.availability != next else { return }
            self.availability = next
            DispatchQueue.main.async {
                for menu in NSApp.mainMenu?.items.compactMap({ $0.submenu }) ?? [] {
                    guard menu.items.contains(where: { [",", "o", "f", "l", "["].contains($0.keyEquivalent) }) else { continue }
                    menu.delegate?.menuNeedsUpdate?(menu)
                    menu.update()
                }
            }
        }
    }
}

struct KakaMenuAnchor: NSViewRepresentable {
    let navigator: KakaNavigator

    static func activeWindow(for navigator: KakaNavigator) -> NSWindow? {
        KakaMenuFocus.shared.browsing === navigator ? NSApp.keyWindow : nil
    }

    final class KakaWindowView: NSView {
        weak var navigator: KakaNavigator?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
                center.removeObserver(self, name: name, object: nil)
                if let window {
                    center.addObserver(self, selector: #selector(refresh), name: name, object: window)
                }
            }
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }

        @objc private func refresh() { KakaMenuFocus.shared.update(self) }
    }

    func makeNSView(context: Context) -> KakaWindowView {
        let view = KakaWindowView()
        view.navigator = navigator
        return view
    }

    func updateNSView(_ view: KakaWindowView, context: Context) {}
}

@MainActor
struct KakaMacCommands: Commands {
    @Environment(\.openURL) private var openURL
    @ObservedObject private var focus = KakaMenuFocus.shared
    @ObservedObject private var session = KakaLockSession.shared

    private var unlocked: KakaNavigator? { focus.unlocked }
    private var browsing: KakaNavigator? { focus.browsing }
    private var vault: KakaNavigator? { focus.vault }

    private func showInVault(_ page: KakaPage) {
        guard let nav = vault else { return }
        if nav.section != .vault { nav.switchTab(.vault) }
        nav.go(page)
    }

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button(KakaPage.settings.title) { vault?.switchTab(.settings) }
                .keyboardShortcut(",").disabled(vault == nil)
        }
        CommandGroup(after: .newItem) {
            Button(KakaL("新建保险库…", "New Vault…")) { browsing?.beginVaultCreation() }
                .keyboardShortcut("n", modifiers: [.command, .shift]).disabled(browsing == nil)
            Button(KakaL("打开已有保险库…", "Open Existing Vault…")) { browsing?.chooseVaultFile() }
                .keyboardShortcut("o").disabled(browsing == nil)
            Button(KakaPage.manageVaults.title) { showInVault(.manageVaults) }
                .keyboardShortcut("o", modifiers: [.command, .option]).disabled(vault == nil)
        }
        CommandGroup(replacing: .saveItem) {
            Button(KakaPage.add.title) { vault?.go(.add) }
                .keyboardShortcut("n", modifiers: [.command, .option]).disabled(vault == nil)
            Button(KakaL("保存", "Save")) { focus.saveTarget?.saveItem() }
                .keyboardShortcut("s").disabled(focus.saveTarget == nil)
            Divider()
            Button(KakaL("在访达中显示", "Show in Finder")) {
                guard let nav = vault else { return }
                do {
                    _ = try nav.exportCurrentVault()
                    try nav.library.showInFinder(nav.vaultName)
                } catch { nav.fileError = KakaVaultLibrary.explanation(error) }
            }.disabled(vault == nil)
            Button(KakaPage.backup.title) { vault?.go(.backup) }.disabled(vault == nil)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button(KakaPage.search.title) {
                guard let nav = vault, !nav.items.isEmpty else { return }
                if nav.page != .vault { nav.switchTab(.vault) }
                guard nav.page == .vault else { return }
                nav.searchFocusRequest = UUID()
            }
            .keyboardShortcut("f").disabled(vault?.items.isEmpty != false)
        }
        CommandGroup(after: .toolbar) {
            Button(KakaL("返回", "Back")) { focus.backPath?.wrappedValue.removeLast() }
                .keyboardShortcut("[").disabled(focus.backPath == nil)
        }
        CommandMenu(KakaL("工具", "Tools")) {
            Button(KakaPage.vault.title) { vault?.switchTab(.vault) }
                .keyboardShortcut("1").disabled(vault == nil)
            Button(KakaPage.authenticator.title) { vault?.switchTab(.authenticator) }
                .keyboardShortcut("2").disabled(vault == nil)
            Button(KakaPage.generator.title) { vault?.switchTab(.generator) }
                .keyboardShortcut("3").disabled(vault == nil)
            Button(KakaPage.health.title) { showInVault(.health) }
                .keyboardShortcut("4").disabled(vault == nil)
            Divider()
            Button(session.enabled ? KakaL("立即锁定", "Lock now") : KakaL("设置应用锁", "Set up App Lock")) {
                unlocked?.go(.lock)
            }.keyboardShortcut("l").disabled(unlocked == nil)
        }
        CommandGroup(replacing: .help) {
            Button(KakaPage.help.title) { vault?.go(.help) }.disabled(vault == nil)
            Button(KakaPage.transparency.title) { vault?.switchTab(.transparency) }.disabled(vault == nil)
            Button(KakaPage.downloadIOS.title) { vault?.switchTab(.downloadIOS) }.disabled(vault == nil)
            Button(KakaReviewPrompt.title) { KakaReviewPrompt.writeReview(using: openURL) }
                .disabled(unlocked == nil)
            if let address = KakaBrand.supportURL {
                Divider()
                Link(KakaBrand.supportEmail, destination: address)
            }
        }
    }
}
