import PassLockKit
import SwiftUI

/// Local initials keep login tiles recognizable without sending domains to an icon service.
struct KakaItemIcon: View {
    let item: KakaItem
    let size: CGFloat

    var body: some View {
        if item.kind == .login, let initial = item.title.first, initial.isLetter || initial.isNumber {
            Text(verbatim: String(initial).uppercased())
                .font(.system(size: size * 0.50, weight: .semibold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.55)
                .foregroundColor(KakaTheme.onBrand)
                .frame(width: size, height: size)
                .background(KakaTheme.brandGradient, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: item.kind.symbol)
                        .font(.system(size: size * 0.22, weight: .semibold))
                        .foregroundColor(KakaTheme.selection)
                        .frame(width: size * 0.42, height: size * 0.42)
                        .background(KakaTheme.onBrand, in: Circle())
                        .overlay(Circle().strokeBorder(KakaTheme.line))
                        .offset(x: size * 0.07, y: size * 0.07)
                }
                .accessibilityHidden(true)
        } else {
            KakaGlyph(item.kind.symbol, color: item.kind.tint, size: size)
        }
    }
}
