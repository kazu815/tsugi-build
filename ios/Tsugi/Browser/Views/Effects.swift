import SwiftUI

/// A crack running from left to right, as in Tsugi's icon. Trimmed, it shows how far a page is.
struct CrackLine: Shape {
    var seed: UInt64
    /// Only stone cracks. Elsewhere it's a line.
    var plain: Bool
    @MainActor init(seed: UInt64 = 7) { (self.seed, plain) = (seed, Theme.skin != .obsidian) }

    func path(in r: CGRect) -> Path {
        if plain {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            return p
        }
        var dice = Dice(seed), p = Path(), x = r.minX, up = true
        p.move(to: CGPoint(x: x, y: r.midY))
        while x < r.maxX {
            x += 9 + dice.next() * 34
            let y = r.midY + (up ? -1 : 1) * (0.2 + 0.8 * dice.next()) * r.height / 2
            p.addLine(to: CGPoint(x: min(x, r.maxX), y: y))
            up.toggle()
        }
        return p
    }
}

/// Chance that comes out the same every time.
struct Dice {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> Double {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return Double(s >> 11) / Double(1 << 53)
    }
}

/// The page's progress: molten gold running into a crack under the bar.
struct LoadingCrack: View {
    var progress: Double
    var active: Bool
    @Environment(\.crowned) private var crowned
    var body: some View {
        ZStack {
            Rectangle().fill(Theme.edge.opacity(Theme.skin == .liquid || crowned ? 0 : 0.35)).frame(height: 1)
            CrackLine().trim(from: 0, to: active ? max(0.04, progress) : 1)
                .stroke(Theme.ember, style: StrokeStyle(lineWidth: 5, lineJoin: .miter)).blur(radius: 4)
                .opacity(active ? 0.9 * Theme.shine : 0)
            CrackLine().trim(from: 0, to: active ? max(0.04, progress) : 1)
                .stroke(Theme.skin == .obsidian ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.gold), style: StrokeStyle(lineWidth: Theme.skin == .obsidian ? 1.8 : 2.5, lineJoin: .miter))
                .opacity(active ? 1 : 0)
        }
        .frame(height: 7)
        .animation(.easeOut(duration: 0.35), value: progress)
        .animation(.easeOut(duration: active ? 0.1 : 0.9), value: active)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A picture breaking like obsidian: gold runs through the cracks, then the pieces fall.
struct Shatter: View {
    let image: UIImage?
    let frame: CGRect
    /// Where it was hit, in parts of the picture.
    var hit = UnitPoint(x: 0.9, y: 0.05)
    let done: () -> Void

    @State private var start = Date.now
    @State private var pieces: [Piece] = []
    @Environment(\.accessibilityReduceMotion) private var still
    private static let length = 0.85

    /// Stone and cells break. Paper and glass just go.
    private var breaks: Bool { Theme.skin == .obsidian || Theme.skin == .comb }

    private struct Piece {
        var path: Path
        var middle: CGPoint
        var way: CGVector
        var turn: Double
        var wait: Double
    }

    var body: some View {
        if breaks { broken } else { Away(image: image, frame: frame, done: done) }
    }

    private struct Away: View {
        var image: UIImage?
        var frame: CGRect
        var done: () -> Void
        @State private var gone = false
        var body: some View {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Theme.stone }
            }
            .frame(width: frame.width, height: frame.height).clipShape(Cut(corner: 18))
            .scaleEffect(gone ? 0.8 : 1).blur(radius: gone ? 14 : 0).opacity(gone ? 0 : 1)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false).accessibilityHidden(true)
            .task {
                withAnimation(.easeOut(duration: 0.28)) { gone = true }
                try? await Task.sleep(for: .seconds(0.3))
                done()
            }
        }
    }

    private var broken: some View {
        TimelineView(.animation(paused: still)) { line in
            Canvas { c, _ in
                let t = line.date.timeIntervalSince(start)
                let picture = image.map { c.resolve(Image(uiImage: $0)) }
                for p in pieces {
                    let u = max(0, t - 0.1 - p.wait) / (Self.length - 0.1)
                    guard u < 1 else { continue }
                    var g = c
                    g.opacity = 1 - u * u
                    g.translateBy(x: p.middle.x + p.way.dx * u, y: p.middle.y + p.way.dy * u + 620 * u * u)
                    g.rotate(by: .radians(p.turn * u))
                    g.scaleBy(x: 1 - 0.35 * u, y: 1 - 0.35 * u)
                    g.translateBy(x: -p.middle.x, y: -p.middle.y)
                    g.drawLayer { l in
                        l.clip(to: p.path)
                        if let picture {
                            // Filled from the top, like the card it was.
                            let s = max(frame.width / picture.size.width, frame.height / picture.size.height)
                            l.draw(picture, in: CGRect(x: frame.minX, y: frame.minY, width: picture.size.width * s, height: picture.size.height * s))
                        } else {
                            l.fill(p.path, with: .linearGradient(Gradient(colors: [Theme.stone, Theme.bottom]), startPoint: frame.origin, endPoint: CGPoint(x: frame.maxX, y: frame.maxY)))
                        }
                    }
                    let heat = max(0, 1 - t / 0.45)
                    if heat > 0 {
                        g.stroke(p.path, with: .color(Theme.ember.opacity(0.7 * heat)), lineWidth: 4)
                        g.stroke(p.path, with: .color(Theme.light.opacity(heat)), lineWidth: 1.4)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            pieces = cut()
            start = .now
            if !still { try? await Task.sleep(for: .seconds(Self.length + 0.15)) }
            done()
        }
    }

    private func cells(_ dice: inout Dice) -> [Piece] {
        let w = max(24, frame.width / 7), h = w * 1.1547005, from = CGPoint(x: frame.minX + frame.width * hit.x, y: frame.minY + frame.height * hit.y)
        var out: [Piece] = []
        for j in 0...Int(frame.height / (h * 0.75)) + 1 {
            for i in 0...Int(frame.width / w) + 1 {
                let m = CGPoint(x: frame.minX + (Double(i) + (j % 2 == 0 ? 0 : 0.5)) * w, y: frame.minY + Double(j) * h * 0.75)
                let dx = m.x - from.x, dy = m.y - from.y, far = max(30, hypot(dx, dy)), power = 60 + 90 * dice.next()
                let path = Hexagon().path(in: CGRect(x: m.x - w / 2, y: m.y - h / 2, width: w, height: h)).intersection(Path(frame))
                if !path.isEmpty { out.append(Piece(path: path, middle: m, way: CGVector(dx: dx / far * power, dy: dy / far * power - 60), turn: 0, wait: far / max(frame.width, 1) * 0.16)) }
            }
        }
        return out
    }

    private func cut() -> [Piece] {
        var dice = Dice(UInt64(bitPattern: Int64(frame.minX * 31 + frame.minY * 17)) &+ 99)
        if Theme.skin == .comb { return cells(&dice) }
        let across = 6, down = 5
        var points: [[CGPoint]] = []
        for j in 0...down {
            points.append((0...across).map { i in
                let edgeX = i == 0 || i == across, edgeY = j == 0 || j == down
                return CGPoint(x: frame.minX + frame.width * (Double(i) + (edgeX ? 0 : (dice.next() - 0.5) * 0.8)) / Double(across),
                               y: frame.minY + frame.height * (Double(j) + (edgeY ? 0 : (dice.next() - 0.5) * 0.8)) / Double(down))
            })
        }
        let from = CGPoint(x: frame.minX + frame.width * hit.x, y: frame.minY + frame.height * hit.y)
        var out: [Piece] = []
        for j in 0..<down {
            for i in 0..<across {
                let (a, b, d, e) = (points[j][i], points[j][i + 1], points[j + 1][i], points[j + 1][i + 1])
                for corners in dice.next() > 0.5 ? [[a, b, e], [a, e, d]] : [[a, b, d], [b, e, d]] {
                    let m = CGPoint(x: corners.reduce(0) { $0 + $1.x } / 3, y: corners.reduce(0) { $0 + $1.y } / 3)
                    let dx = m.x - from.x, dy = m.y - from.y, far = max(30, hypot(dx, dy)), power = 160 + 220 * dice.next()
                    var path = Path()
                    path.addLines(corners)
                    path.closeSubpath()
                    out.append(Piece(path: path, middle: m, way: CGVector(dx: dx / far * power, dy: dy / far * power - 90), turn: (dice.next() - 0.5) * 5, wait: far / max(frame.width, 1) * 0.09))
                }
            }
        }
        return out
    }
}

/// Sparks flying off when something is stopped.
struct Sparks: View {
    var count: Int
    @State private var start = Date.distantPast
    @State private var running = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(paused: !running)) { line in
            Canvas { c, size in
                let t = line.date.timeIntervalSince(start)
                guard running, t < 0.7 else { return }
                var dice = Dice(UInt64(max(count, 1)))
                for _ in 0..<14 {
                    let a = dice.next() * 2 * .pi, far = (10 + 26 * dice.next()) * (1 - pow(1 - t / 0.7, 3)), s = (1 + 2 * dice.next()) * (1 - t / 0.7)
                    let p = CGPoint(x: size.width / 2 + cos(a) * far, y: size.height / 2 + sin(a) * far + 18 * t * t)
                    c.fill(Path(ellipseIn: CGRect(x: p.x - s, y: p.y - s, width: 2 * s, height: 2 * s)), with: .color(dice.next() > 0.5 ? Theme.light : Theme.ember))
                }
            }
        }
        .frame(width: 90, height: 90)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: count) { old, new in
            guard new > old, !still, !running, Theme.skin == .obsidian else { return }
            start = .now
            running = true
            Task {
                try? await Task.sleep(for: .seconds(0.75))
                running = false
            }
        }
    }
}

/// A plain picture as a button: the stone lights up under the finger.
struct Key: ButtonStyle {
    var lit = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(lit || configuration.isPressed ? Theme.gold : Theme.text)
            .frame(minWidth: Phone.on ? 44 : 42, minHeight: Phone.on ? 44 : 42)
            .modifier(Face(lit: lit, pressed: configuration.isPressed))
            // Glass gives by itself.
            .scaleEffect(configuration.isPressed && Theme.skin != .liquid ? 0.92 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
            .opacity(enabled ? 1 : 0.28)
            .contentShape(.rect)
    }
}

private struct Face: ViewModifier {
    var lit: Bool
    var pressed: Bool
    func body(content: Content) -> some View {
        if Theme.skin == .liquid { content.modifier(Ground(kind: .key, shape: Capsule(), lit: lit, pressed: pressed)) } else {
            content.modifier(Ground(kind: .key, shape: Cut(corner: 10), lit: lit, pressed: pressed))
        }
    }
}

/// A slab that gives a little where it's pressed.
struct Slab: ButtonStyle {
    var lit = false
    var corner: CGFloat = 14
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(Ground(kind: .slab, shape: Cut(corner: corner), lit: lit, pressed: configuration.isPressed))
            .rotation3DEffect(.degrees(configuration.isPressed && Theme.skin == .obsidian ? 7 : 0), axis: (x: 1, y: -0.4, z: 0), perspective: 0.6)
            .scaleEffect(configuration.isPressed && Theme.skin != .liquid ? 0.96 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.45), value: configuration.isPressed)
            .contentShape(.rect)
    }
}

/// Light that passes over a slab every few seconds.
struct Sweep: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var since = Date.now
    func body(content: Content) -> some View {
        content.overlay {
            if !still, Theme.skin == .obsidian {
                // By the clock: a view with an animation that never ends is never taken away.
                TimelineView(.animation) { time in
                    let t = max(0, time.date.timeIntervalSince(since).truncatingRemainder(dividingBy: 7) - 3) / 4, way = t * t * (3 - 2 * t)
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, Theme.light.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 120)
                            .rotationEffect(.degrees(18))
                            .offset(x: -280 + (g.size.width + 440) * way)
                    }
                }
                .clipShape(Cut(corner: 18))
                .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    /// Pieces of a panel arrive one after another.
    func arrive(_ i: Int, _ shown: Bool) -> some View {
        self.opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 14)
            .scaleEffect(shown ? 1 : 0.94)
            .animation(.spring(duration: 0.42, bounce: 0.3).delay(Double(i) * 0.022), value: shown)
    }

    func panel() -> some View {
        modifier(Ground(kind: .panel, shape: Cut(corner: 22)))
    }
}
