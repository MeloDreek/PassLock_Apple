import SwiftUI

@main
struct KakaPassLockApp: App {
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
        #if os(macOS)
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

private struct KakaWindow: View {
    @StateObject private var nav = KakaNavigator()
    var body: some View {
        Group {
            #if os(macOS)
            KakaWorkspace().onDisappear { nav.returnToWelcome() }
            #else
            KakaRootView()
            #endif
        }.environmentObject(nav).preferredColorScheme(.dark)
            .tint(nav.theme.accent)
    }
}
