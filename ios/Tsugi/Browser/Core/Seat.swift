import Foundation

/// The shapes a panel can take. Each one lays its content out anew; between them there is only
/// the size.
enum Form: String, Codable { case wide, stack, tall, dial, small }

/// Where a panel stands and how it looks, for each way the iPad is held.
struct Seat: Codable, Equatable {
    var form: Form
    var scale = 1.0
    /// Its middle, in parts of the room there is. None: where it opens the first time.
    var x: Double?
    var y: Double?

    static func key(_ name: String, _ flat: Bool) -> String { "browser.seat.\(name).\(flat ? "flat" : "upright")" }
    static func load(_ name: String, _ flat: Bool, among forms: [Form]) -> Seat? {
        guard let d = UserDefaults.standard.data(forKey: key(name, flat)), var s = try? JSONDecoder().decode(Seat.self, from: d), forms.contains(s.form), s.scale.isFinite else { return nil }
        // The ring alone was once used at sizes where everything has room.
        if s.form == .dial, s.scale > range(.dial).upperBound { (s.form, s.scale) = (.stack, 0.7) }
        return s
    }
    func save(_ name: String, _ flat: Bool) { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key(name, flat)) } }

    /// A panel that also has the ring keeps all its keys down to where they can just still be pressed.
    static func range(_ f: Form, _ ring: Bool = false) -> ClosedRange<Double> { f == .dial ? 0.6...0.85 : f == .small ? 0.8...1.35 : ring && f == .stack ? 0.68...1.3 : 0.88...1.3 }

    /// Past its ends a pull goes on, but less and less.
    static func soft(_ want: Double, _ low: Double, _ high: Double) -> Double {
        func give(_ d: Double) -> Double { 60 * (1 - 1 / (d / 110 + 1)) }
        return want > high ? high + give(want - high) : want < low ? low - give(low - want) : want
    }
    /// How far a drawn size is from the shape it would become: 0 where it fits.
    static func off(_ want: CGSize, _ size: CGSize) -> Double {
        guard size.width > 0, size.height > 0, want.width > 0, want.height > 0 else { return 0 }
        return abs(log(want.width / size.width)) + abs(log(want.height / size.height))
    }

    /// The shape and size that come closest to what a finger has drawn.
    static func nearest(_ want: CGSize, _ sizes: [Form: CGSize], in room: CGSize) -> (form: Form, scale: Double) {
        var best = (form: Form.stack, scale: 1.0, off: Double.infinity)
        for (f, s) in sizes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where s.width > 0 && s.height > 0 {
            let r = range(f, sizes[.dial] != nil), most = min(r.upperBound, room.width / s.width)
            let k = min(max(most, r.lowerBound), max(r.lowerBound, (want.width / s.width * want.height / s.height).squareRoot()))
            let off = abs(log(max(20, want.width) / (s.width * k))) + abs(log(max(20, want.height) / (s.height * k)))
            if off < best.off { best = (f, k, off) }
        }
        return (best.form, best.scale)
    }

    /// Kept inside, and drawn to a border that is near.
    static func fit(_ c: CGPoint, _ size: CGSize, in room: CGRect, near: Double = 0) -> CGPoint {
        func one(_ v: Double, _ half: Double, _ low: Double, _ high: Double) -> Double {
            guard high - low > half * 2 else { return (low + high) / 2 }
            if v - half < low + near { return low + half }
            if v + half > high - near { return high - half }
            return v
        }
        return CGPoint(x: one(c.x, size.width / 2, room.minX, room.maxX), y: one(c.y, size.height / 2, room.minY, room.maxY))
    }
}
