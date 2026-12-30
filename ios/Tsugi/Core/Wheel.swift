import SwiftUI
import UIKit

/// The ring's state on screen: runs `Spin` along with the display while there's something to move.
@MainActor @Observable
final class Wheel {
    private(set) var spin = Spin()
    /// `heat` in steps, for what needn't follow every frame.
    private(set) var warmth = 0
    /// Counts up for each burst of light: when the ring catches fire and when a job has worked.
    private(set) var bursts = 0
    /// How many stones burn, in parts too. Follows `aim` smoothly.
    private(set) var lit = 0.0
    @ObservationIgnored private var aim: Double?
    /// Where the finger took hold, as an angle on the ring that turns with it.
    private(set) var finger = -Double.pi / 2
    /// Where the ring is in the window, for the cracks behind it.
    var place = CGRect.zero

    @ObservationIgnored var fire: () -> Void = {}
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var touched: CFTimeInterval = 0
    /// A finger that was on the ring when it caught fire has to let go before it counts again.
    @ObservationIgnored private var spent = false

    var armed: Bool {
        get { spin.armed }
        set { if spin.armed != newValue { spin.armed = newValue } }
    }

    func burn(_ stones: Double) {
        if aim == nil { lit = stones }
        aim = stones
        if lit != stones { wake() }
    }

    func grab(_ speed: Double) {
        if spin.mode == .running { spent = true }
        guard !spent else { return }
        spin.grip = speed
        touched = CACurrentMediaTime()
        wake()
    }

    func take(_ angle: Double) { if spin.mode == .free { finger = angle - spin.angle } }

    func release(_ speed: Double) {
        defer { spent = false }
        guard !spent else { return }
        spin.grip = nil
        if spin.mode == .free, abs(speed) > abs(spin.speed) || speed * spin.speed < 0 {
            spin.speed = min(max(speed, -Spin.top), Spin.top)
        }
        wake()
    }

    func run() { spin.run(); wake() }
    func nudge() { spin.nudge(); wake() }

    func finish(ok: Bool) {
        spin.finish()
        wake()
        guard ok else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            bursts += 1
        }
    }

    private func wake() {
        spin.calm = UIAccessibility.isReduceMotionEnabled
        guard link == nil else { return }
        last = CACurrentMediaTime()
        let link = CADisplayLink(target: Target { [weak self] in self?.tick() }, selector: #selector(Target.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func tick() {
        let now = CACurrentMediaTime()
        // A finger that rests sends nothing, and that means it holds the ring.
        if spin.grip != nil, now - touched > 0.08 { spin.grip = 0 }
        let dt = min(now - last, 0.05)
        let caught = spin.step(dt)
        last = now
        if let aim, lit != aim {
            lit += (aim - lit) * (1 - exp(-5 * dt))
            if abs(aim - lit) < 0.01 { lit = aim }
        }
        let w = Int((spin.heat * 20).rounded())
        if w != warmth { warmth = w }
        if caught {
            bursts += 1
            fire()
        }
        if spin.still, lit == aim ?? lit {
            link?.invalidate()
            link = nil
        }
    }

    /// The display link keeps its target alive, so that isn't the wheel itself.
    @MainActor private final class Target: NSObject {
        let action: () -> Void
        init(_ action: @escaping () -> Void) { self.action = action }
        @objc func tick() { action() }
    }
}

/// Follows a finger going round. In UIKit, because it has to win against the scroll view.
struct Turning: UIViewRepresentable {
    let wheel: Wheel

    func makeCoordinator() -> Coordinator { Coordinator(wheel) }

    func makeUIView(context: Context) -> Disc {
        let view = Disc()
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan))
        pan.maximumNumberOfTouches = 1
        pan.allowedScrollTypesMask = .all
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: Disc, context: Context) {}

    final class Disc: UIView {
        override func point(inside p: CGPoint, with event: UIEvent?) -> Bool {
            hypot(p.x - bounds.midX, p.y - bounds.midY) <= bounds.width / 2
        }
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let wheel: Wheel
        init(_ wheel: Wheel) { self.wheel = wheel }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let view = g.view else { return }
            let p = g.location(in: view), v = g.velocity(in: view)
            let x = p.x - view.bounds.midX, y = p.y - view.bounds.midY
            // Close to the middle the smallest move would be a whole turn.
            let r = max(hypot(x, y), view.bounds.width * 0.22)
            let speed = Double((x * v.y - y * v.x) / (r * r))
            switch g.state {
            case .began: wheel.take(Double(atan2(y, x))); wheel.grab(speed)
            case .changed: wheel.grab(speed)
            case .ended: wheel.release(speed)
            default: wheel.release(0)
            }
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
    }
}
