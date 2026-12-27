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
                KakaLaunchArtwork(showName: showName)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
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

/// Share the storyboard's artwork, brand typography and relative spacing with App Lock.
struct KakaLaunchArtwork: View {
    var side: CGFloat = 312
    var showName = true

    var body: some View {
        ZStack {
            Image("LaunchMark")
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
            Text(verbatim: KakaBrand.name)
                .font(.system(size: max(18, side / 12), weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(.white)
                .offset(y: side * (showName ? 111 : 117) / 312)
                .opacity(showName ? 1 : 0)
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
    }
}
