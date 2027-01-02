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
        } else if Demo.pad {
            // An iPad's screen on an iPhone's, made smaller as a whole.
            GeometryReader { g in BrowserView().frame(width: 1180, height: 820).clipped().scaleEffect(min(g.size.width / 1180, g.size.height / 820), anchor: .topLeading) }.ignoresSafeArea()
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
                    guard url.isFileURL else { return Link.take(url) }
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

/// A link that Safari hands over: a web address and nothing else, into a tab of its own.
@MainActor enum Link {
    private static var last: (url: URL, at: Date)?
    static func web(_ url: URL) -> URL? {
        guard url.scheme?.lowercased() == "tsugi", url.host()?.lowercased() == "open",
              let s = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value, s.count < 8000,
              let to = URL(string: s), ["http", "https"].contains(to.scheme?.lowercased() ?? ""), to.host()?.isEmpty == false, to.user() == nil, to.password() == nil else { return nil }
        return to
    }
    static func take(_ url: URL) {
        guard let to = web(url) else { return }
        // Both ways of handing it over may come through.
        if let last, last.url == to, last.at > .now - 3 { return }
        last = (to, .now)
        Browser.shared.signer = false
        Browser.shared.overview = false
        Browser.shared.open(to, secret: false)
    }
}
