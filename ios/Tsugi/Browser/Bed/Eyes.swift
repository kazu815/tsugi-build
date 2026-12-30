import ARKit
import AVFoundation
import CoreMotion
import UIKit

/// Where the person's eyes are, read with the front camera on this iPad. No picture is kept, shown
/// or sent; only six numbers and the tongue leave this class.
///
/// The camera is the costly part. Once everything lies still it is off most of the time and only
/// looks up now and then; when the iPad itself is moved, its own sensor says so.
@MainActor
final class Eyes: NSObject, ARSessionDelegate {
    struct Look { var pose: Pose; var tongue: Bool; var shut: Bool; var dt: Double; var first: Bool }
    var seen: ((Look) -> Void)?
    /// Asked before the camera is put to rest: nil keeps it on, a number lets it rest for so long.
    var rest: (() -> Double?)?
    /// The camera is not to be had, for example because two apps share the screen.
    var stopped: ((String?) -> Void)?

    static var able: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        ARFaceTrackingConfiguration.isSupported
        #endif
    }

    private let session = ARSession(), motion = CMMotionManager()
    private var on = false, running = false
    private var since = Date.now, last = 0.0, frames = 0, missed = 0
    private var ticking: Task<Void, Never>?
    private var up: CMAcceleration?

    func start() {
        guard !on else { return }
        on = true
        #if targetEnvironment(simulator)
        pretend()
        #else
        AVCaptureDevice.centerStageControlMode = .app
        AVCaptureDevice.isCenterStageEnabled = false
        session.delegate = self
        motion.deviceMotionUpdateInterval = 0.25
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            MainActor.assumeIsolated { self?.moved(g) }
        }
        run()
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                self?.tick()
            }
        }
        #endif
    }

    func stop() {
        on = false
        ticking?.cancel()
        motion.stopDeviceMotionUpdates()
        if running { session.pause(); running = false }
    }

    private func run() {
        guard on, !running else { return }
        let c = ARFaceTrackingConfiguration()
        c.worldAlignment = .camera
        c.maximumNumberOfTrackedFaces = 1
        c.isLightEstimationEnabled = false
        // The smallest picture and the fewest of them.
        if let f = ARFaceTrackingConfiguration.supportedVideoFormats.min(by: { ($0.framesPerSecond, $0.imageResolution.width) < ($1.framesPerSecond, $1.imageResolution.width) }) { c.videoFormat = f }
        (running, since, frames, last) = (true, .now, 0, 0)
        session.run(c)
    }

    private func pause(_ seconds: Double) {
        session.pause()
        (running, since, up) = (false, .now + seconds, nil)
    }

    private func tick() {
        guard on else { return }
        if !running { if Date.now >= since { run() }; return }
        let gone = Date.now.timeIntervalSince(since)
        // Nobody to be seen: looks again later, less and less often.
        if frames == 0, gone > 2.5 { missed = min(missed + 1, 5); return pause(Double(missed)) }
        if frames > 6, let s = rest?() { pause(s) }
    }

    /// The iPad was moved while the camera rested.
    private func moved(_ g: CMAcceleration) {
        guard !running else { return }
        guard let u = up else { up = g; return }
        if g.x * u.x + g.y * u.y + g.z * u.z < 0.9976 { since = .now; run() }
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        MainActor.assumeIsolated { read(frame) }
    }
    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            running = false
            since = .now + 5
            stopped?((error as? ARError)?.code == .cameraUnauthorized ? "カメラを使えません。iPadの設定でTsugiにカメラを許可してください" : nil)
        }
    }
    nonisolated func sessionWasInterrupted(_ session: ARSession) {}

    private func read(_ frame: ARFrame) {
        guard on, running, let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first, face.isTracked,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) else { return }
        let way = scene.effectiveGeometry.interfaceOrientation, view = frame.camera.viewMatrix(for: way)
        // The camera's own directions: its right is the screen's left, and it looks along its -z.
        func onScreen(_ m: simd_float4x4) -> SIMD3<Double> {
            let p = view * face.transform * m.columns.3
            return SIMD3(-Double(p.x), -Double(p.y), -Double(p.z)) * 1000
        }
        let a = onScreen(face.leftEyeTransform), b = onScreen(face.rightEyeTransform), place = Camera.place(way, scene.screen.bounds.size)
        let mid = ((a + b) / 2 + place) * Camera.points, d = b - a, l = (d * d).sum().squareRoot()
        guard mid.z > 200, l > 20 else { return }
        frames += 1
        missed = 0
        // The first ones after a rest are still finding the face.
        guard frames > 2 else { last = frame.timestamp; return }
        let shapes = face.blendShapes
        func much(_ k: ARFaceAnchor.BlendShapeLocation) -> Double { shapes[k]?.doubleValue ?? 0 }
        seen?(Look(pose: Pose(eye: mid, line: d / l), tongue: much(.tongueOut) > 0.45, shut: min(much(.eyeBlinkLeft), much(.eyeBlinkRight)) > 0.6, dt: min(0.2, frame.timestamp - last), first: frames == 3))
        last = frame.timestamp
    }

    #if targetEnvironment(simulator)
    /// No camera there. `-lie "x,y,z,lx,ly,lz"` says where the eyes are.
    private func pretend() {
        let n = (UserDefaults.standard.string(forKey: "lie") ?? "0,0,2234,1,0,0").split(separator: ",").compactMap { Double($0) }
        guard n.count == 6 else { return }
        ticking = Task { [weak self] in
            var first = true
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.seen?(Look(pose: Pose(eye: SIMD3(n[0], n[1], n[2]), line: SIMD3(n[3], n[4], n[5])), tongue: UserDefaults.standard.bool(forKey: "tongue"), shut: false, dt: 0.1, first: first))
                first = false
            }
        }
    }
    #endif
}

/// Where this iPad has its front camera.
enum Camera {
    private static let model: (Int, Int) = {
        var u = utsname()
        uname(&u)
        let s = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        guard s.hasPrefix("iPad") else { return (0, 0) }
        let n = s.dropFirst(4).split(separator: ",").compactMap { Int($0) }
        return n.count == 2 ? (n[0], n[1]) : (0, 0)
    }()
    /// Newer iPads have it on the long side.
    private static let sideways: Bool = switch model {
    case (13, 18...19), (14, 8...11), (15, _), (16, 3...), (17..., _): true
    default: false
    }
    private static let mini: Bool = switch model { case (11, 1...2), (14, 1...2), (16, 1...2): true; default: false }
    /// Points in a millimetre.
    static var points: Double { (model.0 == 0 ? 153 : mini ? 163 : 132) / 25.4 }

    /// From the middle of the screen, in millimetres. It sits 4 mm outside the picture.
    static func place(_ way: UIInterfaceOrientation, _ size: CGSize) -> SIMD3<Double> {
        let w = Double(size.width) / 2 / points + 4, h = Double(size.height) / 2 / points + 4
        // Turned so that the lower edge comes to the right, what was right comes up.
        return switch (way, sideways) {
        case (.portrait, false), (.landscapeRight, true): SIMD3(0, -h, 0)
        case (.landscapeRight, false), (.portraitUpsideDown, true): SIMD3(-w, 0, 0)
        case (.landscapeLeft, false), (.portrait, true): SIMD3(w, 0, 0)
        default: SIMD3(0, h, 0)
        }
    }
}
