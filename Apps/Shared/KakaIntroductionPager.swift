import SwiftUI
#if os(macOS)
import AppKit
#endif

struct KakaIntroductionPager: View {
    @Environment(\.kakaSpacious) private var spacious
    @EnvironmentObject private var nav: KakaNavigator
    @ObservedObject private var store = KakaStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOffer: Bool { nav.introductionPage == .introOffer }

    var body: some View {
        VStack(spacing: 0) {
            pager
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(!store.busy)
                .overlay(alignment: .topTrailing) {
                    if isOffer {
                        Button(action: nav.home) {
                            Image(systemName: "xmark").font(.system(size: 16, weight: .medium))
                                .foregroundColor(KakaTheme.secondary)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 10)
                        .accessibilityLabel(KakaL("关闭", "Close"))
                        .accessibilityIdentifier("offer.close")
                        .disabled(store.busy)
                    }
                }
            footer
                .frame(maxWidth: spacious ? 540 : 410)
                .padding(.horizontal, 18).padding(.bottom, 10)
        }
        .background(KakaBackdrop())
        #if os(iOS)
        .navigationBarHidden(true)
        #else
        .navigationTitle(KakaPage.welcome.title)
        .onMoveCommand { direction in
            if direction == .left { move(-1) }
            if direction == .right { move(1) }
        }
        #endif
        .task { await store.load() }
    }

    // Keep controls outside the platform pager so a partial swipe only moves the artwork and copy.
    @ViewBuilder private var footer: some View {
        if isOffer {
            KakaPaywall(onboarding: true, dismiss: nav.home)
        } else {
            VStack(spacing: 0) {
                KakaIntroductionProgress(page: nav.introductionPage)
                Button(KakaL("继续", "Continue")) { move(1) }
                    .buttonStyle(KakaIntroButtonStyle())
                    .accessibilityIdentifier("intro.continue")
                legalLinks
            }
        }
    }

    private var legalLinks: some View {
        HStack(spacing: 10) {
            if let privacy = KakaBrand.legalLinks.privacy {
                Link(destination: privacy) {
                    Text(KakaL("隐私政策", "Privacy Policy")).frame(minHeight: 46).padding(.horizontal, 6)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("intro.privacy")
            }
            Rectangle().fill(KakaTheme.line).frame(width: 1, height: 14).accessibilityHidden(true)
            if let terms = KakaBrand.legalLinks.terms {
                Link(destination: terms) {
                    Text(KakaL("服务条款", "Terms of Service")).frame(minHeight: 46).padding(.horizontal, 6)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("intro.terms")
            }
        }.font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.secondary)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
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
        guard !store.busy else { return }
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
    @Environment(\.kakaSpacious) private var spacious
    @EnvironmentObject private var nav: KakaNavigator
    let page: KakaPage

    var body: some View {
        if page == .introOffer {
            KakaTrialOffer(store: .shared, dismiss: nav.home)
        } else {
            GeometryReader { geometry in
                ScrollView {
                    KakaIntroduction(page: page)
                        .frame(maxWidth: spacious ? 640 : 490, minHeight: geometry.size.height)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity)
                        .foregroundColor(KakaTheme.primary)
                        .buttonStyle(.plain)
                }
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
                .environmentObject(nav).tint(nav.theme.accent)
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
