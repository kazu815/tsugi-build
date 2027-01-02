import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// Words and pictures put down for a while. They stay, also when Tsugi is closed, until the person
/// wipes them away. Only on this device.
@MainActor @Observable
final class Memo {
    static let shared = Memo()

    struct Piece: Identifiable, Codable, Equatable {
        var id = UUID()
        var words = ""
        /// The name of a picture's file.
        var file: String?
        /// Of a private tab: it goes when Tsugi does.
        var secret: Bool?
        var picture: Bool { file != nil }
    }

    private(set) var open = false
    /// Out of sight for the moment in which the screen is taken.
    private(set) var ducked = false
    var pieces: [Piece] = [Piece()] { didSet { keep() } }
    var last: UUID?
    @ObservationIgnored private var images: [UUID: UIImage] = [:]
    @ObservationIgnored private var writing: Task<Void, Never>?
    @ObservationIgnored private var gone: Set<UUID> = []
    @ObservationIgnored private let folder = Memory.folder.appending(path: "Memo", directoryHint: .isDirectory)
    private var list: URL { folder.appending(path: "memo.json") }

    private init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: list), let p = try? JSONDecoder().decode([Piece].self, from: d), !p.isEmpty { pieces = p }
        tidy()
    }

    var empty: Bool { pieces.allSatisfy { !$0.picture && $0.words.isEmpty } }
    var text: String { pieces.map(\.words).filter { !$0.isEmpty }.joined(separator: "\n") }
    var pictures: [UIImage] { pieces.filter(\.picture).compactMap { image($0) } }

    func show(_ on: Bool) {
        guard open != on else { return }
        Buzz.hit(.light)
        withAnimation(.spring(duration: 0.38, bounce: 0.16)) { open = on }
        if !on { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
    }

    func image(_ p: Piece) -> UIImage? {
        guard let f = p.file else { return nil }
        if let i = images[p.id] { return i }
        guard p.secret != true, let i = UIImage(contentsOfFile: folder.appending(path: f).path(percentEncoded: false)) else { return nil }
        images[p.id] = i
        return i
    }

    /// Behind the words that were written last, and a place to write on below it.
    func put(_ image: UIImage, secret: Bool) {
        let p = Piece(file: UUID().uuidString + ".jpg", secret: secret ? true : nil)
        images[p.id] = image
        if !secret, let d = image.jpegData(compressionQuality: 0.86) { try? d.write(to: folder.appending(path: p.file!), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        let i = last.flatMap { id in pieces.firstIndex { $0.id == id } } ?? pieces.count - 1
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
            pieces.insert(p, at: min(pieces.count, i + 1))
            if i + 2 >= pieces.count || pieces[i + 2].picture { let new = Piece(); pieces.insert(new, at: i + 2); last = new.id }
        }
    }

    /// Only this one picture. The file goes when the moment to take it back is over.
    func remove(_ p: Piece) {
        guard let i = pieces.firstIndex(where: { $0.id == p.id }) else { return }
        let before = pieces
        var all = pieces
        all.remove(at: i)
        // The words before and after it are one again.
        if i > 0, i < all.count, !all[i - 1].picture, !all[i].picture {
            let after = all.remove(at: i)
            all[i - 1].words += all[i - 1].words.isEmpty || after.words.isEmpty ? after.words : "\n" + after.words
            if last == after.id { last = all[i - 1].id }
        }
        if !all.contains(where: { !$0.picture }) { all.append(Piece()) }
        let after = all
        withAnimation(.spring(duration: 0.3)) { pieces = after }
        gone.insert(p.id)
        Browser.shared.say(Notice(kind: .word, words: "画像を消しました") { [weak self] in
            guard let self, gone.remove(p.id) != nil else { return }
            // What was written since then stays; then only the picture comes back.
            withAnimation(.spring(duration: 0.3)) { if self.pieces == after { self.pieces = before } else { self.pieces.insert(p, at: min(i, self.pieces.count)) } }
        })
        #if targetEnvironment(simulator)
        let wait = 26.0
        #else
        let wait = 6.0
        #endif
        Task { try? await Task.sleep(for: .seconds(wait)); if gone.remove(p.id) != nil { drop(p) } }
    }
    func wipe() {
        let old = pieces
        withAnimation(.easeOut(duration: 0.25)) { pieces = [Piece()] }
        old.forEach(drop)
        last = nil
    }
    private func drop(_ p: Piece) {
        images[p.id] = nil
        if let f = p.file { try? FileManager.default.removeItem(at: folder.appending(path: f)) }
    }

    private func keep() {
        writing?.cancel()
        writing = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { save() }
        }
    }
    func save() {
        let all = pieces.filter { $0.secret != true }
        if let d = try? JSONEncoder().encode(all) { try? d.write(to: list, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }
    /// Pictures that no line of it names any more.
    private func tidy() {
        let names = Set(pieces.compactMap(\.file))
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "jpg" && !names.contains(f.lastPathComponent) { try? FileManager.default.removeItem(at: f) }
    }

    // MARK: The screen

    /// All that is on the screen just now, but for the memo.
    func shoot() async {
        guard !ducked, let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        ducked = true
        // Two or three frames, so that it has really gone.
        try? await Task.sleep(for: .milliseconds(110))
        let f = UIGraphicsImageRendererFormat()
        (f.scale, f.opaque) = (min(2, window.screen.scale), true)
        var image = UIGraphicsImageRenderer(size: window.bounds.size, format: f).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
        let browser = Browser.shared, on = browser.seen + [browser.floated].compactMap { $0 }
        // A film now and then isn't in such a picture. Then it is asked for its own.
        for t in on where t.playing != nil {
            guard let s = await t.film(), let r = t.screen(s.at), image.even(in: r), !s.image.even(in: CGRect(origin: .zero, size: s.image.size)) else { continue }
            let page = image
            image = UIGraphicsImageRenderer(size: page.size, format: f).image { _ in page.draw(at: .zero); s.image.draw(in: r) }
        }
        withAnimation(.easeOut(duration: 0.18)) { ducked = false }
        put(image, secret: on.contains(where: \.secret))
    }
}

extension UIImage {
    /// One colour in all of that part, in points.
    func even(in r: CGRect) -> Bool {
        guard let all = cgImage else { return false }
        let box = CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale).insetBy(dx: r.width * scale * 0.08, dy: r.height * scale * 0.08).integral.intersection(CGRect(x: 0, y: 0, width: all.width, height: all.height))
        guard box.width > 8, box.height > 8, let part = all.cropping(to: box), let c = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.draw(part, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        guard let d = c.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        return (0..<3).allSatisfy { n in let v = (0..<256).map { d[$0 * 4 + n] }; return Int(v.max()!) - Int(v.min()!) < 10 }
    }
}

/// From the right border inwards, in the lowest quarter: the corner itself is the iPad's own, and higher
/// up the same movement goes forward a page.
final class EdgePull: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    /// What the memo leaves free below.
    static var end: Double { Phone.on ? Browser.shared.bare ? 92 : 104 : 64 }
    init() {
        super.init(target: nil, action: nil)
        maximumNumberOfTouches = 1
        delegate = self
        addTarget(self, action: #selector(pulled))
    }
    @objc private func pulled() { if state == .began { Memo.shared.show(true) } }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard Wish.on(Wish.memo, true), !Memo.shared.open, let w = view, (w as? UIWindow)?.rootViewController?.presentedViewController == nil, Bed.shared.stage == nil else { return false }
        let p = touch.location(in: w)
        // The lowest quarter; all above it goes forward a page, also where there is none to go to. On an iPhone
        // whose rows are put away the very end brings those back.
        return p.x > w.bounds.width - 28 && p.y > w.bounds.height * 0.75 && p.y < w.bounds.height - Self.end
    }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { let v = velocity(in: nil); return v.x < 0 && -v.x > abs(v.y) * 1.2 }
    /// Everything else that moves waits for it; it knows after a few points whether it is meant.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
}

struct MemoEdge: UIViewRepresentable {
    private final class Hook: UIView {
        private let pull = EdgePull()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            pull.view?.removeGestureRecognizer(pull)
            window?.addGestureRecognizer(pull)
        }
    }
    func makeUIView(context: Context) -> UIView { let v = Hook(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: UIView, context: Context) {}
}
