import AVFoundation
import CoreMotion
import UIKit

/// Where the person's eyes are, read with the front camera on this iPad. No picture is kept, shown
/// or sent; only a few numbers and the tongue leave this file.
///
/// Read the way the trial page read them: the very wide camera, whole, and the face looked for four
/// ways round (`shield/src/face.rs`). While everything lies still it only looks three times a second.
@MainActor
final class Eyes {
    struct Look { var pose: Pose; var tongue: Bool; var shut: Bool; var dt: Double; var first: Bool }
    var seen: ((Look) -> Void)?
    /// Whether nothing moves and nothing is wanted: then it looks less often.
    var calm: (() -> Bool)?
    /// The camera is not to be had, for example because two apps share the screen.
    var stopped: ((String?) -> Void)?

    static var able: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        Camera.device != nil
        #endif
    }

    private let motion = CMMotionManager()
    private var camera: Camera?
    private var on = false
    private var last = Date.distantPast, met = Date.distantPast, told = Date.now, moved = Date.distantPast
    private var looks = 0, hits = 0, cost = 0.0, open = 0.0, lost = false
    private var ticking: Task<Void, Never>?
    private var up: CMAcceleration?

    func start() {
        guard !on else { return }
        on = true
        #if targetEnvironment(simulator)
        pretend()
        #else
        (last, met, told, looks, hits, cost, lost) = (.distantPast, .now, .now, 0, 0, 0, false)
        motion.deviceMotionUpdateInterval = 0.25
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            MainActor.assumeIsolated { self?.moved(g) }
        }
        let c = Camera { [weak self] r in Task { @MainActor in self?.read(r) } }
        c.start()
        camera = c
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        #endif
    }

    func stop() {
        guard on else { return }
        on = false
        ticking?.cancel()
        motion.stopDeviceMotionUpdates()
        camera?.stop()
        camera = nil
        write()
    }

    private func tick() {
        guard on, let camera else { return }
        camera.turn()
        let gone = Date.now.timeIntervalSince(met), still = Date.now.timeIntervalSince(moved) > 5
        // Nobody there for long: looking everywhere is the costly part, so it looks now and then.
        camera.pace = gone > 120 && still ? 2 : gone > 15 && still ? 0.7 : gone < 1 && still && calm?() == true ? 0.3 : 0
        if gone > 5, !lost { lost = true; Diary.shared.note(.face) }
        if Date.now.timeIntervalSince(told) > 60 { write() }
        if let words = camera.trouble { camera.trouble = nil; stopped?(words.isEmpty ? nil : words) }
    }

    /// The iPad itself was moved: it looks as often as it can for a while.
    private func moved(_ g: CMAcceleration) {
        guard let u = up else { up = g; return }
        if g.x * u.x + g.y * u.y + g.z * u.z < 0.9976 { up = g; moved = .now }
    }

    /// How well the face was found, in numbers only.
    private func write() {
        told = .now
        guard looks > 0 else { return }
        let c = camera?.words ?? ""
        Diary.shared.note(.lie, nil, "顔が見えた割合 \(hits * 100 / looks)%（\(looks)回）、1回 \(Int((cost / Double(looks) * 1000).rounded()))ミリ秒" + (c.isEmpty ? "" : "、" + c))
        (looks, hits, cost) = (0, 0, 0)
    }

    private func read(_ r: Camera.Read) {
        guard on else { return }
        looks += 1
        cost += r.took
        guard let n = r.numbers, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .background && $0.activationState != .unattached }) else { return }
        hits += 1
        let at = Lens.place(scene.effectiveGeometry.interfaceOrientation, scene.screen.bounds.size), dt = Date.now.timeIntervalSince(last)
        // How wide this person's eyes are when open differs: shut is less than half of that.
        let wide = Double(n[6])
        open = max(wide, open * 0.999)
        // A tongue fills the open mouth: bright where it would be dark, and redder than the cheeks.
        let tongue = n[7] > 0.12 && n[8] > 0.5 && n[9] > 0.035
        met = .now
        last = .now
        lost = false
        seen?(Look(pose: Pose(eye: (SIMD3(Double(n[0]), Double(n[1]), Double(n[2])) + at) * Lens.points, line: SIMD3(Double(n[3]), Double(n[4]), Double(n[5]))),
                   tongue: tongue, shut: wide < max(0.1, open * 0.45), dt: min(0.3, dt), first: dt > 1.5))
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

/// The very wide camera in front, and what reads its pictures. Both work beside the main thread;
/// a picture that comes while one is being read is dropped.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// Eleven numbers if a face was read, and how long it took.
    struct Read { var numbers: [Float]?; var took: Double }

    static var device: AVCaptureDevice? {
        .default(.builtInUltraWideCamera, for: .video, position: .front) ?? .default(.builtInTrueDepthCamera, for: .video, position: .front) ?? .default(.builtInWideAngleCamera, for: .video, position: .front)
    }

    private let told: (Read) -> Void
    private let session = AVCaptureSession(), out = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "tsugi.eyes", qos: .userInitiated)
    private var faces: OpaquePointer?
    private var watching: [NSObjectProtocol] = []
    private let lock = NSLock()
    private var held = (pace: 0.0, trouble: String?.none, words: "", fov: Float(110))
    private var next = 0.0
    /// Knows how the camera is built in against the way the screen is held.
    @MainActor private var level: AVCaptureDevice.RotationCoordinator?
    @MainActor private var preview: AVCaptureVideoPreviewLayer?

    /// Seconds between two looks.
    var pace: Double { get { lock.withLock { held.pace } } set { lock.withLock { held.pace = newValue } } }
    var trouble: String? { get { lock.withLock { held.trouble } } set { lock.withLock { held.trouble = newValue } } }
    /// Which camera and how wide, for the notes.
    var words: String { lock.withLock { held.words } }

    init(_ told: @escaping (Read) -> Void) { self.told = told; super.init() }

    @MainActor func start() {
        AVCaptureDevice.centerStageControlMode = .app
        AVCaptureDevice.isCenterStageEnabled = false
        for n in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.interruptionEndedNotification] {
            watching.append(NotificationCenter.default.addObserver(forName: n, object: session, queue: nil) { [weak self] _ in
                self?.queue.asyncAfter(deadline: .now() + 1) { [weak self] in if let self, self.faces != nil, !self.session.isRunning { self.session.startRunning() } }
            })
        }
        guard let device = Self.device else { return }
        // Only the layer knows how the camera sits against the screen. It is never to be seen.
        let layer = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
        layer.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        layer.opacity = 0
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.layer.addSublayer(layer)
        preview = layer
        level = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        queue.async { [self] in open(device) }
    }

    @MainActor func stop() {
        preview?.removeFromSuperlayer()
        (preview, level) = (nil, nil)
        watching.forEach(NotificationCenter.default.removeObserver)
        watching = []
        queue.async { [self] in
            session.stopRunning()
            tsugi_faces_close(faces)
            faces = nil
        }
    }

    /// Up in the picture has to be up on the screen, whichever way it is held.
    @MainActor func turn() {
        guard let a = level?.videoRotationAngleForHorizonLevelPreview else { return }
        queue.async { [self] in
            guard let c = out.connection(with: .video), c.videoRotationAngle != a, c.isVideoRotationAngleSupported(a) else { return }
            c.videoRotationAngle = a
        }
    }

    private func open(_ device: AVCaptureDevice) {
        faces = tsugi_faces_open(Shield.web.appending(path: "third/face").path)
        guard faces != nil else { trouble = "顔を読む部品を開けませんでした"; return }
        session.beginConfiguration()
        session.automaticallyConfiguresApplicationAudioSession = false
        if session.isMultitaskingCameraAccessSupported { session.isMultitaskingCameraAccessEnabled = true }
        session.sessionPreset = .inputPriority
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { session.commitConfiguration(); trouble = ""; return }
        session.addInput(input)
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        out.alwaysDiscardsLateVideoFrames = true
        out.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(out) { session.addOutput(out) }
        // The whole of the sensor, 4:3 and as wide as it goes; not larger than it helps.
        func size(_ f: AVCaptureDevice.Format) -> CMVideoDimensions { CMVideoFormatDescriptionGetDimensions(f.formatDescription) }
        let fit = device.formats.filter { let d = size($0); return abs(Double(d.width) / Double(d.height) - 4.0 / 3) < 0.03 && d.width >= 1200 && d.width <= 2100 }
        let widest = fit.map(\.videoFieldOfView).max() ?? 0
        let best = fit.filter { $0.videoFieldOfView > widest - 1 }.min { (size($0).width, $0.videoSupportedFrameRateRanges.first?.minFrameRate ?? 0) < (size($1).width, $1.videoSupportedFrameRateRanges.first?.minFrameRate ?? 0) }
        if (try? device.lockForConfiguration()) != nil {
            if let best { device.activeFormat = best }
            device.videoZoomFactor = device.minAvailableVideoZoomFactor
            if device.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 15 && $0.maxFrameRate >= 15 }) {
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 15)
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 15)
            }
            var fov = device.activeFormat.videoFieldOfView
            if device.isGeometricDistortionCorrectionSupported, device.isGeometricDistortionCorrectionEnabled { fov = device.activeFormat.geometricDistortionCorrectedVideoFieldOfView }
            device.unlockForConfiguration()
            let d = size(device.activeFormat), kind = device.deviceType == .builtInUltraWideCamera ? "超広角" : "普通の"
            lock.withLock { held.fov = fov > 20 && fov < 140 ? fov : 110; held.words = "\(kind)カメラ \(d.width)×\(d.height)、\(Int(fov.rounded()))度" }
        }
        session.commitConfiguration()
        session.startRunning()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime(), (pace, fov) = lock.withLock { (held.pace, held.fov) }
        guard now >= next, let faces, let b = CMSampleBufferGetImageBuffer(sample) else { return }
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let p = CVPixelBufferGetBaseAddress(b) else { return }
        // Some connections hand it over as in a mirror: that would put the eyes on the wrong side.
        if connection.isVideoMirrored, connection.isVideoMirroringSupported { connection.automaticallyAdjustsVideoMirroring = false; connection.isVideoMirrored = false; return }
        var n = [Float](repeating: 0, count: 11)
        let found = tsugi_faces_look(faces, p.assumingMemoryBound(to: UInt8.self), UInt(CVPixelBufferGetWidth(b)), UInt(CVPixelBufferGetHeight(b)), UInt(CVPixelBufferGetBytesPerRow(b)), fov, &n)
        next = now + pace
        told(Read(numbers: found ? n : nil, took: CACurrentMediaTime() - now))
    }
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
