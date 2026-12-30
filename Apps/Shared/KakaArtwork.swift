import PassLockKit
import SwiftUI

struct KakaItemIcon: View {
    let item: KakaItem
    let size: CGFloat

    @AppStorage(KakaWebsiteIcons.preference) private var online = KakaWebsiteIcons.defaultEnabled
    @State private var downloaded: (host: String, data: Data)?

    var body: some View {
        if let host = item.websiteHosts.first {
            let remote = online && KakaAuthenticatorService.logoID(for: host) == nil
            KakaWebsiteLogo(host: host, thumbnail: remote && downloaded?.host == host ? downloaded?.data : nil,
                            size: size, fullBleed: true) { fallback }
                .task(id: remote ? host : nil) {
                    guard remote else { downloaded = nil; return }
                    // Scrolling past a row should not initiate a network request.
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled, let data = await KakaWebsiteIcons.shared.thumbnail(for: host),
                          !Task.isCancelled else { return }
                    downloaded = (host, data)
                }
        } else {
            fallback
        }
    }

    @ViewBuilder private var fallback: some View {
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
                        .foregroundColor(KakaTheme.tint)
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
