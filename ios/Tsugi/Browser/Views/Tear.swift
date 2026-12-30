import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// The bar on top is torn in the middle with two fingers and put away to both sides. A sweep in
/// from the upper left or right border brings the halves back. Between the fingers it is a picture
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
    @ObservationIgnored private var turn = 0

    private var browser: Browser { .shared }
    private var calm: Bool { UIAccessibility.isReduceMotionEnabled }
    /// Both halves are outside.
    var full: Double { zone.width * 1.12 }

    func may(_ p: CGPoint) -> Bool { !browser.bare && !browser.typing && !browser.overview && !on && zone.contains(p) }

    func begin() {
        turn += 1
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
        guard on, !calm else { on = false; browser.bare = true; return }
        withAnimation(.easeOut(duration: 0.16)) { gap = 16 }
        let mine = turn
        Task { try? await Task.sleep(for: .milliseconds(170)); if mine == turn { away() } }
    }

    private func away() {
        UIImpactFeedbackGenerator(style: Theme.skin == .obsidian ? .rigid : .soft).impactOccurred()
        browser.bare = true
        finish(at: full, in: 0.34, .easeIn(duration: 0.34)) {}
    }

    private func heal() { finish(at: 0, in: 0.3, .spring(duration: 0.3, bounce: 0.2)) {} }

    private func finish(at end: Double, in seconds: Double, _ how: Animation, then: @escaping () -> Void) {
        turn += 1
        let mine = turn
        withAnimation(how) { gap = end }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard mine == turn else { return }
            on = false
            then()
        }
    }

    // MARK: Back again

    /// False: there's no picture that fits, so the bar just comes.
    func call() -> Bool {
        turn += 1
        guard browser.bare, let picture, !calm, abs(picture.size.width - (window?.bounds.width ?? 0)) < 1 else { return false }
        (gap, on) = (full, true)
        return true
    }
    func come(_ d: Double) { if on { gap = full * (1 - min(1, max(0, d) / (zone.width * 0.4))) } }
    func settle(_ yes: Bool) {
        guard on else { if yes { browser.bare = false }; return }
        guard yes else { return finish(at: full, in: 0.25, .easeIn(duration: 0.25)) {} }
        finish(at: 0, in: 0.26, .spring(duration: 0.3, bounce: 0.1)) { [self] in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            browser.bare = false
        }
    }
    func back() { let drawn = call(); if drawn { settle(true) } else { browser.bare = false } }

    private func shot(_ window: UIWindow) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        (format.opaque, format.scale, format.preferredRange) = (true, window.traitCollection.displayScale, .standard)
        return UIGraphicsImageRenderer(size: CGSize(width: window.bounds.width, height: zone.maxY), format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }
}

/// The two halves, each look with its own way of breaking.
struct Torn: View {
    var tear = Tear.shared
    var body: some View {
        if tear.on, let p = tear.picture {
            let gap = tear.gap, size = p.size
            ZStack(alignment: .topLeading) {
                half(p, left: true, gap).offset(x: -gap / 2)
                half(p, left: false, gap).offset(x: gap / 2)
                if Theme.skin == .liquid, gap < 110 {
                    Color.clear.frame(width: gap + 60, height: size.height).glassEffect(.regular, in: Neck(gap: gap)).offset(x: size.width / 2 - gap / 2 - 30)
                }
                if Theme.skin == .comb { bits(gap, size) }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func half(_ p: UIImage, left: Bool, _ gap: Double) -> some View {
        let round = Theme.skin == .liquid ? min(Double(p.size.height) * 0.42, gap * 0.5) : 0.0
        return Image(uiImage: p).frame(width: p.size.width, height: p.size.height)
            .clipShape(Half(left: left, skin: Theme.skin, round: round))
            .overlay {
                // The light in the crack: there at once, gone when the halves are far apart.
                if Theme.skin != .liquid {
                    Rim(left: left, skin: Theme.skin).stroke(Theme.goldFill, style: StrokeStyle(lineWidth: Theme.skin == .lumen ? 1 : 1.6, lineJoin: Theme.skin == .lumen ? .round : .miter))
                        .opacity(min(1, gap / 8) * max(0, 1 - gap / (Double(p.size.width) * 0.8)))
                }
            }
            .shadow(color: .black.opacity(0.35 * min(1, gap / 40)), radius: 8, y: 2)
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
    var round: Double
    var animatableData: Double { get { round } set { round = newValue } }
    func path(in r: CGRect) -> Path {
        if round > 0 {
            let box = CGRect(x: left ? r.minX : r.midX, y: r.minY, width: r.width / 2, height: r.height)
            return UnevenRoundedRectangle(bottomLeadingRadius: left ? 0 : round, bottomTrailingRadius: left ? round : 0, topTrailingRadius: 0, style: .continuous).path(in: box)
        }
        var p = Path(), line = Crack.points(skin, r.size)
        line.append(CGPoint(x: left ? r.minX : r.maxX, y: r.maxY))
        line.append(CGPoint(x: left ? r.minX : r.maxX, y: r.minY))
        p.addLines(line)
        p.closeSubpath()
        return p
    }
}

/// A drop between the halves: drawn out it gets thin in the middle, and then it parts.
private struct Neck: Shape {
    var gap: Double
    var animatableData: Double { get { gap } set { gap = newValue } }
    func path(in r: CGRect) -> Path {
        let k = pow(max(0, 1 - gap / 110), 1.4), bottom = Double(r.maxY) - 6, top = bottom - 42, mid = (top + bottom) / 2, thin = 21 * k, near = Double(r.minX), far = Double(r.maxX), half = Double(r.midX)
        var p = Path()
        p.move(to: CGPoint(x: near, y: top))
        p.addQuadCurve(to: CGPoint(x: half, y: mid - thin), control: CGPoint(x: near + 30, y: top + (1 - k) * 12))
        p.addQuadCurve(to: CGPoint(x: far, y: top), control: CGPoint(x: far - 30, y: top + (1 - k) * 12))
        p.addLine(to: CGPoint(x: far, y: bottom))
        p.addQuadCurve(to: CGPoint(x: half, y: mid + thin), control: CGPoint(x: far - 30, y: bottom - (1 - k) * 12))
        p.addQuadCurve(to: CGPoint(x: near, y: bottom), control: CGPoint(x: near + 30, y: bottom - (1 - k) * 12))
        p.closeSubpath()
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

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            for g in [spread, sweep] as [UIGestureRecognizer] {
                g.view?.removeGestureRecognizer(g)
                g.delegate = self
                window?.addGestureRecognizer(g)
            }
            sweep.maximumNumberOfTouches = 1
            Tear.shared.window = window
        }

        @objc private func spreading(_ g: Spread) {
            let t = Tear.shared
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

        /// The borders, but only their upper part: below it they lead to the pages before and after.
        static func corner(_ p: CGPoint, _ width: Double) -> Bool { p.y < 150 && (p.x < 30 || p.x > width - 30) }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let p = touch.location(in: nil)
            if g === spread { return spread.busy || Tear.shared.may(p) }
            guard Browser.shared.bare, !Tear.shared.on, let window, Self.corner(p, window.bounds.width) else { return false }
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
    }
}
