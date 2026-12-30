import SwiftUI
import PassLockKit
#if os(macOS)
import AppKit
#elseif os(iOS)
import IQKeyboardManagerSwift
import IQKeyboardToolbarManager
#endif

@main
struct KakaPassLockApp: App {
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @NSApplicationDelegateAdaptor(KakaMacLifecycle.self) private var lifecycle
    #elseif os(iOS)
    init() {
        IQKeyboardManager.shared.isEnabled = true
        IQKeyboardManager.shared.resignOnTouchOutside = true
        IQKeyboardToolbarManager.shared.isEnabled = true
    }
    #endif
    var body: some Scene {
        WindowGroup {
            #if os(macOS)
            KakaWindow()
                .frame(minWidth: 510, idealWidth: 1140, minHeight: 520, idealHeight: 820)
            #else
            KakaWindow()
            #endif
        }
        #if os(iOS)
        .onChange(of: phase) { phase in
            if phase == .active { KakaLockSession.shared.resume() }
            if phase == .background { KakaLockSession.shared.leave() }
        }
        #else
        .windowToolbarStyle(.unified)
        .commands { KakaMacCommands() }
        #endif
    }
}

#if os(macOS)
@MainActor
private final class KakaMacLifecycle: NSObject, NSApplicationDelegate {
    private var restoredWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.async { self.showWorkspaceIfNeeded() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        KakaLockSession.shared.resume()
    }

    func applicationDidResignActive(_ notification: Notification) {
        KakaLockSession.shared.leave()
    }

    func applicationWillTerminate(_ notification: Notification) {
        KakaClipboard.clearExpiringCopy()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows visible: Bool) -> Bool {
        if !visible { showWorkspaceIfNeeded() }
        return visible
    }

    private func showWorkspaceIfNeeded() {
        // Some fresh launches finish restoration without creating a WindowGroup scene.
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            if !window.isVisible { window.makeKeyAndOrderFront(nil) }
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1140, height: 820),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        // Give the restoration fallback a controller for window-scoped StoreKit presentations.
        window.contentViewController = NSHostingController(rootView: KakaWindow())
        window.minSize = NSSize(width: 510, height: 520)
        window.title = KakaBrand.name
        window.isReleasedWhenClosed = false
        window.center()
        restoredWindow = window
        window.makeKeyAndOrderFront(nil)
    }
}
#endif

/// Keep the system grant alive until application authentication succeeds.
final class KakaPendingDocument: Identifiable, Equatable {
    static func == (lhs: KakaPendingDocument, rhs: KakaPendingDocument) -> Bool { lhs === rhs }
    let url: URL
    let destination: String
    let csvFormat: KakaCSVImport.Source?
    private let scoped: Bool
    init(_ url: URL, destination: String = "", csvFormat: KakaCSVImport.Source? = nil) {
        self.url = url
        self.destination = destination
        self.csvFormat = csvFormat
        scoped = url.startAccessingSecurityScopedResource()
    }
    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
}

private struct KakaWindow: View {
    @StateObject private var nav = KakaNavigator()
    @ObservedObject private var session = KakaLockSession.shared
    @Environment(\.scenePhase) private var phase

    // Files can deliver a URL while the scene is still in the background.
    // Observe the combined state so callback ordering can't strand a document.
    private var readyDocument: KakaPendingDocument? {
        phase == .active && session.screen == .open && !session.hidden ? nav.nextDocument : nil
    }

    var body: some View {
        Group {
            #if os(macOS)
            KakaProtectedWorkspace()
                .background(KakaMenuAnchor(navigator: nav).frame(width: 0, height: 0))
                .onDisappear { nav.returnToWelcome() }
            #else
            KakaRootView()
                .modifier(KakaWebLinks())
            #endif
        }.environmentObject(nav).environmentObject(session)
            .kakaAppearance(session.screen == .open ? nav.windowAppearance : .dark)
            .tint(nav.theme.accent)
            .onAppear {
                KakaStore.shared.start()
                session.start()
            }
            .task(id: phase) {
                if phase == .active { try? await KakaGeneratorHistory.shared.purgeExpired() }
            }
            .onOpenURL { url in
                guard url.isFileURL, url.pathExtension.lowercased() == "passlock" else { return }
                nav.enqueue(KakaPendingDocument(url))
            }
            .onChange(of: readyDocument) { document in
                if let document = document { nav.present(document) }
            }
            .onChange(of: session.screen) { screen in
                if screen == .open {
                    nav.refreshVaults()
                    KakaFillPublisher.shared.resume()
                } else {
                    nav.clearVaultSearch()
                }
            }
            .onChange(of: phase) { phase in
                guard phase == .active else { return }
                KakaStore.shared.resume()
                guard session.screen == .open else { return }
                nav.refreshVaults()
                KakaFillPublisher.shared.refresh()
            }
    }
}

struct KakaProtectedWorkspace: View {
    @EnvironmentObject private var session: KakaLockSession

    var body: some View {
        ZStack {
            if session.screen == .open {
                KakaWorkspace()
            } else {
                KakaLockScreen(session: session).id(session.screen)
            }
            #if os(iOS)
            KakaPrivacyCover()
            #endif
        }
    }
}

#if os(iOS)
/// Each presented sheet has its own surface above the workspace's privacy cover.
struct KakaPrivacyCover: View {
    @EnvironmentObject private var session: KakaLockSession
    @Environment(\.scenePhase) private var phase
    @AppStorage("PassLock.v3.privacyCover") private var privacyCover = true
    var body: some View {
        // Face ID, purchases and Notification Center can all make a foreground scene inactive.
        // After a real background transition, keep the cover until resume() checks App Lock.
        if (phase == .background || session.hidden) && (privacyCover || session.enabled) {
            // Present the complete launch artwork immediately for the app switcher snapshot.
            GeometryReader { area in
                KakaLaunchArtwork(side: min(312, area.size.width, area.size.height))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color("LaunchBackground").ignoresSafeArea())
            .ignoresSafeArea(.container)
            .accessibilityHidden(true)
            .transition(.identity)
        }
    }
}
#endif
