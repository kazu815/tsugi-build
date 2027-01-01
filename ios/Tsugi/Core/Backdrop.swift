import SwiftUI
import UIKit

/// What is behind every screen, by look. First of all broken obsidian: the cracks start at the ring and carry its light. Drawn
/// once and moved by Core Animation, so it costs next to nothing while it glows.
struct Backdrop: View {
    /// The screen with the ring. Others get the same stone, standing still.
    var wheel: Wheel?
    var light = 0.12
    /// The browser already has the picture behind all of it.
    var walled = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        switch Theme.skin {
        case .obsidian:
            Obsidian(live: wheel != nil, ring: wheel?.place ?? .zero, light: light,
                     heat: Double(wheel?.warmth ?? 0) / 20, bursts: wheel?.bursts ?? 0, still: still)
        case .comb: Comb(live: wheel != nil, still: still)
        case .lumen: LinearGradient(colors: [Theme.top, Theme.bottom], startPoint: .top, endPoint: .bottom)
        case .plain: Theme.bottom
        case .liquid: if walled { Color.clear } else { Wall() }
        }
    }
}

private struct Obsidian: UIViewRepresentable {
    var live: Bool
    var ring: CGRect
    var light: Double
    var heat: Double
    var bursts: Int
    var still: Bool

    func makeUIView(context: Context) -> BackdropView { BackdropView(live: live) }

    func updateUIView(_ view: BackdropView, context: Context) {
        view.ring = ring
        view.still = still
        view.set(light: light, heat: heat)
        view.burst(bursts)
    }
}

final class BackdropView: UIView {
    private let live: Bool
    private let facets = UIImageView(image: UIImage(named: "facets"))
    private let veins = UIImageView(image: UIImage(named: "veins"))
    /// The same cracks once more, seen only where a wave of light passes.
    private let wave = UIImageView(image: UIImage(named: "veins"))
    /// The window the wave is masked in: as large as the screen, not as the picture, which would
    /// take a hundred megabytes to draw.
    private let pane = UIView()
    private let front = CAGradientLayer()
    private let shade = CAGradientLayer()
    private let embers = CAEmitterLayer()
    private let sparks = CAEmitterLayer()
    private var bursts = 0
    private var light = 0.0
    private var heat = 0.0

    /// The ring's place in the window.
    var ring = CGRect.zero { didSet { if ring != oldValue { setNeedsLayout() } } }
    var still = false { didSet { if still != oldValue { restart() } } }

    /// Whether anything may move by itself.
    private var moving: Bool {
        live && !still && !ProcessInfo.processInfo.isLowPowerModeEnabled && window != nil
    }

    init(live: Bool) {
        self.live = live
        super.init(frame: .zero)
        clipsToBounds = true
        isUserInteractionEnabled = false
        backgroundColor = UIColor(red: 0.027, green: 0.031, blue: 0.043, alpha: 1)
        // The cracks have to end up behind the ring: in the picture its radius is 0.17.
        for v in [facets, veins, pane] { addSubview(v) }
        pane.addSubview(wave)
        pane.clipsToBounds = true
        front.type = .radial
        front.startPoint = CGPoint(x: 0.5, y: 0.5)
        front.endPoint = CGPoint(x: 1, y: 1)
        front.colors = [UIColor.clear, .white, .white, .clear].map(\.cgColor)
        front.locations = [0, 0, 0, 0.01]
        pane.layer.mask = front
        pane.alpha = 0
        // Behind a page of text the stone keeps to itself.
        shade.colors = (live ? [0.25, 0, 0.35] : [0.6, 0.6, 0.7]).map { UIColor(white: 0, alpha: $0).cgColor }
        layer.addSublayer(shade)
        guard live else { return }
        for (v, far) in [(facets, 14.0), (veins, 4.0), (wave, 4.0)] {
            let x = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
            let y = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
            for e in [x, y] { e.minimumRelativeValue = far; e.maximumRelativeValue = -far }
            let both = UIMotionEffectGroup()
            both.motionEffects = [x, y]
            v.addMotionEffect(both)
        }
        embers.emitterShape = .line
        embers.renderMode = .additive
        embers.emitterCells = [Self.spark(life: 11, speed: 42, scale: 0.16, up: true)]
        embers.birthRate = 0
        layer.addSublayer(embers)
        sparks.emitterShape = .circle
        sparks.emitterMode = .outline
        sparks.renderMode = .additive
        sparks.emitterCells = [Self.spark(life: 0.9, speed: 190, scale: 0.2, up: false)]
        sparks.birthRate = 0
        layer.addSublayer(sparks)
        for n in [Notification.Name.NSProcessInfoPowerStateDidChange, UIApplication.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restart() }
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private static func spark(life: Float, speed: CGFloat, scale: CGFloat, up: Bool) -> CAEmitterCell {
        let size = CGSize(width: 32, height: 32)
        let dot = UIGraphicsImageRenderer(size: size).image { c in
            let g = CGGradient(colorsSpace: nil, colors: [UIColor.white.cgColor, UIColor(white: 1, alpha: 0.35).cgColor, UIColor.clear.cgColor] as CFArray, locations: [0, 0.3, 1])!
            c.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 16, y: 16), startRadius: 0, endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        }
        let cell = CAEmitterCell()
        cell.contents = dot.cgImage
        cell.color = UIColor(red: 1, green: 0.55, blue: 0.16, alpha: 0.9).cgColor
        cell.greenRange = 0.25
        cell.birthRate = up ? 6 : 90
        cell.lifetime = life
        cell.lifetimeRange = life * 0.4
        cell.velocity = speed
        cell.velocityRange = speed * 0.6
        cell.emissionLongitude = up ? -.pi / 2 : 0
        cell.emissionRange = up ? 0.7 : 0.9
        cell.yAcceleration = up ? -3 : 60
        cell.scale = scale
        cell.scaleRange = scale * 0.6
        cell.scaleSpeed = -scale / CGFloat(life) * 0.7
        cell.alphaSpeed = -0.9 / life
        return cell
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let place = ring.isEmpty ? CGRect(x: bounds.midX - 160, y: bounds.minY + 100, width: 320, height: 320) : convert(ring, from: nil)
        let c = CGPoint(x: place.midX, y: place.midY), r = place.width * Ring.part
        // Large enough for the farthest corner too.
        let need = max(c.x, bounds.width - c.x, c.y, bounds.height - c.y) + 24
        let half = live ? max(r / 0.17, need) : need
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for v in [facets, veins, wave] {
            v.bounds = CGRect(x: 0, y: 0, width: half * 2, height: half * 2)
            v.center = c
        }
        pane.frame = bounds
        front.frame = CGRect(x: c.x - half, y: c.y - half, width: half * 2, height: half * 2)
        shade.frame = bounds
        embers.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY + 10)
        embers.emitterSize = CGSize(width: bounds.width, height: 1)
        sparks.emitterPosition = c
        sparks.emitterSize = CGSize(width: r * 2, height: r * 2)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    func set(light: Double, heat: Double) {
        guard light != self.light || heat != self.heat else { return }
        (self.light, self.heat) = (light, heat)
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.veins.alpha = light + (1 - light) * heat
        }
        flow()
    }

    private func flow() {
        embers.birthRate = moving ? Float(0.6 + light * 0.8 + heat * 5) : 0
        sparks.birthRate = moving && heat > 0.25 ? Float(heat) : 0
    }

    private func restart() {
        flow()
        pane.layer.removeAnimation(forKey: "breath")
        front.removeAnimation(forKey: "breath")
        guard moving else { return }
        #if targetEnvironment(simulator)
        // The tests wait for animations to end, and this one doesn't.
        if UserDefaults.standard.bool(forKey: "steady") { return }
        #endif
        // Every now and then light runs outward, slowly and at a low rate of frames.
        let run = CABasicAnimation(keyPath: "locations")
        run.fromValue = [0.0, 0.0, 0.05, 0.16]
        run.toValue = [0.55, 0.8, 0.86, 1.0]
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values = [0, 0.75, 0.5, 0]
        show.keyTimes = [0, 0.2, 0.7, 1]
        for (animation, target) in [(run, front as CALayer), (show, pane.layer)] as [(CAAnimation, CALayer)] {
            animation.duration = 4.5
            let group = CAAnimationGroup()
            group.animations = [animation]
            group.duration = 7.5
            group.repeatCount = .infinity
            group.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            target.add(group, forKey: "breath")
        }
    }

    /// A flash through all cracks at once.
    func burst(_ count: Int) {
        guard count != bursts else { return }
        bursts = count
        guard live, !still else { return }
        let run = CABasicAnimation(keyPath: "locations")
        run.fromValue = [0.0, 0.0, 0.06, 0.18]
        run.toValue = [0.5, 0.9, 0.96, 1.0]
        run.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values = [0.4, 1, 1, 0]
        show.keyTimes = [0, 0.1, 0.5, 1]
        for (animation, target) in [(run, front as CALayer), (show, pane.layer)] as [(CAAnimation, CALayer)] {
            animation.duration = 1.3
            target.add(animation, forKey: "burst")
        }
    }
}
