import Foundation

/// How a picture has to lie on the screen to look straight to someone who lies beside it.
/// The middle of the screen is the origin: x to the right, y down, z towards the person, in points.
/// The two strengths were fitted to what their owner set by hand on the iPad, fifteen times.
struct Pose: Equatable {
    /// Halfway between the eyes.
    var eye: SIMD3<Double>
    /// From the left eye to the right one, as the person has them. One long.
    var line: SIMD3<Double>
    static let front = Pose(eye: SIMD3(0, 0, 2234), line: SIMD3(1, 0, 0))

    /// How far from straight in front the person looks, in degrees.
    var aside: Double { atan2(hypot(eye.x, eye.y), eye.z) * 180 / .pi }
    var roll: Double { atan2(line.y, line.x) * 180 / .pi }
    init(eye: SIMD3<Double>, line: SIMD3<Double>) { (self.eye, self.line) = (eye, line) }

    /// From what ARKit gives, seen by its camera, in metres: both eyes and the face's own upward direction.
    /// ARKit hands over everything the front camera sees as in a mirror (its frames, its faces and
    /// where they are), so its x runs to the right of the screen already. Only y, which points up
    /// there, and z, which points away from the person, are turned round. Which eye is called the
    /// left one doesn't matter then: the right one is a quarter turn clockwise from the crown.
    init?(eyes a: SIMD3<Double>, _ b: SIMD3<Double>, up: SIMD3<Double>, camera: SIMD3<Double>, points: Double) {
        let turn = SIMD3(1.0, -1, -1), p = a * turn * 1000, q = b * turn * 1000, u = up * turn
        var d = q - p
        let l = (d * d).sum().squareRoot()
        eye = ((p + q) / 2 + camera) * points
        guard l > 20, eye.z > 200 else { return nil }
        if d.x * -u.y + d.y * u.x < 0 { d = -d }
        line = d / l
    }
}

struct Lie: Equatable {
    /// From the upper left, clockwise, as the person sees it.
    var corners: [CGPoint]
    var turn: Double

    static let grow = 0.297
    static func turn(_ p: Pose, lean: Double) -> Double {
        let e = p.eye, l = p.line, flat = hypot(e.x, e.y)
        let m = min(1, 1.7 * e.z / (flat == 0 ? 1 : flat)), w = min(1, 1.25 * lean) * m * l.z / e.z
        let x = atan2(l.y - w * e.y, l.x - w * e.x)
        return x - (1 - 0.75 * lean) * sin(4 * x) / 4
    }

    /// As large as it fits, in the middle. `aspect` is width by height.
    init(_ p: Pose, lean: Double, aspect: Double, in size: CGSize, margin: Double = 6) {
        let e = p.eye, flat = hypot(e.x, e.y), t = Self.turn(p, lean: lean), c = cos(t), s = sin(t)
        let v = min(0.6, Self.grow * min(75 * .pi / 180, atan2(flat, e.z)) / (.pi / 2))
        let n = flat > 1e-6 ? (e.x / flat, e.y / flat) : (0, 0)
        let across = abs(n.0 * c + n.1 * s) * aspect + abs(n.1 * c - n.0 * s), k = v / (across == 0 ? 1 : across)
        // The side near the eyes a little smaller, the far one larger.
        let q = [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)].map { i, j in
            let x = i * aspect * c - j * s, y = i * aspect * s + j * c, d = 1 + k * (n.0 * x + n.1 * y)
            return (x / d, y / d)
        }
        let xs = q.map(\.0), ys = q.map(\.1), x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
        let z = min((Double(size.width) - 2 * margin) / (x1 - x0), (Double(size.height) - 2 * margin) / (y1 - y0)) * 0.995
        corners = q.map { CGPoint(x: ($0.0 - (x0 + x1) / 2) * z, y: ($0.1 - (y0 + y1) / 2) * z) }
        turn = t
    }

    var area: Double {
        var a = 0.0
        for i in 0..<4 { let p = corners[i], q = corners[(i + 1) % 4]; a += Double(p.x * q.y - q.x * p.y) }
        return abs(a) / 2
    }

    /// The map of a flat w × h, its middle at the origin, onto the corners. Rows of a 3 × 3.
    func map(_ w: Double, _ h: Double) -> [[Double]] {
        let q = corners.map { (Double($0.x), Double($0.y)) }
        let dx1 = q[1].0 - q[2].0, dx2 = q[3].0 - q[2].0, sx = q[0].0 - q[1].0 + q[2].0 - q[3].0
        let dy1 = q[1].1 - q[2].1, dy2 = q[3].1 - q[2].1, sy = q[0].1 - q[1].1 + q[2].1 - q[3].1
        let d = dx1 * dy2 - dx2 * dy1, g = (sx * dy2 - dx2 * sy) / d, k = (dx1 * sy - sx * dy1) / d
        let a = [[(q[1].0 - q[0].0 + g * q[1].0) / w, (q[3].0 - q[0].0 + k * q[3].0) / h, q[0].0],
                 [(q[1].1 - q[0].1 + g * q[1].1) / w, (q[3].1 - q[0].1 + k * q[3].1) / h, q[0].1],
                 [g / w, k / h, 1]]
        // Its corner was the origin so far.
        let m = a.map { [$0[0], $0[1], $0[0] * w / 2 + $0[1] * h / 2 + $0[2]] }
        return m.map { $0.map { $0 / m[2][2] } }
    }

    /// The shape of a page that fills the most of the screen when it lies like this.
    static func best(_ p: Pose, lean: Double, in size: CGSize) -> Double {
        let a = Double(size.width / size.height), steps = 8
        func fill(_ x: Double) -> Double { Lie(p, lean: lean, aspect: x, in: size, margin: 0).area }
        return (0...steps).map { pow(a, 1 - 2 * Double($0) / Double(steps)) }.max { fill($0) < fill($1) } ?? a
    }
}

/// Follows a move at once and otherwise so slowly that nobody sees it tremble.
struct Steady {
    private var raw: [Double]?, shown: [Double]?
    private(set) var moving = false
    private var calm = 0.0
    /// For how long it has been still.
    private(set) var still = 0.0

    mutating func push(_ p: Pose, _ dt: Double) {
        let v = [p.eye.x / p.eye.z, p.eye.y / p.eye.z, log(p.eye.z), p.line.x, p.line.y, p.line.z]
        guard let raw else { self.raw = v; return }
        let k = 1 - exp(-dt / 0.16)
        self.raw = zip(raw, v).map { $0 + k * ($1 - $0) }
    }

    /// Taken as it is, for one look after a pause.
    mutating func set(_ p: Pose) { raw = nil; push(p, 0) }

    mutating func step(_ dt: Double) -> Pose? {
        guard let raw else { return nil }
        if shown == nil { shown = [0, 0, raw[2], 1, 0, 0]; moving = true }
        let d = zip(raw, shown!).map { $0 - $1 }
        let e = max(hypot(d[0], d[1]) / 0.05, abs(d[2]) / 0.1, (d[3] * d[3] + d[4] * d[4] + d[5] * d[5]).squareRoot() / 0.05)
        if e > 1 { moving = true; calm = 0 } else if e < 0.25 { calm += dt; if calm > 0.35 { moving = false } }
        still = moving ? 0 : still + dt
        let k = 1 - exp(-dt / (moving ? 0.22 : 3))
        var s = zip(shown!, d).map { $0 + k * $1 }
        if (s[3] * s[3] + s[4] * s[4] + s[5] * s[5]).squareRoot() < 0.2 { s = raw }
        shown = s
        let z = exp(s[2]), l = (s[3] * s[3] + s[4] * s[4] + s[5] * s[5]).squareRoot()
        return Pose(eye: SIMD3(s[0] * z, s[1] * z, z), line: SIMD3(s[3] / l, s[4] / l, s[5] / l))
    }
}

/// Cards in the room a tilted film leaves, turned like it, in straight rows as the person sees them.
struct Beside: Equatable {
    var middles: [CGPoint] = []
    var card = CGSize.zero

    /// Words below the picture take this much.
    static let words = 46.0

    init() {}
    init(_ lie: Lie, in size: CGSize, most: Int = 6, gap: Double = 14) {
        let w = Double(size.width) / 2 - 10, h = Double(size.height) / 2 - 10, c = cos(lie.turn), s = sin(lie.turn)
        // In the person's own directions the cards are upright and the screen is what lies askew.
        func own(_ p: CGPoint) -> (Double, Double) { (Double(p.x) * c + Double(p.y) * s, Double(p.y) * c - Double(p.x) * s) }
        let film = lie.corners.map(own)
        let reach = hypot(w, h)
        for wide in stride(from: 300.0, through: 150, by: -25) {
            let high = wide * 9 / 16 + Self.words, a = wide / 2, b = high / 2
            func fits(_ u: Double, _ v: Double) -> Bool {
                for (i, j) in [(-a, -b), (a, -b), (a, b), (-a, b)] {
                    let x = (u + i) * c - (v + j) * s, y = (u + i) * s + (v + j) * c
                    if abs(x) > w || abs(y) > h { return false }
                }
                return !Self.meet(film, (u - a - gap, v - b - gap), (u + a + gap, v + b + gap))
            }
            var best: [(Double, Double)] = [], near = Double.infinity
            for i in 0..<8 { for j in 0..<8 {
                let u0 = Double(i) / 8 * (wide + gap), v0 = Double(j) / 8 * (high + gap)
                var got: [(Double, Double)] = []
                for m in stride(from: -(reach / (wide + gap)).rounded(.up), through: (reach / (wide + gap)).rounded(.up), by: 1) {
                    for n in stride(from: -(reach / (high + gap)).rounded(.up), through: (reach / (high + gap)).rounded(.up), by: 1) {
                        let u = u0 + m * (wide + gap), v = v0 + n * (high + gap)
                        if fits(u, v) { got.append((u, v)) }
                    }
                }
                let far = got.map { hypot($0.0, $0.1) }.reduce(0, +) / Double(max(1, got.count))
                if got.count > best.count || got.count == best.count && far < near { (best, near) = (got, far) }
            } }
            if best.count >= (wide > 200 ? 3 : wide > 175 ? 2 : 1) {
                // Read from above to below, then from left to right.
                best.sort { abs($0.1 - $1.1) > 1 ? $0.1 < $1.1 : $0.0 < $1.0 }
                middles = best.prefix(most).map { CGPoint(x: $0.0 * c - $0.1 * s, y: $0.0 * s + $0.1 * c) }
                card = CGSize(width: wide, height: high)
                return
            }
        }
    }

    /// Whether a four-cornered shape and an upright box touch: no line between them can be drawn.
    private static func meet(_ q: [(Double, Double)], _ a: (Double, Double), _ b: (Double, Double)) -> Bool {
        let box = [(a.0, a.1), (b.0, a.1), (b.0, b.1), (a.0, b.1)]
        var ways = [(1.0, 0.0), (0.0, 1.0)]
        for i in 0..<4 { let p = q[i], r = q[(i + 1) % 4]; ways.append((p.1 - r.1, r.0 - p.0)) }
        for n in ways {
            let x = q.map { $0.0 * n.0 + $0.1 * n.1 }, y = box.map { $0.0 * n.0 + $0.1 * n.1 }
            if x.max()! <= y.min()! || y.max()! <= x.min()! { return false }
        }
        return true
    }
}

/// Something done with the face takes a second, and can be taken back until then.
struct Holding: Equatable {
    enum Act: Equatable { case back, next }
    private(set) var act: Act?
    private(set) var part = 0.0
    private var rest = 0.0, lost = 0.0

    /// True once for each time it is done. Held on, going back is done again each second.
    mutating func see(tongue: Bool, shut: Bool, next: Bool, _ dt: Double) -> Act? {
        if !tongue {
            // One look that misses it doesn't undo it.
            lost += dt
            if lost > 0.2 { (act, part, rest) = (nil, 0, 0) }
            return nil
        }
        lost = 0
        if rest > 0 { return nil }
        let now: Act = shut ? .next : .back
        if now == .next, !next { (act, part) = (nil, 0); return nil }
        if now != act { (act, part) = (now, 0) }
        part += dt
        guard part >= 1 else { return nil }
        part = 0
        if now == .next { rest = 1; act = nil }
        return now
    }
}
