import SwiftUI
import WebKit

/// The dynamic tab bar: a page reaches to the upper edge of the screen, behind the bar, and shines
/// through it. WebKit keeps what a page fixes to its top below the bar.
final class PageView: WKWebView {
    private(set) var lift = 0.0
    private var foot = 0.0
    /// The home line's place, when the page goes on behind it: a page with a row of its own below leaves room for it there.
    private(set) var sole = 0.0
    private var told = false

    /// Where a finger belongs to a film on the page, in parts of what is seen of the page. With
    /// `whole` the page stands still under it altogether; without, it only isn't pulled to be loaded anew.
    var hands: [(at: CGRect, whole: Bool)] = []
    /// The page's film, in the view's own points, and the shape of its picture.
    var film: (at: CGRect, shape: Double)? { didSet { if let film { lay = film } } }
    /// The one before, and YouTube's own small player on the pages around.
    private(set) var lay: (at: CGRect, shape: Double)?
    var corner: CGRect?
    /// Whether the film may be moved about, and whether this is the page with the Shorts.
    var moves = false, reels = false
    /// A finger is on a button of the film.
    var pressing = false
    /// The window with a live film's chat, in parts of the view.
    var talk: CGRect?
    func talks(_ p: CGPoint) -> Bool { talk?.insetBy(dx: -0.01, dy: -0.02).contains(CGPoint(x: p.x / max(1, bounds.width), y: p.y / max(1, bounds.height))) == true }
    weak var tab: Tab?
    /// Parts of what is seen of the page, in the view's own points.
    func place(_ r: CGRect) -> CGRect {
        let high = max(1, bounds.height - lift - foot)
        return CGRect(x: r.minX * bounds.width, y: lift + r.minY * high, width: r.width * bounds.width, height: r.height * high)
    }
    /// The finger that is down, or was last, began there.
    private(set) var held = false

    /// Asked for each finger before anything begins to move: what a script says about it comes too late.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if event?.type == .touches, !scrollView.isTracking, bounds.width > 1, bounds.height > lift + foot + 1 {
            let p = CGPoint(x: point.x / bounds.width, y: (point.y - lift) / (bounds.height - lift - foot)), on = hands.first { $0.at.contains(p) }
            held = on != nil
            scrollView.bounces = !held
            let free = on?.whole != true, pan = scrollView.panGestureRecognizer
            if pan.isEnabled != free { pan.isEnabled = free }
        }
        return super.hitTest(point, with: event)
    }

    /// The clock's place is behind the bar as well. Pages mustn't leave room for it a second time.
    override var safeAreaInsets: UIEdgeInsets {
        var i = super.safeAreaInsets
        if lift > 0 || Phone.on { i.top = 0 }
        // What covers the lower edge there is said by `foot` alone; a film held sideways has all of it.
        if Phone.on { i.bottom = sole }
        return i
    }

    /// What is on screen stays where it is.
    func lie(under new: Double, foot low: Double, sole deep: Double = 0) {
        if deep != sole { sole = deep; told = false; safeAreaInsetsDidChange(); tab?.soles(deep) }
        guard new != lift || low != foot || ((new > 0 || Phone.on) && !told) else { return }
        // The bars only go or come over the page: nothing that can be seen moves, unless it is the page's very beginning.
        let s = scrollView, over = Browser.shared.turning && told && s.contentOffset.y > -lift + 1
        let y = over ? s.contentOffset.y : s.contentOffset.y - (new - lift), i = UIEdgeInsets(top: new, left: 0, bottom: low, right: 0)
        (lift, foot) = (new, low)
        s.contentInsetAdjustmentBehavior = new > 0 || low > 0 || sole > 0 ? .never : .always
        obscuredContentInsets = i
        // How high "the window" is for a page that asks: what can be seen of it, without the part
        // behind the bar. Otherwise what is as high as the window (a Short, a film) is cut off below.
        // A page that has no size yet is told once it has one.
        told = bounds.height > i.top + i.bottom + 40
        if told { setMinimumViewportInset(i, maximumViewportInset: i) }
        // The end of the page can be pushed up over the home line.
        s.contentInset = UIEdgeInsets(top: new, left: 0, bottom: max(low, sole), right: 0)
        s.verticalScrollIndicatorInsets = s.contentInset
        s.contentOffset.y = max(y, -new)
    }

    /// A page that only learns its width after it is shown grows, and WebKit lets the room above it grow
    /// along. Once nothing moves any more, it stands right below the bar again.
    private var calming = false
    func rest() {
        func high() -> Bool { scrollView.contentOffset.y < -scrollView.adjustedContentInset.top - 2 }
        guard !calming, high() else { return }
        calming = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self else { return }
            calming = false
            let s = scrollView
            guard high(), !s.isTracking, !s.isDragging, !s.isDecelerating, !s.isZooming, s.refreshControl?.isRefreshing != true else { return }
            s.contentOffset.y = -s.adjustedContentInset.top
        }
    }
}

extension UIScrollView {
    /// Another magnification, with the same line of the page right below the bar. The room above the page
    /// would otherwise grow or shrink along with it.
    func show(at k: Double) {
        let top = adjustedContentInset.top, was = zoomScale, y = contentOffset.y + top
        setZoomScale(k, animated: false)
        guard was > 0, zoomScale != was else { return }
        contentOffset.y = max(0, y) * zoomScale / was - top
    }
}

/// The colour that goes on upwards from a page, behind everything that stands above it.
struct Roof: Equatable {
    var color: UIColor
    var bright: Bool
    /// The page itself is one colour there, or has a row of its own that stays: then this is all there
    /// is to see. Otherwise what has scrolled up shines through a little.
    var solid: Bool

    init(_ c: UIColor, solid: Bool, was: Roof? = nil) {
        (color, self.solid) = (c, solid)
        let l = c.shine
        // Between the two the words don't change back and forth.
        bright = was.map { $0.bright ? l > 0.46 : l > 0.58 } ?? (l > 0.52)
    }

    static func == (a: Roof, b: Roof) -> Bool { a.bright == b.bright && a.solid == b.solid && a.color.near(b.color) }
}

extension UIColor {
    private var parts: [Double] {
        var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b].map { min(1, max(0, Double($0))) }
    }
    var shine: Double { let p = parts; return 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2] }
    func near(_ o: UIColor) -> Bool { zip(parts, o.parts).allSatisfy { abs($0 - $1) < 0.006 } }
    func mixed(_ o: UIColor, _ k: Double) -> UIColor { let p = zip(parts, o.parts).map { $0 * (1 - k) + $1 * k }; return UIColor(red: p[0], green: p[1], blue: p[2], alpha: 1) }
    /// Less colourful by that much.
    func calmed(_ k: Double) -> UIColor { let l = shine; return mixed(UIColor(red: l, green: l, blue: l, alpha: 1), k) }

    /// The mean of a picture.
    convenience init?(mean image: UIImage) {
        guard let c = image.cgImage, let to = CGContext(data: nil, width: 16, height: 1, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        to.interpolationQuality = .medium
        to.draw(c, in: CGRect(x: 0, y: 0, width: 16, height: 1))
        guard let raw = to.data else { return nil }
        let px = UnsafeRawBufferPointer(start: raw, count: 64)
        guard px[3] > 200 else { return nil }
        // What most of it has: a mark or a button at its edge doesn't stain the whole.
        let all = (0..<16).map { i in (0..<3).map { Double(px[i * 4 + $0]) / 255 } }
        let best = all.max { a, b in Self.like(a, all) < Self.like(b, all) } ?? all[0]
        let same = all.filter { x in zip(x, best).allSatisfy { abs($0 - $1) < 0.06 } }, use = same.count >= 8 ? same : all
        let sum = (0..<3).map { k in use.reduce(0.0) { $0 + $1[k] } / Double(use.count) }
        self.init(red: sum[0], green: sum[1], blue: sum[2], alpha: 1)
    }
    private static func like(_ a: [Double], _ all: [[Double]]) -> Int { all.filter { x in zip(x, a).allSatisfy { abs($0 - $1) < 0.06 } }.count }
}

extension EnvironmentValues {
    /// How far a page reaches up behind the bar.
    @Entry var lift = 0.0
}

/// A pane's outline, open to the top as far as its page reaches up.
struct Raised: Shape {
    var cut: Cut
    var up: Double
    @MainActor init(corner: CGFloat, up: Double) { (cut, self.up) = (Cut(corner: corner), up) }
    func path(in r: CGRect) -> Path {
        let p = cut.path(in: r)
        return up > 0 ? p.union(Path(CGRect(x: r.minX, y: r.minY - up, width: r.width, height: up + r.height / 2))) : p
    }
}

/// What a page's colour covers: from the lower edge of the lowest bar over it to the upper end of the
/// screen, in one piece. Beside another page the two run into each other.
struct Crown: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var roof: Roof?
    var left: UIColor?
    var right: UIColor?
    var width: Double
    var secret = false

    /// Soft on both sides of the line between two pages.
    static let blend = 70.0

    var body: some View {
        let base = roof?.color ?? UIColor(Theme.bottom), plain = opaque || ProcessInfo.processInfo.isLowPowerModeEnabled
        let solid = plain || roof?.solid != false, k = min(0.45, Self.blend / max(1, width)), dim = solid ? 1 : 0.42
        VStack(spacing: 0) {
            ZStack {
                if !solid { Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, roof?.bright == true ? .light : .dark) }
                LinearGradient(stops: [
                    .init(color: Color(left.map { base.mixed($0, 0.5) } ?? base).opacity(dim), location: 0),
                    .init(color: Color(base).opacity(dim), location: left == nil ? 0 : k),
                    .init(color: Color(base).opacity(dim), location: right == nil ? 1 : 1 - k),
                    .init(color: Color(right.map { base.mixed($0, 0.5) } ?? base).opacity(dim), location: 1),
                ], startPoint: .leading, endPoint: .trailing)
                if secret { Color(hex: 0x3A1E66).opacity(0.35) }
            }
            // Where things slide under it, no hard edge.
            LinearGradient(colors: [Color(base).opacity(solid ? 0 : 0.28), Color(base).opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 12).padding(.bottom, -12)
        }
        .animation(.easeInOut(duration: 0.32), value: roof)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The clock and the battery are black on bright pages and white on dark ones. SwiftUI only knows one
/// answer for the whole app, so the screen's own controller is asked to give this one.
@MainActor
enum ClockInk {
    private(set) static var style = UIStatusBarStyle.default
    private static var taught: Set<ObjectIdentifier> = []

    static func follow(_ scheme: ColorScheme) {
        let new: UIStatusBarStyle = scheme == .light ? .darkContent : .lightContent
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow ?? ($0 as? UIWindowScene)?.windows.first }).first?.rootViewController else { style = new; return }
        if let c = object_getClass(root), taught.insert(ObjectIdentifier(c)).inserted {
            let ask: @convention(block) (AnyObject) -> Int = { _ in MainActor.assumeIsolated { style.rawValue } }
            class_replaceMethod(c, #selector(getter: UIViewController.preferredStatusBarStyle), imp_implementationWithBlock(ask), "q@:")
            let none: @convention(block) (AnyObject) -> UIViewController? = { _ in nil }
            class_replaceMethod(c, #selector(getter: UIViewController.childForStatusBarStyle), imp_implementationWithBlock(none), "@@:")
        }
        guard new != style else { return }
        style = new
        UIView.animate(withDuration: 0.3) { root.setNeedsStatusBarAppearanceUpdate() }
    }
}
