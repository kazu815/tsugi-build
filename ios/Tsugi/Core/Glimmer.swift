import MetalKit
import UIKit.UIGestureRecognizerSubclass
import SwiftUI

/// The graphics chip, asked once.
@MainActor
final class Glimmer {
    static let shared = Glimmer()
    let device: MTLDevice?
    let queue: MTLCommandQueue?
    private(set) var comb: MTLRenderPipelineState?
    private(set) var turning: MTLRenderPipelineState?
    /// What was wrong, for the log.
    private(set) var problem: String?

    private init() {
        device = MTLCreateSystemDefaultDevice()
        queue = device?.makeCommandQueue()
        guard let device else { problem = "no Metal"; return }
        do {
            let library = try device.makeLibrary(source: glimmerSource, options: nil)
            func make(_ name: String) throws -> MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = library.makeFunction(name: "whole")
                d.fragmentFunction = library.makeFunction(name: name)
                d.colorAttachments[0].pixelFormat = .bgra8Unorm
                return try device.makeRenderPipelineState(descriptor: d)
            }
            (comb, turning) = (try make("honeycomb"), try make("turning"))
        } catch {
            problem = "\(error)"
        }
    }

    func view() -> MTKView {
        let v = MTKView(frame: .zero, device: device)
        v.colorPixelFormat = .bgra8Unorm
        // Pictures of pages are in this space; without it a wide screen would show them too bright.
        (v.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        v.framebufferOnly = true
        v.isPaused = true
        v.enableSetNeedsDisplay = false
        v.isUserInteractionEnabled = false
        return v
    }

    func texture(_ image: CGImage) -> MTLTexture? {
        guard let device else { return nil }
        return try? MTKTextureLoader(device: device).newTexture(cgImage: image, options: [.SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue])
    }

    func draw(_ view: MTKView, _ state: MTLRenderPipelineState?, _ numbers: [SIMD4<Float>], _ textures: [MTLTexture] = []) {
        guard let state, let pass = view.currentRenderPassDescriptor, let target = view.currentDrawable,
              let buffer = queue?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.setRenderPipelineState(state)
        e.setFragmentBytes(numbers, length: numbers.count * MemoryLayout<SIMD4<Float>>.stride, index: 0)
        for (i, t) in textures.enumerated() { e.setFragmentTexture(t, index: i) }
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        buffer.present(target)
        buffer.commit()
    }
}

/// The honeycomb: dark cells with light wandering through the gaps between them.
struct Comb: UIViewRepresentable {
    /// Moves by itself. Behind a page of text it stands still and is darker.
    var live: Bool
    var still: Bool

    func makeUIView(context: Context) -> Net { Net(live: live) }
    func updateUIView(_ v: Net, context: Context) { v.still = still }

    final class Net: UIView, MTKViewDelegate {
        private let live: Bool
        private let glass = Glimmer.shared.view()
        private var time = Double.random(in: 8...40)
        private var last = 0.0
        private var touch = CGPoint.zero, press = 0.0
        private weak var feeler: Feeler?
        var still = false { didSet { if still != oldValue { settle() } } }

        init(live: Bool) {
            self.live = live
            super.init(frame: .zero)
            backgroundColor = UIColor(red: 0.012, green: 0.018, blue: 0.03, alpha: 1)
            glass.delegate = self
            glass.preferredFramesPerSecond = 30
            glass.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(glass)
            for n in [Notification.Name.NSProcessInfoPowerStateDidChange, UIApplication.willEnterForegroundNotification, UIApplication.didEnterBackgroundNotification] {
                NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.settle() } }
            }
        }
        required init?(coder: NSCoder) { fatalError() }

        private var moving: Bool {
            live && !still && window != nil && !ProcessInfo.processInfo.isLowPowerModeEnabled && UIApplication.shared.applicationState != .background
        }

        private func settle() {
            glass.isPaused = !moving
            if !moving, window != nil, bounds.width > 0 { glass.draw() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // The light gathers under a finger wherever it is, and nobody loses a touch by it.
            if live, let window, feeler == nil {
                let f = Feeler { [weak self] p in self?.felt(p) }
                window.addGestureRecognizer(f)
                feeler = f
            } else if window == nil, let feeler { feeler.view?.removeGestureRecognizer(feeler) }
            settle()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            glass.frame = bounds
            settle()
        }

        private var down = false
        private func felt(_ p: CGPoint?) {
            down = p != nil
            if let p { touch = convert(p, from: nil) }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            let now = CACurrentMediaTime(), dt = min(now - last, 0.1)
            last = now
            if moving { time += dt }
            press += ((down ? 1 : 0) - press) * min(1, dt * 6)
            let s = Double(view.drawableSize.width) / max(1, bounds.width)
            Glimmer.shared.draw(view, Glimmer.shared.comb, [
                SIMD4(Float(view.drawableSize.width), Float(view.drawableSize.height), Float(time), live ? 1 : 0.55),
                SIMD4(Float(touch.x * s), Float(view.drawableSize.height - touch.y * s), Float(press), 0),
            ])
        }
    }

    /// Sees fingers and never takes them.
    final class Feeler: UIGestureRecognizer, UIGestureRecognizerDelegate {
        private let seen: (CGPoint?) -> Void
        init(_ seen: @escaping (CGPoint?) -> Void) {
            self.seen = seen
            super.init(target: nil, action: nil)
            (cancelsTouchesInView, delaysTouchesBegan, delaysTouchesEnded, delegate) = (false, false, false, self)
        }
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { seen(t.first?.location(in: nil)) }
        override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent) { seen(t.first?.location(in: nil)) }
        override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { over() }
        override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { over() }
        private func over() { seen(nil); state = .failed }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
