import AVKit
import UIKit
import WebKit

/// A trial: a film that isn't in full screen goes on in a small window when Tsugi is left.
///
/// iOS makes a film within a page small only for a finger. What it does by itself is the small window
/// of a video call, which may show any view. So the page is put into such a window with nothing but
/// its film to be seen. Whether the picture goes on moving while Tsugi is away only the iPad can tell:
/// that is written into the notes, in numbers. Off unless the person switches it on.
@MainActor
final class Aside: NSObject, AVPictureInPictureControllerDelegate {
    static let shared = Aside()
    static let key = "browser.aside"
    static var wished: Bool { UserDefaults.standard.bool(forKey: key) && AVPictureInPictureController.isPictureInPictureSupported() }

    private var pip: AVPictureInPictureController?
    private var screen: AVPictureInPictureVideoCallViewController?
    private weak var tab: Tab?
    private weak var from: UIView?
    private weak var stood: UIView?
    private var out = false
    private var looking: Task<Void, Never>?

    /// Called whenever something begins or stops to play: is there a film to be taken along?
    func look() {
        guard !out else { return }
        guard Self.wished, !Bed.shared.on, let t = Browser.shared.tab, let p = t.playing, p.playing, p.big, !p.small, !p.full, let stand = t.stand, stand.window != nil else { return drop() }
        guard pip == nil || from !== stand || tab !== t else { return }
        drop()
        let s = AVPictureInPictureVideoCallViewController()
        s.preferredContentSize = CGSize(width: 640, height: 360)
        s.view.backgroundColor = .black
        // The small window belongs to whoever has a sound of their own; the page's keeps playing along.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        let c = AVPictureInPictureController(contentSource: .init(activeVideoCallSourceView: stand, contentViewController: s))
        c.canStartPictureInPictureAutomaticallyFromInline = true
        c.delegate = self
        (pip, screen, tab, from) = (c, s, t, stand)
    }

    private func drop() {
        pip?.canStartPictureInPictureAutomaticallyFromInline = false
        pip?.delegate = nil
        (pip, screen, from, tab) = (nil, nil, nil, nil)
    }

    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) { MainActor.assumeIsolated { leave() } }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        let code = (error as NSError).code
        MainActor.assumeIsolated { Diary.shared.note(.aside, nil, "始められなかった（\(code)）"); home() }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void) { MainActor.assumeIsolated { home() }; done(true) }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) { MainActor.assumeIsolated { home() } }

    private func leave() {
        guard !out, let tab, let web = tab.web, let screen else { return }
        out = true
        stood = tab.stand
        // A place like the one it has on the screen; the page keeps its size and is shown smaller.
        let stand = PageHost.Stand(frame: screen.view.bounds)
        stand.backgroundColor = .black
        stand.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        (stand.web, stand.tab) = (web, tab)
        web.transform = .identity
        web.bounds.size = CGSize(width: 960, height: 540)
        stand.addSubview(web)
        screen.view.addSubview(stand)
        tab.stand = stand
        looking = Task {
            if let size = await tab.bed(true), size.width > 0, size.height > 0 {
                screen.preferredContentSize = CGSize(width: 640, height: 640 * size.height / size.width)
                web.bounds.size = CGSize(width: 960, height: 960 * size.height / size.width)
                stand.setNeedsLayout()
            }
            let first = await frames(tab)
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, out else { return }
            let then = await frames(tab)
            Diary.shared.note(.aside, nil, first.flatMap { a in then.map { b in "8秒で映像\(b.0 - a.0)枚、時間\(b.1 - a.1)秒進んだ" } } ?? "ページが答えなかった")
        }
    }

    /// How many pictures the film has drawn so far, and where it is.
    private func frames(_ tab: Tab) async -> (Int, Int)? {
        let got = await tab.within(2) { await tab.video("drawn()") as? [NSNumber] }
        return got.flatMap { $0.count == 2 ? ($0[0].intValue, $0[1].intValue) : nil }
    }

    private func home() {
        looking?.cancel()
        guard out, let tab else { return }
        out = false
        tab.back(to: stood)
        Task { _ = await tab.bed(false) }
        drop()
        Task { try? await Task.sleep(for: .seconds(1)); look() }
    }
}
