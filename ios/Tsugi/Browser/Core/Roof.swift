import SwiftUI
import WebKit

/// The dynamic tab bar: a page reaches to the upper edge of the screen, behind the bar, and shines
/// through it. WebKit keeps what a page fixes to its top below the bar.
final class PageView: WKWebView {
    private(set) var lift = 0.0
    private var foot = 0.0

    /// The clock's place is behind the bar as well. Pages mustn't leave room for it a second time.
    override var safeAreaInsets: UIEdgeInsets {
        var i = super.safeAreaInsets
        if lift > 0 { i.top = 0 }
        return i
    }

    /// What is on screen stays where it is.
    func lie(under new: Double, foot low: Double) {
        guard new != lift || (new > 0 && low != foot) else { return }
        let s = scrollView, y = s.contentOffset.y - (new - lift), i = UIEdgeInsets(top: new, left: 0, bottom: new > 0 ? low : 0, right: 0)
        (lift, foot) = (new, low)
        s.contentInsetAdjustmentBehavior = new > 0 ? .never : .always
        obscuredContentInsets = i
        s.contentInset = i
        s.verticalScrollIndicatorInsets = i
        s.contentOffset.y = max(y, -new)
    }
}

/// The colour a page has at its upper edge.
struct Roof: Equatable {
    var color: UIColor
    var bright: Bool

    /// The mean of a strip of it.
    init?(_ image: UIImage) {
        guard let c = image.cgImage, let to = CGContext(data: nil, width: 16, height: 1, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        to.interpolationQuality = .medium
        to.draw(c, in: CGRect(x: 0, y: 0, width: 16, height: 1))
        guard let raw = to.data else { return nil }
        let px = UnsafeRawBufferPointer(start: raw, count: 64)
        let sum = (0..<3).map { k in (0..<16).reduce(0.0) { $0 + Double(px[$1 * 4 + k]) } / 16 / 255 }
        guard px[3] > 200 else { return nil }
        color = UIColor(red: sum[0], green: sum[1], blue: sum[2], alpha: 1)
        bright = 0.2126 * sum[0] + 0.7152 * sum[1] + 0.0722 * sum[2] > 0.5
    }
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

/// What lies between a page and the bar: the page's own colours, blurred.
struct Veil: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    var tabs: [Tab]
    var secret = false

    var body: some View {
        // Writing keeps the look's colours. Over a page that is as bright as they are, more of the
        // look is laid between them.
        let dark = Look.shared.scheme == .dark, clash = tabs.contains { !$0.empty && $0.roof?.bright == dark }
        let plain = solid || ProcessInfo.processInfo.isLowPowerModeEnabled
        ZStack {
            if tabs.contains(where: { !$0.empty }) {
                if plain { Color(tabs.first { !$0.empty }?.roof?.color ?? UIColor(Theme.bottom)) } else { Rectangle().fill(.ultraThinMaterial) }
                Theme.bottom.opacity(clash ? 0.52 : 0.1)
            }
            if secret { Color(hex: 0x3A1E66).opacity(0.35) }
        }
        .animation(.easeInOut(duration: 0.6), value: clash)
    }
}
