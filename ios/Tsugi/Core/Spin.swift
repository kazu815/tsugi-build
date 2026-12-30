import Foundation

/// How the ring turns: a finger speeds it up, friction slows it down, and one brisk turn, or a few
/// flicks close together, builds up charge until it catches fire. No views in here, so the tests can run it by itself.
struct Spin {
    enum Mode: Equatable { case free, running, homing }

    /// In radians and radians per second, clockwise.
    var angle = 0.0
    var speed = 0.0
    /// 0…1. At 1 the ring catches fire.
    private(set) var charge = 0.0
    private(set) var mode = Mode.free
    /// How fast a finger is going round, nil while none is on the ring.
    var grip: Double? { didSet { if oldValue != nil, grip == nil { left = charge } } }
    /// The charge there was when the finger let go.
    private var left = 0.0
    /// Whether catching fire means anything now. Without it the ring only turns.
    var armed = false
    /// For people who don't want things to move by themselves.
    var calm = false

    /// A bit less than one turn a second. Slower turning never charges, so a touch or a slow drag
    /// is harmless.
    static let threshold = 5.5
    /// How far a fast finger has to go round, in radians: two thirds of a turn. A straight swipe
    /// across the ring sweeps at most 2.4, so one that lands here by mistake doesn't do it.
    static let turn = 4.0
    static let top = 30.0
    private static let cruise = 4.6

    private var home: (from: Double, to: Double, speed: Double, time: Double, length: Double)?

    var still: Bool { mode == .free && grip == nil && speed == 0 && charge == 0 }
    /// How hard it glows, 0…1.
    var heat: Double { mode == .running ? 0.62 : min(1, max(charge, min(1, abs(speed) / 26) * 0.7)) }
    /// How far the stones have moved apart.
    var spread: Double { min(1, abs(speed) / 14) }

    /// Moves on by `dt` seconds. True exactly once per fire.
    mutating func step(_ dt: Double) -> Bool {
        let dt = min(max(dt, 0), 0.05)
        switch mode {
        case .free:
            if let grip {
                if abs(grip) < 0.5 {
                    speed *= exp(-6 * dt)
                } else if grip * speed > 0, abs(grip) < abs(speed) {
                    // A finger slower than the ring slips, so flick after flick adds up.
                    speed *= exp(-1.2 * dt)
                } else {
                    speed += (grip - speed) * (1 - exp(-40 * dt))
                }
            } else {
                speed *= exp(-dt / 1.5)
            }
            speed = min(max(speed, -Self.top), Self.top)
            angle += speed * dt
            if armed, let grip, abs(grip) >= Self.threshold {
                charge += min(abs(grip), 24) * dt / Self.turn
            } else if armed, grip == nil, charge > 0, abs(speed) >= Self.threshold {
                // The swing after the finger adds a little, for a turn that was nearly enough.
                charge = min(charge + abs(speed) * dt / Self.turn, max(charge, left + 0.2))
            } else {
                charge = max(0, charge - 0.5 * dt)
            }
            if charge >= 1 {
                charge = 1
                armed = false
                mode = .running
                return true
            }
            if grip == nil, abs(speed) < 0.5, charge == 0 { goHome(turns: 0, length: 1.1) }
        case .running:
            let aim = calm ? 0 : speed < 0 ? -Self.cruise : Self.cruise
            speed += (aim - speed) * (1 - exp(-1.1 * dt))
            angle += speed * dt
        case .homing:
            if grip != nil {
                home = nil
                mode = .free
                return false
            }
            guard var h = home else { mode = .free; return false }
            h.time += dt
            home = h
            let t = min(1, h.time / h.length), before = angle
            // From where it is and as fast as it goes, to a standstill at home.
            angle = h.from * (1 + t * t * (2 * t - 3)) + h.speed * h.length * t * (1 - t) * (1 - t) + h.to * t * t * (3 - 2 * t)
            speed = dt > 0 ? (angle - before) / dt : 0
            charge = max(0, charge - dt / 0.8)
            if t >= 1 {
                angle = 0; speed = 0; charge = 0
                home = nil
                mode = .free
            }
        }
        return false
    }

    /// Turns by itself, for a job that began with the button.
    mutating func run() {
        guard mode != .running else { return }
        home = nil; grip = nil; armed = false; charge = 1
        mode = .running
        if abs(speed) < 9, !calm { speed = 9 }
    }

    /// The job is over: the stones go back to where the cracks meet.
    mutating func finish() {
        guard mode == .running else { return }
        grip = nil
        goHome(turns: 1, length: 1.5)
    }

    /// A small push that shows the ring can be turned.
    mutating func nudge() {
        guard still else { return }
        speed = 2.2
    }

    private mutating func goHome(turns: Double, length: Double) {
        let turn = 2 * Double.pi
        angle = angle.truncatingRemainder(dividingBy: turn)
        let way = speed < 0 ? -1.0 : 1.0
        // After a job it goes on in its own direction, otherwise the short way.
        let to = turns > 0 ? ((angle * way / turn + 0.4).rounded(.up)) * turn * way : (angle / turn).rounded() * turn
        if to == angle, abs(speed) < 0.01 { speed = 0; mode = .free; return }
        home = (angle, to, speed, 0, length)
        mode = .homing
    }
}
