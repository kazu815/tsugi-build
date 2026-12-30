import Foundation

/// The rows and widths of the tabs: only numbers, so that they can be tried without a screen.
enum Order {
    /// Where a new tab goes: beside the one it came from, but never among the pinned ones.
    static func new(after current: Int?, pins: [Bool]) -> Int {
        min(pins.count, max(current.map { $0 + 1 } ?? pins.count, first(pins)))
    }

    /// The first place after the pinned ones. They always stand together in front.
    static func first(_ pins: [Bool]) -> Int { pins.firstIndex(of: false) ?? pins.count }

    /// Whether a tab may take the place of another: pinned ones keep to themselves.
    static func may(_ from: Int, _ to: Int, pins: [Bool]) -> Bool {
        pins.indices.contains(from) && pins.indices.contains(to) && from != to && pins[from] == pins[to]
    }

    /// Kept tabs in the order they have to be in.
    static func sorted<T>(_ all: [T], _ pinned: (T) -> Bool) -> [T] { all.filter(pinned) + all.filter { !pinned($0) } }
}

/// The column of tabs on the left. Opened where it would squeeze the pages it lies over them
/// instead, so that no site has to change its layout for it.
struct Side: Equatable {
    static let slim = 60.0, broad = 236.0
    /// Below this a page starts to look like one for a phone.
    static let room = 700.0, least = 560.0

    var width = 0.0
    /// What the pages leave free for it.
    var taken = 0.0
    var over: Bool { width > taken }

    init(on: Bool, open: Bool, in whole: Double) {
        guard on, whole >= Self.least else { return }
        width = open ? Self.broad : Self.slim
        taken = open && whole - Self.broad >= Self.room ? Self.broad : Self.slim
    }
}
