import SwiftUI

/// Scalable artwork for the generator. The orbit stays still when the die rolls.
struct KakaDieArtwork: View {
    let rolls: Int
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            GeometryReader { bounds in
                let scale = min(bounds.size.width / 386, bounds.size.height / 210)
                let glow = KakaTheme.rgb(0x7441FF)
                RadialGradient(colors: [glow.opacity(scheme == .dark ? 0.48 : 0.18), .clear],
                               center: .center, startRadius: 0, endRadius: max(1, 148 * scale))
                    .padding(.vertical, -44 * scale)
            }
            Canvas { context, size in
                let scale = min(size.width / 386, size.height / 210)
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.scaleBy(x: scale, y: scale)
                orbit(in: context)
            }
            Canvas { context, size in
                let scale = min(size.width / 386, size.height / 210) * 0.89
                context.translateBy(x: size.width / 2, y: size.height / 2 - 5)
                context.scaleBy(x: scale, y: scale)
                context.rotate(by: .degrees(10))
                context.translateBy(x: -90, y: -92)
                die(in: context)
            }
            .shadow(color: KakaTheme.rgb(0x6022FF).opacity(scheme == .dark ? 0.48 : 0.20), radius: 18, y: 9)
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(rolls) * 360))
            .animation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.77), value: rolls)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func orbit(in context: GraphicsContext) {
        var sky = context
        let dark = scheme == .dark
        let ink = dark ? KakaTheme.rgb(0xBEAAFF) : KakaTheme.selection
        let glow = KakaTheme.rgb(0x7441FF)
        sky.rotate(by: .degrees(-13))
        for r: CGFloat in [124, 155, 182] {
            let circle = Path(ellipseIn: CGRect(x: -r, y: -r * 0.36, width: r * 2, height: r * 0.72))
            let fade = ink.opacity(r == 155 ? 0.45 : 0.19)
            let gradient = Gradient(colors: [fade, ink.opacity(0.02), fade])
            sky.stroke(circle, with: .linearGradient(gradient, startPoint: CGPoint(x: -r, y: 0),
                                                    endPoint: CGPoint(x: r, y: 0)), lineWidth: 0.9)
        }
        let stars: [(CGFloat, CGFloat, CGFloat)] = [
            (-115, -42, 8), (123, 33, 9), (78, -77, 4.5), (-72, 81, 4)
        ]
        for (x, y, r) in stars {
            var path = Path()
            path.move(to: CGPoint(x: x, y: y - r))
            for (dx, dy): (CGFloat, CGFloat) in [(1, 0), (0, 1), (-1, 0), (0, -1)] {
                path.addQuadCurve(to: CGPoint(x: x + dx*r, y: y + dy*r),
                                  control: CGPoint(x: x + (dx+dy)*r*0.18, y: y + (dy-dx)*r*0.18))
            }
            context.fill(path, with: .color(ink))
        }
        let lights: [(CGFloat, CGFloat, CGFloat)] = [
            (155, 0, 3.5), (-143, -22, 2.4), (-116, 36, 3.4), (110, 20, 2.1), (40, 94, 1.3),
            (89, -22, 1.5), (-80, -82, 1.3), (177, 42, 1.7), (-180, -39, 1.4), (-109, -9, 1)
        ]
        for (x, y, r) in lights {
            let bead = Path(ellipseIn: CGRect(x: x-r, y: y-r, width: r*2, height: r*2))
            sky.fill(bead, with: .linearGradient(Gradient(colors: [dark ? .white : ink, glow]),
                                                startPoint: CGPoint(x: x, y: y-r), endPoint: CGPoint(x: x, y: y+r)))
        }
    }

    private func die(in context: GraphicsContext) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func paint(_ colors: [Int], _ from: CGPoint, _ to: CGPoint) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: colors.map(KakaTheme.rgb)), startPoint: from, endPoint: to)
        }

        // One continuous silhouette keeps the rounded corners smooth at every scale.
        var body = Path()
        body.move(to: p(27, 43))
        body.addLine(to: p(62, 21))
        body.addQuadCurve(to: p(88, 18), control: p(74, 13))
        body.addLine(to: p(151, 36))
        body.addQuadCurve(to: p(166, 57), control: p(166, 40))
        body.addLine(to: p(166, 119))
        body.addQuadCurve(to: p(155, 139), control: p(166, 132))
        body.addLine(to: p(120, 161))
        body.addQuadCurve(to: p(92, 166), control: p(107, 170))
        body.addLine(to: p(30, 148))
        body.addQuadCurve(to: p(14, 127), control: p(14, 144))
        body.addLine(to: p(14, 66))
        body.addQuadCurve(to: p(27, 43), control: p(14, 52))
        body.closeSubpath()
        var faces = context
        faces.clip(to: body)
        faces.fill(body, with: paint([0xC4A5FF, 0x9566FF, 0x7040FF, 0x4222BF], p(33, 44), p(88, 174)))

        var right = Path()
        right.move(to: p(106, 96))
        right.addQuadCurve(to: p(97, 169), control: p(107, 169))
        right.addLine(to: p(180, 178))
        right.addLine(to: p(180, 24))
        right.addLine(to: p(92, 69))
        right.addQuadCurve(to: p(106, 96), control: p(106, 78))
        faces.fill(right, with: paint([0x8056FF, 0x4920D5, 0x29158B, 0x6646F0], p(116, 43), p(161, 152)))

        var top = Path()
        top.move(to: p(11, 67))
        top.addQuadCurve(to: p(34, 58), control: p(12, 51))
        top.addLine(to: p(92, 74))
        top.addQuadCurve(to: p(119, 70), control: p(107, 79))
        top.addLine(to: p(153, 49))
        top.addQuadCurve(to: p(169, 55), control: p(168, 40))
        top.addLine(to: p(165, 0))
        top.addLine(to: p(0, 0))
        top.closeSubpath()
        faces.fill(top, with: paint([0xF1DFFF, 0xBE98FF, 0x9867FF], p(52, 19), p(114, 77)))
        faces.stroke(top, with: paint([0xBD97FF, 0xFCF4FF, 0xAD8EFF], p(20, 60), p(156, 60)), lineWidth: 1.6)

        var edge = Path()
        edge.move(to: p(106, 76))
        edge.addCurve(to: p(102, 167), control1: p(105, 106), control2: p(109, 163))
        faces.stroke(edge, with: .linearGradient(Gradient(colors: [.white.opacity(0.94), .white.opacity(0.02)]),
                                                startPoint: p(106, 75), endPoint: p(105, 158)), lineWidth: 1.6)
        faces.stroke(body, with: paint([0xFCF5FF, 0xA78DFF, 0x704AEF], p(40, 19), p(112, 162)), lineWidth: 2)

        // Project the same recessed pearl inlay onto each of the three faces.
        func pip(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) {
            var face = faces
            face.concatenate(CGAffineTransform(a: a, b: b, c: c, d: d, tx: x, ty: y))
            let rim = Path(ellipseIn: CGRect(x: -10.5, y: -10.5, width: 21, height: 21))
            face.fill(rim, with: paint([0x381399, 0xB89EFF], p(0, -10), p(0, 10)))
            let core = Path(ellipseIn: CGRect(x: -9, y: -8, width: 18, height: 17.8))
            face.fill(core, with: paint([0xC9BAFF, 0xFBF8FF, 0xFFFFFF], p(0, -8), p(0, 6)))
        }
        for (x, y): (CGFloat, CGFloat) in [(37, 82), (82, 95), (60, 111), (37, 127), (82, 140)] {
            pip(x, y, 0.97, 0.28, 0, 0.99)
        }
        for (x, y): (CGFloat, CGFloat) in [(122, 130), (136, 102), (150, 74)] {
            pip(x, y, 0.65, -0.4, 0, 1.0)
        }
        pip(90, 46, 1.13, 0, 0, 0.59)
    }
}
