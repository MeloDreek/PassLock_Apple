import SwiftUI

#if os(iOS)
/// Older systems keep the same path as NavigationStack. The root is never in the binding.
struct KakaLegacyNavigation: View {
    let root: KakaPage
    @Binding var path: [KakaPage]
    let embedded: Bool

    var body: some View {
        if embedded {
            firstScreen
        } else {
            NavigationView { firstScreen }
                .navigationViewStyle(.stack)
        }
    }

    private var firstScreen: some View {
        KakaLegacyLevel(route: root, prefix: [], path: $path).id(root)
    }
}

private struct KakaLegacyLevel: View {
    let route: KakaPage
    let prefix: [KakaPage]
    @Binding var path: [KakaPage]

    var body: some View {
        let next = path.dropFirst(prefix.count).first
        KakaScreen(route: route, root: prefix.isEmpty)
            .background {
                NavigationLink(isActive: presented(next)) {
                    if let next = next {
                        KakaLegacyLevel(route: next, prefix: prefix + [next], path: $path)
                            .id(next)
                    }
                } label: { EmptyView() }
                .isDetailLink(false)
                .accessibilityHidden(true)
            }
    }

    private func presented(_ next: KakaPage?) -> Binding<Bool> {
        // Back and interactive pop write false. Ignore late events from a
        // branch already replaced by a new selection or a programmatic pop.
        Binding(get: {
            guard let next = next else { return false }
            return path.starts(with: prefix + [next])
        }, set: { active in
            guard !active, let next = next, path.starts(with: prefix + [next]) else { return }
            path = prefix
        })
    }
}
#elseif os(macOS)
import AppKit

/// NSViewController supplies the same directional transitions on Monterey
/// and newer macOS versions, without animating the split view or its sidebar.
struct KakaMacDetailStack: View {
    let root: KakaPage
    @Binding var path: [KakaPage]

    var body: some View {
        let current = path.last ?? root
        KakaMacDetail(routes: [root] + path, onBack: back)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Keep the sky under the native title bar and stationary during a push.
            .background(KakaBackdrop())
            .navigationTitle(current == .vault ? "" : current.title)
            .modifier(KakaVaultToolbar(visible: current == .vault))
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if current == .manageVaults { KakaNewVaultButton() }
                    if current == .transparency {
                        KakaTransparencyHelp()
                    }
                    if current.isEditor {
                        KakaEditorFavorite()
                        KakaSaveItemButton()
                    }
                }
                ToolbarItem(placement: .navigation) {
                    if !path.isEmpty {
                        Button(action: back) {
                            Label(KakaL("返回", "Back"), systemImage: "chevron.backward")
                        }
                        .keyboardShortcut("[", modifiers: .command)
                        .accessibilityIdentifier("navigation.back")
                        .help(KakaL("返回", "Back"))
                    }
                }
            }
    }

    private func back() {
        if !path.isEmpty { path.removeLast() }
    }
}

struct KakaMacDetail: NSViewControllerRepresentable {
    @EnvironmentObject private var nav: KakaNavigator
    let routes: [KakaPage]
    let onBack: () -> Void

    func makeNSViewController(context: Context) -> KakaMacDetailController<KakaPage> {
        KakaMacDetailController()
    }

    func updateNSViewController(_ controller: KakaMacDetailController<KakaPage>, context: Context) {
        controller.onBack = context.environment.isEnabled && !nav.saving ? onBack : nil
        guard let page = routes.last else { return }
        let scheme = context.environment.kakaWindowScheme
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        if controller.view.appearance != appearance { controller.view.appearance = appearance }
        let content = KakaScreen(route: page, root: routes.count == 1,
                                 hostedDetail: !nav.inFlow && !nav.creatingFromWelcome)
            .disabled(nav.saving)
            .environmentObject(nav)
            .environment(\.colorScheme, scheme)
            .foregroundColor(KakaTheme.primary)
            .tint(nav.theme.accent)
            .buttonStyle(.plain)
        controller.show(routes, content: AnyView(content), reduceMotion: context.environment.accessibilityReduceMotion)
    }
}

final class KakaMacDetailController<Route: Hashable>: NSViewController {
    var onBack: (() -> Void)?
    private var current: [Route] = []
    private var screens: [[Route]: NSHostingController<AnyView>] = [:]
    private var transitioning = false
    private var pending: (() -> Void)?

    override func loadView() {
        view = NSView()
        view.wantsLayer = true
        view.layer?.masksToBounds = true
    }

    private var canSwipeBack: Bool {
        current.count > 1 && onBack != nil && !transitioning &&
        view.window?.isKeyWindow == true && view.window?.attachedSheet == nil
    }

    // Let nested scroll views handle their own content until they reach an edge.
    override func wantsScrollEventsForSwipeTracking(on axis: NSEvent.GestureAxis) -> Bool {
        axis == .horizontal && NSEvent.isSwipeTrackingFromScrollEventsEnabled && canSwipeBack
    }

    override func scrollWheel(with event: NSEvent) {
        let direction: CGFloat = view.userInterfaceLayoutDirection == .rightToLeft ? -1 : 1
        guard wantsScrollEventsForSwipeTracking(on: .horizontal),
              event.phase == .began || event.phase == .changed,
              event.momentumPhase.isEmpty, event.hasPreciseScrollingDeltas,
              event.scrollingDeltaX * direction > abs(event.scrollingDeltaY) * 1.5 else {
            super.scrollWheel(with: event)
            return
        }
        let origin = current
        event.trackSwipeEvent(options: [.lockDirection, .clampGestureAmount],
                              dampenAmountThresholdMin: -1, max: 1) { [weak self] _, phase, _, stop in
            guard let self, self.canSwipeBack, self.current == origin else {
                stop.pointee = true
                return
            }
            // AppKit resolves reversals and short gestures as cancelled. Reuse
            // the toolbar action and slide animation only after a committed swipe.
            if phase == .ended { self.onBack?() }
        }
    }

    func show(_ routes: [Route], content: AnyView, reduceMotion: Bool) {
        if transitioning {
            // A sidebar change during a slide supersedes earlier requests.
            pending = { [weak self] in self?.show(routes, content: content, reduceMotion: reduceMotion) }
            return
        }
        if current == routes {
            screens[current]?.rootView = content
            return
        }

        let previous = screens[current]
        let next: NSHostingController<AnyView>
        if let cached = screens[routes] {
            next = cached
            next.rootView = content
        } else {
            next = NSHostingController(rootView: content)
            screens[routes] = next
            addChild(next)
        }
        next.view.frame = view.bounds
        next.view.autoresizingMask = [.width, .height]
        let pushing = routes.starts(with: current)
        let popping = current.starts(with: routes)
        current = routes
        guard let previous = previous else {
            view.addSubview(next.view)
            return
        }

        let options: NSViewController.TransitionOptions = reduceMotion || (!pushing && !popping)
            ? [] : (pushing ? .slideForward : .slideBackward)
        transitioning = true
        transition(from: previous, to: next, options: options) { [weak self] in
            guard let self = self else { return }
            // Retain ancestors so returning to a form restores its local state.
            for route in self.screens.keys.filter({ !self.current.starts(with: $0) }) {
                self.screens.removeValue(forKey: route)?.removeFromParent()
            }
            self.transitioning = false
            let latest = self.pending
            self.pending = nil
            latest?()
        }
    }
}
#endif
