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
            #if DEBUG
            if CommandLine.arguments.contains("--preview-launch") { return }
            if CommandLine.arguments.contains("--page") {
                launching = false
                return
            }
            #endif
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
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var illuminated = false

    var body: some View {
        ZStack {
            Color("LaunchBackground")
            VStack(spacing: 22) {
                Image("LaunchMark")
                    .resizable()
                    .frame(width: 108, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 12, y: 8)
                    .background(halo)
                Text(verbatim: KakaBrand.name)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                HStack(spacing: 9) {
                    ForEach(0..<5) { index in
                        Circle()
                            .fill(nav.theme.accent)
                            .frame(width: 6, height: 6)
                            .opacity(illuminated || reduceMotion ? 1 : 0.22)
                            .animation(reduceMotion ? nil : .easeIn(duration: 0.17)
                                .delay(0.09 * Double(index)), value: illuminated)
                    }
                }
                .accessibilityHidden(true)
            }
            .offset(y: -12)
        }
        .ignoresSafeArea()
        .onAppear { illuminated = true }
        .preferredColorScheme(.dark)
    }

    private var halo: some View {
        ZStack {
            RadialGradient(colors: [nav.theme.glow.opacity(0.24), .clear],
                           center: .center, startRadius: 6, endRadius: 270)
                .frame(width: 540, height: 540)
            ForEach([190, 304, 444], id: \.self) { size in
                Circle()
                    .stroke(AngularGradient(
                        stops: [.init(color: .white, location: 0.05),
                                .init(color: .clear, location: 0.14),
                                .init(color: .clear, location: 0.36),
                                .init(color: .white, location: 0.45)],
                        center: .center
                    ), lineWidth: 0.7)
                    .opacity(0.085)
                    .frame(width: CGFloat(size), height: CGFloat(size))
            }
        }
        .accessibilityHidden(true)
    }
}
