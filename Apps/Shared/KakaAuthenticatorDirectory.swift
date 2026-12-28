import SwiftUI

/// First-use guidance and a local service picker. Searching never contacts a service.
struct KakaAuthenticatorDirectory: View {
    let width: CGFloat
    let choose: (KakaAuthenticatorService?) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @ScaledMetric(relativeTo: .body) private var tileMinimum: CGFloat = 158

    private var contentWidth: CGFloat { max(1, width - 36) }
    private var compact: Bool { width < 530 || typeSize.isAccessibilitySize }
    private var spacing: CGFloat { compact ? 10 : 12 }
    private var columnCount: Int {
        guard !typeSize.isAccessibilitySize else { return 1 }
        let minimum = compact ? tileMinimum : max(tileMinimum, 182)
        let count = Int((contentWidth + spacing) / (minimum + spacing))
        // Use divisors of twelve so the featured rows stay balanced.
        return count == 5 ? 4 : min(6, max(1, count))
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: compact ? 16 : 22) {
            introduction
            let title = term.isEmpty ? KakaL("常用平台", "Popular services") : KakaL("搜索结果", "Results")
            if compact {
                search
                heading(title)
            } else {
                HStack(spacing: 12) {
                    heading(title)
                    Spacer(minLength: 0)
                    search.frame(width: min(320, contentWidth * 0.48))
                }
            }
            if term.isEmpty {
                grid(KakaAuthenticatorService.popular)
                heading(KakaL("更多平台", "More services")).padding(.top, 6)
                grid(KakaAuthenticatorService.more)
            } else {
                let results = (KakaAuthenticatorService.popular + KakaAuthenticatorService.more)
                    .filter { $0.matches(term) }
                if results.isEmpty {
                    Text(KakaL("没有匹配项", "No matches"))
                        .foregroundColor(KakaTheme.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                } else {
                    grid(results)
                }
            }
            VStack(spacing: 8) {
                Text(KakaAuthenticatorText.storage)
                Text(KakaL("平台信息来自 2factorauth 维护的 2FA Directory。",
                           "Data sourced from 2FA Directory by 2factorauth."))
            }
            .foregroundColor(KakaTheme.secondary).font(.footnote)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: compact ? 10 : 20) {
                VStack(alignment: .leading, spacing: compact ? 7 : 10) {
                    Text(KakaL("双重验证", "Two-factor authentication"))
                        .font(.system(compact ? .title2 : .title, design: .rounded).bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(KakaL("密码卫士可离线生成一次性验证码。登录时，先输入密码，再填入验证码。",
                               "After entering your password, use a one-time code from PassLock to finish signing in. Codes work offline."))
                        .foregroundColor(KakaTheme.secondary)
                        .font(compact ? .subheadline : .body)
                        .lineSpacing(2)
                        .frame(maxWidth: 510, alignment: .leading)
                    if !compact {
                        add.frame(maxWidth: 218).padding(.top, 6)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    let size = compact ? min(96, contentWidth * 0.255) : min(154, contentWidth * 0.26)
                    KakaCodeDial()
                        .scaleEffect(size / 166)
                        .frame(width: size, height: size)
                        .background {
                            ZStack {
                                ForEach([1.34, 1.72, 2.1], id: \.self) { factor in
                                    Circle().stroke(KakaTheme.tint.opacity(0.13), lineWidth: 1)
                                        .frame(width: size * factor, height: size * factor)
                                }
                            }
                            .mask(RadialGradient(colors: [.white, .clear], center: .center,
                                                 startRadius: size * 0.5, endRadius: size * 1.15))
                        }
                        .padding(.horizontal, compact ? 0 : 18)
                }
            }
            if compact { add }
        }
        .padding(compact ? 16 : 22)
        .background(LinearGradient(colors: [KakaTheme.selection.opacity(0.06), KakaTheme.tint.opacity(0.17)],
                                   startPoint: .leading, endPoint: .trailing))
        .clipShape(shape)
        .kakaSurface(22)
    }

    private var add: some View {
        KakaAction(KakaAuthenticatorText.add, icon: "plus") { choose(nil) }
            .accessibilityIdentifier("totp.add")
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.headline).accessibilityAddTraits(.isHeader)
    }

    private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(KakaTheme.secondary)
            TextField(KakaL("搜索平台", "Search services"), text: $query)
                .textFieldStyle(.plain).disableAutocorrection(true)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                #endif
                .accessibilityIdentifier("totp.services.search")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(KakaTheme.secondary)
                        .frame(minWidth: 32, minHeight: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(KakaL("清除搜索", "Clear search"))
            }
        }
        .padding(.leading, 12).padding(.trailing, 6)
        .frame(minHeight: compact ? 44 : 38).kakaSurface(12)
    }

    private func grid(_ services: [KakaAuthenticatorService]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: spacing), count: columnCount)
        let tileWidth = (contentWidth + spacing) / CGFloat(columnCount) - spacing
        return LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(services) { service in
                Button { choose(service) } label: {
                    KakaServiceTile(service: service, compact: tileWidth < 182)
                }
                .buttonStyle(KakaPressStyle())
                .accessibilityLabel(Text(verbatim: service.name))
                .accessibilityIdentifier("totp.service." + service.id)
            }
        }
    }
}

private struct KakaServiceTile: View {
    let service: KakaAuthenticatorService
    let compact: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: compact ? 8 : 11) {
            KakaServiceLogo(service: service, size: compact ? 32 : 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: service.name)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !compact {
                    Text(verbatim: service.domain)
                        .font(.caption).foregroundColor(KakaTheme.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward").font(.caption2.weight(.semibold))
                .foregroundColor(hovering ? KakaTheme.tint : KakaTheme.muted)
        }
        .padding(.horizontal, compact ? 10 : 13).padding(.vertical, 10)
        .frame(minHeight: compact ? 60 : 69)
        .background(KakaTheme.tint.opacity(hovering ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 14))
        .kakaSurface(14).contentShape(Rectangle())
        #if os(macOS)
        .onHover { hovering = $0 }
        #endif
    }
}

struct KakaServiceLogo: View {
    let id: String
    let size: CGFloat

    init(service: KakaAuthenticatorService, size: CGFloat) {
        self.init(id: service.id, size: size)
    }

    init(id: String, size: CGFloat) {
        self.id = id
        self.size = size
    }

    private var logo: Image { Image("Authenticator-" + id) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            if id == "apple" {
                Color.white
                Image(systemName: "applelogo").resizable().scaledToFit()
                    .foregroundColor(.black).padding(size * 0.18)
            } else if id == "instagram" {
                RadialGradient(colors: [.yellow, .orange, .pink, .purple],
                               center: .bottomLeading, startRadius: 0, endRadius: size * 1.1)
                logo.renderingMode(.template).resizable().scaledToFit()
                    .foregroundColor(.white).padding(size * 0.13)
            } else {
                Color.white
                logo.renderingMode(.original).resizable().scaledToFit().padding(size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape).overlay(shape.strokeBorder(.black.opacity(0.08), lineWidth: 0.6))
        .accessibilityHidden(true)
    }
}

private struct KakaCodeDial: View {
    var body: some View {
        ZStack {
            Circle().fill(KakaTheme.tint.opacity(0.09)).frame(width: 156, height: 156)
            ForEach(0..<60, id: \.self) { n in
                Capsule().fill(KakaTheme.tint.opacity(n % 5 == 0 ? 0.85 : 0.35))
                    .frame(width: n % 5 == 0 ? 2 : 1, height: n % 5 == 0 ? 9 : 4)
                    .offset(y: -70).rotationEffect(.degrees(Double(n) * 6))
            }
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 78, weight: .medium))
                .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0xBBA3FF), KakaTheme.selection],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: KakaTheme.selection.opacity(0.38), radius: 12, y: 7)
            HStack(spacing: 7) {
                ForEach(0..<6, id: \.self) { _ in Circle().frame(width: 6, height: 6) }
            }
            .foregroundColor(.white).padding(12)
            .background(KakaTheme.brandGradient, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.3)))
            .shadow(color: KakaTheme.selection.opacity(0.28), radius: 8, y: 4)
            .offset(y: 62)
        }
        .frame(width: 166, height: 166).accessibilityHidden(true)
    }
}
