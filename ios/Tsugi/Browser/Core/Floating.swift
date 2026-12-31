import UIKit
import WebKit

/// Films in a small window, when Tsugi is left and when it comes back.
///
/// From full screen, iOS makes a film small by itself. From within a page there is no such way: it
/// can only be asked for by a finger, and what is asked for while Tsugi is being left fails, now and
/// then leaving WebKit's clear window over all of Tsugi: the film plays on and nothing can be
/// touched any more. So nothing is asked for on leaving. Should such a window ever be there, it is
/// taken away on the way back.
@MainActor
final class Floating {
    static let shared = Floating()
    private var clearing: Task<Void, Never>?
    /// Tsugi itself has something laid over it.
    var hold = false

    func watch() {
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { for t in Browser.shared.shown { t.typed() } }
        }
        NotificationCenter.default.addObserver(forName: UIScene.willDeactivateNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { Floating.shared.clearing?.cancel() }
        }
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: nil) { n in
            MainActor.assumeIsolated { if let s = n.object as? UIWindowScene { Floating.shared.back(s) } }
        }
    }

    private func back(_ scene: UIWindowScene) {
        clearing?.cancel()
        clearing = Task {
            for pause in [0.05, 0.35, 0.8, 1.5] {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled, scene.activationState == .foregroundActive else { return }
                await clear(scene)
            }
        }
    }

    /// Takes away WebKit's window for a film that isn't in it.
    private func clear(_ scene: UIWindowScene) async {
        guard !hold, scene.windows.contains(where: { !$0.isHidden && Self.films($0) }) else { return }
        // A film may really fill the screen in that window. A page that doesn't answer has none.
        for t in Browser.shared.tabs where t.web != nil {
            if t.web?.fullscreenState != .notInFullscreen { return }
            if await t.within(0.5, { await t.mode() }) == "fullscreen" { return }
        }
        let left = scene.windows.filter { !$0.isHidden && Self.films($0) }
        guard !left.isEmpty else { return }
        for w in left { w.isHidden = true }
        scene.windows.first { !$0.isHidden && $0.windowLevel == .normal }?.makeKey()
        Diary.shared.note(.sheet)
        // The page still takes its film for a small one, and there is no window.
        for t in Browser.shared.tabs where t.web != nil && !t.floats {
            if await t.within(0.5, { await t.mode() }) == "picture-in-picture" { t.ask("small(false)") }
        }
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
