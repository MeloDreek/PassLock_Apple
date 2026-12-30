import SwiftUI
import PassLockKit

extension KakaPasswordCheck.Filter {
    var label: String {
        switch self {
        case .weak: return KakaL("弱密码", "Weak")
        case .reused: return KakaL("重复密码", "Reused")
        case .unflagged: return KakaL("未见异常", "No flags")
        case .both: return KakaL("弱且重复", "Weak & reused")
        }
    }

    var title: String {
        switch self {
        case .weak: return KakaPage.weak.title
        case .reused: return KakaPage.reused.title
        case .unflagged, .both: return label
        }
    }

    var symbol: String {
        switch self {
        case .weak: return "exclamationmark.triangle.fill"
        case .reused: return "repeat"
        case .unflagged: return "checkmark.shield.fill"
        case .both: return "exclamationmark.2"
        }
    }

    fileprivate var color: Color {
        switch self {
        case .weak: return KakaTheme.rgb(0xF96850)
        case .reused: return KakaTheme.rgb(0x5987FF)
        case .unflagged: return KakaTheme.rgb(0x12B28E)
        case .both: return KakaTheme.rgb(0xA064EB)
        }
    }

    private var highlight: Color {
        switch self {
        case .weak: return KakaTheme.rgb(0xFFAA63)
        case .reused: return KakaTheme.rgb(0x6CCBFF)
        case .unflagged: return KakaTheme.rgb(0x58E3BD)
        case .both: return KakaTheme.rgb(0xDD94FA)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [highlight, color], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct KakaSecurityFilters: View {
    @Environment(\.kakaSpacious) private var spacious
    private typealias Filter = KakaPasswordCheck.Filter
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var check: KakaPasswordCheck { nav.passwordCheck }

    var body: some View {
        VStack(spacing: 0) {
            header
            if typeSize.isAccessibilitySize {
                pie
                legend
            } else {
                HStack(spacing: spacious ? 32 : 12) {
                    pie.padding(.leading, spacious ? 20 : 6)
                    legend
                }
            }
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
        .kakaSurface(20)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button { nav.go(.health) } label: {
                HStack(spacing: 6) {
                    Text(KakaPage.health.title).font(.headline)
                    Image(systemName: "chevron.forward").font(.caption.bold())
                        .foregroundColor(KakaTheme.muted)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("vault.security.report")
            Spacer(minLength: 6)
            let total = KakaL("已检查", "Checked") + " · " + check.checked.count.formatted()
            if nav.passwordFilter != nil {
                Button { choose(nil) } label: {
                    HStack(spacing: 6) {
                        Text(total).font(.subheadline)
                        Image(systemName: "xmark.circle.fill")
                    }.foregroundColor(KakaTheme.tint)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(KakaL("清除筛选条件", "Clear filters")))
                .accessibilityIdentifier("vault.security.clear")
            } else {
                Text(total).font(.subheadline).foregroundColor(KakaTheme.secondary)
            }
        }.padding(.horizontal, 6)
    }

    private var pie: some View {
        KakaPasswordPie(check: check, selection: nav.passwordFilter, select: { choose($0) })
            .frame(width: 104, height: 104)
            .scaleEffect(spacious ? 1.4 : 1)
            .padding(spacious ? 26 : 4)
    }

    private var legend: some View {
        VStack(spacing: 1) {
            ForEach(Filter.allCases, id: \.self) { filter in
                if filter != .both || !check[.both].isEmpty {
                    entry(filter)
                }
            }
        }
    }

    private func choose(_ filter: Filter?) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            nav.applyPasswordFilter(filter)
        }
    }

    private func entry(_ filter: Filter) -> some View {
        let active = nav.passwordFilter == filter
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let count = check[filter].count.formatted()
        return Button { choose(filter) } label: {
            HStack(spacing: 8) {
                Image(systemName: active ? "checkmark" : filter.symbol)
                    .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                    .frame(width: 23, height: 23)
                    .background(filter.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .shadow(color: filter.color.opacity(0.2), radius: 4, y: 2)
                Text(filter.label).font(.subheadline.weight(active ? .semibold : .medium))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(count).font(.body.weight(.semibold).monospacedDigit()).lineLimit(1)
            }
            .padding(.horizontal, 9).padding(.vertical, 4)
            #if os(macOS)
            .frame(minHeight: 36)
            #else
            .frame(minHeight: 44)
            #endif
            .background(shape.fill(filter.color.opacity(active ? 0.16 : 0)))
            .overlay(shape.strokeBorder(filter.color.opacity(active ? 0.75 : 0)))
            .contentShape(shape)
        }
        .buttonStyle(KakaPressStyle())
        .accessibilityLabel(Text(filter.title))
        .accessibilityValue(Text(count))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("vault.security." + filter.rawValue)
        .help(filter.title)
    }
}

/// The chart and the legend both use the same vault snapshot. Give overlapping
/// findings their own sector, then highlight it with either matching filter.
private struct KakaPasswordPie: View {
    typealias Filter = KakaPasswordCheck.Filter
    let check: KakaPasswordCheck
    let selection: Filter?
    let select: (Filter) -> Void

    private struct KakaSector: Shape {
        let start: Double
        let fraction: Double
        var middle: Double { (start + fraction / 2) * 2 * .pi - .pi / 2 }

        func path(in rect: CGRect) -> Path {
            if fraction == 1 { return Path(ellipseIn: rect) }
            let center = CGPoint(x: rect.midX, y: rect.midY)
            var path = Path()
            path.move(to: center)
            path.addArc(center: center, radius: min(rect.width, rect.height) / 2,
                        startAngle: .degrees(start * 360 - 90),
                        endAngle: .degrees((start + fraction) * 360 - 90), clockwise: false)
            path.closeSubpath()
            return path
        }
    }

    var body: some View {
        let order: [Filter] = [.weak, .both, .reused, .unflagged]
        let total = Double(max(1, check.checked.count))
        return ZStack {
            ForEach(order, id: \.self) { filter in
                let count = check.sectorCount(filter)
                if count > 0 {
                    let preceding = order.prefix { $0 != filter }.map(check.sectorCount).reduce(0, +)
                    wedge(filter, KakaSector(start: Double(preceding) / total, fraction: Double(count) / total))
                }
            }
        }
        // The larger legend buttons provide equivalent VoiceOver and keyboard actions.
        .accessibilityHidden(true)
    }

    private func wedge(_ filter: Filter, _ sector: KakaSector) -> some View {
        let active = selection == filter || (filter == .both && (selection == .weak || selection == .reused))
        let radius: CGFloat = sector.fraction == 1 ? 0 : 1.05 + (active ? 3.5 : 0)
        let dx = CGFloat(cos(sector.middle))
        let dy = CGFloat(sin(sector.middle))
        return Button { select(filter) } label: {
            sector.fill(filter.gradient)
                .overlay(sector.stroke(.white.opacity(0.27), lineWidth: 0.7))
                .overlay {
                    if sector.fraction > 0.105 {
                        let distance: CGFloat = sector.fraction == 1 ? 0 : 32
                        let size: CGFloat = sector.fraction == 1 ? 30 : (sector.fraction > 0.2 ? 15 : 12)
                        Image(systemName: filter.symbol)
                            .font(.system(size: size, weight: .semibold))
                            .foregroundColor(.white).shadow(color: .black.opacity(0.16), radius: 1, y: 1)
                            .offset(x: dx * distance, y: dy * distance)
                    }
                }
                .shadow(color: filter.color.opacity(active ? 0.42 : 0.2), radius: 5, y: 2)
                .opacity(selection == nil || active ? 1 : 0.42)
                .contentShape(sector)
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .focusable(false)
        #endif
        .help(filter.title)
        .offset(x: dx * radius, y: dy * radius)
    }
}
