import SwiftUI

extension View {
    /// Monterey uses toolbar buttons instead of a system navigation stack.
    @ViewBuilder func kakaNavigationBackButtonHidden(_ hidden: Bool) -> some View {
        if #available(macOS 13, *) {
            navigationBarBackButtonHidden(hidden)
        } else {
            self
        }
    }
}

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
import QuartzCore

/// NavigationStack owns destination state, toolbar items and Back. Animate only
/// the AppKit pane that contains this stack, never its sidebar or parent window.
struct KakaMacPush: NSViewRepresentable {
    let depth: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction

    final class Coordinator {
        var depth: Int?
        weak var content: CALayer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        defer { context.coordinator.depth = depth }
        // During a native pop SwiftUI can temporarily detach the marker before
        // replacing the page. Keep only a weak reference to this stack's pane.
        if let layer = pane(for: view)?.layer { context.coordinator.content = layer }
        guard let previous = context.coordinator.depth, previous != depth,
              !reduceMotion, let layer = context.coordinator.content else { return }
        let push = CATransition()
        // A full-width detail pane can extend behind the sidebar. Sliding both
        // layers then exposes the hidden inset as an empty strip between pages.
        if layer.bounds.width > view.bounds.width + 1 {
            push.type = depth > previous ? .moveIn : .reveal
        } else {
            push.type = .push
        }
        push.subtype = (depth > previous) == (direction == .leftToRight) ? .fromRight : .fromLeft
        push.duration = 0.30
        push.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(push, forKey: "PassLock.navigation")
    }

    private func pane(for view: NSView) -> NSView? {
        guard let window = view.window else { return nil }
        if window.isSheet { return window.contentView }
        var pane = view
        while let parent = pane.superview {
            if parent is NSSplitView { return pane }
            pane = parent
        }
        return nil
    }
}

/// Monterey has no NavigationStack. Keep one detail column and use the
/// same path binding as the native stack when the user goes back.
struct KakaMacDetailStack: View {
    let root: KakaPage
    @Binding var path: [KakaPage]

    var body: some View {
        let current = path.last ?? root
        KakaScreen(route: current, root: path.isEmpty)
            .id(current)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    if root != .add && !path.isEmpty {
                        Button {
                            if !path.isEmpty { path.removeLast() }
                        } label: {
                            Label(KakaL("返回", "Back"), systemImage: "chevron.backward")
                                .labelStyle(.iconOnly)
                        }
                        .help(KakaL("返回", "Back"))
                        .accessibilityIdentifier("navigation.back")
                    }
                }
            }
    }
}
#endif
