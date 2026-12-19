import SwiftUI

// 20 pochettes et 20 visualiseurs supplémentaires (les mêmes que dans Cinevo).

/// Les 20 pochettes ajoutées : formes, cadres et objets autour de la pochette du morceau.
struct MusicExtraCover: View {
    static let ids: Set<String> = ["hexagon", "halo", "film", "tv", "phone", "card3d", "fan", "mosaic", "bubble", "heart",
                                   "star", "diamond", "goldframe", "glass", "split", "orbit", "spinner", "stamp", "sticker", "eclipse"]
    let song: Song
    let style: String
    let playing: Bool
    let size: CGFloat
    let bass: CGFloat
    let animated: Bool

    private func art(_ width: CGFloat, _ height: CGFloat? = nil, radius: CGFloat = 0) -> some View {
        let h = height ?? width
        return SongArtwork(song: song, size: max(width, h), radius: 0)
            .frame(width: width, height: h)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    var body: some View {
        let colors = artworkColors(song.id)
        let main = colors.first ?? .accentColor
        let pulse = animated && playing ? 1 + bass * 0.05 : 1
        TimelineView(.animation(minimumInterval: Energy.interval(1.0 / 30), paused: Energy.paused || !(animated && playing))) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            Group {
                switch style {
                case "hexagon":
                    art(size * 0.86)
                        .clipShape(PolygonShape(sides: 6))
                        .overlay(PolygonShape(sides: 6).stroke(main, lineWidth: 4))
                        .shadow(color: main.opacity(0.4 + Double(bass) * 0.5), radius: 18 + bass * 24)
                        .scaleEffect(pulse)
                case "halo":
                    ZStack {
                        ForEach(0..<3) { ring in
                            Circle()
                                .stroke(main.opacity(0.5 - Double(ring) * 0.14), lineWidth: 2)
                                .frame(width: size * (0.82 + CGFloat(ring) * 0.07 + bass * 0.08))
                        }
                        art(size * 0.74).clipShape(Circle())
                    }
                case "film":
                    VStack(spacing: 0) {
                        sprockets
                        art(size * 0.8, size * 0.62)
                        sprockets
                    }
                    .padding(.horizontal, 8)
                    .background(Color(white: 0.08))
                    .rotationEffect(.degrees(playing ? -2 : 0))
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 10)
                case "tv":
                    VStack(spacing: 6) {
                        art(size * 0.72, size * 0.54, radius: 18)
                            .overlay(scanlines.clipShape(RoundedRectangle(cornerRadius: 18)))
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 26).fill(Color(red: 0.36, green: 0.22, blue: 0.14)))
                        HStack(spacing: size * 0.3) {
                            Capsule().fill(Color(white: 0.2)).frame(width: 8, height: 24).rotationEffect(.degrees(-25))
                            Capsule().fill(Color(white: 0.2)).frame(width: 8, height: 24).rotationEffect(.degrees(25))
                        }
                    }
                    .scaleEffect(pulse)
                case "phone":
                    art(size * 0.5, size * 0.86, radius: 26)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 32).fill(Color.black))
                        .overlay(Capsule().fill(Color.black).frame(width: size * 0.16, height: 10).padding(.top, 14), alignment: .top)
                        .shadow(color: main.opacity(0.5), radius: 22)
                        .scaleEffect(pulse)
                case "card3d":
                    art(size * 0.78, radius: 20)
                        .rotation3DEffect(.degrees(sin(time * 0.6) * 18), axis: (x: 0.2, y: 1, z: 0))
                        .shadow(color: .black.opacity(0.5), radius: 24, y: 14)
                case "fan":
                    ZStack {
                        ForEach([-14.0, 0, 14.0], id: \.self) { angle in
                            art(size * 0.62, radius: 16)
                                .rotationEffect(.degrees(angle * (playing ? 1 + Double(bass) * 0.4 : 0.6)), anchor: .bottom)
                                .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                        }
                    }
                case "mosaic":
                    let tile = size * 0.84 / 3
                    VStack(spacing: 4) {
                        ForEach(0..<3) { row in
                            HStack(spacing: 4) {
                                ForEach(0..<3) { column in
                                    art(size * 0.84)
                                        .offset(x: size * 0.84 / 2 - tile * (CGFloat(column) + 0.5),
                                                y: size * 0.84 / 2 - tile * (CGFloat(row) + 0.5))
                                        .frame(width: tile, height: tile)
                                        .clipped()
                                        .scaleEffect((row + column) % 2 == 0 ? 1 + bass * 0.06 : 1)
                                }
                            }
                        }
                    }
                case "bubble":
                    art(size * 0.8)
                        .clipShape(Circle())
                        .overlay(Circle().fill(LinearGradient(colors: [.white.opacity(0.45), .clear],
                                                              startPoint: .topLeading, endPoint: .center)))
                        .scaleEffect(x: 1 + sin(time * 2) * 0.03, y: 1 - sin(time * 2) * 0.03)
                        .scaleEffect(pulse)
                case "heart":
                    art(size * 0.86).clipShape(HeartShape())
                        .shadow(color: Color.pink.opacity(0.6), radius: 16 + bass * 20)
                        .scaleEffect(pulse * (1 + (playing ? CGFloat(abs(sin(time * 2.4))) * 0.04 : 0)))
                case "star":
                    art(size * 0.9).clipShape(StarShape())
                        .rotationEffect(.degrees(playing ? time * 8 : 0))
                        .shadow(color: Color.yellow.opacity(0.5), radius: 16)
                case "diamond":
                    art(size * 0.64)
                        .rotationEffect(.degrees(45))
                        .clipShape(Rectangle().rotation(.degrees(0)))
                        .overlay(Rectangle().stroke(main, lineWidth: 3).rotationEffect(.degrees(45)))
                        .scaleEffect(pulse)
                case "goldframe":
                    art(size * 0.7)
                        .padding(size * 0.06)
                        .background(Rectangle().fill(LinearGradient(colors: [Color(red: 0.95, green: 0.8, blue: 0.4),
                                                                             Color(red: 0.6, green: 0.42, blue: 0.12),
                                                                             Color(red: 0.98, green: 0.88, blue: 0.55)],
                                                                    startPoint: .topLeading, endPoint: .bottomTrailing)))
                        .shadow(color: .black.opacity(0.5), radius: 18, y: 12)
                case "glass":
                    ZStack {
                        art(size * 0.86, radius: 28).blur(radius: 18).opacity(0.7)
                        art(size * 0.66, radius: 20)
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.5), lineWidth: 1.5))
                    }
                    .scaleEffect(pulse)
                case "split":
                    HStack(spacing: 6 + bass * 30) {
                        art(size * 0.84, radius: 0)
                            .frame(width: size * 0.42, alignment: .leading).clipped()
                            .offset(y: -bass * 18)
                        art(size * 0.84, radius: 0)
                            .frame(width: size * 0.42, alignment: .trailing).clipped()
                            .offset(y: bass * 18)
                    }
                case "orbit":
                    ZStack {
                        art(size * 0.7).clipShape(Circle())
                        Circle().stroke(Color.white.opacity(0.18), lineWidth: 1).frame(width: size * 0.92)
                        Circle().fill(main).frame(width: 14, height: 14)
                            .shadow(color: main, radius: 8)
                            .offset(x: CGFloat(cos(time * 1.4)) * size * 0.46, y: CGFloat(sin(time * 1.4)) * size * 0.46)
                    }
                case "spinner":
                    ZStack {
                        art(size * 0.72).clipShape(Circle())
                        Circle()
                            .trim(from: 0, to: 0.75)
                            .stroke(AngularGradient(colors: colors + [colors.first ?? .accentColor], center: .center),
                                    style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [2, 10]))
                            .frame(width: size * 0.88)
                            .rotationEffect(.degrees(time * 60))
                    }
                case "stamp":
                    art(size * 0.68)
                        .padding(10)
                        .background(Color(white: 0.96))
                        .overlay(Rectangle().stroke(style: StrokeStyle(lineWidth: 6, dash: [2, 6])).foregroundColor(Color(white: 0.96)).padding(-3))
                        .rotationEffect(.degrees(3))
                        .shadow(color: .black.opacity(0.4), radius: 12, y: 8)
                case "sticker":
                    art(size * 0.74, radius: 24)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 30).fill(Color.white))
                        .rotationEffect(.degrees(-6 + sin(time) * 2))
                        .shadow(color: .black.opacity(0.35), radius: 10, x: 6, y: 10)
                default: // éclipse
                    ZStack {
                        Circle().fill(main.opacity(0.35)).frame(width: size * 0.9).blur(radius: 12 + bass * 20)
                        ZStack {
                            art(size * 0.76).clipShape(Circle())
                            Circle().fill(Color.black.opacity(0.75))
                                .frame(width: size * 0.76)
                                .offset(x: CGFloat(sin(time * 0.4)) * size * 0.5)
                        }
                        .frame(width: size * 0.76, height: size * 0.76)
                        .clipShape(Circle())
                    }
                }
            }
            .frame(width: size, height: size)
        }
    }

    private var sprockets: some View {
        HStack(spacing: 8) {
            ForEach(0..<8) { _ in RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.85)).frame(width: 12, height: 9) }
        }
        .padding(.vertical, 6)
    }

    private var scanlines: some View {
        VStack(spacing: 3) {
            ForEach(0..<40) { _ in Rectangle().fill(Color.black.opacity(0.18)).frame(height: 1) }
        }
    }
}

struct PolygonShape: Shape {
    let sides: Int
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<sides {
            let angle = Double(index) / Double(sides) * 2 * .pi - .pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.5
        var path = Path()
        for index in 0..<10 {
            let radius = index.isMultiple(of: 2) ? outer : inner
            let angle = Double(index) / 10 * 2 * .pi - .pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY + h * 0.92))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.32),
                      control1: CGPoint(x: rect.minX + w * 0.18, y: rect.minY + h * 0.72),
                      control2: CGPoint(x: rect.minX, y: rect.minY + h * 0.55))
        path.addArc(center: CGPoint(x: rect.minX + w * 0.25, y: rect.minY + h * 0.3), radius: w * 0.25,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addArc(center: CGPoint(x: rect.minX + w * 0.75, y: rect.minY + h * 0.3), radius: w * 0.25,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addCurve(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY + h * 0.92),
                      control1: CGPoint(x: rect.maxX, y: rect.minY + h * 0.55),
                      control2: CGPoint(x: rect.minX + w * 0.82, y: rect.minY + h * 0.72))
        return path
    }
}

/// Les 20 visualiseurs ajoutés, dessinés dans un Canvas à partir du spectre.
struct MusicExtraVisualizer: View {
    static let ids: Set<String> = ["leds", "flame", "ribbons", "heartbeat", "bubbles", "stars", "skyline", "neonwave", "dna", "comet",
                                   "ripples", "confetti", "steps", "beat", "matrix", "zigzag", "petals", "blocks", "spectrum", "snake"]
    @ObservedObject var meter: SpectrumMeter
    let style: String
    let playing: Bool

    private var values: [CGFloat] {
        let spectrum = meter.spectrum
        let count = 28
        guard spectrum.count > count else { return spectrum.map { CGFloat($0) } }
        let step = max(1, spectrum.count / count)
        return stride(from: 0, to: spectrum.count, by: step).prefix(count).map { CGFloat(spectrum[$0]) }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: Energy.interval(1.0 / 30), paused: Energy.paused || !playing)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let list = values
            let bass = CGFloat(meter.bass)
            Canvas { canvas, size in
                draw(canvas, size: size, time: time, values: list, bass: bass)
            }
        }
        .opacity(playing ? 1 : 0.35)
    }

    private func color(_ index: Int, _ count: Int, saturation: Double = 0.85) -> Color {
        Color(hue: Double(index) / Double(max(count, 1)), saturation: saturation, brightness: 1)
    }

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    private func draw(_ canvas: GraphicsContext, size: CGSize, time: Double, values: [CGFloat], bass: CGFloat) {
        guard !values.isEmpty else { return }
        let count = values.count
        let w = size.width, h = size.height
        let step = w / CGFloat(count)
        switch style {
        case "leds":
            for (i, v) in values.enumerated() {
                let lit = Int(v * 6)
                for level in 0..<6 {
                    let rect = CGRect(x: CGFloat(i) * step + 1, y: h - CGFloat(level + 1) * h / 6 + 1, width: step - 2, height: h / 6 - 2)
                    let tint: Color = level > 4 ? .red : level > 2 ? .yellow : .green
                    canvas.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(tint.opacity(level < lit ? 0.95 : 0.12)))
                }
            }
        case "flame":
            for (i, v) in values.enumerated() {
                let height = max(3, v * h * (0.8 + 0.2 * CGFloat(sin(time * 9 + Double(i)))))
                let rect = CGRect(x: CGFloat(i) * step + 1, y: h - height, width: step - 2, height: height)
                canvas.fill(Path(roundedRect: rect, cornerRadius: step / 2),
                            with: .linearGradient(Gradient(colors: [.yellow, .orange, .red.opacity(0.6)]),
                                                  startPoint: CGPoint(x: 0, y: h), endPoint: CGPoint(x: 0, y: h - height)))
            }
        case "ribbons":
            for ribbon in 0..<3 {
                var path = Path()
                for x in stride(from: 0, through: w, by: 3) {
                    let y = h / 2 + CGFloat(sin(Double(x) / 22 + time * (1.5 + Double(ribbon)) + Double(ribbon))) * h * 0.35 * (0.3 + bass)
                    if x == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                canvas.stroke(path, with: .color(color(ribbon, 3).opacity(0.85)), lineWidth: 2)
            }
        case "heartbeat":
            var path = Path()
            let shift = CGFloat(time * 80).truncatingRemainder(dividingBy: w)
            for x in stride(from: 0, through: w, by: 2) {
                let local = (x + shift).truncatingRemainder(dividingBy: 70)
                var y = h / 2
                if local > 30 && local < 34 { y -= h * 0.45 * (0.4 + bass) }
                if local >= 34 && local < 38 { y += h * 0.3 * (0.4 + bass) }
                if x == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            canvas.stroke(path, with: .color(.green), lineWidth: 2)
        case "bubbles":
            for (i, v) in values.enumerated() {
                let rise = CGFloat((time * 18 + Double(i) * 13).truncatingRemainder(dividingBy: Double(h + 20)))
                let r = 2 + v * 7
                canvas.stroke(Path(ellipseIn: CGRect(x: CGFloat(i) * step, y: h - rise, width: r * 2, height: r * 2)),
                              with: .color(color(i, count).opacity(0.8)), lineWidth: 1.2)
            }
        case "stars":
            for i in 0..<14 {
                let x = CGFloat((time * 60 + Double(i) * 47).truncatingRemainder(dividingBy: Double(w + 40))) - 20
                let y = CGFloat(i) / 14 * h
                var trail = Path()
                trail.move(to: CGPoint(x: x, y: y))
                trail.addLine(to: CGPoint(x: x - 14 - bass * 30, y: y))
                canvas.stroke(trail, with: .linearGradient(Gradient(colors: [.white, .clear]),
                                                          startPoint: CGPoint(x: x, y: y), endPoint: CGPoint(x: x - 30, y: y)), lineWidth: 1.5)
            }
        case "skyline":
            for (i, v) in values.enumerated() {
                let height = max(6, v * h)
                let rect = CGRect(x: CGFloat(i) * step, y: h - height, width: step - 1, height: height)
                canvas.fill(Path(rect), with: .color(Color(white: 0.15)))
                if height > 12 {
                    for row in stride(from: h - height + 4, to: h - 2, by: 5) {
                        canvas.fill(Path(CGRect(x: rect.minX + 2, y: row, width: max(1, step - 5), height: 2)),
                                    with: .color(.yellow.opacity(v > 0.3 ? 0.9 : 0.3)))
                    }
                }
            }
        case "neonwave":
            var path = Path()
            for (i, v) in values.enumerated() {
                let point = CGPoint(x: CGFloat(i) * step + step / 2, y: h - v * h * 0.9 - 2)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            canvas.stroke(path, with: .color(.cyan.opacity(0.35)), lineWidth: 7)
            canvas.stroke(path, with: .color(.cyan), lineWidth: 2)
        case "dna":
            for i in 0..<count {
                let x = CGFloat(i) * step + step / 2
                let phase = Double(i) / 3 + time * 3
                let a = h / 2 + CGFloat(sin(phase)) * h * 0.4
                let b = h / 2 - CGFloat(sin(phase)) * h * 0.4
                var bar = Path(); bar.move(to: CGPoint(x: x, y: a)); bar.addLine(to: CGPoint(x: x, y: b))
                canvas.stroke(bar, with: .color(.white.opacity(0.25 + Double(values[i]) * 0.6)), lineWidth: 1)
                canvas.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: a - 2.5, width: 5, height: 5)), with: .color(.pink))
                canvas.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: b - 2.5, width: 5, height: 5)), with: .color(.cyan))
            }
        case "comet":
            let x = CGFloat((time * 0.4).truncatingRemainder(dividingBy: 1)) * w
            let y = h / 2 + CGFloat(sin(time * 3)) * h * 0.3
            for tail in 0..<20 {
                let tx = x - CGFloat(tail) * (4 + bass * 6)
                let r = max(0.5, 5 - CGFloat(tail) * 0.25)
                canvas.fill(Path(ellipseIn: CGRect(x: tx - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(.orange.opacity(1 - Double(tail) / 20)))
            }
        case "ripples":
            for ring in 0..<4 {
                let grow = CGFloat((time * 0.8 + Double(ring) * 0.25).truncatingRemainder(dividingBy: 1))
                let r = grow * w / 2 * (0.6 + bass)
                canvas.stroke(Path(ellipseIn: CGRect(x: w / 2 - r, y: h / 2 - r * 0.25, width: r * 2, height: r * 0.5)),
                              with: .color(.cyan.opacity(Double(1 - grow))), lineWidth: 1.5)
            }
        case "confetti":
            for i in 0..<36 {
                let fall = CGFloat((time * 25 + Double(i * 17)).truncatingRemainder(dividingBy: Double(h + 10))) - 5
                let x = CGFloat((i * 37) % Int(max(w, 1)))
                let rect = CGRect(x: x, y: fall, width: 4, height: 2 + bass * 4)
                canvas.fill(Path(rect), with: .color(color(i, 36)))
            }
        case "steps":
            var path = Path()
            path.move(to: CGPoint(x: 0, y: h))
            for (i, v) in values.enumerated() {
                let y = h - v * h
                path.addLine(to: CGPoint(x: CGFloat(i) * step, y: y))
                path.addLine(to: CGPoint(x: CGFloat(i + 1) * step, y: y))
            }
            path.addLine(to: CGPoint(x: w, y: h))
            canvas.fill(path, with: .linearGradient(Gradient(colors: [.purple, .blue]), startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
        case "beat":
            let r = (0.2 + bass * 0.8) * h
            for ring in 0..<3 {
                let rr = r + CGFloat(ring) * 6
                canvas.stroke(Path(ellipseIn: CGRect(x: w / 2 - rr, y: h / 2 - rr, width: rr * 2, height: rr * 2)),
                              with: .color(.white.opacity(0.6 - Double(ring) * 0.18)), lineWidth: 2)
            }
        case "matrix":
            for (i, v) in values.enumerated() {
                let drops = Int(2 + v * 6)
                for d in 0..<drops {
                    let y = CGFloat((time * 30 + Double(d * 9 + i * 5)).truncatingRemainder(dividingBy: Double(h)))
                    canvas.fill(Path(ellipseIn: CGRect(x: CGFloat(i) * step + step / 2 - 1.5, y: y, width: 3, height: 3)),
                                with: .color(.green.opacity(0.4 + Double(v) * 0.6)))
                }
            }
        case "zigzag":
            var path = Path()
            for (i, v) in values.enumerated() {
                let y = i.isMultiple(of: 2) ? h / 2 - v * h * 0.48 : h / 2 + v * h * 0.48
                let point = CGPoint(x: CGFloat(i) * step, y: y)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            canvas.stroke(path, with: .color(.yellow.opacity(0.4)), lineWidth: 5)
            canvas.stroke(path, with: .color(.white), lineWidth: 1.5)
        case "petals":
            let center = CGPoint(x: w / 2, y: h / 2)
            for (i, v) in values.enumerated() {
                let angle = Double(i) / Double(count) * 2 * .pi + time * 0.5
                let length = h * 0.15 + v * h * 0.45
                var petal = Path()
                petal.move(to: center)
                petal.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * length * 3, y: center.y + CGFloat(sin(angle)) * length))
                canvas.stroke(petal, with: .color(color(i, count).opacity(0.8)), lineWidth: 2)
            }
        case "blocks":
            for (i, v) in values.enumerated() {
                let side = max(3, v * h)
                let rect = CGRect(x: CGFloat(i) * step + (step - min(step - 1, side)) / 2, y: (h - side) / 2,
                                  width: min(step - 1, side), height: side)
                canvas.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color(i, count)))
            }
        case "spectrum":
            var path = Path()
            path.move(to: CGPoint(x: 0, y: h))
            for (i, v) in values.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * step + step / 2, y: h - v * h))
            }
            path.addLine(to: CGPoint(x: w, y: h))
            path.closeSubpath()
            canvas.fill(path, with: .linearGradient(Gradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple]),
                                                    startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
        default: // serpent
            var path = Path()
            for (i, v) in values.enumerated() {
                let point = CGPoint(x: CGFloat(i) * step + step / 2,
                                    y: h / 2 + CGFloat(sin(time * 4 + Double(i) / 2)) * h * 0.3 * (0.4 + v))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            canvas.stroke(path, with: .linearGradient(Gradient(colors: [.green, .yellow]), startPoint: .zero, endPoint: CGPoint(x: w, y: 0)),
                          style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Noms et icônes des styles ajoutés.
enum MusicExtraNames {
    static let cover: [String: String] = [
        "hexagon": "Hexagone lumineux", "halo": "Halo qui respire", "film": "Pellicule", "tv": "Télé rétro",
        "phone": "Écran de téléphone", "card3d": "Carte qui pivote", "fan": "Éventail", "mosaic": "Mosaïque",
        "bubble": "Bulle", "heart": "Cœur", "star": "Étoile", "diamond": "Losange", "goldframe": "Cadre doré",
        "glass": "Verre dépoli", "split": "Coupée en deux", "orbit": "Satellite", "spinner": "Anneau qui tourne",
        "stamp": "Timbre", "sticker": "Autocollant", "eclipse": "Éclipse",
    ]
    static let coverIcons: [String: String] = [
        "hexagon": "hexagon.fill", "halo": "sun.max.fill", "film": "film", "tv": "tv", "phone": "iphone",
        "card3d": "rotate.3d", "fan": "rectangle.stack.fill", "mosaic": "square.grid.3x3.fill", "bubble": "bubble.left.fill",
        "heart": "heart.fill", "star": "star.fill", "diamond": "diamond.fill", "goldframe": "photo.artframe",
        "glass": "rectangle.portrait.on.rectangle.portrait", "split": "rectangle.split.2x1.fill", "orbit": "circle.dashed",
        "spinner": "arrow.triangle.2.circlepath", "stamp": "envelope.fill", "sticker": "seal.fill", "eclipse": "moon.fill",
    ]
    static let visualizer: [String: String] = [
        "leds": "Vumètre à LED", "flame": "Flammes", "ribbons": "Rubans", "heartbeat": "Battement de cœur",
        "bubbles": "Bulles", "stars": "Étoiles filantes", "skyline": "Ville la nuit", "neonwave": "Onde néon",
        "dna": "Double hélice", "comet": "Comète", "ripples": "Ronds dans l'eau", "confetti": "Confettis",
        "steps": "Escalier", "beat": "Pouls", "matrix": "Pluie de points", "zigzag": "Éclair", "petals": "Pétales",
        "blocks": "Blocs colorés", "spectrum": "Spectre dégradé", "snake": "Serpent",
    ]
    static let visualizerIcons: [String: String] = [
        "leds": "square.stack.3d.up.fill", "flame": "flame.fill", "ribbons": "scribble.variable", "heartbeat": "waveform.path.ecg",
        "bubbles": "circle.circle", "stars": "sparkles", "skyline": "building.2.fill", "neonwave": "water.waves",
        "dna": "allergens", "comet": "moon.stars.fill", "ripples": "drop.fill", "confetti": "party.popper.fill",
        "steps": "stairs", "beat": "dot.radiowaves.left.and.right", "matrix": "circle.grid.cross.fill", "zigzag": "bolt.fill",
        "petals": "camera.macro", "blocks": "square.split.2x2.fill", "spectrum": "chart.xyaxis.line", "snake": "point.3.connected.trianglepath.dotted",
    ]
}

// MARK: - Boutons rapides et changement automatique

/// Petits boutons sous la pochette : pochette, visualiseur et fond suivants, et Auto.
struct MusicStyleButtons: View {
    @ObservedObject private var appearance = Appearance.shared
    @AppStorage("autoCover") private var coverEvery = 0
    @AppStorage("autoVisualizer") private var visualizerEvery = 0
    @AppStorage("autoBackground") private var backgroundEvery = 0
    @AppStorage("hideCover") private var hideCover = false

    var body: some View {
        let auto = coverEvery != 0 || visualizerEvery != 0 || backgroundEvery != 0
        HStack(spacing: 8) {
            chip("square.stack.fill", L("Pochette")) {
                appearance.coverStyle = MusicStyleCycle.next(appearance.coverStyle, Appearance.CoverStyle.allCases)
            }
            chip("waveform", L("Visuel")) {
                appearance.visualizer = MusicStyleCycle.next(appearance.visualizer, Appearance.Visualizer.allCases.filter { $0 != .none })
            }
            chip("paintpalette.fill", L("Fond")) {
                appearance.background = MusicStyleCycle.next(appearance.background, Appearance.Background.allCases.filter { $0 != .photo })
            }
            // Cacher la pochette pour voir le fond (ta photo, par exemple).
            Button {
                withAnimation { hideCover.toggle() }
            } label: {
                Image(systemName: hideCover ? "eye.slash.fill" : "eye.fill")
                    .font(.ui(size: 12, weight: .bold))
                    .frame(width: 32, height: 28)
                    .background(Capsule().fill(hideCover ? appearance.accent.opacity(0.85) : Color.white.opacity(0.14)))
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(hideCover ? L("Montrer la pochette") : L("Cacher la pochette"))
            Menu {
                Section(L("Changer tout seul")) {
                    ForEach(MusicStyleCycle.intervals, id: \.value) { option in
                        Button {
                            coverEvery = option.value
                            visualizerEvery = option.value
                            backgroundEvery = option.value
                        } label: {
                            if coverEvery == option.value && visualizerEvery == option.value && backgroundEvery == option.value {
                                Label(L(option.name), systemImage: "checkmark")
                            } else {
                                Text(L(option.name))
                            }
                        }
                    }
                }
            } label: {
                label("wand.and.stars", auto ? L("Auto") : L("Manuel"), active: auto)
            }
        }
    }

    private func chip(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { action() }
        } label: {
            label(icon, title, active: false)
        }
        .buttonStyle(.plain)
    }

    private func label(_ icon: String, _ title: String, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.ui(size: 11, weight: .bold))
            Text(title).font(.ui(size: 12, weight: .semibold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Capsule().fill(active ? Color.accentColor.opacity(0.85) : Color.white.opacity(0.14)))
    }
}

enum MusicStyleCycle {
    /// 0 = manuel, -1 = à chaque morceau, sinon un nombre de secondes.
    static let intervals: [(value: Int, name: String)] = [
        (0, "Manuel"), (-1, "À chaque morceau"), (10, "Toutes les 10 s"), (30, "Toutes les 30 s"),
        (60, "Toutes les minutes"), (300, "Toutes les 5 minutes"),
    ]

    static func next<T: Equatable>(_ value: T, _ list: [T]) -> T {
        guard let index = list.firstIndex(of: value), !list.isEmpty else { return list.first ?? value }
        return list[(index + 1) % list.count]
    }

    static func random<T: Equatable>(_ value: T, _ list: [T]) -> T {
        list.filter { $0 != value }.randomElement() ?? value
    }
}

/// Fait tourner pochette, visualiseur et fond (manuel, à chaque morceau ou toutes les N secondes).
struct MusicStyleRotation: ViewModifier {
    let trackIndex: Int
    @ObservedObject private var appearance = Appearance.shared
    @AppStorage("autoCover") private var coverEvery = 0
    @AppStorage("autoVisualizer") private var visualizerEvery = 0
    @AppStorage("autoBackground") private var backgroundEvery = 0
    @State private var elapsed = 0
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    func body(content: Content) -> some View {
        content
            .onReceive(tick) { _ in
                elapsed += 1
                change { $0 > 0 && elapsed % $0 == 0 }
            }
            .onChange(of: trackIndex) { _ in change { $0 == -1 } }
    }

    private func change(_ rule: (Int) -> Bool) {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) {
            if rule(coverEvery) { appearance.coverStyle = MusicStyleCycle.random(appearance.coverStyle, Appearance.CoverStyle.allCases) }
            if rule(visualizerEvery) {
                appearance.visualizer = MusicStyleCycle.random(appearance.visualizer, Appearance.Visualizer.allCases.filter { $0 != .none })
            }
            // Une photo personnelle choisie comme fond n'est jamais remplacée automatiquement.
            if rule(backgroundEvery) && appearance.background != .photo {
                appearance.background = MusicStyleCycle.random(appearance.background, Appearance.Background.allCases.filter { $0 != .photo })
            }
        }
    }
}

/// Réglages : changement automatique de chaque élément.
struct MusicStyleIntervalsSection: View {
    @AppStorage("autoCover") private var coverEvery = 0
    @AppStorage("autoVisualizer") private var visualizerEvery = 0
    @AppStorage("autoBackground") private var backgroundEvery = 0

    var body: some View {
        Section {
            picker(L("Pochette"), $coverEvery)
            picker(L("Visualiseur"), $visualizerEvery)
            picker(L("Fond"), $backgroundEvery)
        } header: {
            Text(L("Changement automatique"))
        } footer: {
            Text(L("Manuel : rien ne change tout seul. Sinon, un nouveau style est choisi au hasard à chaque morceau ou à l'intervalle choisi."))
        }
    }

    private func picker(_ title: String, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(MusicStyleCycle.intervals, id: \.value) { Text(L($0.name)).tag($0.value) }
        }
    }
}
