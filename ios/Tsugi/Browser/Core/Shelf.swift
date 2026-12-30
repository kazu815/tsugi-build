import Foundation

/// A folder of tabs. It stays, also empty, until the person takes it away.
struct Folder: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var open = true
    /// The folder it is in.
    var parent: UUID?
    /// For private tabs. These are never written down.
    var secret = false
    /// Stands in front, with the pinned tabs.
    var pinned = false
    /// Its picture: "e:" and an emoji, "s:" and a symbol's name, "t:" and the tab whose site it shows.
    var icon: String?
    /// Which of the colours; none for the look's own.
    var tint: Int?
}

extension Folder {
    /// What an older version wrote down lacks some of it; that mustn't cost anybody their tabs.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        open = try c.decodeIfPresent(Bool.self, forKey: .open) ?? true
        parent = try c.decodeIfPresent(UUID.self, forKey: .parent)
        secret = try c.decodeIfPresent(Bool.self, forKey: .secret) ?? false
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        tint = try c.decodeIfPresent(Int.self, forKey: .tint)
    }
}

/// Which tab is in which folder. Only ids, so that it can be tried without a screen. The order is
/// that of the tabs: a folder stands where its first tab stands, an empty one in front.
struct Shelf: Codable, Equatable {
    private(set) var folders: [Folder] = []
    private(set) var place: [UUID: UUID] = [:]
    static let deepest = 3

    indirect enum Node: Equatable, Identifiable {
        /// One tab, or those that share a screen.
        case tabs([UUID])
        case folder(Folder, [Node])
        var id: UUID { switch self { case .tabs(let t): t[0]; case .folder(let f, _): f.id } }
        var tabs: [UUID] { switch self { case .tabs(let t): t; case .folder(_, let n): n.flatMap(\.tabs) } }
        var folder: Folder? { if case .folder(let f, _) = self { f } else { nil } }
    }
    /// What a list shows, one below the other.
    struct Line: Equatable, Identifiable {
        var node: Node
        var depth: Int
        var folded: Bool { if case .folder = node { true } else { false } }
        var id: UUID { node.id }
    }

    func folder(_ id: UUID?) -> Folder? { folders.first { $0.id == id } }
    /// The folders around something, from the outside in.
    func way(_ id: UUID?) -> [Folder] {
        var out: [Folder] = [], at = folder(id)
        while let f = at, out.count <= Self.deepest, !out.contains(where: { $0.id == f.id }) { out.insert(f, at: 0); at = folder(f.parent) }
        return out
    }
    func depth(_ id: UUID?) -> Int { way(id).count }
    /// How many folders lie in each other here, this one counted.
    private func height(_ id: UUID) -> Int { 1 + (folders.filter { $0.parent == id }.map { height($0.id) }.max() ?? 0) }
    func holds(_ f: UUID, _ inner: UUID?) -> Bool { way(inner).contains { $0.id == f } }

    func tree(_ rows: [[UUID]], in parent: UUID? = nil, secret: Bool = false) -> [Node] {
        let used = Set(rows.compactMap(\.first).flatMap { way(place[$0]).map(\.id) })
        var done = Set<UUID>()
        var out = folders.filter { $0.parent == parent && $0.secret == secret && !used.contains($0.id) }.map { Node.folder($0, tree([], in: $0.id, secret: secret)) }
        for r in rows {
            guard let first = r.first else { continue }
            let way = way(place[first]), at = parent.map { p in way.firstIndex { $0.id == p }.map { $0 + 1 } ?? -1 } ?? 0
            guard at >= 0 else { continue }
            if at == way.count { out.append(.tabs(r)) } else if done.insert(way[at].id).inserted {
                out.append(.folder(way[at], tree(rows, in: way[at].id, secret: secret)))
            }
        }
        return out
    }

    static func lines(_ nodes: [Node], depth: Int = 0) -> [Line] {
        nodes.flatMap { n -> [Line] in
            if case .folder(let f, let inner) = n, f.open { return [Line(node: n, depth: depth)] + lines(inner, depth: depth + 1) }
            return [Line(node: n, depth: depth)]
        }
    }

    // MARK: Changes

    /// Whether something fits there: at most three deep, and no folder inside itself.
    func may(_ f: UUID, into to: UUID?) -> Bool { f != to && !holds(f, to) && depth(to) + height(f) <= Self.deepest }

    mutating func put(_ tabs: [UUID], in f: UUID?) {
        guard f == nil || folder(f) != nil else { return }
        for t in tabs { place[t] = f }
    }
    @discardableResult
    mutating func put(folder f: UUID, in to: UUID?) -> Bool {
        guard may(f, into: to), let i = folders.firstIndex(where: { $0.id == f }) else { return false }
        folders[i].parent = to
        if to != nil { folders[i].pinned = false }
        return true
    }
    /// A folder around these, where the first of them is.
    @discardableResult
    mutating func make(_ name: String, around tabs: [UUID], secret: Bool) -> UUID? {
        guard let first = tabs.first, depth(place[first]) < Self.deepest else { return nil }
        let f = Folder(name: name, parent: place[first], secret: secret)
        folders.append(f)
        for t in tabs { place[t] = f.id }
        return f.id
    }
    mutating func turn(_ f: UUID, open: Bool) { if let i = folders.firstIndex(where: { $0.id == f }) { folders[i].open = open } }
    mutating func name(_ f: UUID, _ s: String) {
        let s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty, let i = folders.firstIndex(where: { $0.id == f }) { folders[i].name = String(s.prefix(40)) }
    }
    mutating func dress(_ f: UUID, icon: String?, tint: Int?) { if let i = folders.firstIndex(where: { $0.id == f }) { (folders[i].icon, folders[i].tint) = (icon, tint) } }
    /// In front stand only folders that are in no other.
    mutating func pin(_ f: UUID, _ on: Bool) {
        guard let i = folders.firstIndex(where: { $0.id == f }) else { return }
        if on { folders[i].parent = nil }
        folders[i].pinned = on
    }
    /// An empty one.
    @discardableResult
    mutating func new(_ name: String, in to: UUID? = nil, secret: Bool) -> UUID? {
        guard depth(to) < Self.deepest else { return nil }
        let f = Folder(name: name, parent: to, secret: secret)
        folders.append(f)
        return f.id
    }
    /// Takes the folder away and leaves what was in it.
    mutating func undo(_ f: UUID) {
        let up = folder(f)?.parent
        for (t, p) in place where p == f { place[t] = up }
        for i in folders.indices where folders[i].parent == f { folders[i].parent = up }
        folders.removeAll { $0.id == f }
    }
    /// With all folders in it. Its tabs are closed one by one before.
    mutating func remove(_ f: UUID) {
        let gone = Set(folders.map(\.id).filter { holds(f, $0) })
        folders.removeAll { gone.contains($0.id) }
        prune()
    }
    mutating func forget(_ t: UUID) { place[t] = nil }
    /// With the last private tab its folders go, too.
    mutating func hush() { folders.removeAll(where: \.secret); prune() }
    /// All folders around a tab are opened, so that it can be seen.
    mutating func reveal(_ t: UUID) { for f in way(place[t]) { turn(f.id, open: true) } }

    /// Nothing is in a folder that is gone.
    private mutating func prune() { place = place.filter { p in folders.contains { $0.id == p.value } } }

    /// What was kept, with only what makes sense in it.
    func sound(_ tabs: Set<UUID>) -> Shelf {
        var s = self
        s.place = s.place.filter { tabs.contains($0.key) }
        for i in s.folders.indices where s.folders[i].parent != nil {
            // Around in a circle, too deep, or in one that is gone.
            var seen: Set<UUID> = [s.folders[i].id], at = s.folders[i].parent
            while let p = at, let f = s.folder(p), seen.insert(p).inserted { at = f.parent }
            if at != nil || seen.count > Self.deepest { s.folders[i].parent = nil }
            if s.folders[i].parent != nil { s.folders[i].pinned = false }
        }
        s.prune()
        return s
    }
    /// Without the private ones.
    var plain: Shelf {
        var s = self
        s.folders.removeAll(where: \.secret)
        s.prune()
        return s
    }
}

extension Order {
    /// Some of a row, taken together to the place of others: behind them when they come from the front.
    static func moved(_ all: [UUID], _ some: [UUID], to: [UUID]) -> [UUID] {
        let some = all.filter(some.contains), to = all.filter { to.contains($0) && !some.contains($0) }
        guard let a = some.first.flatMap(all.firstIndex), let b = to.first.flatMap(all.firstIndex), let end = a < b ? to.last : to.first else { return all }
        var out = all.filter { !some.contains($0) }
        out.insert(contentsOf: some, at: out.firstIndex(of: end)! + (a < b ? 1 : 0))
        return out
    }
}
