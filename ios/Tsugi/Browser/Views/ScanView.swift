import AVFoundation
import PhotosUI
import SwiftUI

/// Reads a QR code with the camera or out of a photo. An address is shown first and opens with a
/// press; anything else a code can hold is only shown.
struct ScanView: View {
    @Environment(Browser.self) private var browser
    @Environment(\.dismiss) private var dismiss
    @State private var eye = Eye()
    @State private var said: String?
    @State private var none = false
    @State private var photo: PhotosPickerItem?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if eye.state == .on { Picture(session: eye.session, turned: { eye.turn($0) }).ignoresSafeArea() }
            if eye.state == .on, said == nil {
                RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white.opacity(0.85), lineWidth: 3).frame(width: 240, height: 240).accessibilityHidden(true)
            }
            VStack(spacing: 16) {
                HStack {
                    Text("QRコード").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Button("閉じる", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 46, height: 46).background(.black.opacity(0.45), in: .circle).buttonStyle(.plain).accessibilityIdentifier("scanshut")
                }
                Spacer()
                if let text = eye.words, said == nil { Text(text).font(.subheadline).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 30) }
                if let said { Said(text: said, again: { self.said = nil; none = false }) { dismiss() } } else {
                    if none { Text("この写真からは、QRコードを読めませんでした。").font(.subheadline).foregroundStyle(.white) }
                    PhotosPicker(selection: $photo, matching: .images) { Label("写真から読む", systemImage: "photo") }.buttonStyle(StoneButton()).accessibilityIdentifier("scanphoto")
                }
            }
            .padding(20).frame(maxWidth: 560)
        }
        .environment(\.colorScheme, .dark)
        .onAppear { eye.found = { s in if said == nil { Buzz.hit(.medium); withAnimation(.spring(duration: 0.3)) { said = s } } } }
        .task { await eye.start() }
        .onDisappear { eye.stop() }
        .onChange(of: photo) {
            guard let photo else { return }
            self.photo = nil
            Task {
                guard let d = try? await photo.loadTransferable(type: Data.self), let i = UIImage(data: d)?.upright, let s = await Codes.read(i) else { none = true; return }
                withAnimation(.spring(duration: 0.3)) { said = s }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan")
    }

    private struct Picture: UIViewRepresentable {
        var session: AVCaptureSession
        var turned: (UIView) -> Void
        final class Screen: UIView {
            override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
            var layer_: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
            var turned: ((UIView) -> Void)?
            override func layoutSubviews() { super.layoutSubviews(); turned?(self) }
        }
        func makeUIView(context: Context) -> Screen {
            let v = Screen()
            v.layer_.session = session
            v.layer_.videoGravity = .resizeAspectFill
            v.turned = turned
            return v
        }
        func updateUIView(_ v: Screen, context: Context) {}
    }
}

/// What a code says, and what can be done with it.
struct Said: View {
    @Environment(Browser.self) private var browser
    var text: String
    var again: (() -> Void)?
    var done: () -> Void

    var body: some View {
        let to = Codes.link(text)
        VStack(alignment: .leading, spacing: 14) {
            Text(to == nil ? "QRコードの中身" : to?.host() ?? "").font(.subheadline.weight(.bold)).foregroundStyle(Theme.gold)
            ScrollView { Text(text).font(.callout).foregroundStyle(Theme.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 130).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("said")
            if to == nil { Text("リンクではないので、開かずに見せています。").font(.footnote).foregroundStyle(Theme.quiet) }
            HStack {
                if let to { Button("開く") { done(); browser.open(to, vpn: browser.tab?.vpn == true) }.buttonStyle(GoldButton()).accessibilityIdentifier("saidopen") }
                Button("コピー") { UIPasteboard.general.string = text; done(); browser.say(Notice(kind: .word, words: "コピーしました")) }.buttonStyle(StoneButton())
                Spacer(minLength: 0)
                if let again { Button("読み直す", action: again).buttonStyle(StoneButton()) } else { Button("閉じる", action: done).buttonStyle(StoneButton()) }
            }
        }
        .padding(20).frame(maxWidth: 480)
        .panel()
    }
}

/// The camera, for codes only. Nothing of its picture is kept.
@MainActor @Observable
final class Eye: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    enum State { case off, on, none, refused }
    private(set) var state = State.off
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored var found: ((String) -> Void)?
    @ObservationIgnored private let queue = DispatchQueue(label: "tsugi.scan")
    @ObservationIgnored private var coordinator: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var device: AVCaptureDevice?

    var words: String? {
        switch state {
        case .off: nil
        case .on: "QRコードを枠に入れてください"
        case .none: "ここではカメラを使えません。写真からは読めます。"
        case .refused: "カメラが許可されていません。設定アプリのTsugiで許可するか、写真から読んでください。"
        }
    }

    func start() async {
        guard state == .off else { return }
        guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) ?? AVCaptureDevice.default(for: .video) else { state = .none; return }
        guard await AVCaptureDevice.requestAccess(for: .video) else { state = .refused; return }
        guard let input = try? AVCaptureDeviceInput(device: d) else { state = .none; return }
        let out = AVCaptureMetadataOutput()
        session.beginConfiguration()
        guard session.canAddInput(input), session.canAddOutput(out) else { session.commitConfiguration(); state = .none; return }
        session.addInput(input)
        session.addOutput(out)
        out.setMetadataObjectsDelegate(self, queue: .main)
        out.metadataObjectTypes = [.qr, .microQR].filter(out.availableMetadataObjectTypes.contains)
        session.commitConfiguration()
        device = d
        let s = session
        queue.async { s.startRunning() }
        state = .on
    }
    func stop() {
        let s = session
        queue.async { if s.isRunning { s.stopRunning() } }
        state = .off
    }
    /// The picture stands upright however the iPad is held.
    func turn(_ v: UIView) {
        guard let device, let layer = v.layer as? AVCaptureVideoPreviewLayer else { return }
        let c = coordinator ?? AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        coordinator = c
        let a = c.videoRotationAngleForHorizonLevelPreview
        if let way = layer.connection, way.isVideoRotationAngleSupported(a) { way.videoRotationAngle = a }
    }
    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput all: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let s = all.lazy.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first(where: { !$0.isEmpty }) else { return }
        let text = String(s.prefix(4000))
        MainActor.assumeIsolated { found?(text) }
    }
}

private extension UIImage {
    /// As it is looked at, and no larger than reading needs.
    var upright: CGImage? {
        let k = min(1, 2400 / max(size.width * scale, size.height * scale, 1)), s = CGSize(width: size.width * scale * k, height: size.height * scale * k), f = UIGraphicsImageRendererFormat()
        (f.scale, f.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: s, format: f).image { _ in draw(in: CGRect(origin: .zero, size: s)) }.cgImage
    }
}
