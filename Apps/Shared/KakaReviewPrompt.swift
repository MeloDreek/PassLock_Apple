import PassLockKit
import StoreKit
import SwiftUI

/// Only a completed workflow can schedule a prompt. Returning to a window never replays it.
@MainActor
struct KakaReviewPrompt: ViewModifier {
    @EnvironmentObject private var nav: KakaNavigator
    @EnvironmentObject private var session: KakaLockSession
    @Environment(\.scenePhase) private var phase
    @State private var pending: Opportunity?

    private struct Opportunity: Equatable {
        let id = UUID()
        let path: [KakaPage]
        let milestone: KakaReviewPolicy.Milestone
    }

    private static let key = "PassLock.v3.reviewPolicy"
    private static var policy: KakaReviewPolicy {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let value = try? JSONDecoder().decode(KakaReviewPolicy.self, from: data) else {
                return KakaReviewPolicy()
            }
            return value
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }

    static var title: String { KakaL("为密码卫士评分", "Rate PassLock") }

    static func writeReview(using openURL: OpenURLAction) {
        openURL(KakaBrand.writeReviewURL) { accepted in
            if accepted { policy.recordRequest(version: KakaBrand.version, at: Date()) }
        }
    }

    private var interrupted: Bool {
        phase != .active || session.screen != .open || session.hidden || session.busy ||
            nav.showingWelcome || nav.showingAdd || nav.showingLegacy || nav.pickingVault ||
            nav.presentedFlow != nil || nav.fileError != nil || nav.reviewing != nil
    }

    func body(content: Content) -> some View {
        content
            .onReceive(nav.reviewMilestone) { event in
                pending = nil
                guard let milestone = event else { return }
                let now = Date()
                Self.policy.recordCompletion(at: now)
                if phase == .active, Self.policy.isEligible(for: milestone, version: KakaBrand.version, at: now) {
                    pending = Opportunity(path: nav.path, milestone: milestone)
                }
            }
            .onChange(of: nav.path) { if pending?.path != $0 { pending = nil } }
            .onChange(of: nav.query) { if !$0.isEmpty { pending = nil } }
            .onChange(of: interrupted) { if $0 { pending = nil } }
            .onDisappear { pending = nil }
            .task(id: pending) {
                guard let opportunity = pending else { return }
                // Give the success message and the editor or document sheet time to disappear.
                do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
                guard !Task.isCancelled, pending == opportunity else { return }
                pending = nil
                guard nav.path == opportunity.path, !interrupted, nav.readyForAppReview else { return }
                requestIfEligible(for: opportunity.milestone)
            }
    }

    private func requestIfEligible(for milestone: KakaReviewPolicy.Milestone) {
        // Another window or a manual review may have used the opportunity during the delay.
        let now = Date()
        guard Self.policy.isEligible(for: milestone, version: KakaBrand.version, at: now) else { return }
        #if os(iOS)
        guard let window = nav.hostWindow, window.isKeyWindow,
              let scene = window.windowScene, scene.activationState == .foregroundActive,
              let root = window.rootViewController, root.presentedViewController == nil else { return }
        if #available(iOS 16, *) {
            AppStore.requestReview(in: scene)
        } else {
            SKStoreReviewController.requestReview(in: scene)
        }
        #else
        guard let window = KakaMenuAnchor.activeWindow(for: nav), NSApp.isActive,
              !(window.firstResponder is NSTextView) else { return }
        if #available(macOS 13, *) {
            guard let controller = window.contentViewController else { return }
            AppStore.requestReview(in: controller)
        } else {
            SKStoreReviewController.requestReview()
        }
        #endif
        Self.policy.recordRequest(version: KakaBrand.version, at: now)
    }
}
