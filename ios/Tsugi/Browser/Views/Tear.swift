import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The bar on top, and on an iPhone the one below, is torn in the middle with two fingers and put away to both sides. A sweep in
/// from the left or right border, where it was, brings the halves back. Between the fingers it is a picture
/// of the bar that comes apart; the page learns of its new room only once.
@MainActor @Observable
final class Tear {
    static let shared = Tear()
    /// How far the halves are apart. Nothing is drawn while there is no picture.
    private(set) var gap = 0.0
    private(set) var picture: UIImage?
    private(set) var on = false
    @ObservationIgnored weak var window: UIWindow?
    /// The bar, in the window, from its upper border.
    @ObservationIgnored var zone = CGRect.zero
    /// On an iPhone: where its rows begin. They may be there before the window is known.
    @ObservationIgnored private var top = 0.0
    func rows(from y: Double) { top = y; measure() }
    func measure() {
        guard Phone.on, let all = window?.bounds, top > 0, top < all.height else { return }
        zone = CGRect(x: 0, y: top, width: all.width, height: all.height - top)
    }
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var lid: UIWindow?
    @ObservationIgnored private var link: CADisplayLink?
    /// On its way back, as far as the finger has brought it, and what the finger decided meanwhile.
    @ObservationIgnored private var coming = false
    @ObservationIgnored private var reach = 0.0
    @ObservationIgnored private var wanted: Bool?

    private var browser: Browser { .shared }
    /// The bar takes its place without being seen to.
    var quiet: Bool { coming || on }
    /// The page makes room for it at once as well, still under the lid.
    var sudden: Bool { coming }
    private var calm: Bool { UIAccessibility.isReduceMotionEnabled }
    /// Both halves are outside.
    var full: Double { zone.width * 1.12 }

    func may(_ p: CGPoint) -> Bool { Theme.skin != .plain && !browser.bare && !browser.typing && !browser.overview && !on && zone.contains(p) }

    func begin() {
        turn += 1
        (coming, wanted) = (false, nil)
        lift()
        guard let window, zone.width > 100, let image = shot(window) else { return }
        (picture, gap, on) = (image, 0, true)
    }

    func pull(_ d: Double) { if on { gap = max(0, d) } }

    func release(_ speed: Double) {
        guard on else { return }
        if gap > 120 || speed > 700 && gap > 24 { away() } else { heal() }
    }

    /// From the menu, for those who can't or don't want to use two fingers.
    func alone() {
        guard !browser.bare else { return }
        begin()
        guard on, !calm else { on = false; browser.bare = true; hint(); return }
        gap = 1
        away()
    }

    /// On an iPhone nothing is left on the page to get the bars back with. How it is done is said the first few times.
    private func hint() {
        let said = UserDefaults.standard.integer(forKey: "tear.said")
        guard Phone.on, said < 3 else { return }
        UserDefaults.standard.set(said + 1, forKey: "tear.said")
        browser.say(Notice(kind: .word, words: "左下か右下の端から内側へなでると、バーが戻ります"))
    }

    private func away() {
        Buzz.hit(Theme.skin == .obsidian ? .rigid : .soft)
        // The halves leave over the plain colour; only then the page takes the room, in one move.
        finish(at: full, in: 0.3, soft: false) { [self] in leave() }
    }

    /// The page takes the bar's room at once, under a picture of the plain colour that then melts away.
    private func leave() {
        lift()
        if !calm, let window, let before = shot(window) { cover(window, before) }
        (coming, turn) = (true, turn + 1)
        let mine = turn
        browser.bare = true
        hint()
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            if mine == turn { coming = false }
            guard let old = lid else { return }
            UIView.animate(withDuration: 0.24, delay: 0, options: .curveEaseOut) { old.alpha = 0 } completion: { _ in
                old.isHidden = true
                if self.lid === old { self.lid = nil }
            }
        }
    }

    /// The clock keeps its colour under it.
    private final class Holder: UIViewController { override var preferredStatusBarStyle: UIStatusBarStyle { ClockInk.style } }

    private func cover(_ window: UIWindow, _ picture: UIImage) {
        guard let scene = window.windowScene else { return }
        let cover = UIWindow(windowScene: scene)
        cover.frame = CGRect(origin: CGPoint(x: 0, y: zone.minY), size: picture.size)
        cover.windowLevel = window.windowLevel + 1
        cover.backgroundColor = .clear
        cover.isUserInteractionEnabled = false
        let holder = Holder()
        holder.view.backgroundColor = .clear
        holder.view.addSubview(UIImageView(image: picture))
        cover.rootViewController = holder
        cover.isHidden = false
        lid = cover
    }

    private func heal() { finish(at: 0, in: 0.24, soft: true) {} }

    /// Picture by picture and by the clock: what comes afterwards comes exactly when the halves are
    /// there, and nothing of them fades into anything else.
    private func finish(at end: Double, in seconds: Double, soft: Bool, then: @escaping () -> Void) {
        turn += 1
        let mine = turn, start = gap, began = CACurrentMediaTime()
        link?.invalidate()
        let l = CADisplayLink(target: Beat { [weak self] _ in
            guard let self else { return }
            guard mine == turn, on else { link?.invalidate(); link = nil; return }
            let t = min(1, (CACurrentMediaTime() - began) / seconds), k = soft ? 1 - pow(1 - t, 3) : t * t
            gap = start + (end - start) * k
            guard t >= 1 else { return }
            link?.invalidate(); link = nil
            // Together: the bar isn't to be seen again in between.
            then()
            on = false
        }, selector: #selector(Beat.tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
    }

    // MARK: Back again

    /// The bar takes its place again at once, unseen: a lid shows the screen as it was until there is a
    /// picture of the bar as it is now, with this page's name and colours. An old one would look
    /// pasted on. False: it can't be drawn, so the bar just comes.
    func call() -> Bool {
        turn += 1
        guard browser.bare, !calm, let window, zone.height > 40, abs(zone.width - window.bounds.width) < 1, let before = shot(window) else { return false }
        let mine = turn
        lift()
        cover(window, before)
        (coming, reach) = (true, 0)
        browser.bare = false
        Task {
            try? await Task.sleep(for: .milliseconds(34))
            guard mine == turn, coming, let image = shot(window, fresh: true) else { return lift() }
            (picture, on) = (image, true)
            gap = full * (1 - reach)
            try? await Task.sleep(for: .milliseconds(17))
            lift()
            if let yes = wanted { wanted = nil; settle(yes) }
        }
        return true
    }
    private func lift() { lid?.isHidden = true; lid = nil }
    func come(_ d: Double) {
        reach = min(1, max(0, d) / (zone.width * 0.4))
        if on { gap = full * (1 - reach) }
    }
    func settle(_ yes: Bool) {
        // The finger was quicker than the picture.
        if coming, !on { wanted = yes; return }
        guard on else { if yes { browser.bare = false }; return }
        coming = false
        guard yes else { return finish(at: full, in: 0.22, soft: false) { [self] in leave() } }
        finish(at: 0, in: 0.28, soft: true) { Buzz.hit(.light) }
    }
    func back() { if call() { wanted = true } else { withAnimation(.easeOut(duration: 0.25)) { browser.bare = false } } }

    private func shot(_ window: UIWindow, fresh: Bool = false) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        (format.opaque, format.scale, format.preferredRange) = (true, window.traitCollection.displayScale, .standard)
        return UIGraphicsImageRenderer(size: CGSize(width: window.bounds.width, height: zone.height), format: format).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: 0, dy: -zone.minY), afterScreenUpdates: fresh)
        }
    }
}

/// The two halves, each look with its own way of breaking. They lie on the same colour that goes on
/// behind them, so that nothing of them is to be seen but the bar itself coming apart.
struct Torn: View {
    var tear = Tear.shared
    @AppStorage(Wish.roof) private var dynamic = true
    var body: some View {
        if tear.on, let p = tear.picture {
            let gap = tear.gap, size = p.size
            ZStack(alignment: .topLeading) {
                // Whole as long as it is whole: no line down the middle.
                if gap < 0.75 { Image(uiImage: p) } else {
                    half(p, left: true, gap).offset(x: -gap / 2)
                    half(p, left: false, gap).offset(x: gap / 2)
                    if Theme.skin == .comb { bits(gap, size) }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .offset(y: tear.zone.minY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.identity)
        }
    }

    private func half(_ p: UIImage, left: Bool, _ gap: Double) -> some View {
        let skin = Theme.skin, soft = min(1, gap / 46)
        return Image(uiImage: p).frame(width: p.size.width, height: p.size.height)
            .clipShape(Half(left: left, skin: skin, soft: soft))
            .overlay {
                if skin == .liquid, !Phone.on {
                    // The drop closes at its new end.
                    Cap(left: left, soft: soft).stroke(Color.primary.opacity(0.28), lineWidth: 1).opacity(soft)
                        .environment(\.colorScheme, Browser.shared.above ?? Look.shared.scheme)
                } else {
                    // The light in the crack: there at once, gone when the halves are far apart.
                    Rim(left: left, skin: skin).stroke(Theme.goldFill, style: StrokeStyle(lineWidth: skin == .lumen ? 1 : 1.6, lineJoin: skin == .lumen ? .round : .miter))
                        .opacity(min(1, gap / 8) * max(0, 1 - gap / (Double(p.size.width) * 0.8)))
                }
            }
            .shadow(color: .black.opacity(dynamic ? 0 : 0.35 * min(1, gap / 40)), radius: 8, y: 2)
    }

    /// A few cells come loose between the halves and are gone soon.
    private func bits(_ gap: Double, _ size: CGSize) -> some View {
        let left = max(0, 1 - gap / 260)
        return ZStack {
            ForEach(0..<5, id: \.self) { i in
                let at = [(-0.28, 0.2), (0.22, 0.34), (-0.05, 0.55), (0.3, 0.72), (-0.24, 0.86)][i]
                Hexagon().stroke(Theme.goldFill, lineWidth: 1.2).background { Hexagon().fill(Theme.stone) }
                    .frame(width: 15, height: 13)
                    .scaleEffect(left * min(1, gap / 20))
                    .offset(x: at.0 * gap, y: (at.1 - 0.5) * Double(size.height))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private struct Hexagon: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.addLines([(0.25, 0.0), (0.75, 0), (1, 0.5), (0.75, 1), (0.25, 1), (0, 0.5)].map { CGPoint(x: r.minX + r.width * $0.0, y: r.minY + r.height * $0.1) })
            p.closeSubpath()
            return p
        }
    }
}

/// The line both halves share, from top to bottom, around the middle.
enum Crack {
    static func points(_ skin: Skin, _ size: CGSize) -> [CGPoint] {
        let mid = Double(size.width) / 2, h = Double(size.height)
        switch skin {
        case .obsidian: return [(0.0, 4.0), (0.13, -6), (0.29, 7), (0.41, -2), (0.58, 9), (0.73, -7), (0.87, 4), (1, -3)].map { CGPoint(x: mid + $0.1, y: h * $0.0) }
        case .comb:
            // Along the borders of cells that lie on their sides.
            let r = 9.0, step = r * 0.866
            let out = [0, r / 2, r / 2, 0]
            return (0...Int((h / step).rounded(.up))).map { i in CGPoint(x: mid + out[i % 4], y: min(h, Double(i) * step)) }
        default: return [CGPoint(x: mid, y: 0), CGPoint(x: mid, y: h)]
        }
    }
}

private struct Rim: Shape {
    var left: Bool
    var skin: Skin
    func path(in r: CGRect) -> Path { var p = Path(); p.addLines(Crack.points(skin, r.size)); return p }
}

private struct Half: Shape {
    var left: Bool
    var skin: Skin
    /// How round the end has become, in the glass look.
    var soft: Double
    var animatableData: Double { get { soft } set { soft = newValue } }
    func path(in r: CGRect) -> Path {
        if skin == .liquid, !Phone.on {
            // Above and below the field there is only the ground; the field itself ends round.
            // The field's own thin edge stands a little outside of it. It ends round with the field:
            // cut off straight, it stayed as a line on each side of the gap.
            let slab = Cap.slab(r).insetBy(dx: 0, dy: -2), far = left ? r.minX : r.maxX, mid = r.midX, k = slab.height / 2 * soft
            var p = Path(CGRect(x: min(far, mid), y: r.minY, width: abs(mid - far), height: slab.minY - r.minY))
            p.addRect(CGRect(x: min(far, mid), y: slab.maxY, width: abs(mid - far), height: r.maxY - slab.maxY))
            p.addPath(UnevenRoundedRectangle(topLeadingRadius: left ? 0 : k, bottomLeadingRadius: left ? 0 : k, bottomTrailingRadius: left ? k : 0, topTrailingRadius: left ? k : 0, style: .circular)
                .path(in: CGRect(x: min(far, mid), y: slab.minY, width: abs(mid - far), height: slab.height)))
            return p
        }
        var p = Path(), line = Crack.points(skin, r.size)
        line.append(CGPoint(x: left ? r.minX : r.maxX, y: r.maxY))
        line.append(CGPoint(x: left ? r.minX : r.maxX, y: r.minY))
        p.addLines(line)
        p.closeSubpath()
        return p
    }
}

/// The new round end of one half of the field.
private struct Cap: Shape {
    var left: Bool
    var soft: Double
    var animatableData: Double { get { soft } set { soft = newValue } }
    /// Where the field stands in the bar.
    static func slab(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: r.maxY - 49, width: r.width, height: 42) }
    func path(in r: CGRect) -> Path {
        let s = Self.slab(r).insetBy(dx: 0, dy: 0.5), k = s.height / 2 * soft, x = r.midX + (left ? -0.5 : 0.5), d = left ? -1.0 : 1.0
        var p = Path()
        p.move(to: CGPoint(x: x + d * k, y: s.minY))
        p.addArc(tangent1End: CGPoint(x: x, y: s.minY), tangent2End: CGPoint(x: x, y: s.midY), radius: k)
        p.addLine(to: CGPoint(x: x, y: s.maxY - k))
        p.addArc(tangent1End: CGPoint(x: x, y: s.maxY), tangent2End: CGPoint(x: x + d * k, y: s.maxY), radius: k)
        return p
    }
}

/// Hangs the two gestures on the window, so that they work over the page as well as over the keys.
struct TearHands: UIViewRepresentable {
    func makeUIView(context: Context) -> Hands { Hands() }
    func updateUIView(_ v: Hands, context: Context) {}

    final class Hands: UIView, UIGestureRecognizerDelegate {
        private lazy var spread = Spread(target: self, action: #selector(spreading))
        private lazy var sweep = UIPanGestureRecognizer(target: self, action: #selector(sweeping))
        private var from = 1.0
        private lazy var uproot = Uproot()

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            uproot.view?.removeGestureRecognizer(uproot)
            window?.addGestureRecognizer(uproot)
            for g in [spread, sweep] as [UIGestureRecognizer] {
                g.view?.removeGestureRecognizer(g)
                g.delegate = self
                window?.addGestureRecognizer(g)
            }
            sweep.maximumNumberOfTouches = 1
            guard let window else { return }
            Tear.shared.window = window
            Tear.shared.measure()
        }

        @objc private func spreading(_ g: Spread) {
            let t = Tear.shared
            #if targetEnvironment(simulator)
            try? "state \(g.state.rawValue) gap \(Int(g.gap)) speed \(Int(g.speed)) on \(t.on)\n".write(toFile: "/tmp/tsugi-shots/tear.txt", atomically: true, encoding: .utf8)
            #endif
            switch g.state {
            case .began: t.begin(); t.pull(g.gap)
            case .changed: t.pull(g.gap)
            case .ended: t.release(g.speed)
            case .cancelled, .failed: t.release(0)
            default: break
            }
        }

        @objc private func sweeping(_ g: UIPanGestureRecognizer) {
            let t = Tear.shared, d = Double(g.translation(in: nil).x) * from
            switch g.state {
            case .began: _ = t.call()
            case .changed: t.come(d)
            case .ended: t.settle(d > 80 || Double(g.velocity(in: nil).x) * from > 500)
            case .cancelled, .failed: t.settle(false)
            default: break
            }
        }

        /// The borders, but only their upper part, on an iPhone the lower one: elsewhere they lead to the pages before
        /// and after. At the right the memo lies right above it.
        static func corner(_ p: CGPoint, _ all: CGSize) -> Bool { Phone.on ? p.x < 30 && p.y > all.height - 170 || p.x > all.width - 30 && p.y > all.height - EdgePull.end : p.y < 150 && (p.x < 30 || p.x > all.width - 30) }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let p = touch.location(in: nil)
            if g === spread { return spread.busy || Tear.shared.may(p) }
            guard Theme.skin != .plain, Browser.shared.bare, !Tear.shared.on, let window, Self.corner(p, window.bounds.size) else { return false }
            from = p.x < window.bounds.midX ? 1 : -1
            return true
        }
        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard g === sweep else { return true }
            let v = sweep.velocity(in: nil)
            return abs(v.x) > abs(v.y) && Double(v.x) * from > 0
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { false }
        /// Going back and scrolling wait for the sweep; it says at once whether it's meant.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { g === sweep && o is UIPanGestureRecognizer && o !== sweep }
    }

    /// Two fingers on the bar that move apart sideways.
    final class Spread: UIGestureRecognizer {
        private var held: [UITouch] = []
        private var start = 0.0, last = (gap: 0.0, at: 0.0)
        private(set) var gap = 0.0, speed = 0.0
        var busy: Bool { !held.isEmpty }

        private var apart: Double { held.count == 2 ? Double(abs(held[0].location(in: nil).x - held[1].location(in: nil).x)) : 0 }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for t in touches { if held.count < 2 { held.append(t) } else { ignore(t, for: event) } }
            if held.count == 2, state == .possible { start = apart }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard held.count == 2 else { return }
            let d = apart - start, now = event.timestamp
            if state == .possible {
                guard d > 14 else { return }
                start += 14; gap = 0; last = (0, now); state = .began
            } else {
                gap = max(0, d)
                if now - last.at > 0.02 { speed = (gap - last.gap) / (now - last.at); last = (gap, now) }
                state = .changed
            }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { over(touches, .ended) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { over(touches, .cancelled) }
        private func over(_ touches: Set<UITouch>, _ how: UIGestureRecognizer.State) {
            guard held.contains(where: touches.contains) else { return }
            if state == .began || state == .changed { state = how } else { held.removeAll(where: touches.contains); if held.isEmpty { state = .failed } }
        }
        override func reset() { super.reset(); held = []; (start, gap, speed) = (0, 0, 0) }
        /// Two fingers that move apart on the bar mean nothing else; the tabs there would be scrolled by them.
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { true }
    }
}
