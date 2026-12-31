// Checks what the bed mode makes of ARKit's mirrored view: swiftc Lie.swift lie-read.swift (as main.swift)
import Foundation
typealias V = SIMD3<Double>
// A person: eyes and crown in the screen's own directions (x right, y down, z to the person), mm.
func person(at c: V, tilt deg: Double) -> (V, V, V) {   // deg > 0: head to the person's right
    let t = deg * .pi / 180, right = V(cos(t), sin(t), 0), up = V(sin(t), -cos(t), 0)
    return (c - right * 31, c + right * 31, up)
}
// What ARKit's camera hands over: mirrored, metres, y up, looking along -z.
func arkit(_ p: V) -> V { V(p.x, -p.y, -p.z) / 1000 }
let mm = 132 / 25.4
for (name, camera) in [("top", V(0, -82.9, 0)), ("bottom", V(0, 82.9, 0)), ("left", V(-117.6, 0, 0))] {
    for (say, c, d) in [("straight", V(0, 0, 430), 0.0), ("to the right 50", V(0, 0, 430), 50), ("to the left 50", V(0, 0, 430), -50), ("left 90", V(-60, 0, 380), -90), ("from the left", V(-300, 0, 300), 0), ("from above", V(0, -300, 300), 0)] {
        let (l, r, up) = person(at: c, tilt: d)
        for swap in [false, true] {
            let a = arkit(l - camera), b = arkit(r - camera)
            guard let p = Pose(eyes: swap ? b : a, swap ? a : b, up: V(up.x, -up.y, -up.z), camera: camera, points: mm) else { print("none"); continue }
            let turn = Lie.turn(p, lean: 0.3) * 180 / .pi, e = p.eye / mm
            let ok = abs(p.roll - d) < 0.01 && abs(e.x - c.x) < 0.01 && abs(e.y - c.y) < 0.01 && abs(e.z - c.z) < 0.01 && (d == 0 || turn * d > 0)
            print(ok ? "OK" : "NG", name, say, swap ? "names swapped" : "", "roll", p.roll.rounded(), "turn", turn.rounded(), "eye", e)
        }
    }
}
