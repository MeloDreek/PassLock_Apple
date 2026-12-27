import SwiftUI

struct KakaRootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var session: KakaLockSession
    @State private var launching = true
    @State private var showName = false

    private var ready: Bool {
        phase == .active && session.screen != .checking && !session.hidden
    }

    var body: some View {
        ZStack {
            KakaProtectedWorkspace()
                .allowsHitTesting(!launching).accessibilityHidden(launching)
            if launching {
                // Let the name disappear before revealing text on the next screen.
                Color("LaunchBackground").ignoresSafeArea()
                    .transition(reduceMotion ? .identity : .opacity.animation(.easeInOut(duration: 0.16).delay(0.09)))
                    .zIndex(1)
                KakaLaunchView(showName: showName)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .task(id: ready) {
            guard launching, ready else { return }
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.24)) { showName = true }
                do {
                    try await Task.sleep(nanoseconds: 520_000_000)
                } catch { return }
            }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.1)) {
                launching = false
            }
        }
    }
}

private struct KakaLaunchView: View {
    let showName: Bool

    var body: some View {
        // Match LaunchScreen.storyboard in window coordinates, including the safe areas.
        ZStack {
            Image("LaunchMark")
                .resizable()
                .scaledToFit()
                .frame(width: 312, height: 312)
                .accessibilityHidden(true)
            Text(verbatim: KakaBrand.name)
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(.white)
                .offset(y: showName ? 111 : 117)
                .opacity(showName ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}
