import SwiftUI

struct KakaRootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var launching = true

    var body: some View {
        ZStack {
            KakaProtectedWorkspace()
                .allowsHitTesting(!launching).accessibilityHidden(launching)
            if launching {
                KakaLaunchView()
                    .transition(.opacity)
            }
        }
        .task {
            guard launching else { return }
            do {
                try await Task.sleep(nanoseconds: reduceMotion ? 250_000_000 : 850_000_000)
            } catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
                launching = false
            }
        }
    }
}

private struct KakaLaunchView: View {
    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            VStack(spacing: 18) {
                Image("LaunchMark")
                    .resizable()
                    .frame(width: 94, height: 94)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(KakaTheme.line))
                    .accessibilityHidden(true)
                Text(verbatim: KakaBrand.name)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(KakaTheme.primary)
            }
        }
    }
}
