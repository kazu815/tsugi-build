import Foundation

/// How the open pages share the screen: one or two columns, each with one page or two on top of
/// each other. Only places and sizes, so that all of it can be tried without a screen.
struct Panes: Codable, Equatable {
    struct Column: Codable, Equatable {
        var tabs: [UUID]
        /// The part of the height the upper one has.
        var part = 0.5
    }
    enum Side: Equatable { case left, right, top, bottom, middle }
    enum Line: Hashable { case upright, level(Int) }

    private(set) var columns: [Column]
    /// The part of the width the left column has.
    private(set) var part = 0.5

    /// In the plain look each has half, with only a thin line between them, and nothing pulls it. What was
    /// pulled before stays known for the other looks.
    nonisolated(unsafe) static var plain = false
    /// What covers the lower border of the pages there: both halves have the same room above it.
    nonisolated(unsafe) static var foot = 0.0
    static var gap: Double { plain ? 1 : 12 }
    static let narrow = 320.0, low = 240.0

    init(_ tab: UUID) { columns = [Column(tabs: [tab])] }
    /// As a set was kept.
    init?(_ columns: [Column], part: Double) {
        guard (1...2).contains(columns.count), columns.allSatisfy({ (1...2).contains($0.tabs.count) }) else { return nil }
        self.columns = columns.map { Column(tabs: $0.tabs, part: Self.fair($0.part)) }
        self.part = Self.fair(part)
    }

    /// What was kept may be old or damaged.
    init?(_ kept: Panes, among open: Set<UUID>) {
        self = kept
        for t in Set(kept.all) where !open.contains(t) { remove(t) }
        guard all.allSatisfy(open.contains), Set(all).count == all.count, (1...4).contains(all.count), columns.count <= 2, columns.allSatisfy({ (1...2).contains($0.tabs.count) }) else { return nil }
        part = Self.fair(part)
        for i in columns.indices { columns[i].part = Self.fair(columns[i].part) }
    }

    var all: [UUID] { columns.flatMap(\.tabs) }
    var split: Bool { all.count > 1 }
    func has(_ t: UUID) -> Bool { all.contains(t) }

    private static func fair(_ p: Double) -> Double { p.isFinite ? min(0.88, max(0.12, p)) : 0.5 }
    private func spot(_ t: UUID) -> (Int, Int)? {
        for (c, col) in columns.enumerated() { if let r = col.tabs.firstIndex(of: t) { return (c, r) } }
        return nil
    }

    // MARK: Changing

    /// Shows `new` where `old` was.
    mutating func replace(_ old: UUID, with new: UUID) {
        guard old != new, let (c, r) = spot(old) else { return }
        if let (d, s) = spot(new) { columns[d].tabs[s] = old }
        columns[c].tabs[r] = new
    }

    /// The others take the room.
    mutating func remove(_ t: UUID) {
        guard split, let (c, r) = spot(t) else { return }
        columns[c].tabs.remove(at: r)
        columns[c].part = 0.5
        if columns[c].tabs.isEmpty { columns.remove(at: c); part = 0.5 }
    }

    /// Where `new` would stand after being let go on that side of `target`; nil when it can't.
    func dropped(_ new: UUID, on target: UUID, _ side: Side) -> Panes? {
        var p = self
        guard new != target, p.spot(target) != nil else { return nil }
        if side == .middle { p.replace(target, with: new); return p }
        p.remove(new)
        guard let (c, r) = p.spot(target) else { return nil }
        switch side {
        case .left, .right:
            guard p.columns.count == 1 else { return nil }
            p.columns.insert(Column(tabs: [new]), at: side == .left ? 0 : 1)
            p.part = 0.5
        case .top, .bottom:
            guard p.columns[c].tabs.count == 1 else { return nil }
            p.columns[c].tabs.insert(new, at: side == .top ? r : r + 1)
            p.columns[c].part = 0.5
        case .middle: break
        }
        return p
    }

    // MARK: Places

    func frames(in size: CGSize) -> [UUID: CGRect] {
        var out: [UUID: CGRect] = [:]
        let widths = Self.cut(size.width, columns.count, Self.plain ? 0.5 : part, Self.narrow)
        for (c, col) in columns.enumerated() {
            let heights = Self.cut(size.height, col.tabs.count, Self.plain ? (size.height - Self.foot - Self.gap) / 2 / max(1, size.height - Self.gap) : col.part, Self.low)
            for (r, t) in col.tabs.enumerated() { out[t] = CGRect(x: widths[c].0, y: heights[r].0, width: widths[c].1, height: heights[r].1) }
        }
        return out
    }

    /// Whole points only: half a point makes thin lines and blurred text at the edges.
    private static func cut(_ whole: Double, _ n: Int, _ part: Double, _ least: Double) -> [(Double, Double)] {
        guard n == 2 else { return [(0, max(0, whole))] }
        let room = max(0, whole - gap), small = min(least, room / 2)
        let a = min(room - small, max(small, room * part)).rounded()
        return [(0, a), (a + gap, room - a)]
    }

    /// The lines between pages that can be pulled.
    func lines(in size: CGSize) -> [(line: Line, frame: CGRect)] {
        let f = frames(in: size)
        var out: [(Line, CGRect)] = []
        if columns.count == 2, let a = f[columns[0].tabs[0]] { out.append((.upright, CGRect(x: a.maxX, y: 0, width: Self.gap, height: size.height))) }
        for (c, col) in columns.enumerated() where col.tabs.count == 2 {
            if let a = f[col.tabs[0]] { out.append((.level(c), CGRect(x: a.minX, y: a.maxY, width: a.width, height: Self.gap))) }
        }
        return out
    }

    /// Pulls a line to a point. Near halves and thirds it settles there.
    mutating func pull(_ line: Line, to at: CGPoint, in size: CGSize) {
        func near(_ v: Double, _ whole: Double, _ least: Double) -> Double {
            let room = whole - Self.gap
            guard room > 0 else { return 0.5 }
            let p = (v - Self.gap / 2) / room, small = min(0.5, least / room)
            let stop = [0.5, 1.0 / 3, 2.0 / 3].first { abs($0 - p) < 0.018 } ?? p
            return Self.fair(min(1 - small, max(small, stop)))
        }
        switch line {
        case .upright: part = near(at.x, size.width, Self.narrow)
        case .level(let c): if columns.indices.contains(c) { columns[c].part = near(at.y, size.height, Self.low) }
        }
    }

    /// No more than two, in the one way that suits a small screen.
    func folded(_ flat: Bool) -> Panes {
        let two = Array(all.prefix(2)), k = columns.count == 2 ? part : columns[0].part
        guard two.count == 2 else { return self }
        var p = self
        p.columns = flat ? two.map { Column(tabs: [$0]) } : [Column(tabs: two, part: k)]
        p.part = flat ? k : 0.5
        return p
    }

    mutating func even(_ line: Line) {
        switch line {
        case .upright: part = 0.5
        case .level(let c): if columns.indices.contains(c) { columns[c].part = 0.5 }
        }
    }

    // MARK: Where a drop lands

    struct Landing: Equatable { var target: UUID; var side: Side; var after: Panes; var frame: CGRect }

    /// What letting go of `new` at a point would do. The left and right of a single page make two
    /// columns; the upper and lower part of a whole column make two rows; the middle swaps.
    func landing(_ new: UUID, at p: CGPoint, in size: CGSize) -> Landing? {
        let f = frames(in: size)
        guard let (target, r) = f.first(where: { $0.value.insetBy(dx: -Self.gap / 2, dy: -Self.gap / 2).contains(p) }) else { return nil }
        // Already among them: the two change places.
        if Self.plain, split, has(new) { return new == target ? nil : dropped(new, on: target, .middle).map { Landing(target: target, side: .middle, after: $0, frame: r) } }
        let x = (p.x - r.minX) / max(1, r.width), y = (p.y - r.minY) / max(1, r.height)
        var ways: [(Side, Double)] = []
        let rest = columns.count - (columns.contains { $0.tabs == [new] } ? 1 : 0)
        if rest < 2 { ways += [(.left, x), (.right, 1 - x)] }
        if columns.count == 2 || size.height > size.width { ways += [(.top, y), (.bottom, 1 - y)] }
        ways.sort { $0.1 < $1.1 }
        for (side, far) in ways where far < 0.36 || Self.plain {
            // The page may be dragged onto itself: the same site twice.
            guard let after = new == target ? nil : dropped(new, on: target, side), after.fits(size) else { continue }
            return Landing(target: target, side: side, after: after, frame: after.frames(in: size)[new] ?? r)
        }
        guard new != target, !Self.plain, let after = dropped(new, on: target, .middle) else { return nil }
        return Landing(target: target, side: .middle, after: after, frame: r)
    }

    /// Whether each page has room enough to be of use.
    func fits(_ size: CGSize) -> Bool { frames(in: size).values.allSatisfy { $0.width >= Self.narrow && $0.height >= Self.low } }
}

/// Pages that share the screen belong together. Looking at another tab puts them away as they
/// stand, and any one of them brings all of them back.
extension [Panes] {
    /// Brings a tab on screen: with those it belongs to, or by itself.
    mutating func show(_ t: UUID, on screen: inout Panes?) {
        let mine = firstIndex { $0.has(t) }
        if screen?.has(t) == true {
            // It was made large for a while; asked for once more, it goes back among the others.
            if screen?.split != true, let mine { screen = remove(at: mine) }
            return
        }
        let old = screen
        screen = mine.map { remove(at: $0) } ?? Panes(t)
        if let old, old.split { append(old) }
    }

    /// One of them alone for a while. The others wait.
    mutating func enlarge(_ t: UUID, on screen: inout Panes?) {
        if let s = screen, s.split { append(s) }
        screen = Panes(t)
    }

    /// Nobody belongs to two groups, and one alone is none.
    mutating func drop(_ gone: [UUID]) {
        self = compactMap { p in
            var p = p
            for t in gone { if p.all == [t] { return nil }; p.remove(t) }
            return p.split ? p : nil
        }
    }
}
