import SwiftUI

/// Offline sample thumbnails. All coordinates except the sun are relative to the frame.
struct KakaArtwork: View {
    let index: Int

    var body: some View {
        Canvas { context, size in
            let variant = index % 3
            let palette: [Color]
            switch variant {
            case 0: palette = [0x524463, 0xDE857D, 0xFFCF86, 0xD37A73, 0x9B5161, 0x563956, 0x261F39, 0xFFF2C1].map(color)
            case 1: palette = [0x162F55, 0x6CB6BD, 0xFDE8BC, 0x65A8AD, 0x397F89, 0x1B5360, 0x0E2B38, 0xFFFFE0].map(color)
            default: palette = [0x151B42, 0x695E99, 0xE5AEBD, 0x7873AD, 0x545288, 0x393468, 0x151933, 0xFFEBD0].map(color)
            }
            let w = size.width, h = size.height
            let horizon: CGFloat = [0.63, 0.58, 0.68][variant]
            let sunX: CGFloat = [0.68, 0.30, 0.54][variant]
            let sunY: CGFloat = [0.39, 0.29, 0.24][variant]
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }
            func polygon(_ points: [CGPoint]) -> Path {
                Path { p in p.addLines(points); p.closeSubpath() }
            }
            let bounds = Path(CGRect(origin: .zero, size: size))
            let sky = Gradient(colors: [palette[0], palette[1], palette[2]])
            context.fill(bounds, with: .linearGradient(sky, startPoint: .zero, endPoint: point(0, horizon)))
            let center = point(sunX, sunY)
            let r = min(w, h) * (variant == 2 ? 0.065 : 0.105)
            context.fill(bounds, with: .radialGradient(Gradient(colors: [palette[7].opacity(0.68), .clear]),
                                                       center: center, startRadius: 0, endRadius: r * 3.8))
            context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2*r, height: 2*r)), with: .color(palette[7]))
            let water = Gradient(colors: [palette[2], palette[3], palette[5]])
            context.fill(Path(CGRect(x: 0, y: h*horizon, width: w, height: h*(1-horizon))),
                         with: .linearGradient(water, startPoint: point(0, horizon), endPoint: point(0, 1)))

            let ridges: [[CGFloat]] = [
                [0.35, 0.39, 0.30, 0.43, 0.36, 0.40, 0.45, 0.44, 0.48, 0.40, 0.35],
                [0.37, 0.43, 0.46, 0.50, 0.54, 0.49, 0.42, 0.31, 0.26, 0.39, 0.31],
                [0.29, 0.39, 0.44, 0.47, 0.51, 0.56, 0.48, 0.44, 0.49, 0.38, 0.35]
            ]
            for layer in 0..<3 {
                let base = horizon + CGFloat(layer) * 0.018
                var line = [point(0, base)]
                for i in 0...10 {
                    let step = variant == 1 ? 10-i : i
                    let height = ridges[(layer + variant) % 3][step] + CGFloat(layer) * 0.045
                    line.append(point(CGFloat(i)/10, min(base, height)))
                }
                line.append(point(1, base))
                context.fill(polygon(line), with: .color(palette[3+layer]))
                let reflection = line.map { CGPoint(x: $0.x, y: h * base + (h * base - $0.y) * 0.67) }
                context.fill(polygon(reflection), with: .color(palette[3+layer].opacity(0.31)))
            }
            for i in 0..<38 {
                let y = horizon + 0.043 + CGFloat(i) * 0.007
                let x = sunX + sin(CGFloat(i) * 29) * 0.065
                let length = w * CGFloat((i * 11) % 17 + 4) * 0.004
                let rect = CGRect(x: x*w - length/2, y: y*h, width: length, height: max(0.65, h*0.005))
                context.fill(Path(ellipseIn: rect), with: .color(palette[7].opacity(0.55 - Double(i)*0.012)))
            }
            let dark = GraphicsContext.Shading.color(palette[6])
            for i in 0..<3 {
                let x = 1 - sunX + CGFloat(i) * 0.055
                let y = 0.15 + CGFloat((i * 2) % 3) * 0.033
                var bird = Path()
                bird.move(to: point(x-0.021, y))
                bird.addQuadCurve(to: point(x, y+0.019), control: point(x-0.01, y))
                bird.addQuadCurve(to: point(x+0.02, y-0.01), control: point(x+0.008, y))
                context.stroke(bird, with: dark, lineWidth: max(0.8, h * 0.006))
            }
            func near(_ x: CGFloat, _ y: CGFloat) -> CGPoint { point(variant == 0 ? x : 1-x, y) }
            context.fill(polygon([near(0,0.72), near(0.16,0.79), near(0.32,0.89), near(0.46,0.92),
                                  near(0.64,1), near(0,1)]), with: dark)
            for i in 0..<12 {
                let x = CGFloat(i)*0.036
                let base = 0.77 + x*0.48
                let height = (0.47-x) * (0.49 + CGFloat((i*7)%5) * 0.16)
                for branch in 0..<5 {
                    let t = CGFloat(branch)
                    let width = height * (0.048 + t*0.018)
                    let y = base - height + t*0.175*height
                    context.fill(polygon([near(x, y), near(x-width,y+height*0.38), near(x+width,y+height*0.38)]), with: dark)
                }
            }
        }.accessibilityHidden(true)
    }

    private func color(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16)/255, green: Double((hex >> 8) & 255)/255, blue: Double(hex & 255)/255)
    }
}

struct KakaItemIcon: View {
    let item: KakaItem
    let size: CGFloat

    var body: some View {
        if item.kind != .login {
            KakaGlyph(item.kind == .note ? "note.text" : "photo.on.rectangle", color: item.color, size: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(tile)
                if item.id == 0 {
                    Image(systemName: "applelogo").font(.system(size: size*0.61)).foregroundColor(.black)
                } else if item.id == 2 {
                    Text(verbatim: "N").font(.system(size: size*0.48, weight: .black, design: .serif))
                        .foregroundColor(.black).frame(width: size*0.56, height: size*0.60)
                        .overlay(RoundedRectangle(cornerRadius: size*0.045).stroke(.black, lineWidth: size*0.048))
                        .rotationEffect(.degrees(-5))
                } else {
                    Canvas { canvas, _ in
                        canvas.scaleBy(x: size/100, y: size/100)
                        drawMark(&canvas)
                    }
                }
            }.frame(width: size, height: size)
                .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(KakaTheme.line))
                .accessibilityHidden(true)
        }
    }

    private var tile: Color {
        switch item.id {
        case 1, 3, 4: return Color(white: 0.065)
        case 5: return Color(red: 0, green: 0.38, blue: 1)
        case 7: return Color(red: 1, green: 0.35, blue: 0.38)
        default: return .white
        }
    }

    private func drawMark(_ canvas: inout GraphicsContext) {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func shape(_ vertices: [CGPoint], _ color: Color) {
            canvas.fill(Path { path in path.addLines(vertices); path.closeSubpath() }, with: .color(color))
        }
        let white = GraphicsContext.Shading.color(.white)
        switch item.id {
        case 1:
            var cat = Path()
            cat.move(to: pt(22,36))
            cat.addQuadCurve(to: pt(22,18), control: pt(19,26))
            cat.addQuadCurve(to: pt(36,24), control: pt(28,18))
            cat.addQuadCurve(to: pt(64,24), control: pt(50,20))
            cat.addQuadCurve(to: pt(78,18), control: pt(72,18))
            cat.addQuadCurve(to: pt(78,36), control: pt(81,26))
            cat.addCurve(to: pt(59,69), control1: pt(87,51), control2: pt(79,67))
            cat.addQuadCurve(to: pt(63,87), control: pt(64,73))
            cat.addLine(to: pt(37,87))
            cat.addQuadCurve(to: pt(41,69), control: pt(36,73))
            cat.addCurve(to: pt(22,36), control1: pt(21,67), control2: pt(13,51))
            canvas.fill(cat, with: white)
            var tail = Path()
            tail.move(to: pt(39,78))
            tail.addCurve(to: pt(13,64), control1: pt(19,82), control2: pt(27,68))
            canvas.stroke(tail, with: white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        case 3:
            let colors: [Color] = [.red, .pink, Color(red: 0.63, green: 0.35, blue: 1), .cyan, .mint]
            for i in 0..<5 {
                let x: CGFloat = i % 2 == 0 ? 26 : 50
                let y = CGFloat(i/2)*24 + 14
                var path = Path(ellipseIn: CGRect(x: x, y: y, width: 24, height: 24))
                if i < 3 { path.addRect(CGRect(x: i == 1 ? 50 : 38, y: y, width: 12, height: 24)) }
                if i == 4 { path.addRect(CGRect(x: 38, y: y, width: 12, height: 12)) }
                canvas.fill(path, with: .color(colors[i]))
            }
        case 4:
            let shade = Color(red: 0.7, green: 0.02, blue: 0.06)
            shape([pt(28,15),pt(43,15),pt(43,81),pt(28,84)], shade)
            shape([pt(57,15),pt(72,15),pt(72,84),pt(57,81)], shade)
            shape([pt(28,15),pt(43,15),pt(72,84),pt(57,81)], Color(red: 0.94, green: 0, blue: 0.08))
        case 5:
            for center in [pt(31,28),pt(69,28),pt(31,52),pt(69,52),pt(50,74)] {
                let x = center.x, y = center.y
                shape([pt(x-19,y),pt(x,y-12),pt(x+19,y),pt(x,y+12)], .white)
            }
        case 6:
            shape([pt(16,27),pt(30,35),pt(30,78),pt(16,78)], .blue)
            shape([pt(84,27),pt(70,35),pt(70,78),pt(84,78)], .green)
            shape([pt(16,26),pt(25,23),pt(50,42),pt(75,23),pt(84,26),pt(84,42),pt(50,59),pt(16,42)], .red)
            shape([pt(70,27),pt(75,23),pt(84,26),pt(84,42),pt(70,51)], .yellow)
        case 7:
            var loop = Path()
            loop.move(to: pt(50,16))
            for side: CGFloat in [-1, 1] {
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { pt(50 + side*x,y) }
                loop.move(to: p(0,16))
                loop.addCurve(to: p(29,63), control1: p(10,16), control2: p(14,31))
                loop.addCurve(to: p(0,70), control1: p(36,83), control2: p(17,89))
                loop.addCurve(to: p(0,43), control1: p(-16,54), control2: p(-11,43))
            }
            canvas.stroke(loop, with: white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        default: break
        }
    }
}
