import SwiftUI

@main
struct KakaPassLockApp: App {
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @NSApplicationDelegateAdaptor(KakaMacLifecycle.self) private var lifecycle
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
        .commands {
            CommandGroup(replacing: .help) {
                if let address = KakaBrand.supportURL {
                    Link(KakaBrand.supportEmail, destination: address)
                }
            }
        }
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
        window.contentView = NSHostingView(rootView: KakaWindow())
        window.minSize = NSSize(width: 510, height: 520)
        window.title = KakaBrand.name
        window.isReleasedWhenClosed = false
        window.center()
        restoredWindow = window
        window.makeKeyAndOrderFront(nil)
    }
}
#endif

/// Keep the system grant alive while the user unlocks the app. Never pass a
/// document URL to an in-memory preview or use it as an authentication shortcut.
private final class KakaPendingDocument: Equatable {
    static func == (lhs: KakaPendingDocument, rhs: KakaPendingDocument) -> Bool { lhs === rhs }
    let url: URL
    private let scoped: Bool
    init(_ url: URL) {
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
    }
    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
}

private struct KakaWindow: View {
    @StateObject private var nav = KakaNavigator()
    @ObservedObject private var session = KakaLockSession.shared
    @Environment(\.scenePhase) private var phase
    @State private var pending: KakaPendingDocument?

    // Files can deliver a URL while the scene is still in the background.
    // Observe the combined state so callback ordering can't strand a document.
    private var readyDocument: KakaPendingDocument? {
        phase == .active && session.screen == .open && !session.hidden ? pending : nil
    }

    var body: some View {
        Group {
            #if os(macOS)
            KakaProtectedWorkspace().onDisappear { nav.returnToWelcome() }
            #else
            KakaRootView()
            #endif
        }.environmentObject(nav).environmentObject(session).preferredColorScheme(.dark)
            .tint(nav.theme.accent)
            .onAppear {
                guard !nav.isPreview else { return }
                session.start()
            }
            .onOpenURL { url in
                guard !nav.isPreview, url.isFileURL, url.pathExtension.lowercased() == "passlock" else { return }
                pending = KakaPendingDocument(url)
            }
            .onChange(of: readyDocument) { document in
                guard let document = document, pending === document else { return }
                pending = nil
                nav.handleFile(.success(document.url))
            }
            .onChange(of: session.screen) { screen in
                guard !nav.isPreview else { return }
                if screen == .open {
                    nav.refreshVaults()
                }
            }
            .onChange(of: phase) { phase in
                guard !nav.isPreview, phase == .active, session.screen == .open else { return }
                nav.refreshVaults()
            }
    }
}

struct KakaProtectedWorkspace: View {
    @EnvironmentObject private var nav: KakaNavigator
    @EnvironmentObject private var session: KakaLockSession
    #if os(iOS)
    @Environment(\.scenePhase) private var phase
    @AppStorage("PassLock.v3.privacyCover") private var privacyCover = true
    #endif

    var body: some View {
        ZStack {
            if nav.isPreview || session.screen == .open {
                KakaWorkspace()
            } else {
                KakaLockScreen(session: session).id(session.screen)
            }
            #if os(iOS)
            // Conceal the app-switcher snapshot. On Mac the user can keep
            // the window visible beside other apps until App Lock expires.
            if !nav.isPreview && (phase != .active || session.hidden) && (privacyCover || session.enabled) {
                KakaTheme.base.ignoresSafeArea()
                KakaMark(size: 76)
            }
            #endif
        }
    }
}
