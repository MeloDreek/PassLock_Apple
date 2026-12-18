import SwiftUI

/// Older systems keep the same path as NavigationStack. The root is never in the binding.
struct KakaLegacyNavigation: View {
    let root: KakaPage
    @Binding var path: [KakaPage]
    let embedded: Bool

    var body: some View {
        #if os(iOS)
        if embedded {
            firstScreen
        } else {
            NavigationView { firstScreen }
                .navigationViewStyle(.stack)
        }
        #elseif os(macOS)
        // Monterey has no stack-style NavigationView. Keep the split view's
        // sidebar fixed while AppKit transitions only its detail controller.
        KakaLegacyDetail(routes: [root] + path)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle((path.last ?? root).title)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    if !path.isEmpty {
                        Button {
                            if !path.isEmpty { path.removeLast() }
                        } label: {
                            Label(KakaL("返回", "Back"), systemImage: "chevron.backward")
                        }
                        .keyboardShortcut("[", modifiers: .command)
                        .help(KakaL("返回", "Back"))
                    }
                }
            }
        #endif
    }

    #if os(iOS)
    private var firstScreen: some View {
        KakaLegacyLevel(route: root, prefix: [], path: $path).id(root)
    }
    #endif
}

#if os(iOS)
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

private struct KakaLegacyDetail: NSViewControllerRepresentable {
    @EnvironmentObject private var nav: KakaNavigator
    let routes: [KakaPage]

    func makeNSViewController(context: Context) -> KakaLegacyController {
        KakaLegacyController()
    }

    func updateNSViewController(_ controller: KakaLegacyController, context: Context) {
        guard let page = routes.last else { return }
        let content = KakaScreen(route: page, root: routes.count == 1)
            .environmentObject(nav)
            .foregroundColor(KakaTheme.primary)
            .tint(nav.theme.accent)
            .buttonStyle(.plain)
        controller.show(routes, content: AnyView(content), reduceMotion: context.environment.accessibilityReduceMotion)
    }
}

private final class KakaLegacyController: NSViewController {
    private var current: [KakaPage] = []
    private var screens: [[KakaPage]: NSHostingController<AnyView>] = [:]
    private var transitioning = false
    private var pending: (() -> Void)?

    override func loadView() {
        view = NSView()
        view.wantsLayer = true
        view.layer?.masksToBounds = true
    }

    func show(_ routes: [KakaPage], content: AnyView, reduceMotion: Bool) {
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
