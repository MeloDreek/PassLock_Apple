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
                ToolbarItem(placement: root == .add ? .cancellationAction : .navigation) {
                    if !path.isEmpty {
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
