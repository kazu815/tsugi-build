import SwiftUI
import UserNotifications

@main
struct TsugiApp: App {
    @Environment(\.scenePhase) private var phase

    init() {
        UNUserNotificationCenter.current().delegate = Banners.shared
        Daily.register()
        Floating.shared.watch()
        Theme.prepare()
    }

    /// The browser. The signing screen opens from its menu.
    @ViewBuilder private var first: some View {
        #if targetEnvironment(simulator)
        if Demo.on, Demo.name != "browser" { HomeView() } else if let w = Demo.window {
            BrowserView().frame(width: w.width, height: w.height).clipped()
        } else { BrowserView() }
        #else
        BrowserView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            first
                .environment(Model.shared)
                .modifier(Dressed())
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    // A page is waiting for a file: it's for that page.
                    if Hand.shared.wanted != nil { return Hand.shared.receive(url) }
                    Browser.shared.signer = true
                    Model.shared.take(url)
                }
        }
        .onChange(of: phase) {
            switch phase {
            case .active: Task { await Model.shared.refresh(); Model.shared.pickUp(); Model.shared.renewQuietly() }
            case .background: Daily.schedule()
            default: break
            }
        }
    }
}

/// A view of its own, so that it follows when the look changes.
private struct Dressed: ViewModifier {
    func body(content: Content) -> some View { content.preferredColorScheme(Look.shared.wanted).tint(Theme.gold).background { Follow() } }
    /// The plain look goes by day and night as the device does.
    private struct Follow: View {
        @Environment(\.colorScheme) private var now
        var body: some View { Color.clear.onChange(of: now, initial: true) { Look.shared.device(now) } }
    }
}
