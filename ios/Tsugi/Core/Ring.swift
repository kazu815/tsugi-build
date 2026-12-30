import SwiftUI

/// How the days that are left look: in the look's own colour while there's time, red when there isn't.
struct Mood: Equatable {
    var core: Color
    var glow: Color
    /// Laid over the gold numerals.
    var numeral: Color
    /// How much light is in the cracks behind.
    var light: Double

    @MainActor static var calm: Mood {
        Theme.skin == .obsidian ? Mood(core: Color(hex: 0xFFDF90), glow: Theme.ember, numeral: .white, light: 0.8) : Mood(core: Theme.skin == .liquid ? Theme.text : Theme.gold, glow: Theme.ember, numeral: .white, light: 0.8)
    }
    static let soon = Mood(core: Color(hex: 0xFFC07A), glow: Color(hex: 0xFF4A10), numeral: Color(hex: 0xFFC9A0), light: 0.5)
    static let late = Mood(core: Color(hex: 0xFF9A7A), glow: Color(hex: 0xFF1E10), numeral: Color(hex: 0xFF8E78), light: 0.28)

    @MainActor static func of(_ days: Int) -> Mood { days >= 4 ? calm : days == 3 ? soon : late }
}

/// The circle in the middle of the signing screen, by look.
struct Ring: View {
    let wheel: Wheel
    var mood: Mood
    /// The ring's radius as a part of this view's width. The rest is room for the glow.
    static let part = 0.42

    var body: some View {
        if Theme.skin == .obsidian { Stones(wheel: wheel, mood: mood) } else { Hoop(wheel: wheel, mood: mood) }
    }
}

/// The circle of the other looks: a rim in seven parts, one for each day. Turned, light runs along
/// it from under the finger, and that starts the signing.
private struct Hoop: View {
    let wheel: Wheel
    var mood: Mood

    var body: some View {
        GeometryReader { space in
            let r: Double = min(space.size.width, space.size.height) * Ring.part, spin = wheel.spin, skin = Theme.skin
            let thick: Double = skin == .lumen ? r * 0.105 : skin == .liquid ? r * 0.20 : 2.0
            // How much of the light is out: some while it's turned, all of it once it has caught.
            let fire: Double = spin.mode == .running ? 1 : max(spin.heat, spin.mode == .free ? spin.charge : 0)
            ZStack {
                if skin == .liquid { Color.clear.frame(width: r * 2 + thick, height: r * 2 + thick).glassEffect(.regular.interactive(), in: Annulus(part: thick / (r + thick / 2))) }
                if skin == .lumen { Circle().fill(.white).frame(width: r * 2.3, height: r * 2.3).shadow(color: .black.opacity(0.08), radius: 26, y: 12) }
                ForEach(0..<7, id: \.self) { i in part(i, r, thick, wheel.lit, fire) }
                if fire > 0.01 { comet(r, thick, spin, fire) }
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func part(_ i: Int, _ r: Double, _ thick: Double, _ lit: Double, _ fire: Double) -> some View {
        let gap = Theme.skin == .comb ? 0.006 : 0.012, on = min(1, max(0, lit - Double(i))), arc = Circle().trim(from: Double(i) / 7 + gap, to: Double(i + 1) / 7 - gap)
        let line = StrokeStyle(lineWidth: Theme.skin == .liquid ? 4 : thick, lineCap: Theme.skin == .liquid ? .round : .butt)
        return ZStack {
            arc.stroke(Theme.edge.opacity(Theme.skin == .lumen ? 0.4 : Theme.skin == .liquid ? 1 : 0.8), style: line)
            if Theme.skin == .comb { arc.stroke(mood.glow, style: StrokeStyle(lineWidth: 7)).blur(radius: 7).opacity(on * (0.55 + 0.45 * fire)) }
            arc.stroke(mood.core, style: line).opacity(on * (Theme.skin == .comb ? 0.75 + 0.25 * fire : 1))
        }
        .frame(width: r * 2, height: r * 2)
        .rotationEffect(.degrees(-90))
    }

    /// The light: brightest where the finger is and trailing away behind it.
    private func comet(_ r: Double, _ thick: Double, _ spin: Spin, _ fire: Double) -> some View {
        let forward = spin.speed >= 0, long = 0.10 + 0.72 * fire, comb = Theme.skin == .comb
        let tint = Theme.skin == .lumen ? Color(hex: 0x7F92FF) : comb ? Color(hex: 0xD6ECFF) : Theme.text
        let fade = AngularGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 1 - long), .init(color: tint.opacity(0.35), location: 1 - long * 0.4), .init(color: tint, location: 1)], center: .center)
        return ZStack {
            if comb { Circle().stroke(fade, style: StrokeStyle(lineWidth: 12)).blur(radius: 9).opacity(0.8) }
            Circle().stroke(fade, style: StrokeStyle(lineWidth: Theme.skin == .lumen ? thick : comb ? 3 : 4))
        }
        .frame(width: r * 2, height: r * 2)
        .scaleEffect(x: 1, y: forward ? 1 : -1)
        .rotationEffect(.radians(wheel.finger + spin.angle))
        .opacity(min(1, fire * 1.6))
    }

    private struct Annulus: Shape {
        /// The rim's thickness as a part of the radius.
        var part: Double
        func path(in r: CGRect) -> Path {
            let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
            var p = Path()
            p.addArc(center: c, radius: R, startAngle: .zero, endAngle: .degrees(360), clockwise: false)
            p.closeSubpath()
            // The other way round, so that the middle stays open.
            p.move(to: CGPoint(x: c.x + R * (1 - part), y: c.y))
            p.addArc(center: c, radius: R * (1 - part), startAngle: .degrees(360), endAngle: .zero, clockwise: true)
            p.closeSubpath()
            return p
        }
    }
}

/// Seven stones in a ring, one for each day a signature lasts. The pictures come from
/// design/render_art.py, which also prints the numbers below.
private struct Stones: View {
    let wheel: Wheel
    var mood: Mood

    /// Centre, size and the way outward of each stone, for a ring with radius 1.
    private static let stones: [(x: Double, y: Double, w: Double, h: Double, ox: Double, oy: Double)] = [
        (0.3578, -0.7582, 0.8503, 0.7015, 0.3914, -0.9202),
        (0.7635, -0.1754, 0.6944, 1.1869, 0.9724, -0.2334),
        (0.6528, 0.5456, 0.7812, 0.8184, 0.7745, 0.6326),
        (0.0204, 0.8246, 1.0930, 0.6111, 0.0157, 0.9999),
        (-0.6501, 0.5412, 0.8149, 0.8591, -0.7765, 0.6301),
        (-0.7688, -0.1825, 0.6838, 1.1373, -0.9709, -0.2396),
        (-0.3197, -0.7529, 0.9654, 0.7157, -0.4029, -0.9152),
    ]

    var body: some View {
        GeometryReader { space in
            let r = min(space.size.width, space.size.height) * Ring.part
            let spin = wheel.spin, lit = wheel.lit
            ZStack {
                // Light between the stones and the blur of a fast ring.
                RadialGradient(stops: [.init(color: .clear, location: 0.44), .init(color: mood.glow, location: 0.73), .init(color: mood.glow.opacity(0.35), location: 0.86), .init(color: .clear, location: 1)],
                               center: .center, startRadius: 0, endRadius: r * 1.18)
                    .opacity(0.12 * min(1, lit) + 0.75 * spin.heat)
                ForEach(0..<7, id: \.self) { i in stone(i, r, spin, lit) }
                    .rotationEffect(.radians(spin.angle))
                Circle().trim(from: 0, to: spin.mode == .free ? spin.charge : 0)
                    .stroke(Theme.goldFill, style: StrokeStyle(lineWidth: 3, dash: [2, 5]))
                    .rotationEffect(.degrees(-90))
                    .frame(width: r * 2.26, height: r * 2.26)
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func stone(_ i: Int, _ r: Double, _ spin: Spin, _ lit: Double) -> some View {
        let s = Self.stones[i]
        let burning = max(min(1, max(0, lit - Double(i))), spin.mode == .free ? spin.charge * 0.9 : 0)
        // Each stone flashes when it passes the lamp, up on the left.
        let a = spin.angle, side = s.ox * cos(a) - s.oy * sin(a), up = s.ox * sin(a) + s.oy * cos(a)
        let facing = max(0, -0.5 * side - 0.86 * up)
        let away = r * 0.055 * spin.spread
        return ZStack {
            Image("glow\(i)").resizable().foregroundStyle(mood.glow).opacity(burning * (0.8 + 0.2 * spin.heat))
            Image("stone\(i)").resizable()
            Image("glint\(i)").resizable().foregroundStyle(Color(hex: 0xDFE8FF)).opacity(0.12 + 0.6 * facing * facing)
            Image("burn\(i)").resizable().foregroundStyle(Theme.edge).opacity(0.55 * (1 - burning))
            Image("burn\(i)").resizable().foregroundStyle(mood.core).opacity(burning)
        }
        .frame(width: s.w * r, height: s.h * r)
        .offset(x: s.x * r + s.ox * away, y: s.y * r + s.oy * away)
    }
}

/// A number: cut from gold, or in the look's own letters.
struct Numeral: View {
    var text: String
    var height: Double
    var tint = Color.white

    private static let widths: [Character: Double] = ["1": 0.3726, "4": 0.7042]

    var body: some View {
        if Theme.skin == .obsidian { cut } else {
            Text(text).font(Theme.digits(height * 1.32)).monospacedDigit().lineLimit(1).fixedSize()
                .foregroundStyle(tint != .white ? tint : Theme.skin == .comb ? Color(hex: 0xBFE0FF) : Theme.text)
                .contentTransition(.numericText())
                .padding(.vertical, -height * 0.2)
                .accessibilityHidden(true)
        }
    }

    private var cut: some View {
        HStack(spacing: 0) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, c in
                Image(c == "%" ? "digit-percent" : "digit-\(c)").resizable()
                    .frame(width: height * 1.26 * (Self.widths[c] ?? 0.6504), height: height * 1.26)
            }
        }
        .modifier(Tint(color: tint))
        .padding(.vertical, -height * 0.09)
        .accessibilityHidden(true)
    }
}

private struct Tint: ViewModifier {
    var color: Color
    func body(content: Content) -> some View {
        if color == .white { content } else { content.colorMultiply(color) }
    }
}

/// The same days in one line, for an app's row.
struct DayBar: View {
    var days: Int
    private var colors: [Color] { days >= 4 ? (Theme.skin == .liquid ? [Theme.text, Theme.text] : [Theme.light, Theme.gold]) : [Mood.of(days).core, Mood.of(days).glow] }
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { i in
                Slant(straight: Theme.skin != .obsidian).fill(LinearGradient(colors: i < days ? colors : [Theme.edge.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 20, height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    private struct Slant: Shape {
        var straight: Bool
        func path(in r: CGRect) -> Path {
            if straight { return Path(roundedRect: r, cornerRadius: 2) }
            var p = Path()
            p.addLines([CGPoint(x: r.minX + 4, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX - 4, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
            p.closeSubpath()
            return p
        }
    }
}
