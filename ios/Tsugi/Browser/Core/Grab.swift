import SwiftUI
import WebKit

/// A link under a finger that stays down. Let go where it is, its page floats over this one; carried
/// to the tabs it opens there, and beside a page it stands beside it.
@MainActor @Observable
final class Grab {
    static let shared = Grab()

    struct Load: Equatable { var url: URL; var words: String; var secret: Bool }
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
        if !moved { b.letGo(); return b.float(l.url, secret: l.secret) }
        if case .tabs(let before, _, _) = to { b.letGo(); return b.drop(l.url, secret: l.secret, before: before) }
        if b.landing != nil { b.land() } else { b.letGo() }
    }

    /// The tabs wherever they are: the row on top, the column, an iPhone's row below. Where all that is
    /// put away, the border it would come from.
    private func aim(_ p: CGPoint) -> Goal? {
        let b = Browser.shared, all = net?.window?.bounds ?? .zero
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
/// menu, and the page hears no more of that finger. It hangs on what holds the page, never on the page
/// itself: WebKit keeps everything there waiting until the page has dealt with the finger's end.
final class Rest: UILongPressGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var tab: Tab?
    private var page: PageView? { tab?.web as? PageView }
    /// It is about to begin, or has, with something to carry.
    private var taking = false

    init(_ tab: Tab) {
        self.tab = tab
        super.init(target: nil, action: nil)
        minimumPressDuration = 0.42
        allowableMovement = 9
        delegate = self
        addTarget(self, action: #selector(held))
    }
    @objc private func held() {
        let p = location(in: nil)
        switch state {
        case .began:
            from = p
            up = false
            waiting?.cancel()
            if let l = load { lift(l, p); return }
            // The page is busy and hasn't said yet what the finger is on, or the picture is still being
            // looked through. Meanwhile the finger stays where it is.
            let finger = tab?.fingers
            waiting = Task { [weak self] in
                for _ in 0..<60 where self?.tab?.grip == nil { try? await Task.sleep(for: .milliseconds(50)) }
                let said = await self?.tab?.grip?.code?.value
                guard let self, !Task.isCancelled, self.tab?.fingers == finger, self.up || self.state == .began || self.state == .changed else { return }
                guard let page = self.page, let tab = self.tab, !tab.hovering, let g = tab.grip else { return self.give() }
                // Up again before the page had said anything: that was a long press all the same.
                if self.up { if let url = g.url ?? said.flatMap(Codes.link) { Browser.shared.float(url, secret: tab.secret) }; return }
                if let url = g.url ?? said.flatMap(Codes.link) { return self.lift(Grab.Load(url: url, words: g.words, secret: tab.secret), self.location(in: nil)) }
                if let said { Browser.shared.read = said; self.quiet(page) }
                self.give()
            }
        case .changed:
            if Grab.shared.load == nil { if hypot(p.x - from.x, p.y - from.y) > 14 { give() } } else { Grab.shared.moved(p) }
        case .ended:
            if Grab.shared.load == nil { up = true; return }
            page?.scrollView.isScrollEnabled = true
            Grab.shared.ended(true)
        case .cancelled, .failed: waiting?.cancel(); page?.scrollView.isScrollEnabled = true; Grab.shared.ended(false)
        default: break
        }
    }
    private var from = CGPoint.zero
    private var up = false
    private var waiting: Task<Void, Never>?
    /// Gives the finger back.
    private func give() { waiting?.cancel(); isEnabled = false; isEnabled = true }
    private func lift(_ l: Grab.Load, _ p: CGPoint) {
        Grab.shared.began(l, p)
        // WebKit's own menu for a picture, where the code in it is meant. And the page stands still.
        if let page { quiet(page); page.scrollView.isScrollEnabled = false }
    }
    private func quiet(_ v: UIView) {
        for i in v.interactions { (i as? UIContextMenuInteraction)?.dismissMenu() }
        v.subviews.forEach(quiet)
    }
    /// WebKit has a dozen of its own on the same finger, and some begin with the touch. From here on they
    /// have to yield, above all its own menu and its own way of carrying a link.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { !taking && Grab.shared.load == nil }
    override func canBePrevented(by g: UIGestureRecognizer) -> Bool { !taking && super.canBePrevented(by: g) }
    override func reset() { super.reset(); taking = false }
    private var load: Grab.Load? {
        guard let tab, !tab.hovering, let g = tab.grip, g.at > .now - 1.6, tab.rapid == nil, let url = g.url ?? g.said.flatMap(Codes.link) else { return nil }
        return Grab.Load(url: url, words: g.words, secret: tab.secret)
    }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard Wish.on(Wish.hover, true), Grab.shared.load == nil, let tab else { return false }
        // A code that holds something else is shown as it is.
        if load == nil, let said = tab.grip?.said, tab.grip!.at > .now - 1.6, tab.grip?.url == nil { Browser.shared.read = said; return false }
        guard !tab.hovering, tab.rapid == nil else { return false }
        taking = load != nil
        return taking || tab.grip.map { $0.code != nil && $0.said == nil } ?? true
    }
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
                    Cut(corner: 14).fill(Theme.gold.opacity(0.12)).overlay { Cut(corner: 14).stroke(Theme.goldFill, lineWidth: 2) }
                        .frame(width: zone.width, height: zone.height).position(x: zone.midX - o.x, y: zone.midY - o.y)
                        .transition(.opacity).accessibilityIdentifier("dropzone")
                    if let mark { Capsule().fill(Theme.goldFill).frame(width: mark.width, height: mark.height).shadow(color: Theme.aura(0.9), radius: 6).position(x: mark.midX - o.x, y: mark.midY - o.y) }
                }
                if let l = g.load {
                    HStack(spacing: 9) {
                        Image(systemName: "link").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.goldFill)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String((l.words.isEmpty ? l.url.host() ?? "" : l.words).prefix(22))).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                            Text(say(g.goal, g.carrying)).font(.caption2).foregroundStyle(Theme.quiet).lineLimit(1)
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
    private func say(_ goal: Grab.Goal?, _ carrying: Bool) -> String {
        if case .tabs? = goal { return "離すと、別のタブで開きます" }
        if Browser.shared.landing != nil { return "離すと、並べて開きます" }
        return carrying ? "タブの所へ運ぶと、別のタブで開きます" : "離すと、浮かせて見られます"
    }
}
