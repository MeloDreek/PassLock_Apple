import SwiftUI
#if os(macOS)
import AppKit
#endif

struct KakaIntroductionPager: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var previousPlacement: ToolbarItemPlacement {
        #if os(iOS)
        return .cancellationAction
        #else
        return .navigation
        #endif
    }

    var body: some View {
        pager
            .background(KakaBackdrop(theme: nav.theme))
            #if os(iOS)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            #else
            .navigationTitle(KakaPage.welcome.title)
            .onMoveCommand { direction in
                if direction == .left { move(-1) }
                if direction == .right { move(1) }
            }
            #endif
            .toolbar {
                ToolbarItem(placement: previousPlacement) {
                    if nav.introductionPage != .welcome {
                        Button { move(-1) } label: {
                            Image(systemName: "chevron.backward").frame(minWidth: 28, minHeight: 30)
                        }.accessibilityLabel(Text(KakaL("上一步", "Previous step")))
                    }
                }
                ToolbarItem(placement: .principal) {
                    KakaIntroductionProgress(page: nav.introductionPage)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: nav.introductionPage)
                        .accessibilityAdjustableAction { direction in
                            move(direction == .increment ? 1 : -1)
                        }
                }
                ToolbarItem(placement: .primaryAction) {
                    if nav.introductionPage == .introOffer {
                        Button(action: nav.home) {
                            Image(systemName: "xmark").frame(minWidth: 28, minHeight: 30)
                        }.accessibilityLabel(Text(KakaL("关闭", "Close")))
                    } else {
                        Button(KakaL("跳过", "Skip"), action: nav.home)
                    }
                }
            }
    }

    private var pager: some View {
        #if os(iOS)
        TabView(selection: $nav.introductionPage) {
            ForEach(KakaPage.introduction) { page in
                KakaIntroductionSlide(page: page).tag(page)
            }
        }.tabViewStyle(.page(indexDisplayMode: .never))
        #else
        KakaMacIntroductionPager(nav: nav, reduceMotion: reduceMotion)
        #endif
    }

    private func move(_ offset: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            nav.moveIntroduction(by: offset)
        }
    }
}

extension KakaNavigator {
    func moveIntroduction(by offset: Int) {
        let steps = KakaPage.introduction
        guard let current = steps.firstIndex(of: introductionPage),
              steps.indices.contains(current + offset) else { return }
        introductionPage = steps[current + offset]
    }
}

/// Each slide scrolls vertically on small displays. Horizontal paging is owned
/// by the platform's page container, including at the first and last page.
private struct KakaIntroductionSlide: View {
    let page: KakaPage
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                KakaScreen(route: page, root: true, slideOnly: true)
                    .frame(minHeight: max(0, geometry.size.height - 4))
            }
        }
    }
}

#if os(macOS)
private struct KakaMacIntroductionPager: NSViewControllerRepresentable {
    @ObservedObject var nav: KakaNavigator
    let reduceMotion: Bool

    func makeCoordinator() -> KakaCoordinator { KakaCoordinator(nav: nav) }

    func makeNSViewController(context: Context) -> NSPageController {
        let controller = NSPageController()
        // The page controller prepares slide one before SwiftUI proposes the window size.
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 490, height: 640))
        controller.transitionStyle = .horizontalStrip
        controller.delegate = context.coordinator
        controller.arrangedObjects = KakaPage.introduction.map(\.rawValue)
        controller.selectedIndex = KakaPage.introduction.firstIndex(of: nav.introductionPage) ?? 0
        return controller
    }

    func updateNSViewController(_ controller: NSPageController, context: Context) {
        guard !context.coordinator.tracking,
              let index = KakaPage.introduction.firstIndex(of: nav.introductionPage),
              controller.selectedIndex != index else { return }
        if reduceMotion || context.transaction.disablesAnimations {
            controller.selectedIndex = index
        } else {
            controller.animator().selectedIndex = index
        }
    }

    @MainActor final class KakaCoordinator: NSObject, NSPageControllerDelegate {
        let nav: KakaNavigator
        var tracking = false
        init(nav: KakaNavigator) { self.nav = nav }

        func pageController(_ pageController: NSPageController, identifierFor object: Any) -> NSPageController.ObjectIdentifier {
            object as? String ?? KakaPage.welcome.rawValue
        }

        func pageController(_ pageController: NSPageController, viewControllerForIdentifier identifier: NSPageController.ObjectIdentifier) -> NSViewController {
            let page = KakaPage(rawValue: identifier) ?? .welcome
            let root = KakaIntroductionSlide(page: page)
                .environmentObject(nav).environment(\.colorScheme, .dark).tint(nav.theme.accent)
            let host = NSHostingController(rootView: root)
            host.view.frame = pageController.view.bounds
            host.view.autoresizingMask = [.width, .height]
            return host
        }

        func pageControllerWillStartLiveTransition(_ pageController: NSPageController) {
            tracking = true
        }

        func pageControllerDidEndLiveTransition(_ pageController: NSPageController) {
            pageController.completeTransition()
            tracking = false
            let index = pageController.selectedIndex
            if KakaPage.introduction.indices.contains(index) {
                nav.introductionPage = KakaPage.introduction[index]
            }
        }
    }
}
#endif
