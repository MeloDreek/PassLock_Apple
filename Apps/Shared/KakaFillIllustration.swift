import SwiftUI

/// Shared by the app and the lightweight provider. No account data or app assets are needed.
struct KakaFillIllustration: View {
    enum State {
        case setup, enabled, empty, locked

        var symbol: String {
            switch self {
            case .setup: return "gearshape.fill"
            case .enabled: return "checkmark"
            case .empty: return "plus"
            case .locked: return "lock.fill"
            }
        }
    }

    let state: State
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let violet = Color(red: 0.48, green: 0.26, blue: 0.99)
        let lavender = Color(red: 0.76, green: 0.68, blue: 1)
        let card = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            Circle()
                .fill(violet.opacity(scheme == .dark ? 0.27 : 0.15))
                .frame(width: 100, height: 100).blur(radius: 26)
            card
                .fill(LinearGradient(colors: [lavender, violet], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(card.strokeBorder(.white.opacity(0.38)))
                .frame(width: 110, height: 71)
                .rotationEffect(.degrees(-14))
                .offset(x: -11, y: -7)
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "key.fill").font(.system(size: 19, weight: .semibold))
                    .rotationEffect(.degrees(45))
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { _ in
                        Circle().frame(width: 5, height: 5)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.leading, 15)
            .frame(width: 114, height: 74, alignment: .leading)
            .background(
                LinearGradient(colors: [Color(red: 0.37, green: 0.32, blue: 0.61),
                                        Color(red: 0.10, green: 0.09, blue: 0.21)],
                               startPoint: .topLeading, endPoint: .bottomTrailing), in: card)
            .overlay(card.strokeBorder(.white.opacity(0.3)))
            .shadow(color: .black.opacity(0.22), radius: 9, y: 6)
            .offset(x: 5, y: 8)
            Image(systemName: state.symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(state == .enabled ? Color(red: 0.05, green: 0.67, blue: 0.52) : violet, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.4)))
                .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                .offset(x: 51, y: 32)
        }
        .frame(width: 160, height: 122)
        .accessibilityHidden(true)
    }
}
