import UIKit
import WebKit

/// Lets the film go on in a small window when Tsugi is left.
///
/// From full screen, iOS does it by itself. From within a page a small window has to be asked for,
/// and iOS only begins one while the app is still in front. Asked a moment later it says no, and
/// WebKit, which has already laid a clear window over all of Tsugi for it, may leave that window
/// there: the film plays on and nothing can be touched any more. So it is asked for before Tsugi
/// stops being in front, Tsugi waits with leaving until the window stands, and whatever is left
/// over is taken away on the way back.
@MainActor
final class Floating {
    static let shared = Floating()
    /// The page whose film was made small on leaving.
    private weak var tab: Tab?
    private var clearing: Task<Void, Never>?
    /// Tsugi itself has something laid over it.
    var hold = false

    /// How often iOS said no although it was asked in time. After the second time it isn't asked again.
    private static let refused = "browser.floatRefused"
    static func forgive() { UserDefaults.standard.removeObject(forKey: refused) }

    func watch() {
        NotificationCenter.default.addObserver(forName: UIScene.willDeactivateNotification, object: nil, queue: nil) { n in
            MainActor.assumeIsolated { if let s = n.object as? UIWindowScene { Floating.shared.leave(s) } }
        }
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: nil) { n in
            MainActor.assumeIsolated { if let s = n.object as? UIWindowScene { Floating.shared.back(s) } }
        }
    }

    private func leave(_ scene: UIWindowScene) {
        clearing?.cancel()
        let store = UserDefaults.standard, browser = Browser.shared
        guard !hold, scene.activationState == .foregroundActive, tab == nil, Wish.on(Wish.small, true), store.integer(forKey: Self.refused) < 2,
              let t = ([browser.tab].compactMap { $0 } + browser.seen).first(where: { $0.playing?.playing == true && $0.playing?.big == true }),
              let p = t.playing, p.can, !p.small, !p.full, let web = t.web, web.window != nil, web.fullscreenState == .notInFullscreen else { return }
        tab = t
        t.floats = false
        t.ask("small(true)")
        if wait(1.0, until: { t.floats }) { return store.removeObject(forKey: Self.refused) }
        // Taken back while iOS still listens.
        store.set(store.integer(forKey: Self.refused) + 1, forKey: Self.refused)
        t.ask("small(false)")
        _ = wait(0.25) { false }
    }

    /// The page and WebKit answer in the meantime; only leaving waits.
    private func wait(_ seconds: Double, until done: () -> Bool) -> Bool {
        let end = Date.now + seconds
        while !done(), Date.now < end { RunLoop.main.run(mode: .default, before: .now + 0.01) }
        return done()
    }

    private func back(_ scene: UIWindowScene) {
        let t = tab, went = t?.floats == true
        tab = nil
        if went { t?.ask("small(false)") }
        clearing?.cancel()
        clearing = Task {
            for (i, pause) in [0.4, 0.8, 1.5].enumerated() {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled, scene.activationState == .foregroundActive else { return }
                await clear(scene, t, last: i == 2)
            }
            if t != nil, !went { Browser.shared.say(Notice(kind: .word, words: "小窓にできませんでした。全画面の動画なら小窓になります")) }
        }
    }

    /// Takes away WebKit's window for a film that isn't in it.
    private func clear(_ scene: UIWindowScene, _ t: Tab?, last: Bool) async {
        let left = scene.windows.filter { !$0.isHidden && Self.films($0) }
        let mode = await t?.mode()
        if !left.isEmpty {
            // A film may really fill the screen in that window.
            for t in Browser.shared.tabs where t.web != nil {
                if t.web?.fullscreenState != .notInFullscreen { return }
                if await t.mode() == "fullscreen" { return }
            }
            for w in left { w.isHidden = true }
            scene.windows.first { !$0.isHidden && $0.windowLevel == .normal }?.makeKey()
        }
        // The page still takes its film for a small one, and there is no window: it starts over
        // where it was.
        if let t, !t.floats, mode == "picture-in-picture" { if last { t.again() } else { t.ask("small(false)") } }
    }

    /// WebKit's: a plain clear window with an empty controller, above everything of Tsugi's.
    private static func films(_ w: UIWindow) -> Bool {
        type(of: w) == UIWindow.self && w.windowLevel > .normal && w.rootViewController.map { type(of: $0) == UIViewController.self } == true
            && (w.backgroundColor.map { $0.cgColor.alpha < 0.01 } ?? true)
    }

    #if targetEnvironment(simulator)
    /// The simulator has no small windows, so the tests lay such a window over Tsugi themselves.
    func pretend(_ scene: UIWindowScene) {
        let w = UIWindow(windowScene: scene)
        w.backgroundColor = .clear
        w.rootViewController = UIViewController()
        w.windowLevel = .init(5)
        w.makeKeyAndVisible()
        left = w
    }
    private var left: UIWindow?
    #endif
}
