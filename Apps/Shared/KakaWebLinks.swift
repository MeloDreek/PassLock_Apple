#if os(iOS)
import SafariServices
import SwiftUI

/// Install once per scene so links in sheets and their nested flows use the originating window.
struct KakaWebLinks: ViewModifier {
    @EnvironmentObject private var nav: KakaNavigator
    @EnvironmentObject private var session: KakaLockSession
    @Environment(\.scenePhase) private var phase
    @State private var browser = Browser()

    func body(content: Content) -> some View {
        content
            .background(WindowAnchor(nav: nav).frame(width: 0, height: 0))
            .environment(\.openURL, OpenURLAction { url in
                browser.open(url, in: nav.hostWindow)
            })
            .onChange(of: phase == .background || session.hidden || session.screen != .open) { hidden in
                // Safari sits above the SwiftUI privacy cover. Reveal that cover before the snapshot.
                if hidden { browser.close() }
            }
    }

    @MainActor private final class Browser {
        private weak var safari: SFSafariViewController?

        func open(_ url: URL, in window: UIWindow?) -> OpenURLAction.Result {
            // Mail, App Store reviews and subscription management use their system handlers.
            guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
                  url.host?.lowercased() != "apps.apple.com" else { return .systemAction }
            guard let host = url.host, !host.isEmpty, safari == nil,
                  window?.windowScene?.activationState == .foregroundActive,
                  var presenter = window?.rootViewController else { return .discarded }

            while let presented = presenter.presentedViewController { presenter = presented }
            guard !presenter.isBeingDismissed, presenter.viewIfLoaded?.window != nil else { return .discarded }
            let controller = SFSafariViewController(url: url)
            controller.preferredControlTintColor = UIColor(KakaTheme.tint)
            safari = controller
            presenter.present(controller, animated: true)
            return .handled
        }

        func close() {
            safari?.presentingViewController?.dismiss(animated: false)
        }
    }

    private struct WindowAnchor: UIViewRepresentable {
        let nav: KakaNavigator

        final class Anchor: UIView {
            weak var nav: KakaNavigator?
            override func didMoveToWindow() {
                super.didMoveToWindow()
                // Full-screen presentations can temporarily detach the underlying view.
                if let window { nav?.hostWindow = window }
            }
        }

        func makeUIView(context: Context) -> Anchor {
            let view = Anchor()
            view.nav = nav
            return view
        }

        func updateUIView(_ view: Anchor, context: Context) {}
    }
}
#endif
