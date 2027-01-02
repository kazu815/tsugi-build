import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// The film of a page on its way: to the whole screen, to the corner, and back.
///
/// Nothing of it is drawn by the page and nothing of the page gets another size. The page's own view
/// is lifted out of its pane and shown through an opening that is as large as the film; that opening
/// is what moves. So the film plays on, there is no black in between, and it follows a finger even
/// while the page is busy. What stays behind in the pane is a picture of the page.
@MainActor @Observable
final class Cinema {
    static let shared = Cinema()

    /// `real`: iOS's own full screen, the only one from which it makes a film small when Tsugi is left.
    enum Stand { case page, moving, full, real }
    private(set) var stand = Stand.page
    var full: Bool { stand == .full || stand == .real }
    /// All of the screen is a film.
    private(set) var filled = false

    private enum Way { case grow, back, shrink, off, rise }

    @ObservationIgnored weak var room: Room?
    @ObservationIgnored private weak var tab: Tab?
    @ObservationIgnored private weak var from: PageHost.Stand?
    @ObservationIgnored private weak var web: PageView?
    @ObservationIgnored private let clip = UIView()
    @ObservationIgnored private let night = UIView()
    @ObservationIgnored private let pane = UIView()
    @ObservationIgnored private var still: UIView?
    @ObservationIgnored private var hole: UIView?
    @ObservationIgnored private var list: UIImageView?
    @ObservationIgnored private var front: UIView?
    @ObservationIgnored private var film = CGRect.zero
    @ObservationIgnored private var start = CGRect.zero
    @ObservationIgnored private var shape = 16.0 / 9
    @ObservationIgnored private var way = Way.grow
    @ObservationIgnored private var part = 0.0
    @ObservationIgnored private var run: UIViewPropertyAnimator?
    /// What it may fill: the whole screen, or beside other pages its own pane.
    @ObservationIgnored private var area = CGRect.zero
    @ObservationIgnored private(set) var alone = true
    /// Where YouTube's own small player last was, in parts of the page.
    @ObservationIgnored private var corner: CGRect?
    @ObservationIgnored private var turns = 0
    /// The screen as it was before, for the way back out of iOS's full screen.
    @ObservationIgnored private var desk: UIView?
    @ObservationIgnored private var veil: Veil?
    @ObservationIgnored private var leaving = false

    private init() {
        clip.clipsToBounds = true
        clip.backgroundColor = .black
        night.backgroundColor = .black
        pane.clipsToBounds = true
        night.isUserInteractionEnabled = false
    }

    // MARK: What starts it

    #if targetEnvironment(simulator)
    var said = ""
    #endif
    /// The buttons on the film.
    func go(_ where_: String, _ tab: Tab) {
        #if targetEnvironment(simulator)
        said = "go \(where_) run \(run != nil) leaving \(leaving) room \(room?.window != nil) stand \(type(of: tab.stand)) lifts \(tab.web?.superview === tab.stand) film \((tab.web as? PageView)?.film != nil)"
        #endif
        guard run == nil, !leaving else { return }
        if stand == .real { if where_ != "full" { out() }; return }
        switch where_ {
        case "full": if stand == .page, lift(tab, .grow) { settle(1, 0) }
        case "page": if full { way = .back; stand = .moving; filled = false; part = 0; tell(false); settle(1, 0) }
        case "small": if full { way = .back; stand = .moving; filled = false; part = 0; tell(false); settle(1, 0) } else if stand == .page, lift(tab, .shrink) { settle(1, 0) }
        case "grow": if stand == .page, lift(tab, .rise) { settle(1, 0) } else if stand == .page { tab.web?.callAsyncJavaScript("await globalThis.tsugiFilm?.grow()", arguments: [:], in: nil, in: .tsugi) { _ in } }
        default: break
        }
    }

    /// Whether a finger that sets off like this moves the film. Seen from the page it came down on.
    func takes(_ g: UIPanGestureRecognizer, _ page: PageView) -> Bool {
        guard run == nil, room != nil, !page.pressing, !leaving else { return false }
        let v = g.velocity(in: nil), up = abs(v.y) > abs(v.x) * 1.2
        if full { return up && page === web }
        guard stand == .page, let tab = page.tab, page.superview === tab.stand else { return false }
        let p = g.location(in: page), t = g.translation(in: page), began = CGPoint(x: p.x - t.x, y: p.y - t.y)
        if page.reels { return v.x > 0 && abs(v.x) > abs(v.y) * 1.4 && began.x > 26 }
        guard let f = page.film, f.at.contains(began) else { return false }
        // On an iPhone a film that goes up is turned with the telephone (pocket.js).
        return up && (!Phone.on || v.y > 0)
    }

    func moved(_ g: UIPanGestureRecognizer, _ page: PageView?) {
        #if targetEnvironment(simulator)
        if g.state == .began { said = "pulled" } else if g.state != .changed { said += " let go \(g.state.rawValue) \(way) \(part)" }
        #endif
        guard let room else { return }
        if stand == .real { return slip(g) }
        let t = g.translation(in: room), v = g.velocity(in: room), high = stand == .page ? room.bounds.height : area.height
        switch g.state {
        case .began:
            if full { way = .back; stand = .moving; filled = false; part = 0; tell(false) }
            else if let page, let tab = page.tab { guard lift(tab, page.reels ? .off : v.y < 0 ? .grow : .shrink) else { g.state = .cancelled; return } }
            follow(t, high)
        case .changed: follow(t, high)
        case .ended, .cancelled, .failed:
            guard stand == .moving, run == nil else { return }
            let s: Double
            switch way {
            case .grow: s = -v.y / (high * 0.42)
            case .back: s = (t.y < 0 ? -v.y : v.y) / (high * 0.42)
            case .shrink: s = v.y / max(1, small.midY - start.midY)
            case .rise: s = 1
            case .off: s = v.x / max(1, pane.bounds.width)
            }
            // Let go fast it goes on, slowly it decides by how far it is.
            let on = g.state == .ended && (s > 0.9 || s > -0.5 && part > (way == .off ? 0.4 : 0.32))
            settle(on ? 1 : 0, s)
        default: break
        }
    }

    // MARK: Lifting it out

    /// The film leaves its pane. False if it can't: then everything is as it was.
    private func lift(_ tab: Tab, _ way: Way) -> Bool {
        guard let room, room.window != nil, let web = tab.web as? PageView, let from = tab.stand as? PageHost.Stand, web.superview === from, from.window != nil, !Bed.shared.on else { return false }
        let f = way == .off ? CGRect(x: 0, y: web.lift, width: web.bounds.width, height: web.bounds.height - web.lift) : way == .rise ? web.corner ?? .zero : web.film?.at ?? .zero
        guard f.width > 60, f.height > 40, let picture = from.snapshotView(afterScreenUpdates: false) else { return false }
        (self.tab, self.from, self.web, self.way, part) = (tab, from, web, way, 0)
        shape = (way == .rise ? web.lay : web.film)?.shape ?? 16.0 / 9
        film = f
        start = web.convert(f, to: room)
        turns += 1
        if way == .grow, Browser.shared.shown.count < 2, let window = room.window, let d = window.snapshotView(afterScreenUpdates: false) {
            let gap = UIView(frame: web.convert(f, to: nil))
            gap.backgroundColor = .black
            d.addSubview(gap)
            desk = d
        }
        // Its place is taken by a picture of the page, with nothing where the film was.
        picture.frame = from.bounds
        let h = UIView(frame: way == .off ? from.bounds : web.convert(f, to: from))
        h.backgroundColor = way == .off ? tab.roof?.color ?? .black : .black
        picture.addSubview(h)
        // Behind it the page that comes next, as it was left.
        if way == .shrink || way == .off {
            let l = UIImageView(image: tab.before)
            l.backgroundColor = tab.roof?.color ?? UIColor(Theme.bottom)
            l.contentMode = .scaleToFill
            l.frame = CGRect(x: 0, y: from.lift, width: from.bounds.width, height: from.bounds.height - from.lift)
            from.addSubview(l)
            list = l
        }
        if way == .off { picture.isHidden = true }
        from.addSubview(picture)
        // The film's own page comes up below the film.
        if way == .rise {
            let p = tab.filmPage ?? UIView(), k = UIView(frame: from.bounds)
            k.backgroundColor = tab.roof?.color ?? .black
            p.frame = from.bounds
            p.alpha = 1
            k.addSubview(p)
            k.alpha = 0
            from.addSubview(k)
            front = k
        }
        (still, hole) = (picture, h)
        let mine = CGRect(x: 0, y: from.lift, width: from.bounds.width, height: from.bounds.height - from.lift)
        alone = Browser.shared.shown.count < 2
        pane.frame = way == .off ? from.convert(from.bounds, to: room) : way == .grow && alone ? room.bounds : from.convert(mine, to: room)
        area = pane.frame
        night.frame = pane.bounds
        night.alpha = 0
        clip.layer.cornerRadius = 0
        clip.transform = .identity
        clip.bounds = CGRect(origin: .zero, size: film.size)
        // It stays within its own pane, and doesn't lie over the ones beside it.
        room.addSubview(pane)
        pane.addSubview(night)
        pane.addSubview(clip)
        tab.stand = room
        clip.addSubview(web)
        web.transform = .identity
        web.center = CGPoint(x: web.bounds.width / 2 - film.minX, y: web.bounds.height / 2 - film.minY)
        put(start)
        stand = .moving
        return true
    }

    /// Back into the pane, in the same moment.
    private func lower() {
        turns += 1
        run?.stopAnimation(true)
        run = nil
        if let web, let from, let tab, tab.web === web {
            tab.stand = from
            from.web = web
            if web.superview !== from { from.insertSubview(web, at: 0) }
            from.setNeedsLayout()
            from.layoutIfNeeded()
            tab.returned()
        }
        still?.removeFromSuperview()
        list?.removeFromSuperview()
        front?.removeFromSuperview()
        (still, hole, list, front) = (nil, nil, nil, nil)
        clip.subviews.forEach { $0.removeFromSuperview() }
        clip.removeFromSuperview()
        pane.removeFromSuperview()
        night.removeFromSuperview()
        stand = .page
        filled = false
        (tab, web, from, desk) = (nil, nil, nil, nil)
    }

    /// The page went away under it, or something else wants the screen.
    func end() {
        guard stand != .page else { return }
        if stand == .real { web?.callAsyncJavaScript("return await globalThis.tsugiFilm?.real(false)", arguments: [:], in: nil, in: .tsugi) { _ in }; return rest() }
        if full { tell(false) }
        lower()
    }

    // MARK: Where it is

    /// The picture as large as the screen has room for. What the player has beside it lies outside.
    private var whole: CGRect {
        let w = min(film.width, film.height * shape), h = w / shape, k = min(area.width / w, area.height / h)
        let s = CGSize(width: film.width * k, height: film.height * k)
        return CGRect(x: area.midX - s.width / 2, y: area.midY - s.height / 2, width: s.width, height: s.height)
    }
    private var small: CGRect {
        guard let room, let from else { return start }
        let p = from.convert(CGRect(x: 0, y: from.lift, width: from.bounds.width, height: from.bounds.height - from.lift), to: room)
        if let c = corner { return CGRect(x: p.minX + c.minX * p.width, y: p.minY + c.minY * p.height, width: c.width * p.width, height: c.height * p.height) }
        if Phone.on { let w = min(260, p.width * 0.52), h = w * film.height / max(1, film.width); return CGRect(x: p.maxX - w - 10, y: p.maxY - h - 67, width: w, height: h) }
        let w = min(400, p.width * 0.4), h = w * film.height / max(1, film.width)
        return CGRect(x: p.maxX - w - 16, y: p.maxY - h - 16, width: w, height: h)
    }

    /// Where the film lies on its own page.
    private var own: CGRect {
        guard let room, let web, let from else { return start }
        // The page is in the opening just now; its pane says where it lies otherwise.
        let k = from.bounds.width / max(1, web.bounds.width), wide = web.bounds.width
        let f = web.lay?.at ?? CGRect(x: 0, y: web.lift, width: wide, height: wide * 9 / 16)
        return from.convert(CGRect(x: f.minX * k, y: f.minY * k, width: f.width * k, height: f.height * k), to: room)
    }

    private func put(_ r: CGRect) {
        let k = r.width / max(1, film.width)
        clip.transform = CGAffineTransform(scaleX: k, y: k)
        clip.center = CGPoint(x: r.midX - pane.frame.minX, y: r.midY - pane.frame.minY)
    }
    fileprivate static func between(_ a: CGRect, _ b: CGRect, _ p: Double) -> CGRect {
        func m(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * p }
        let w = m(a.width, b.width), h = m(a.height, b.height)
        return CGRect(x: m(a.midX, b.midX) - w / 2, y: m(a.midY, b.midY) - h / 2, width: w, height: h)
    }

    /// 0 is where it set off, 1 where it is going.
    private func show(_ p: Double, aside x: Double = 0) {
        part = p
        switch way {
        case .grow: put(Self.between(start, whole, p)); night.alpha = p
        case .back: put(Self.between(whole, start, p)); night.alpha = 1 - p
        case .shrink:
            put(Self.between(start, small, p).offsetBy(dx: x * (1 - p), dy: 0))
            still?.alpha = 1 - min(1, p * 1.4)
            clip.layer.cornerRadius = 12 * p / max(0.2, clip.transform.a)
        case .rise:
            put(Self.between(start, own, p))
            front?.alpha = min(1, p * 1.5)
            clip.layer.cornerRadius = 14 * max(0, 1 - p) / max(0.2, clip.transform.a)
        case .off:
            put(start.offsetBy(dx: pane.bounds.width * p, dy: 0))
            list?.alpha = 0.5 + 0.5 * p
        }
    }

    private func follow(_ t: CGPoint, _ high: Double) {
        guard stand == .moving, run == nil else { return }
        // Past the end it gives way a little.
        func soft(_ p: Double) -> Double { p < 0 ? p / (1 - p * 6) : p > 1 ? 1 + (p - 1) / (1 + (p - 1) * 8) : p }
        switch way {
        case .grow: show(soft(-t.y / (high * 0.42)))
        case .back: show(min(1, soft(abs(t.y) / (high * 0.42))))
        // Its middle stays under the finger.
        case .shrink: show(soft(t.y / max(1, small.midY - start.midY)), aside: t.x * 0.8)
        case .rise: break
        case .off: show(max(0, t.x / max(1, pane.bounds.width)))
        }
    }

    /// On its own the rest of the way, as fast as it was let go.
    private func settle(_ goal: Double, _ speed: Double) {
        let left = goal - part, v = abs(left) < 0.001 ? 0 : max(-30, min(30, speed / left)), calm = UIAccessibility.isReduceMotionEnabled
        let a = calm ? UIViewPropertyAnimator(duration: 0.2, curve: .easeOut) : UIViewPropertyAnimator(duration: 0, timingParameters: UISpringTimingParameters(mass: 1, stiffness: 300, damping: 33, initialVelocity: CGVector(dx: v, dy: v)))
        a.isInterruptible = true
        a.addAnimations { self.show(goal) }
        let mine = turns
        a.addCompletion { [weak self] _ in
            guard let self, mine == turns else { return }
            run = nil
            arrived(goal == 1)
        }
        run = a
        a.startAnimation()
    }

    private func arrived(_ there: Bool) {
        switch way {
        case .grow: if there { fill(); harden() } else { lower() }
        case .back: if there { lower() } else { fill() }
        case .shrink: if there { land() } else { lower() }
        case .off: if there { leave() } else { lower() }
        case .rise: if there { land(up: true) } else { lower() }
        }
    }

    private func fill() {
        stand = .full
        filled = alone
        put(whole)
        night.alpha = 1
        tell(true)
    }

    /// The page keeps its buttons and words at the size they have, crisp, and where the screen shows them.
    private func tell(_ on: Bool) {
        guard let web else { return }
        var how = "false"
        if on {
            let r = whole, k = r.width / film.width, seen = r.intersection(area)
            how = "{k:\(k),x:\((seen.minX - r.minX) / k),y:\((seen.minY - r.minY) / k),w:\(seen.width / k),h:\(seen.height / k)}"
        }
        web.callAsyncJavaScript("globalThis.tsugiFilm?.full(\(how))", arguments: [:], in: nil, in: .tsugi) { _ in }
    }

    // MARK: iOS's own full screen

    /// Lies over all windows with pictures only: of the screen as it was, and of the film on its way.
    private final class Veil: UIWindow {
        final class Holder: UIViewController {
            override var prefersStatusBarHidden: Bool { true }
            override var prefersHomeIndicatorAutoHidden: Bool { true }
        }
        let film = UIView(), night = UIView()
        var from = CGRect.zero, to = CGRect.zero
        init(_ scene: UIWindowScene, _ size: CGSize) {
            super.init(windowScene: scene)
            frame = CGRect(origin: .zero, size: size)
            windowLevel = .alert + 1
            backgroundColor = .clear
            let h = Holder()
            h.view.backgroundColor = .clear
            rootViewController = h
            night.backgroundColor = .black
            night.frame = frame
            film.clipsToBounds = true
            h.view.addSubview(night)
            h.view.addSubview(film)
        }
        required init?(coder: NSCoder) { nil }
        func show(_ p: Double) {
            let r = Cinema.between(from, to, p)
            film.bounds = CGRect(origin: .zero, size: from.size)
            film.transform = CGAffineTransform(scaleX: r.width / max(1, from.width), y: r.height / max(1, from.height))
            film.center = CGPoint(x: r.midX, y: r.midY)
            night.alpha = 1 - max(0, min(1, p))
        }
        func off(_ seconds: Double) {
            isUserInteractionEnabled = false
            UIView.animate(withDuration: seconds, delay: 0, options: .curveEaseOut) { self.alpha = 0 } completion: { _ in self.isHidden = true; self.windowScene = nil }
        }
    }

    /// The film fills the screen already. Under a picture of it the page goes over into iOS's full
    /// screen, whose black nobody sees.
    private func harden() {
        guard alone, let room, let tab, let web, let window = room.window, let scene = window.windowScene, let picture = window.snapshotView(afterScreenUpdates: false) else { return }
        let v = Veil(scene, window.bounds.size), back = start, d = desk
        picture.frame = window.bounds
        v.film.isHidden = true
        v.night.addSubview(picture)
        v.isHidden = false
        tell(false)
        lower()
        (stand, filled, alone, self.tab, self.web, start, desk) = (.real, true, true, tab, web, back, d)
        let mine = turns, began = Date.now
        Task {
            await tab.within(3) { try? await web.callAsyncJavaScript("return await globalThis.tsugiFilm?.real(true)", arguments: [:], in: nil, contentWorld: .tsugi) as? Bool }
            for _ in 0..<40 where web.fullscreenState != .inFullscreen { if mine != turns { break }; try? await Task.sleep(for: .milliseconds(30)) }
            guard mine == turns, stand == .real else { return v.off(0.12) }
            if web.fullscreenState == .notInFullscreen {
                // Refused: then it is as large by Tsugi's own means, and a small window only comes by the button.
                Diary.shared.note(.screen, nil, "\(Phone.word)の全画面に入れず、Tsugiの全画面のまま")
                rest()
                if lift(tab, .grow) { show(1); fill() }
                return v.off(0.12)
            }
            // One more moment for the page to be drawn at its new size.
            try? await Task.sleep(for: .milliseconds(110))
            Diary.shared.note(.screen, Int(Date.now.timeIntervalSince(began) * 1000), "入った")
            v.off(0.14)
        }
    }

    /// Back to how it is when nothing is up.
    private func rest() {
        turns += 1
        (stand, filled, leaving) = (.page, false, false)
        (tab, web, from, desk, veil) = (nil, nil, nil, nil, nil)
    }

    /// The film as it stands in full screen, to be moved.
    private func unveil() -> Veil? {
        guard let web, let window = web.window, let scene = window.windowScene else { return nil }
        let b = window.bounds, k = min(b.width / shape, b.height), s = CGSize(width: k * shape, height: k)
        let r = CGRect(x: (b.width - s.width) / 2, y: (b.height - s.height) / 2, width: s.width, height: s.height)
        guard let picture = window.resizableSnapshotView(from: r, afterScreenUpdates: false, withCapInsets: .zero) else { return nil }
        let v = Veil(scene, b.size)
        // The screen turned meanwhile looks different now: then it comes out of the dark.
        if let desk, desk.bounds.size == b.size { v.rootViewController?.view.insertSubview(desk, at: 0) } else { v.backgroundColor = .black }
        picture.frame = CGRect(origin: .zero, size: r.size)
        v.film.addSubview(picture)
        (v.from, v.to) = (r, desk.map { $0.bounds.size == b.size } == true && start.width > 40 ? start : r.insetBy(dx: r.width * 0.2, dy: r.height * 0.2))
        v.show(0)
        v.isHidden = false
        return v
    }

    /// Up or down with a finger, out of full screen.
    private func slip(_ g: UIPanGestureRecognizer) {
        guard !leaving, let view = g.view?.window else { return }
        let t = g.translation(in: view), v = g.velocity(in: view), high = view.bounds.height * 0.42, p = min(1, abs(t.y) / high)
        switch g.state {
        case .began: veil = unveil()
        case .changed: veil?.show(p)
        case .ended, .cancelled, .failed:
            let s = (t.y < 0 ? -v.y : v.y) / high
            if g.state == .ended, s > 0.9 || s > -0.5 && p > 0.32 { return out(s / max(0.05, 1 - p)) }
            guard let w = veil else { return }
            veil = nil
            UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) { w.show(0) } completion: { _ in w.off(0.08) }
        default: break
        }
    }

    private func out(_ speed: Double = 0) {
        guard stand == .real, !leaving, let tab, let web else { return }
        leaving = true
        guard let v = veil ?? unveil() else { return end() }
        veil = v
        let mine = turns, began = Date.now
        var there = false
        let timing = UISpringTimingParameters(mass: 1, stiffness: 300, damping: 33, initialVelocity: CGVector(dx: min(30, speed), dy: min(30, speed)))
        let a = UIAccessibility.isReduceMotionEnabled ? UIViewPropertyAnimator(duration: 0.2, curve: .easeOut) : UIViewPropertyAnimator(duration: 0, timingParameters: timing)
        a.addAnimations { v.show(1) }
        a.addCompletion { _ in there = true }
        a.startAnimation()
        Task {
            if web.fullscreenState == .inFullscreen { await tab.within(2.5) { try? await web.callAsyncJavaScript("return await globalThis.tsugiFilm?.real(false)", arguments: [:], in: nil, contentWorld: .tsugi) as? Bool } }
            for _ in 0..<80 where !there || web.fullscreenState != .notInFullscreen { try? await Task.sleep(for: .milliseconds(25)) }
            guard mine == turns else { return v.off(0.12) }
            // Until the page has its film at its place again.
            for _ in 0..<16 { if let f = web.film, web.window != nil, abs(web.convert(f.at, to: nil).width - v.to.width) < 4 { break }; try? await Task.sleep(for: .milliseconds(30)) }
            if let f = web.film, web.window != nil {
                let r = web.convert(f.at, to: nil)
                if abs(r.minY - v.to.minY) > 1 || abs(r.minX - v.to.minX) > 1 || abs(r.width - v.to.width) > 1 {
                    v.to = r
                    UIView.animate(withDuration: 0.12) { v.show(1) }
                    try? await Task.sleep(for: .milliseconds(120))
                }
            }
            Diary.shared.note(.screen, Int(Date.now.timeIntervalSince(began) * 1000), "戻った")
            tab.lighten("全画面から戻った")
            rest()
            v.off(0.16)
        }
    }

    /// iOS's full screen changes by itself as well: by its own button, for the small window, and back.
    func screen(_ page: PageView) {
        switch page.fullscreenState {
        case .exitingFullscreen where stand == .real && page === web && !leaving:
            if UIApplication.shared.applicationState == .active { out() } else { rest() }
        case .notInFullscreen where stand == .real && page === web && !leaving && veil == nil && page.window != nil && UIApplication.shared.applicationState != .active: rest()
        case .inFullscreen where stand == .page && run == nil:
            guard let tab = page.tab, ShieldCore.site(page.url) == "youtube.com" else { return }
            turns += 1
            (stand, filled, alone, self.tab, web, desk) = (.real, true, true, tab, page, nil)
            shape = (page.lay ?? page.film)?.shape ?? 16.0 / 9
        default: break
        }
    }

    /// At rest where it was going. Only now is YouTube asked for the change of its page: until the film
    /// lies in the same place there, a picture of it does.
    private func land(up: Bool = false) {
        #if targetEnvironment(simulator)
        said += " land"
        #endif
        guard let room, let tab, let web, let picture = clip.snapshotView(afterScreenUpdates: false), let from else { return lower() }
        let at = pane.convert(clip.frame, to: room), pane = from.convert(from.bounds, to: room)
        picture.frame = at
        picture.layer.cornerRadius = up ? 0 : 12
        picture.clipsToBounds = true
        room.addSubview(picture)
        // The page is back in its pane, and what it changes into is not to be seen yet.
        let cover: UIView
        if up, let front { cover = front; cover.frame = pane } else {
            let c = UIImageView(image: list?.image)
            (c.backgroundColor, c.contentMode, c.frame) = (list?.backgroundColor, .scaleToFill, list?.superview?.convert(list!.frame, to: room) ?? pane)
            cover = c
        }
        cover.alpha = 1
        room.insertSubview(cover, belowSubview: picture)
        if !up { tab.filmPage = still; still?.alpha = 1 }
        if up { front = nil }
        lower()
        stand = .moving
        Task {
            var got: CGRect?
            if let n = await tab.within(up ? 3.2 : 2.6, { try? await web.callAsyncJavaScript("return await globalThis.tsugiFilm?.\(up ? "grow" : "small")()", arguments: [:], in: nil, contentWorld: .tsugi) as? [NSNumber] }), n.count == 4 {
                got = CGRect(x: n[0].doubleValue, y: n[1].doubleValue, width: n[2].doubleValue, height: n[3].doubleValue)
                if !up, got!.width < 0.9, got!.width > 0.05 { corner = got }
            }
            let end = got == nil ? at : self.end(of: got!, web, room)
            UIView.animate(withDuration: 0.12, animations: { picture.frame = end }) { _ in
                UIView.animate(withDuration: 0.16, animations: { cover.alpha = 0; picture.alpha = 0 }) { _ in
                    cover.removeFromSuperview()
                    picture.removeFromSuperview()
                    if self.stand == .moving, self.tab == nil { self.stand = .page }
                    tab.lighten(up ? "大きくした" : "小さくした")
                }
            }
        }
    }
    private func end(of c: CGRect, _ web: PageView, _ room: UIView) -> CGRect { web.superview == nil ? .zero : web.convert(web.place(c), to: room) }

    /// A Short pushed off to the right: the page it was opened from is there.
    private func leave() {
        guard let room, let web, let list else { return lower() }
        let cover = UIImageView(image: list.image)
        (cover.backgroundColor, cover.contentMode, cover.frame) = (list.backgroundColor, .scaleToFill, list.convert(list.bounds, to: room))
        room.addSubview(cover)
        let gone = web.url
        web.callAsyncJavaScript("globalThis.tsugiFilm?.quiet()", arguments: [:], in: nil, in: .tsugi) { _ in }
        lower()
        stand = .moving
        // However many were looked at since: back to where the first one was opened.
        if let b = web.backForwardList.backList.last(where: { !$0.url.path().hasPrefix("/shorts") }) { web.go(to: b) } else if web.canGoBack, web.backForwardList.backItem?.url.path().hasPrefix("/shorts") != true { web.goBack() } else {
            // Opened by itself, with nothing before it: then YouTube's first page.
            web.load(URLRequest(url: URL(string: "https://\(gone?.host() ?? "www.youtube.com")/")!))
        }
        Task {
            for _ in 0..<30 { try? await Task.sleep(for: .milliseconds(40)); if web.url != gone { break } }
            // YouTube puts the page together again after its address has changed.
            try? await Task.sleep(for: .milliseconds(220))
            UIView.animate(withDuration: 0.18, animations: { cover.alpha = 0 }) { _ in
                cover.removeFromSuperview()
                if self.stand == .moving, self.tab == nil { self.stand = .page }
            }
        }
    }

    /// The page has another film, or its film another shape or place.
    func changed(_ page: PageView) {
        guard page === web, stand == .full, run == nil else { return }
        guard let f = page.film else { return end() }
        guard f.at != film || abs(f.shape - shape) > 0.01 else { return }
        (film, shape) = (f.at, f.shape)
        clip.transform = .identity
        clip.bounds.size = film.size
        page.center = CGPoint(x: page.bounds.width / 2 - film.minX, y: page.bounds.height / 2 - film.minY)
        fill()
    }

    /// Lies over everything, and is only there while a film does.
    final class Room: UIView {
        private var last = CGSize.zero
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { Cinema.shared.stand != .page && !Cinema.shared.idle && Cinema.shared.area.contains(point) }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != last else { return }
            last = bounds.size
            Cinema.shared.turned()
        }
        @objc func pulled(_ g: UIPanGestureRecognizer) { Cinema.shared.moved(g, nil) }
        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { !(g is UIPanGestureRecognizer) || Cinema.shared.free }
    }
    private var idle: Bool { web == nil }
    fileprivate var free: Bool { web?.pressing != true }
    private func turned() {
        guard let room, stand != .page, web != nil else { return }
        // A pane's own size comes a moment later, and with it another place for the film.
        guard stand == .full, alone else { return end() }
        (area, pane.frame, night.frame) = (room.bounds, room.bounds, room.bounds)
        fill()
    }
}

/// A finger on the film, up or down. The page doesn't hear of it any more once it is one.
final class FilmPull: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var page: PageView?

    init(_ page: PageView) {
        self.page = page
        super.init(target: nil, action: nil)
        maximumNumberOfTouches = 1
        allowedScrollTypesMask = []
        delegate = self
        addTarget(self, action: #selector(pulled))
    }
    @objc private func pulled() { Cinema.shared.moved(self, page) }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let page, page.moves, !page.talks(touch.location(in: page)) else { return false }
        return page.reels || Cinema.shared.full || page.film?.at.contains(touch.location(in: page)) == true
    }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { page.map { Cinema.shared.takes(self, $0) } ?? false }
    /// The page's own scrolling waits for it: it knows after a few points whether it is meant. Also among Shorts, whose
    /// column otherwise took a finger that went off to the right about every second time.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
}

struct CinemaView: UIViewRepresentable {
    func makeUIView(context: Context) -> Cinema.Room {
        let v = Cinema.Room()
        v.backgroundColor = .clear
        let g = UIPanGestureRecognizer(target: v, action: #selector(Cinema.Room.pulled))
        g.maximumNumberOfTouches = 1
        v.addGestureRecognizer(g)
        Cinema.shared.room = v
        return v
    }
    func updateUIView(_ v: Cinema.Room, context: Context) {}
}
