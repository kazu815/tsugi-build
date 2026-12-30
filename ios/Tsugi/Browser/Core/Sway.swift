import Foundation

/// How a page gives way to the next one: where the line of glass or the torn cells are at each
/// moment. Only numbers, in points from the top left corner; `turning` in GlimmerSource draws them.
struct Sway {
    enum Kind: Int {
        /// A thick rim of glass that follows the finger, and a drop that opens under it.
        case glass = 1, drop
        /// Cells that come off along a rope hanging from the finger, in a band, and a hexagon that opens.
        case rope, band, portal
    }

    let kind: Kind
    /// 1: the next page comes from the right. -1: from the left, as when going back.
    let way: Double
    let size: CGSize
    private(set) var finger: CGPoint
    private(set) var held: Bool
    /// Whether it goes to the next page once nobody holds it.
    private(set) var goal = true
    private(set) var time = 0.0
    private(set) var p = 0.0

    private let from: CGPoint
    /// No finger: it runs across by itself.
    private let alone: Bool
    /// Where the favourite was and how large.
    private let seed: Double
    private var age = 0.0
    // The line of glass.
    private var line = 0.0, speed = 0.0, lag = 0.0, lagging = 0.0, wave = 0.0
    // The rope.
    private var rope: [CGPoint] = [], trail: CGPoint, trailing = CGSize.zero
    private var spread = 0.0, spreading = 0.0, near = 0.0, firm = 0.0, far = 2.0

    init(_ kind: Kind, way: Double, size: CGSize, at: CGPoint, held: Bool = false, alone: Bool = false, seed: Double = 36) {
        (self.kind, self.way, self.size, self.held, self.alone, self.seed) = (kind, way, size, held || alone, alone, seed)
        (finger, from, trail) = (at, at, at)
        line = way > 0 ? size.width + 30 : -30
        lag = size.width * 0.16
        if kind == .rope { rope = Array(repeating: CGPoint(x: edge, y: at.y), count: 10) }
    }

    private var edge: Double { way > 0 ? size.width * 1.03 : -size.width * 0.03 }
    private var least: Double { min(size.width, size.height) }

    mutating func drag(to: CGPoint) {
        guard held else { return }
        finger = to
        p = min(0.97, max(0, (from.x - to.x) * way / (size.width * 0.92)))
    }

    /// `velocity` in points a second, to the right.
    mutating func release(_ velocity: Double, cancelled: Bool = false) {
        guard held else { return }
        held = false
        let v = -velocity * way / 1000
        goal = !cancelled && (v > 0.3 || (p > 0.3 && v > -0.3))
        if kind == .rope {
            // The cells have to reach the corner that is farthest from the rope.
            var most = 0.0
            for x in [0, size.width] { for y in [0, size.height] { most = max(most, rope.map { hypot($0.x - x, $0.y - y) }.min() ?? 0) } }
            far = most / least + 0.34
        }
    }

    /// True once it has arrived, or has gone back to where it was.
    mutating func step(_ dt: Double) -> Bool {
        time += dt
        age += dt
        switch kind {
        case .glass: return pour(dt)
        case .rope: return tear(dt)
        case .drop, .band, .portal:
            p = min(1, age / (kind == .drop ? 0.95 : kind == .band ? 0.85 : 0.95))
            if kind == .band { p = Self.ease(p) }
            return age >= (kind == .band ? 0.85 : 0.95)
        }
    }

    static func ease(_ k: Double) -> Double { let k = min(1, max(0, k)); return k * k * (3 - 2 * k) }

    private mutating func pour(_ dt: Double) -> Bool {
        let w = size.width, off = w * 0.25 + 120
        if alone, held {
            let k = Self.ease(age / 0.8)
            finger.x = way > 0 ? w * (1.05 - 1.3 * k) : w * (1.3 * k - 0.05)
            if age >= 0.8 { held = false }
        }
        let to = held ? finger.x : goal == (way > 0) ? -lag - off : w + lag + off
        let (k, c) = held ? (320.0, 30.0) : (110.0, 19.0)
        for _ in 0..<2 {
            let h = dt / 2
            speed += ((to - line) * k - speed * c) * h
            line += speed * h
            let hang = held ? min(w * 0.30, w * 0.07 + abs(speed) * 0.06) : w * 0.04
            lagging += ((hang - lag) * 120 - lagging * 9) * h
            lag += lagging * h
        }
        wave += (min(1, abs(speed) / 1400) - wave) * min(1, dt * 5)
        if held { return false }
        p = min(1, max(0, way > 0 ? (w - line) / w : line / w))
        // The rim is wider than the line, so it has to be well outside.
        let low = min(line, line + way * lag), high = max(line, line + way * lag)
        return goal == (way > 0) ? high < -90 : low > w + 90
    }

    private mutating func tear(_ dt: Double) -> Bool {
        let w = size.width, went = max(0, (from.x - finger.x) * way), back = !held && !goal
        for _ in 0..<2 {
            let h = dt / 2
            trailing.width += ((finger.x - trail.x) * 190 - trailing.width * 15) * h
            trailing.height += ((finger.y - trail.y) * 190 - trailing.height * 15) * h
            trail.x += trailing.width * h
            trail.y += trailing.height * h
        }
        let tip = back ? edge : edge + (finger.x - edge) * Self.ease(went / (w * 0.26))
        rope[0].x += (tip - rope[0].x) * (1 - exp(-dt * (back ? 13 : 30)))
        rope[0].y += (finger.y - rope[0].y) * (1 - exp(-dt * 34))
        for i in 1..<10 {
            rope[i].x += (rope[0].x + (edge - rope[0].x) * Double(i) / 9 - rope[i].x) * (1 - exp(-dt * 26))
            rope[i].y += (rope[i - 1].y - rope[i].y) * (1 - exp(-dt * 24))
        }
        near += ((held ? 1 : 0) - near) * (1 - exp(-dt * (held ? 12 : 7)))
        firm += ((back ? 0 : Self.ease(went / (w * 0.34))) - firm) * (1 - exp(-dt * (back ? 9 : 22)))
        if held { return false }
        if goal {
            spreading += dt * 6.2
            spread += (0.55 + spreading) * dt
            return spread > far
        }
        return firm < 0.012 && near < 0.02
    }

    /// What the drawing needs, `scale` pixels to a point. The drawing counts from the lower left.
    func numbers(_ scale: Double) -> [SIMD4<Float>] {
        let W = size.width * scale, H = size.height * scale, m = least
        func v(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> SIMD4<Float> { SIMD4(Float(a), Float(b), Float(c), Float(d)) }
        func part(_ q: CGPoint) -> (Double, Double) { ((q.x - size.width / 2) / m, (size.height / 2 - q.y) / m) }
        var first = line
        if kind == .drop {
            // It swells under the finger first and then runs out over everything.
            let start = min(1, p / 0.16), k = p < 0.16 ? 0 : Self.ease((p - 0.16) / 0.84), reach = hypot(max(from.x, size.width - from.x), max(from.y, size.height - from.y)) * 1.06 + 70
            first = seed * (1 + 0.18 * sin(start * .pi / 2)) + (reach - seed * 1.18) * k * k * (3 - 2 * k)
        }
        // The cells under a fast finger are drawn along with it.
        var pull = CGSize(width: (finger.x - trail.x) / m * 0.62, height: -(finger.y - trail.y) / m * 0.62)
        let long = hypot(pull.width, pull.height), calm = (long > 0.17 ? 0.17 / long : 1) * (held ? 1 : max(0, 1 - spread * 1.5))
        pull = CGSize(width: pull.width * calm, height: pull.height * calm)
        var out = [
            v(W, H, time, way), v(Double(kind.rawValue), p, spread, near), v(firm, pull.width, pull.height, 0),
            v(finger.x * scale, H - finger.y * scale, 58 * scale, scale),
            v(first * scale, lag * scale, H - finger.y * scale, wave),
        ]
        for i in stride(from: 0, to: 10, by: 2) {
            let a = rope.isEmpty ? (0, 0) : part(rope[i]), b = rope.isEmpty ? (0, 0) : part(rope[i + 1])
            out.append(v(a.0, a.1, b.0, b.1))
        }
        return out
    }
}
