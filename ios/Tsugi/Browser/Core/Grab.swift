import SwiftUI
import WebKit
import UIKit.UIGestureRecognizerSubclass

/// A link under a finger that stays down. Let go where it is, its page floats over this one; carried
/// to the tabs it opens there, and beside a page it stands beside it.
@MainActor @Observable
final class Grab {
    static let shared = Grab()

    struct Load: Equatable {
        var url: URL, words: String, secret: Bool, tab: UUID?, folder: UUID?
        /// Something that is open already, not a link.
        var own: Bool { tab != nil || folder != nil }
    }
    enum Goal: Equatable { case tabs(before: UUID?, mark: CGRect?, zone: CGRect), page }

    private(set) var load: Load?
    /// On the whole screen.
    private(set) var at = CGPoint.zero
    private(set) var carrying = false
    private(set) var goal: Goal?
    /// What catches a drop over the pages: it knows where they are.
    @ObservationIgnored weak var net: UIView?
    @ObservationIgnored private var start = CGPoint.zero
    /// Among the tabs: what the finger is over, whether it set off in a folder's own window and has left it,
    /// and the list it moves along.
    @ObservationIgnored private var over: Shelf.Node?
    @ObservationIgnored private var card: UUID?
    @ObservationIgnored private var pocketed = false
    @ObservationIgnored private var left = false
    @ObservationIgnored private weak var list: UIScrollView?
    @ObservationIgnored private var rolling: Task<Void, Never>?

    func began(_ l: Load, _ p: CGPoint, in list: UIScrollView? = nil) {
        Buzz.hit(.medium)
        (at, start, carrying, goal) = (p, p, false, nil)
        withAnimation(.spring(duration: 0.28, bounce: 0.3)) { load = l }
        // A tab pulled out of its row is on its way already.
        guard l.own else { return }
        carrying = true
        Browser.shared.carry(l.folder.map { .folder($0) } ?? .tab(l.tab!))
        (over, card, pocketed, left, self.list) = (nil, nil, Browser.shared.reels[.pocket] != nil, false, list)
        moved(p)
        if Self.sorts { roll() }
    }

    func moved(_ p: CGPoint) {
        guard let load else { return }
        at = p
        let b = Browser.shared
        if !carrying {
            guard hypot(p.x - start.x, p.y - start.y) > 16 else { return }
            withAnimation(.easeOut(duration: 0.15)) { carrying = true }
            b.carry(.link(load.url, secret: load.secret))
        }
        if load.own, Self.sorts { return sort(load, p) }
        let new = aim(p)
        if new != goal {
            Buzz.tick()
            withAnimation(.spring(duration: 0.24, bounce: 0.15)) { goal = new }
        }
        if case .tabs = new { if b.landing != nil { withAnimation(.spring(duration: 0.3)) { b.landing = nil } } } else if let net { b.hover(net.convert(p, from: nil), in: net.bounds.size) }
    }

    func ended(_ done: Bool) {
        guard let l = load else { return }
        let b = Browser.shared, (moved, to) = (carrying, goal)
        withAnimation(.easeOut(duration: 0.16)) { (load, carrying, goal) = (nil, false, nil) }
        if l.own, Self.sorts { return sorted(l, done) }
        guard done else { return b.letGo() }
        if let t = l.tab {
            if case .tabs(let before, _, _) = to { b.letGo(); return b.set(t, before: before) }
            return b.landing != nil ? b.land() : b.letGo()
        }
        if !moved { b.letGo(); return b.float(l.url, secret: l.secret) }
        if case .tabs(let before, _, _) = to { b.letGo(); return b.drop(l.url, secret: l.secret, before: before) }
        if b.landing != nil { b.land() } else { b.letGo() }
    }

    // MARK: Among the tabs

    /// Everywhere but in the one row of the plain look and of an iPhone, which has a way of its own.
    static var sorts: Bool { let b = Browser.shared; return b.overview || b.strand.width <= 10 }

    /// What could be taken from a place on the screen.
    static func find(_ p: CGPoint) -> Load? {
        let b = Browser.shared
        func tab(_ id: UUID?) -> Load? { b.tabs.first { $0.id == id }.map { Load(url: $0.url ?? URL(string: "about:blank")!, words: $0.title.isEmpty ? $0.empty ? "新しいタブ" : $0.host : $0.title, secret: $0.secret, tab: $0.id) } }
        func at(_ all: [UUID: CGRect]) -> UUID? { all.first { s in s.value.contains(p) && b.tabs.contains { $0.id == s.key } }?.key }
        if b.overview { return tab(at(b.cards)) }
        let pocket = b.reels[.pocket]
        if pocket == nil, let t = at(b.heads) { return tab(t) }
        if !sorts { return b.strand.contains(p) ? tab(at(b.spots)) : nil }
        guard pocket.map({ $0.contains(p) }) ?? b.reels.values.contains(where: { $0.contains(p) }) else { return nil }
        if let (id, f) = b.folds.first(where: { $0.value.at.contains(p) }), let folder = b.shelf.folder(id) { return Load(url: URL(string: "about:blank")!, words: folder.name, secret: f.node.folder?.secret ?? false, tab: nil, folder: id) }
        return tab(at(b.spots))
    }

    private func sort(_ l: Load, _ p: CGPoint) {
        let b = Browser.shared
        if b.overview {
            let id = b.cards.first { $0.key != l.tab && $0.value.contains(p) }?.key
            guard id != card else { return }
            card = id
            if let id, let t = l.tab { Buzz.tick(); withAnimation(.spring(duration: 0.35, bounce: 0.2)) { b.place(t, at: id) } }
            return
        }
        let pocket = b.reels[.pocket]
        if pocketed, !left, pocket?.insetBy(dx: -14, dy: -14).contains(p) != true {
            // Out of the folder's own window. It lies over where the finger wants to go, and it can't be shut
            // yet: the finger would be lost with it.
            left = true
            net?.window?.rootViewController?.presentedViewController?.presentationController?.containerView?.alpha = 0
        }
        // The lists reach a little further than they are seen, and further still for what is to leave a folder.
        let out = b.mayOut, flat: Bool, zone: CGRect?
        if pocketed, !left { (flat, zone) = (false, pocket) } else if let r = b.reels[.rail], CGRect(x: -20, y: r.minY - 54, width: r.maxX + (out ? 68 : 28), height: r.height + 80).contains(p) { (flat, zone) = (false, r) } else if let r = b.reels[.strip], r.insetBy(dx: -40, dy: -14).union(CGRect(x: r.minX, y: r.minY, width: 1, height: r.height + (out ? 40 : 14))).contains(p) { (flat, zone) = (true, r) } else { (flat, zone) = (false, nil) }

        var (new, own, line): (Shelf.Node?, Bool, CGRect?) = (nil, false, nil)
        if let z = zone {
            let q = CGPoint(x: min(max(p.x, z.minX + 6), z.maxX - 6), y: min(max(p.y, z.minY + 2), z.maxY - 2))
            func there(_ r: CGRect) -> Bool { r.width > 4 && z.contains(CGPoint(x: r.midX, y: r.midY)) && (flat ? r.minX <= q.x && q.x <= r.maxX : r.minY <= q.y && q.y <= r.maxY && r.minX - 30 <= q.x && q.x <= r.maxX + 30) }
            var at = CGRect.zero
            if let f = b.folds.first(where: { there($0.value.at) }) { (new, at) = (f.value.node, f.value.at) } else if let id = b.spots.first(where: { s in there(s.value) && b.tabs.contains { $0.id == s.key } })?.key {
                let all = b.tabs.first { $0.id == id }?.pinned == true ? [id] : b.together(id)
                (new, at) = (.tabs(all), all.compactMap { b.spots[$0] }.reduce(b.spots[id] ?? .zero) { $0.union($1) })
            }
            if let n = new, b.loaded?.contains(where: n.tabs.contains) == true || n.id == l.folder { (new, own) = (nil, true) }
            if new?.id != over?.id { if let over { b.nesting(off: over) }; over = new }
            if let n = new {
                b.nesting(over: n, flat ? (q.x - at.minX) / max(1, at.width) : (q.y - at.minY) / max(1, at.height))
                // Where it would stand: before the other, or behind it when it comes from further up.
                if b.nest == nil, let mine = b.loaded?.first, let i = b.tabs.firstIndex(where: { $0.id == mine }), let k = b.tabs.firstIndex(where: { n.tabs.contains($0.id) }) {
                    line = flat ? CGRect(x: (i < k ? at.maxX + 3 : at.minX - 3) - 1.5, y: at.minY, width: 3, height: at.height) : CGRect(x: at.minX, y: (i < k ? at.maxY + 3 : at.minY - 3) - 1.5, width: at.width, height: 3)
                }
            }
        } else if let o = over { b.nesting(off: o); over = nil }
        let outside = zone != nil && new == nil && !own && out && (!pocketed || left)
        if b.outing != outside { if outside { Buzz.tick() }; withAnimation(.easeOut(duration: 0.15)) { b.outing = outside } }
        let now: Goal? = line.map { .tabs(before: nil, mark: $0, zone: $0) }
        if now != goal { withAnimation(.spring(duration: 0.2)) { goal = now } }
        if zone == nil, l.tab != nil, let net { b.hover(net.convert(p, from: nil), in: net.bounds.size) } else if b.landing != nil { withAnimation(.spring(duration: 0.3)) { b.landing = nil } }
    }

    private func sorted(_ l: Load, _ done: Bool) {
        let b = Browser.shared, free = left
        rolling?.cancel()
        defer { (over, card, left, pocketed, list) = (nil, nil, false, false, nil); if free { b.shutPocket?() } }
        guard done, !b.overview else { if let over { b.nesting(off: over) }; return b.letGo() }
        if let over { return b.nested(over) }
        if b.outing { return b.out() }
        if b.landing != nil { return b.land() }
        // Carried out of its folder's window and let go over the page: out of the folder it is.
        if free, b.mayOut { return b.out() }
        b.letGo()
    }

    /// Near the end of a list that goes on, the list comes along.
    private func roll() {
        rolling?.cancel()
        rolling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, let load = self.load, !self.left, let v = self.list, v.window != nil else { continue }
                let f = v.convert(v.bounds, to: nil), p = self.at, flat = v.contentSize.width > v.bounds.width + 1, edge = min(46, (flat ? f.width : f.height) / 4)
                guard f.insetBy(dx: -10, dy: -30).contains(p) else { continue }
                let (a, z) = flat ? (p.x - f.minX, f.maxX - p.x) : (p.y - f.minY, f.maxY - p.y), by = a < edge ? -(edge - a) / 5 : z < edge ? (edge - z) / 5 : 0
                guard by != 0 else { continue }
                let inset = v.adjustedContentInset, o = v.contentOffset
                let to = flat ? CGPoint(x: min(max(o.x + by, -inset.left), max(-inset.left, v.contentSize.width + inset.right - v.bounds.width)), y: o.y) : CGPoint(x: o.x, y: min(max(o.y + by, -inset.top), max(-inset.top, v.contentSize.height + inset.bottom - v.bounds.height)))
                if to != o { v.contentOffset = to; self.sort(load, p) }
            }
        }
    }

    /// The tabs wherever they are: the row on top, the column, an iPhone's row below. Where all that is
    /// put away, the border it would come from.
    private func aim(_ p: CGPoint) -> Goal? {
        let b = Browser.shared, all = net?.window?.bounds ?? .zero
        if !b.bare, b.strand.width > 10 {
            // The row of tabs, and on an iPhone what stands below it.
            let s = b.strand, zone = CGRect(x: 0, y: Phone.on ? s.minY - 6 : 0, width: all.width, height: Phone.on ? all.maxY - s.minY + 6 : s.maxY + 6)
            guard zone.contains(p) else { return nil }
            let mine = load?.tab, there = b.tabs.filter { !$0.pinned || mine != nil }.compactMap { t -> (UUID, CGRect)? in
                guard t.id != mine, let r = b.spots[t.id], r.width > 4, s.contains(CGPoint(x: r.midX, y: r.midY)) else { return nil }
                return (t.id, r)
            }.sorted { $0.1.minX < $1.1.minX }
            func line(_ r: CGRect, _ after: Bool) -> CGRect { CGRect(x: (after ? r.maxX + 3 : r.minX - 3) - 1.5, y: r.minY, width: 3, height: r.height) }
            let frame = CGRect(x: 4, y: s.minY + 1, width: all.width - 8, height: s.height - 2)
            if let next = there.first(where: { p.x < $0.1.midX }) { return .tabs(before: next.0, mark: line(next.1, false), zone: frame) }
            return .tabs(before: nil, mark: there.last.map { line($0.1, true) }, zone: frame)
        }
        if Phone.on {
            let zone = b.bare || b.row.width < 10 ? CGRect(x: 0, y: all.maxY - 84, width: all.width, height: 84) : CGRect(x: 0, y: b.row.minY - 10, width: all.width, height: all.maxY - b.row.minY + 10)
            return zone.contains(p) ? .tabs(before: nil, mark: nil, zone: zone.insetBy(dx: 8, dy: 8)) : nil
        }
        if b.bare { let zone = CGRect(x: 0, y: 0, width: all.width, height: 84); return zone.contains(p) ? .tabs(before: nil, mark: nil, zone: zone.insetBy(dx: 10, dy: 8)) : nil }
        let column = b.rail.width > 10, bar = Tear.shared.zone
        let zone = column && b.rail.insetBy(dx: -8, dy: 0).contains(p) ? b.rail : bar.contains(p) ? bar : nil
        guard let zone else { return nil }
        // Only the tabs that can be seen there. Pinned ones keep to themselves.
        let side = column && zone == b.rail
        let there = b.shown.filter { !$0.pinned }.compactMap { t -> (UUID, CGRect)? in
            guard let r = b.spots[t.id], r.width > 4, zone.contains(CGPoint(x: r.midX, y: r.midY)) else { return nil }
            return (t.id, r)
        }.sorted { side ? $0.1.minY < $1.1.minY : $0.1.minX < $1.1.minX }
        func line(_ r: CGRect, _ after: Bool) -> CGRect {
            side ? CGRect(x: r.minX, y: (after ? r.maxY + 3 : r.minY - 3) - 1.5, width: r.width, height: 3) : CGRect(x: (after ? r.maxX + 3 : r.minX - 3) - 1.5, y: r.minY, width: 3, height: r.height)
        }
        let frame = zone.insetBy(dx: 4, dy: 3)
        if let next = there.first(where: { side ? p.y < $0.1.midY : p.x < $0.1.midX }) { return .tabs(before: next.0, mark: line(next.1, false), zone: frame) }
        return .tabs(before: nil, mark: there.last.map { line($0.1, true) }, zone: frame)
    }
}

/// A finger that rests on a link, or on a picture with a code in it. It comes before WebKit's own
/// menu, and the page hears no more of that finger. It counts the time itself and never begins the way
/// other gestures do: UIKit would let it wait for the menu's own until the finger is up again.
final class Rest: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var tab: Tab?
    private var page: PageView? { tab?.web as? PageView }
    private var one: UITouch?
    private var from = CGPoint.zero
    private var start = 0.0
    private var waiting: Task<Void, Never>?
    /// Up again, while the page still owed an answer.
    private var up = false
    private var lifted = false

    init(_ tab: Tab) {
        self.tab = tab
        super.init(target: nil, action: nil)
        (cancelsTouchesInView, delaysTouchesEnded) = (false, false)
        delegate = self
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    override func canBePrevented(by g: UIGestureRecognizer) -> Bool { false }
    override func canPrevent(_ g: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        // A second finger means something else.
        guard one == nil, touches.count == 1, !lifted, let t = touches.first else { if !lifted { drop() }; return }
        waiting?.cancel()
        guard Wish.on(Wish.hover, true), Grab.shared.load == nil, let tab, !tab.hovering, tab.rapid == nil else { state = .failed; return }
        (one, from, up) = (t, t.location(in: nil), false)
        start = t.timestamp
        let begun = start
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0.02, 0.42 - (ProcessInfo.processInfo.systemUptime - begun))))
            // The page is busy and hasn't said yet what the finger is on.
            for _ in 0..<60 where self?.tab?.grip == nil && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
            guard !Task.isCancelled, let g = self?.tab?.grip, g.url != nil || g.code != nil else { return }
            // Or the picture is still being looked through.
            let said = g.url == nil ? await g.code?.value : nil
            guard let self, !Task.isCancelled, self.up || self.one != nil, let page = self.page, let tab = self.tab, !tab.hovering, tab.rapid == nil, Grab.shared.load == nil else { return }
            if let url = g.url ?? said.flatMap(Codes.link) {
                // Up again before the page had said anything: that was a long press all the same.
                guard let one = self.one else { if !tab.twiced { Browser.shared.float(url, secret: tab.secret) }; return }
                self.lifted = true
                self.hush(page)
                page.scrollView.isScrollEnabled = false
                Grab.shared.began(Grab.Load(url: url, words: g.words, secret: tab.secret), one.location(in: nil))
            } else if let said {
                // A code that holds something else is shown as it is.
                Browser.shared.read = said
                self.hush(page)
            }
        }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let one, touches.contains(one) else { return }
        let p = one.location(in: nil)
        if lifted { Grab.shared.moved(p) } else if hypot(p.x - from.x, p.y - from.y) > 9 { drop() }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let one, touches.contains(one) else { return }
        // A tap is a tap, however long the page thinks about it.
        if !lifted { if one.timestamp - start < 0.42 { waiting?.cancel() } else { up = true } }
        done(true)
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { waiting?.cancel(); done(false) } }
    override func reset() { super.reset(); if lifted { done(false) }; one = nil }

    private func drop() { waiting?.cancel(); one = nil; state = .failed }
    private func done(_ well: Bool) {
        one = nil
        if lifted { lifted = false; page?.scrollView.isScrollEnabled = true; Grab.shared.ended(well) }
        state = .failed
    }
    /// The page's own gestures lose the finger: its menu, its way of carrying a link, its marking of words.
    private func hush(_ v: UIView) {
        for i in v.interactions { (i as? UIContextMenuInteraction)?.dismissMenu() }
        for g in v.gestureRecognizers ?? [] where g.isEnabled && g !== self { g.isEnabled = false; g.isEnabled = true }
        v.subviews.forEach(hush)
    }
}

/// A tab or a folder taken from where it stands, after the finger has rested on it for a moment. In the one
/// row of the plain look and of an iPhone it may also be pulled towards the page at once; along the row that
/// only moves the row, as long as there is more of it than fits. It hangs on the window, so that it gets on with the keys below it.
final class Uproot: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var one: UITouch?
    private var from = CGPoint.zero
    private var since = 0.0
    private var what: Grab.Load?
    private weak var on: UIView?

    init() {
        super.init(target: nil, action: nil)
        delegate = self
        addTarget(self, action: #selector(pulled))
    }
    @objc private func pulled() {
        let g = Grab.shared
        switch state {
        case .began:
            guard let what else { return }
            // Its menu may have come out by now.
            var v = on, list: UIScrollView?
            while let w = v {
                for i in w.interactions { (i as? UIContextMenuInteraction)?.dismissMenu() }
                if list == nil { list = w as? UIScrollView }
                v = w.superview
            }
            g.began(what, location(in: nil), in: list)
        case .changed: g.moved(location(in: nil))
        case .ended: if g.load?.own == true { g.ended(true) }
        case .cancelled: if g.load?.own == true { g.ended(false) }
        default: break
        }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let b = Browser.shared, p = touch.location(in: nil)
        guard !b.typing, b.floated == nil, Grab.shared.load == nil, b.reels[.pocket] != nil || (view as? UIWindow)?.rootViewController?.presentedViewController == nil else { return false }
        return Grab.find(p) != nil
    }
    /// Scrolling the list, pushing a card aside: they wait until it is clear that the finger doesn't rest.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { o is UIPanGestureRecognizer }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard one == nil, touches.count == 1, let t = touches.first else { for t in touches where t !== one { ignore(t, for: event) }; return }
        let p = t.location(in: nil)
        (one, from, since, what, on) = (t, p, t.timestamp, Grab.find(p), t.view)
        if what == nil { state = .failed }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let one, touches.contains(one) else { return }
        if state == .began || state == .changed { state = .changed; return }
        let p = one.location(in: nil), x = p.x - from.x, y = p.y - from.y
        guard hypot(x, y) > 10 else { return }
        // One that rested first comes along in any direction, and a name out of a split: along the row is
        // the way out of it.
        let b = Browser.shared, split = b.panes?.split == true && what?.tab.map { t in b.seen.contains { $0.id == t } } == true
        state = one.timestamp - since > 0.28 || !Grab.sorts && b.strand.contains(from) && ((Phone.on ? -y : y) > abs(x) || !b.flowing || split) ? .began : .failed
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { state = state == .began || state == .changed ? .ended : .failed } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { state = state == .began || state == .changed ? .cancelled : .failed } }
    override func reset() { super.reset(); (one, what) = (nil, nil) }
    /// The key below has the finger from the first touch on, and would keep this one from ever beginning.
    override func canBePrevented(by g: UIGestureRecognizer) -> Bool { false }
}

/// Two quick taps, by the clock of the screen: a page that is busy, or gone already, can't count them.
final class Twice: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var tab: Tab?
    init(_ tab: Tab) {
        self.tab = tab
        super.init(target: nil, action: nil)
        numberOfTapsRequired = 2
        (cancelsTouchesInView, delaysTouchesEnded) = (false, false)
        delegate = self
        addTarget(self, action: #selector(two))
    }
    /// On a link it is ours, and WebKit doesn't move the page or make it larger for it. Anywhere else it is WebKit's.
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let tab else { return false }
        return tab.linked || tab.grip.map { $0.at < .now - 2 || $0.url != nil || $0.said != nil } ?? true
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { (other as? UITapGestureRecognizer)?.numberOfTapsRequired == 2 && !(other is Twice) && Wish.on(Wish.twice, true) && tab?.hovering == false }
    @objc private func two() { if state == .ended, let tab, let stand = tab.stand { tab.doubled(location(in: stand)) } }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

/// What the finger carries, and where it would go.
struct GrabView: View {
    var body: some View {
        let g = Grab.shared
        GeometryReader { space in
            let o = space.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                if g.carrying, case .tabs(_, let mark, let zone)? = g.goal {
                    if g.load?.own != true { Cut(corner: 14).fill(Theme.gold.opacity(0.12)).overlay { Cut(corner: 14).stroke(Theme.goldFill, lineWidth: 2) }
                        .frame(width: zone.width, height: zone.height).position(x: zone.midX - o.x, y: zone.midY - o.y)
                        .transition(.opacity).accessibilityIdentifier("dropzone") }
                    if let mark { Capsule().fill(Theme.goldFill).frame(width: mark.width, height: mark.height).shadow(color: Theme.aura(0.9), radius: 6).position(x: mark.midX - o.x, y: mark.midY - o.y) }
                }
                if let l = g.load {
                    HStack(spacing: 9) {
                        Image(systemName: l.folder != nil ? "folder.fill" : l.tab == nil ? "link" : "square.on.square").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.goldFill)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String((l.words.isEmpty ? l.url.host() ?? "" : l.words).prefix(22))).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                            Text(l.own ? Grab.sorts ? sort(l) : tell(l.tab ?? UUID(), g.goal) : say(g.goal, g.carrying)).font(.caption2).foregroundStyle(Theme.quiet).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9).fixedSize()
                    .panel()
                    .position(x: min(max(150, g.at.x - o.x), max(150, space.size.width - 150)), y: max(40, g.at.y - o.y - 58))
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                    .accessibilityIdentifier("grabbed")
                }
            }
        }
        .allowsHitTesting(false)
    }
    private func sort(_ l: Grab.Load) -> String {
        let b = Browser.shared
        if b.overview { return "ほかのタブの所へ運ぶと、並びが変わります" }
        if b.nest != nil { return "離すと、フォルダに入ります" }
        if b.outing { return "離すと、フォルダの外に出ます" }
        if let s = b.landing { return s.side == .middle ? "離すと、入れ替わります" : "離すと、ここに並びます" }
        if case .tabs? = Grab.shared.goal { return "離すと、ここに移ります" }
        return l.folder != nil ? "動かすと、並びが変わります" : "ページの端へ運ぶと、並べられます"
    }
    private func tell(_ tab: UUID, _ goal: Grab.Goal?) -> String {
        let b = Browser.shared
        if case .tabs? = goal { return b.band(tab) != nil ? "離すと、分割から外れます" : "離すと、ここに移ります" }
        if let l = b.landing { return l.side == .middle ? "離すと、入れ替わります" : "離すと、ここに並びます" }
        return "ページの端へ運ぶと、並べられます"
    }
    private func say(_ goal: Grab.Goal?, _ carrying: Bool) -> String {
        if case .tabs? = goal { return "離すと、別のタブで開きます" }
        if Browser.shared.landing != nil { return "離すと、並べて開きます" }
        return carrying ? "タブの所へ運ぶと、別のタブで開きます" : "離すと、浮かせて見られます"
    }
}
