import SwiftUI

struct KakaAuthenticator: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            illustration
            Text(KakaL("验证码", "Verification codes"))
                .font(.system(.title2, design: .rounded).bold())
            Text(KakaL("此版本暂不支持生成动态验证码。请继续使用现有的身份验证器。",
                       "This version can’t generate verification codes yet. Keep using your current authenticator."))
                .foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 52)
        .frame(maxWidth: .infinity)
    }

    private var illustration: some View {
        ZStack {
            Circle().fill(KakaTheme.surface)
            Circle().strokeBorder(nav.theme.accent.opacity(0.25), lineWidth: 1)
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 74))
                .foregroundStyle(LinearGradient(colors: [nav.theme.accent, KakaTheme.selection],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: KakaTheme.selection.opacity(0.22), radius: 9, y: 4)
            HStack(spacing: 7) {
                ForEach(0..<6, id: \.self) { _ in Circle().frame(width: 6, height: 6) }
            }
            .foregroundColor(KakaTheme.onBrand).padding(12)
            .background(KakaTheme.brandGradient, in: Capsule())
            .overlay(Capsule().strokeBorder(KakaTheme.line))
            .offset(y: 52)
        }
        .frame(width: 146, height: 146)
        .padding(.bottom, 8).accessibilityHidden(true)
    }
}
