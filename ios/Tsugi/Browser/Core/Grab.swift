import SwiftUI
import WebKit
import UIKit.UIGestureRecognizerSubclass

/// A link under a finger that stays down. Let go where it is, its page floats over this one; carried
/// to the tabs it opens there, and beside a page it stands beside it.
@MainActor @Observable
final class Grab {
    static let shared = Grab()

    struct Load: Equatable { var url: URL; var words: String; var secret: Bool; var tab: UUID? }
    enum Goal: Equatable { case tabs(before: UUID?, mark: CGRect?, zone: CGRect), page }

    private(set) var load: Load?
    /// On the whole screen.
    private(set) var at = CGPoint.zero
    private(set) var carrying = false
    private(set) var goal: Goal?
    /// What catches a drop over the pages: it knows where they are.
    @ObservationIgnored weak var net: UIView?
    @ObservationIgnored private var start = CGPoint.zero

    func began(_ l: Load, _ p: CGPoint) {
        Buzz.hit(.medium)
        (at, start, carrying, goal) = (p, p, false, nil)
        withAnimation(.spring(duration: 0.28, bounce: 0.3)) { load = l }
        // A tab pulled out of its row is on its way already.
        if let t = l.tab { carrying = true; Browser.shared.carry(.tab(t)); moved(p) }
    }

    func moved(_ p: CGPoint) {
        guard let load else { return }
        at = p
        let b = Browser.shared
        if !carrying {
            guard hypot(p.x - start.x, p.y - start.y) > 16 else { return }
            withAnimation(.easeOut(duration: 0.15)) { carrying = true }
            if b.slim { b.slim = false }
            b.carry(.link(load.url, secret: load.secret))
        }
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
        guard done else { return b.letGo() }
        if let t = l.tab {
            if case .tabs(let before, _, _) = to { b.letGo(); return b.set(t, before: before) }
            return b.landing != nil ? b.land() : b.letGo()
        }
        if !moved { b.letGo(); return b.float(l.url, secret: l.secret) }
        if case .tabs(let before, _, _) = to { b.letGo(); return b.drop(l.url, secret: l.secret, before: before) }
        if b.landing != nil { b.land() } else { b.letGo() }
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

/// A tab pulled out of its row, towards the page. Along the row it only moves the row, as long as there is
/// more of it than fits. It hangs on the window, so that it gets on with the keys below it.
final class Uproot: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var one: UITouch?
    private var from = CGPoint.zero
    private var since = 0.0
    private var tab: UUID?

    init() {
        super.init(target: nil, action: nil)
        delegate = self
        addTarget(self, action: #selector(pulled))
    }
    @objc private func pulled() {
        let g = Grab.shared
        switch state {
        case .began:
            guard let t = Browser.shared.tabs.first(where: { $0.id == tab }) else { return }
            g.began(Grab.Load(url: t.url ?? URL(string: "about:blank")!, words: t.title.isEmpty ? t.empty ? "新しいタブ" : t.host : t.title, secret: t.secret, tab: t.id), location(in: nil))
        case .changed: g.moved(location(in: nil))
        case .ended: if g.load?.tab != nil { g.ended(true) }
        case .cancelled: if g.load?.tab != nil { g.ended(false) }
        default: break
        }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let b = Browser.shared, p = touch.location(in: nil)
        guard b.strand.width > 10, !b.bare, !b.typing, !b.overview, b.floated == nil, Grab.shared.load == nil, b.strand.contains(p), (view as? UIWindow)?.rootViewController?.presentedViewController == nil else { return false }
        return b.spots.contains { s in s.value.contains(p) && b.tabs.contains { $0.id == s.key } }
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { o is UIPanGestureRecognizer && (o.view as? UIScrollView).map { $0.convert($0.bounds, to: nil).intersects(Browser.shared.strand) && $0.bounds.height < 60 } == true }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard one == nil, touches.count == 1, let t = touches.first else { for t in touches where t !== one { ignore(t, for: event) }; return }
        let p = t.location(in: nil), b = Browser.shared
        (one, from, since) = (t, p, t.timestamp)
        tab = b.spots.first { s in s.value.contains(p) && b.tabs.contains { $0.id == s.key } }?.key
        if tab == nil { state = .failed }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let one, touches.contains(one) else { return }
        if state == .began || state == .changed { state = .changed; return }
        let p = one.location(in: nil), x = p.x - from.x, y = p.y - from.y
        guard hypot(x, y) > 10 else { return }
        // One that rested first comes along in any direction, and a name out of a split: along the row is
        // the way out of it.
        let b = Browser.shared, split = b.panes?.split == true && tab.map { t in b.seen.contains { $0.id == t } } == true
        state = (Phone.on ? -y : y) > abs(x) || !b.flowing || split || one.timestamp - since > 0.35 ? .began : .failed
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { state = state == .began || state == .changed ? .ended : .failed } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { state = state == .began || state == .changed ? .cancelled : .failed } }
    override func reset() { super.reset(); (one, tab) = (nil, nil) }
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
                    if g.load?.tab == nil { Cut(corner: 14).fill(Theme.gold.opacity(0.12)).overlay { Cut(corner: 14).stroke(Theme.goldFill, lineWidth: 2) }
                        .frame(width: zone.width, height: zone.height).position(x: zone.midX - o.x, y: zone.midY - o.y)
                        .transition(.opacity).accessibilityIdentifier("dropzone") }
                    if let mark { Capsule().fill(Theme.goldFill).frame(width: mark.width, height: mark.height).shadow(color: Theme.aura(0.9), radius: 6).position(x: mark.midX - o.x, y: mark.midY - o.y) }
                }
                if let l = g.load {
                    HStack(spacing: 9) {
                        Image(systemName: l.tab == nil ? "link" : "square.on.square").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.goldFill)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String((l.words.isEmpty ? l.url.host() ?? "" : l.words).prefix(22))).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                            Text(l.tab.map { tell($0, g.goal) } ?? say(g.goal, g.carrying)).font(.caption2).foregroundStyle(Theme.quiet).lineLimit(1)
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
