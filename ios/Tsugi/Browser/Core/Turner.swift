import MetalKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// Changes one tab's page for the next with the look's own drawing. It works on pictures of both
/// pages: the real one moves on behind them and is shown once it is there.
@MainActor
final class Turner: NSObject {
    unowned let tab: Tab
    /// Lies over the page and holds the drawing while there is one.
    let stage = Stage()

    private var glass: MTKView?
    private var sway: Sway?
    private var textures: [MTLTexture] = []
    private var last = 0.0
    private var arrive: (() -> Void)?
    private var ending = false
    private var turn = 0
    /// The page that was set off for has begun to show.
    var landed = false
    /// Pages this tab has shown, by their place in its history. A few, because each is as large as the screen.
    private var seen: [(item: WKBackForwardListItem, image: CGImage)] = []

    init(_ tab: Tab) {
        self.tab = tab
        super.init()
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.seen = [] }
        }
    }

    var ours: Bool { Theme.skin.turns && !UIAccessibility.isReduceMotionEnabled && Glimmer.shared.turning != nil }
    var busy: Bool { sway != nil }

    // MARK: What starts it

    /// A tap on an arrow. False: it can't be drawn, so the page just changes.
    func arrow(_ way: Double) -> Bool {
        guard ours, !busy, let web = tab.web, let item = way < 0 ? web.backForwardList.backItem : web.backForwardList.forwardItem, let old = shot() else { return false }
        keep(old)
        let size = stage.bounds.size, comb = Theme.skin == .comb
        begin(Sway(comb ? .band : .glass, way: way, size: size, at: CGPoint(x: way > 0 ? size.width : 0, y: size.height * 0.55), alone: !comb), old, picture(of: item) ?? card(item.url), nil)
        if way < 0 { web.goBack() } else { web.goForward() }
        return true
    }

    /// A favourite was tapped at `place`, a point of the window.
    func open(_ url: URL, from place: CGPoint, size: Double) -> Bool {
        guard ours, !busy, let old = shot() else { return false }
        begin(Sway(Theme.skin == .comb ? .portal : .drop, way: 1, size: stage.bounds.size, at: stage.convert(place, from: nil), seed: size), old, card(url), nil)
        tab.load(url)
        return true
    }

    /// The pans that lie on the page, from its left and its right border.
    func pan(on view: UIView) {
        let g = Pull(target: self, action: #selector(pulled))
        g.maximumNumberOfTouches = 1
        g.delegate = self
        view.addGestureRecognizer(g)
    }

    private final class Pull: UIPanGestureRecognizer { var way = -1.0 }

    @objc private func pulled(_ g: Pull) {
        guard let view = g.view else { return }
        let p = g.location(in: view)
        switch g.state {
        case .began:
            guard !busy, let web = tab.web, let item = g.way < 0 ? web.backForwardList.backItem : web.backForwardList.forwardItem, let old = shot() else { g.state = .cancelled; return }
            keep(old)
            let way = g.way
            var s = Sway(Theme.skin == .comb ? .rope : .glass, way: way, size: stage.bounds.size, at: CGPoint(x: way < 0 ? 0 : stage.bounds.width, y: p.y), held: true)
            s.drag(to: p)
            begin(s, old, picture(of: item) ?? card(item.url)) { [weak self] in
                if way < 0 { self?.tab.web?.goBack() } else { self?.tab.web?.goForward() }
            }
        case .changed: sway?.drag(to: p)
        case .ended, .cancelled, .failed:
            sway?.release(g.velocity(in: view).x, cancelled: g.state != .ended)
            // The page sets off while the last of it is still being drawn.
            if sway?.goal == true { arrive?() }
            arrive = nil
            limit()
        default: break
        }
    }

    // MARK: Drawing it

    private func begin(_ s: Sway, _ old: CGImage, _ new: CGImage?, _ arrive: (() -> Void)?) {
        guard let new, let a = Glimmer.shared.texture(old), let b = Glimmer.shared.texture(new) else { return }
        let v = glass ?? Glimmer.shared.view()
        glass = v
        v.delegate = self
        v.preferredFramesPerSecond = 120
        v.frame = stage.bounds
        v.alpha = 1
        stage.addSubview(v)
        (textures, self.arrive, sway, ending, landed) = ([a, b], arrive, s, false, false)
        last = CACurrentMediaTime()
        // The first frame is the old page as it was, so nothing blinks.
        v.draw()
        v.isPaused = false
        if !s.held || s.alone { limit() }
    }

    /// Whatever happens to the drawing, the page doesn't stay behind it.
    private func limit() {
        turn += 1
        let mine = turn
        Task {
            try? await Task.sleep(for: .seconds(5))
            guard mine == turn, sway != nil else { return }
            glass?.isPaused = true
            glass?.removeFromSuperview()
            (sway, textures, arrive, ending) = (nil, [], nil, false)
        }
    }

    /// The new page's picture stays until the page itself is there.
    private func finish() {
        guard !ending else { return }
        ending = true
        glass?.isPaused = true
        let went = sway?.goal == true
        Task {
            if went {
                // Some pages change without loading; those are there at once.
                for i in 0..<45 {
                    if landed || tab.trouble != nil || (i > 7 && !tab.loading) { break }
                    try? await Task.sleep(for: .milliseconds(40))
                }
                try? await Task.sleep(for: .milliseconds(90))
            }
            let v = glass
            UIView.animate(withDuration: went ? 0.2 : 0.08, animations: { v?.alpha = 0 }) { _ in
                v?.removeFromSuperview()
                self.sway = nil
                self.textures = []
            }
        }
    }

    // MARK: Pictures

    /// The pane as it stands on the screen.
    private func shot() -> CGImage? {
        guard let window = stage.window, stage.bounds.width > 20, stage.bounds.height > 20 else { return nil }
        Pulse.shared.at("画面の写し")
        let f = stage.convert(stage.bounds, to: nil), format = UIGraphicsImageRendererFormat()
        (format.opaque, format.scale, format.preferredRange) = (true, window.traitCollection.displayScale, .standard)
        return UIGraphicsImageRenderer(size: f.size, format: format).image { _ in
            window.drawHierarchy(in: CGRect(x: -f.minX, y: -f.minY, width: window.bounds.width, height: window.bounds.height), afterScreenUpdates: false)
        }.cgImage
    }

    private func keep(_ image: CGImage, as item: WKBackForwardListItem? = nil) {
        guard let item = item ?? tab.web?.backForwardList.currentItem else { return }
        seen.removeAll { $0.item === item }
        seen.append((item, image))
        if seen.count > 4 { seen.removeFirst() }
    }

    /// The page is about to be left through a link.
    func leaving() {
        guard ours, !busy, let web = tab.web, let item = web.backForwardList.currentItem, web.bounds.width > 20, stage.window != nil else { return }
        let c = WKSnapshotConfiguration()
        c.afterScreenUpdates = false
        web.takeSnapshot(with: c) { [weak self] image, _ in
            if let image = image?.cgImage { self?.keep(image, as: item) }
        }
    }

    private func picture(of item: WKBackForwardListItem) -> CGImage? {
        let p = seen.last { $0.item === item }?.image ?? seen.last { $0.item.url == item.url }?.image
        // One from before the iPad was turned would be drawn out of shape.
        guard let p, stage.bounds.width > 0 else { return nil }
        return abs(Double(p.width) / Double(p.height) / (stage.bounds.width / stage.bounds.height) - 1) < 0.03 ? p : nil
    }

    /// Stands in for a page nobody has seen yet.
    private func card(_ url: URL) -> CGImage? {
        let size = stage.bounds.size, name = (url.host() ?? "").replacing(#/^www\./#, with: "")
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        (format.opaque, format.scale) = (true, 2)
        let traits = UITraitCollection(userInterfaceStyle: Look.shared.scheme == .light ? .light : .dark)
        return UIGraphicsImageRenderer(size: size, format: format).image { c in
            UIColor(Theme.top).resolvedColor(with: traits).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            let words = NSAttributedString(string: name, attributes: [.font: UIFont.systemFont(ofSize: 24, weight: .semibold), .foregroundColor: UIColor(Theme.quiet).resolvedColor(with: traits)])
            let w = words.size()
            words.draw(at: CGPoint(x: (size.width - w.width) / 2, y: size.height * 0.42 - w.height / 2))
        }.cgImage
    }

    /// Lets every touch through, except while the pages change.
    final class Stage: UIView {
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { !subviews.isEmpty && super.point(inside: point, with: event) }
        override func layoutSubviews() {
            super.layoutSubviews()
            clipsToBounds = true
            subviews.forEach { $0.frame = bounds }
        }
    }
}

extension Turner: MTKViewDelegate {
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard var s = sway else { return }
        let now = CACurrentMediaTime(), over = s.step(min(now - last, 0.04))
        last = now
        sway = s
        Glimmer.shared.draw(view, Glimmer.shared.turning, s.numbers(Double(view.drawableSize.width) / max(1, s.size.width)), textures)
        if over { finish() }
    }
}

extension Turner: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let g = g as? Pull, let view = g.view, ours, !busy, let web = tab.web else { return false }
        let x = touch.location(in: view).x
        if x < 26, web.canGoBack { g.way = -1; return true }
        if x > view.bounds.width - 26, web.canGoForward { g.way = 1; return true }
        return false
    }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let g = g as? Pull, let view = g.view else { return true }
        let v = g.velocity(in: view)
        return abs(v.x) > abs(v.y) * 1.1 && v.x * g.way < 0
    }

    /// The page's own scrolling waits; it only has to when the finger came down on the border.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
}

struct TurnLayer: UIViewRepresentable {
    var tab: Tab
    func makeUIView(context: Context) -> UIView { hold(Clear()) }
    func updateUIView(_ v: UIView, context: Context) { _ = hold(v) }
    static func dismantleUIView(_ v: UIView, coordinator: ()) { v.subviews.forEach { $0.removeFromSuperview() } }

    private final class Clear: UIView {
        override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? {
            let v = super.hitTest(p, with: event)
            return v === self ? nil : v
        }
    }

    private func hold(_ v: UIView) -> UIView {
        let s = tab.turner.stage
        if s.superview !== v {
            v.subviews.forEach { $0.removeFromSuperview() }
            s.frame = v.bounds
            s.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            v.addSubview(s)
        }
        return v
    }
}
