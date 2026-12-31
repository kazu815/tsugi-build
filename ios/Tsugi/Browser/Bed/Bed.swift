import AVFoundation
import SwiftUI
import WebKit

/// Watching while lying down. The film, or all of the browser, is turned and shaped so that it
/// looks straight from where the eyes are.
@MainActor @Observable
final class Bed {
    static let shared = Bed()

    struct Near: Identifiable, Equatable { var id: String; var title: String; var by: String; var length: String; var picture: URL? }

    /// Switched on by the person.
    private(set) var on = false
    /// The tab whose film is alone on the screen.
    private(set) var stage: Tab?
    private(set) var near: [Near] = []
    private(set) var beside = Beside()
    /// The turn the cards were laid out for.
    private(set) var turn = 0.0
    private(set) var holding = Holding()
    /// No face to be seen for a while, right after the start.
    private(set) var lost = false
    var keys = false { didSet { if keys { fade() } } }
    /// How strongly it turns, 0 to 10.
    var strength = UserDefaults.standard.object(forKey: Wish.lean) as? Int ?? 3 { didSet { UserDefaults.standard.set(strength, forKey: Wish.lean); anew() } }
    /// All of the browser follows, not only the film.
    var whole: Bool { !Wish.on(Wish.near, true) }

    @ObservationIgnored private let eyes = Eyes()
    @ObservationIgnored private var steady = Steady()
    @ObservationIgnored private(set) var pose = Pose.front
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var then = 0.0
    @ObservationIgnored private var tending: Task<Void, Never>?
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private weak var stood: UIView?
    @ObservationIgnored private var none = 0
    @ObservationIgnored private var misses = 0
    @ObservationIgnored private var roomy = false
    @ObservationIgnored private var written: Pose?
    @ObservationIgnored private var laid = false
    @ObservationIgnored private var tongue = Date.distantPast
    @ObservationIgnored private var dozing = false
    @ObservationIgnored private var looked = Date.distantPast
    @ObservationIgnored private var shape: (aspect: Double, bounds: CGSize)?
    @ObservationIgnored private var within = CGSize.zero
    @ObservationIgnored weak var plate: Plate?
    /// Width by height of the film.
    private(set) var aspect = 16.0 / 9

    private init() {
        eyes.seen = { [weak self] in self?.saw($0) }
        eyes.calm = { [weak self] in self?.calm() ?? false }
        eyes.stopped = { [weak self] words in if let words { self?.stop(); Browser.shared.say(Notice(kind: .word, words: words)) } }
    }

    private var lean: Double { Double(min(10, max(0, strength))) / 10 }

    // MARK: On and off

    func toggle() { on ? stop() : start() }

    func start() {
        guard !on else { return }
        if Phone.on { return Browser.shared.say(Notice(kind: .word, words: "寝ながらモードはiPadで使えます")) }
        guard Eyes.able else { return Browser.shared.say(Notice(kind: .word, words: "この\(Phone.word)では顔の向きを読めないため使えません")) }
        Task {
            #if !targetEnvironment(simulator)
            guard await AVCaptureDevice.requestAccess(for: .video) else { return Browser.shared.say(Notice(kind: .word, words: "カメラを使えません。\(Phone.word)の設定でTsugiにカメラを許可してください")) }
            #endif
            guard !on else { return }
            on = true
            (steady, pose, roomy, laid, looked, lost, none) = (Steady(), .front, false, false, .now, false, 0)
            eyes.start()
            let l = CADisplayLink(target: Beat { [weak self] in self?.step($0) }, selector: #selector(Beat.tick))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 60)
            l.add(to: .main, forMode: .common)
            link = l
            if !whole, Browser.shared.tab?.playing?.big != true { Browser.shared.say(Notice(kind: .word, words: "動画を開くと、寝ながらモードで大きく出ます")) }
            tending = Task { while !Task.isCancelled { await tend(); try? await Task.sleep(for: .seconds(1)) } }
        }
    }

    func stop() {
        guard on else { return }
        on = false
        eyes.stop()
        tending?.cancel()
        link?.invalidate()
        link = nil
        flat()
        leave()
        holding = Holding()
    }

    /// Tsugi is put away or comes back.
    func away(_ gone: Bool) {
        guard on else { return }
        if gone { eyes.stop(); link?.isPaused = true } else { eyes.start(); wake() }
    }

    // MARK: The film

    /// Every second: is there a film, and does the page still show it alone?
    private func tend() async {
        guard on else { return }
        if whole {
            if stage != nil { leave() }
            // The iPad was turned, and its window took the size back.
            if let shape, let v = root, v.bounds.size != shape.bounds || v.window?.bounds.size != within { self.shape = nil; wake() }
            return
        }
        let browser = Browser.shared, tab = stage ?? browser.tab
        guard let tab, browser.tabs.contains(where: { $0 === tab }) else { return leave() }
        if stage == nil {
            guard tab.playing?.playing == true, tab.playing?.big == true, tab.playing?.small != true, tab.playing?.full != true, browser.question == nil, !browser.overview else { return }
            Cinema.shared.end()
            guard await tab.bed(true) != nil, on, stage == nil else { return }
            stood = tab.stand
            (none, near) = (0, [])
            withAnimation(.easeInOut(duration: 0.35)) { stage = tab }
            keys = true
            return
        }
        // Between two films there may be none for a while.
        guard let size = await tab.bed(true) else { none += 1; if none > 14 { leave() }; return }
        none = 0
        if size.width > 0, size.height > 0 {
            let a = min(2.4, max(0.5, Double(size.width / size.height)))
            if abs(a - aspect) > 0.01 { aspect = a; plate?.fill(aspect); relay() }
        }
        // The page must have exactly the film's size and show it from its corner. Coming out of a
        // pane it kept the pane's sheet, its magnification or the room for the bar now and then, and
        // half of the film lay outside.
        if let web = tab.web, let film = web.superview, tab.stand === plate, tab.stage?.isMainFrame != false, tab.sheet.width > 0 {
            let v = tab.sheet
            if max(abs(v.width - film.bounds.width), abs(v.height - film.bounds.height)) > 3 {
                misses += 1
                if misses == 1 || misses == 4 { Diary.shared.note(.lie, nil, "動画の大きさが合わず直した（ページ \(Int(v.width))×\(Int(v.height))、場所 \(Int(film.bounds.width))×\(Int(film.bounds.height))、拡大 \(Int(web.scrollView.zoomScale * 100))%）") }
                plate?.fill(aspect, again: true)
            } else { misses = 0 }
        }
        var new = await tab.near()
        #if targetEnvironment(simulator)
        if Demo.on { new = (1...6).map { Near(id: "sample\($0)", title: "見本の動画 \($0)　夕方の海と山の道", by: "", length: "1\($0):0\($0)", picture: nil) } }
        #endif
        if new != near { near = new; relay() }
    }

    /// Back to the ordinary page.
    private func leave() {
        guard let tab = stage else { return }
        withAnimation(.easeInOut(duration: 0.3)) { stage = nil }
        keys = false
        beside = Beside()
        plate = nil
        tab.back(to: stood)
        Task { _ = await tab.bed(false) }
    }

    func play(_ n: Near) {
        guard let tab = stage ?? Browser.shared.tab else { return }
        beside = Beside()
        laid = false
        Task { await tab.play(near: n.id) }
    }

    private func fade() {
        fading?.cancel()
        fading = Task { try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled, stage?.playing?.playing != false { withAnimation(.easeOut(duration: 0.3)) { keys = false } } }
    }

    // MARK: What the camera saw

    private func saw(_ l: Eyes.Look) {
        looked = .now
        if lost { lost = false }
        if l.first { steady.set(l.pose) } else { steady.push(l.pose, l.dt) }
        if link?.isPaused == true { wake() }
        dozing = l.shut
        if l.tongue { tongue = .now }
        let tab = stage ?? Browser.shared.tab
        guard Wish.on(Wish.tongue, true), tab?.playing != nil, let tab else { return }
        var h = holding
        let did = h.see(tongue: l.tongue, shut: l.shut, next: !near.isEmpty && stage != nil, l.dt)
        if h != holding { holding = h }
        switch did {
        case .back: Task { await tab.video("skip(-10)") }
        case .next: if let n = near.first { play(n) }
        case nil: break
        }
    }

    /// Whether it is enough to look now and then. Not while anything moves, for a tongue, while the
    /// eyes are shut and shortly before the end, because then something may be wanted.
    private func calm() -> Bool {
        guard steady.still > 10, Date.now.timeIntervalSince(tongue) > 3 else { return false }
        if Wish.on(Wish.tongue, true), let p = (stage ?? Browser.shared.tab)?.reel, p.playing {
            return !dozing && !(p.length > 60 && p.length - p.time < 20)
        }
        return true
    }

    // MARK: The picture

    private func wake() { link?.isPaused = false }
    /// Something else than the person changed: the cards are laid out again.
    func anew() { laid = false; wake() }

    private func step(_ now: Double) {
        let dt = min(0.1, now - then)
        then = now
        if !lost, on, Date.now.timeIntervalSince(looked) > 8, steady.still == 0 { lost = true }
        guard let p = steady.step(dt) else { return }
        pose = p
        if whole { all() } else { plate?.lie(p, lean, aspect) }
        if steady.moving {
            if laid { laid = false; withAnimation(.easeOut(duration: 0.2)) { beside = Beside() } }
        } else {
            if !laid, steady.still > 1.5 { relay() }
            if steady.still > 1.5 { write(p) }
        }
        // Settled: nothing changes any more until the camera sees a move.
        if steady.still > 12 { link?.isPaused = true }
    }

    /// Where the person came to rest and how far the picture was turned for it, in numbers only.
    private func write(_ p: Pose) {
        if let w = written, abs(w.roll - p.roll) < 8, abs(w.aside - p.aside) < 8 { return }
        written = p
        let e = p.eye / Lens.points, turn = Lie.turn(p, lean: lean) * 180 / .pi
        func n(_ d: Double) -> String { String(Int(d.rounded())) }
        Diary.shared.note(.lie, nil, "目 \(n(e.x)), \(n(e.y)), \(n(e.z))mm、頭 \(n(p.roll))度、回した角度 \(n(turn))度、画面の向き \(root?.window?.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? 0)")
    }

    /// Lays the cards into the room beside the film, if there is enough of it.
    private func relay() {
        guard on, stage != nil, let size = plate?.bounds.size, size.width > 0, !steady.moving else { return }
        laid = true
        let lie = Lie(pose, lean: lean, aspect: aspect, in: size), part = lie.area / Lie(.front, lean: lean, aspect: aspect, in: size).area
        if part <= 0.6 { roomy = true } else if part >= 0.85 { roomy = false }
        let new = roomy && !near.isEmpty ? Beside(lie, in: size, most: near.count) : Beside()
        if new != beside { withAnimation(.easeOut(duration: 0.4)) { beside = new; turn = lie.turn } }
    }

    // MARK: All of the browser

    private var root: UIView? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow ?? ($0 as? UIWindowScene)?.windows.first }.first?.rootViewController?.view }

    private func all() {
        guard let v = root, let w = v.window else { return }
        let size = w.bounds.size
        w.backgroundColor = .black
        // The page gets a new size only at rest, or it would be laid out anew with each move.
        if shape == nil || !steady.moving && steady.still > 0.8 {
            let a = Lie.best(pose, lean: lean, in: size), l = Lie(pose, lean: lean, aspect: a, in: size, margin: 0)
            // Smaller on the screen, it holds less, so that the words stay large enough to read.
            let room = Double(size.width * size.height), k = min(1, (l.area / room).squareRoot() / 0.85), high = (room / a).squareRoot() * k
            let b = CGSize(width: (high * a).rounded(), height: high.rounded())
            if shape == nil || abs(shape!.aspect - a) > 0.01 || abs(shape!.bounds.width - b.width) > 40 {
                (shape, within) = ((a, b), size)
                UIView.animate(withDuration: 0.3) { v.bounds.size = b; v.layoutIfNeeded() }
            }
        }
        guard let shape else { return }
        v.center = CGPoint(x: size.width / 2, y: size.height / 2)
        v.transform3D = Lie(pose, lean: lean, aspect: Double(shape.bounds.width / shape.bounds.height), in: size, margin: 0).transform(shape.bounds)
    }

    private func flat() {
        guard shape != nil else { return }
        shape = nil
        guard let v = root, let w = v.window else { return }
        UIView.animate(withDuration: 0.3) { v.transform3D = CATransform3DIdentity; v.frame = w.bounds; v.layoutIfNeeded() }
    }
}

/// So that the link doesn't hold what it drives.
@MainActor final class Beat: NSObject {
    let f: (Double) -> Void
    init(_ f: @escaping (Double) -> Void) { self.f = f }
    @objc func tick(_ l: CADisplayLink) { f(l.targetTimestamp) }
}

extension Lie {
    func transform(_ s: CGSize) -> CATransform3D {
        let m = map(Double(s.width), Double(s.height))
        var t = CATransform3DIdentity
        t.m11 = m[0][0]; t.m21 = m[0][1]; t.m41 = m[0][2]
        t.m12 = m[1][0]; t.m22 = m[1][1]; t.m42 = m[1][2]
        t.m14 = m[2][0]; t.m24 = m[2][1]; t.m44 = m[2][2]
        return t
    }
}

/// Black, with the film on it as it has to lie.
final class Plate: UIView {
    private let film = UIView()
    private weak var tab: Tab?
    private var last = CGSize.zero
    private var keys: UIHostingController<BedKeys>?

    init(_ tab: Tab) {
        super.init(frame: .zero)
        self.tab = tab
        backgroundColor = .black
        clipsToBounds = true
        film.backgroundColor = .black
        // Turned edges are smooth only so.
        film.layer.allowsEdgeAntialiasing = true
        addSubview(film)
        let k = UIHostingController(rootView: BedKeys(tab: tab))
        k.view.backgroundColor = .clear
        k.safeAreaRegions = []
        keys = k
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        fill(Bed.shared.aspect)
        if bounds.size != last { last = bounds.size; Bed.shared.anew() }
    }

    /// The film's own size: as large as it can be when seen from the front.
    func fill(_ aspect: Double, again: Bool = false) {
        guard bounds.width > 0, let tab else { return }
        let w = min(bounds.width, bounds.height * aspect), size = CGSize(width: w.rounded(), height: (w / aspect).rounded())
        if let web = tab.web, web.superview !== film {
            tab.stand = self
            web.transform = .identity
            film.addSubview(web)
            if let k = keys?.view { film.addSubview(k) }
        }
        if let web = tab.web as? PageView {
            // Nothing of the pane it came from goes on here.
            if web.lift > 0 { web.lie(under: 0, foot: 0) }
            web.scrollView.contentInset = .zero
            web.scrollView.contentInsetAdjustmentBehavior = .never
            if web.scrollView.zoomScale != 1 { web.scrollView.setZoomScale(max(1, web.scrollView.minimumZoomScale), animated: false) }
            if again { web.frame = film.bounds.insetBy(dx: 0.5, dy: 0.5) }
        }
        film.bounds.size = size
        film.center = CGPoint(x: bounds.midX, y: bounds.midY)
        tab.web?.frame = film.bounds
        tab.web?.scrollView.contentOffset = .zero
        keys?.view.frame = film.bounds
        lie(Bed.shared.pose, Double(Bed.shared.strength) / 10, aspect)
    }

    func lie(_ p: Pose, _ lean: Double, _ aspect: Double) {
        guard bounds.width > 0, film.bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        film.transform3D = Lie(p, lean: lean, aspect: aspect, in: bounds.size).transform(film.bounds.size)
        CATransaction.commit()
    }
}
