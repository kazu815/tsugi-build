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
    private var met = Date.distantPast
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

    private func run(anew: Bool = false) {
        guard on, !running else { return }
        let c = ARFaceTrackingConfiguration()
        c.worldAlignment = .camera
        c.maximumNumberOfTrackedFaces = 1
        c.isLightEstimationEnabled = false
        // Few pictures, but large ones: a face far away or askew is read better from them.
        if let f = ARFaceTrackingConfiguration.supportedVideoFormats.min(by: { ($0.framesPerSecond, -$0.imageResolution.width) < ($1.framesPerSecond, -$1.imageResolution.width) }) { c.videoFormat = f }
        (running, since, frames, last) = (true, .now, 0, 0)
        session.run(c, options: anew ? [.resetTracking, .removeExistingAnchors] : [])
    }

    private func pause(_ seconds: Double) {
        session.pause()
        (running, since, up) = (false, .now + seconds, nil)
    }

    private func tick() {
        guard on else { return }
        if !running { if Date.now >= since { run() }; return }
        let gone = Date.now.timeIntervalSince(max(since, met))
        // Was there and isn't any more: ARKit can hold on to a face it has lost, so it starts afresh.
        // Only after minutes without anybody the camera rests in between.
        if gone > 5 {
            missed += 1
            if missed == 1, met > .distantPast { Diary.shared.note(.face) }
            if missed > 40 { return pause(3) }
            session.pause()
            running = false
            return run(anew: true)
        }
        if frames > 6, gone < 0.5, let s = rest?() { pause(s) }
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
    nonisolated func sessionInterruptionEnded(_ session: ARSession) {
        MainActor.assumeIsolated { running = false; run(anew: true) }
    }

    private func read(_ frame: ARFrame) {
        // One that was seen before a rest can still be in the list, no longer followed, ahead of the
        // one that is there now.
        guard on, running, let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first(where: \.isTracked),
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .background && $0.activationState != .unattached }) else { return }
        let way = scene.effectiveGeometry.interfaceOrientation, m = frame.camera.viewMatrix(for: way) * face.transform
        func seenBy(_ v: simd_float4) -> SIMD3<Double> { let p = m * v; return SIMD3(Double(p.x), Double(p.y), Double(p.z)) }
        guard let pose = Pose(eyes: seenBy(face.leftEyeTransform.columns.3), seenBy(face.rightEyeTransform.columns.3), up: seenBy(SIMD4(0, 1, 0, 0)),
                              camera: Lens.place(way, scene.screen.bounds.size), points: Lens.points) else { return }
        met = .now
        frames += 1
        missed = 0
        // The first ones after a rest are still finding the face.
        guard frames > 2 else { last = frame.timestamp; return }
        let shapes = face.blendShapes
        func much(_ k: ARFaceAnchor.BlendShapeLocation) -> Double { shapes[k]?.doubleValue ?? 0 }
        seen?(Look(pose: pose, tongue: much(.tongueOut) > 0.45, shut: min(much(.eyeBlinkLeft), much(.eyeBlinkRight)) > 0.6, dt: min(0.2, frame.timestamp - last), first: frames == 3))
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
enum Lens {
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
