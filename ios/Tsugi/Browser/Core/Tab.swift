import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// The video a page plays, as video.js tells it.
/// Tapping one place again and again.
struct Rapid {
    struct At { var frame: WKFrameInfo; var x: Double; var y: Double }
    var rate = 10
    var aiming = false
    var on = false
    /// Only while a finger is down.
    var hold = false
    var hits = 0
    var at: At?
    /// The same place on the screen, in the page's view.
    var spot: CGPoint?
}

struct Playing: Equatable {
    var playing = false
    var rate = 1.0
    var time = 0
    var length = 0
    var small = false
    /// In iOS's own full screen for films.
    var full = false
    var can = true
    var loop = false
    /// Large enough to be what the page is about.
    var big = false
}

/// One tab: its page, what the page may do and what was kept from it.
@MainActor @Observable
final class Tab: NSObject, Identifiable {
    let id: UUID
    let secret: Bool
    /// Shown over the page it was opened from, and not yet a tab.
    @ObservationIgnored var hovering = false
    /// Never seen: it only listens ahead for the songs of a series (Songs.swift).
    @ObservationIgnored var scouting: Songs.Scouting?
    @ObservationIgnored unowned let browser: Browser

    var title = ""
    var url: URL?
    var progress = 0.0
    var loading = false
    var canBack = false
    var canForward = false
    /// It began with the page for new tabs, and that is where the way back ends.
    @ObservationIgnored private var blank = false
    /// The page that was left for it, still there for the way forward.
    private var beyond: URL?
    var mayBack: Bool { canBack || blank && !empty }
    var mayForward: Bool { empty ? beyond != nil : canForward }
    var secure = false
    var picture: UIImage?
    /// The site's own small picture.
    var icon: UIImage?
    /// Small, in front, and not closed by a slip of the finger.
    var pinned = false
    /// Stopped on this page, by kind.
    var tally: [String: Int] = [:]
    var stopped: Int { tally.values.reduce(0, +) }
    /// The film without how far it is: that changes every second, and with it all that looks at this
    /// would be made anew every second, the whole screen among it. Who shows the time takes `reel`.
    var playing: Playing? { didSet { if playing == nil, reel != nil { reel = nil } } }
    private(set) var reel: Playing?
    var trouble: String?
    /// Since when there is nothing to see although a page was asked for.
    var waiting: Date?
    /// Shown in one line while something stands still.
    private(set) var slow: Slow?
    @ObservationIgnored private var blamed: Slow?
    @ObservationIgnored private var weighing: Task<Void, Never>?
    @ObservationIgnored private var mended: (page: String, at: Date)?
    /// How far the film of this page has got, and where one is to go on after the page was opened anew.
    @ObservationIgnored private var watched: (page: String, at: Int)?
    @ObservationIgnored private var resume: (page: String, at: Int, since: Date)?
    /// When the page last said anything by itself.
    @ObservationIgnored private var spoke = Date.distantPast
    /// Counts the views made for this tab and those that lost their place, so that the screen takes up the right one.
    private(set) var made = 0
    /// The page asked for the blocker to be switched off.
    var wall = false
    var picking = false
    var picked: String?
    var translated = false
    /// The page has a field for a code that was sent.
    private(set) var asksCode = false
    var readable = false
    /// Silenced by the person, whatever plays in it.
    var hushed = false
    /// How loud, against the iPad's own volume.
    private(set) var loud = 1.0
    /// The slider for it is out.
    var tuning = false
    var rapid: Rapid?
    /// Draws the change from one page to the next.
    @ObservationIgnored private(set) lazy var turner = Turner(self)

    @ObservationIgnored private(set) var web: WKWebView?
    /// The newest place on screen for the page. An older one that is just fading away must not take it back.
    @ObservationIgnored weak var stand: UIView?
    /// The list a film was opened from, and the film's page when it was made small: seen behind the film on its way.
    @ObservationIgnored private(set) var before: UIImage?
    @ObservationIgnored var filmPage: UIView?
    /// Asked for by Tsugi and not yet judged.
    @ObservationIgnored private var asked = false
    @ObservationIgnored private var idle = 0
    /// It became a download or was stopped on purpose: nothing more will come.
    @ObservationIgnored private var settled = false
    @ObservationIgnored private var ends: [Date] = []
    /// Where the video is.
    @ObservationIgnored private var stage: WKFrameInfo?
    @ObservationIgnored private var asleep: Data?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    /// The name of the event page.js speaks to shield.js with. The page never learns it.
    @ObservationIgnored private let key = "k" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
    /// The same for passkey.js and passline.js.
    @ObservationIgnored private let pass = "p" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
    /// And for sound.js, which has its hand on the sound a page makes itself.
    @ObservationIgnored private let tune = "s" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
    @ObservationIgnored private var touched: (href: String, at: Date)?
    /// A small window with this page's film really stands.
    @ObservationIgnored var floats = false
    @ObservationIgnored private var started = Date.distantPast
    @ObservationIgnored private var thin = false
    /// An address Tsugi itself opens: typed, tapped in a list or said yes to.
    @ObservationIgnored private var own: URL?
    @ObservationIgnored private var underway = false
    /// iOS ended the page's process while nobody was looking.
    @ObservationIgnored private var ended = false
    @ObservationIgnored private var guarded: Set<String> = []
    @ObservationIgnored private var tools = false
    @ObservationIgnored private var frames: [WKFrameInfo] = []
    /// The page this one opened from.
    @ObservationIgnored var opener: UUID?
    /// Where the last finger came down on the page.
    @ObservationIgnored var touch = CGPoint.zero
    @ObservationIgnored private var pace: Double?
    /// How far the page reaches up behind the bar, and its colour there.
    @ObservationIgnored var lift = 0.0 {
        didSet {
            guard lift != oldValue else { return }
            tasteSoon()
            if lift == 0, ShieldCore.site(web?.url) == "youtube.com" { web?.evaluateJavaScript("globalThis.tsugiLift?.(0),0", in: nil, in: .tsugi) { _ in } }
        }
    }
    private(set) var roof: Roof?
    @ObservationIgnored private var tasting: Task<Void, Never>?
    /// When the page's upper edge was last asked about, and when it was last painted for that.
    @ObservationIgnored private var tasted = Date.distantPast
    @ObservationIgnored private var painted = (at: Date.distantPast, said: [Int](), y: -1.0)
    @ObservationIgnored private var sizing = 0
    @ObservationIgnored private var narrow = false
    /// It stands beside other pages.
    @ObservationIgnored var paned = false { didSet { if paned != oldValue { beside(); full(["on": paned]) } } }
    /// The room the page has on the screen; its own sheet may be larger.
    @ObservationIgnored private(set) var room = CGSize.zero
    /// When the page last got another size.
    @ObservationIgnored private var sized = Date.distantPast
    /// How often in a row the page didn't answer, and since when.
    @ObservationIgnored private var mute: Date?
    @ObservationIgnored private var asking = false
    @ObservationIgnored private var retried: URL?
    /// Where the page is on its way to, and since when. None: it can't simply be asked for again.
    @ObservationIgnored private var ahead: URL?
    @ObservationIgnored private var began: Date?
    @ObservationIgnored private var curing: Task<Void, Never>?
    /// What was done about the pictures of this page so far, and when last.
    @ObservationIgnored private var cure = (step: 0, at: Date.distantPast, page: "")
    /// When the screen is next looked at: is what has come drawn, too?
    @ObservationIgnored private var gaze: Date?
    @ObservationIgnored private var gazing = false
    @ObservationIgnored private var blind = 0
    /// When the person last said that it stands still.
    @ObservationIgnored private var cried = Date.distantPast
    /// Magnified by the person: not undone while they look.
    @ObservationIgnored private var pinched = false
    @ObservationIgnored private var dialogs = 0
    @ObservationIgnored private(set) var used = Date.now

    var site: String { ShieldCore.site(url) }
    var host: String { url.map(Self.name) ?? "" }
    /// Whether a line shows how far the page has come. On YouTube the page itself shows it.
    var coming: Bool { loading && site != "youtube.com" }
    /// Whether a Short is being watched.
    var short: Bool { site == "youtube.com" && url?.path().hasPrefix("/shorts/") == true }
    static func name(_ url: URL) -> String { (url.host() ?? "").replacing(#/^www\./#, with: "") }
    var level: Level { Memory.shared.level(site) }
    var empty: Bool { url == nil }

    init(_ browser: Browser, id: UUID = UUID(), secret: Bool = false, url: URL? = nil, title: String = "", state: Data? = nil, pinned: Bool = false) {
        self.browser = browser
        self.id = id
        self.secret = secret
        self.url = url
        self.title = title
        self.pinned = pinned
        asleep = state
        blank = url == nil
        super.init()
        if !secret { icon = Icons.shared.known(host) }
    }

    /// Something in it sounds: a film, or what the page makes by itself.
    var noisy: Bool { playing?.playing == true || sounds }
    private(set) var sounds = false

    /// What the finger that is down came down on, as hold.js says it at once.
    struct Grip {
        var url: URL?
        var words = ""
        /// A picture without a link: where the finger is in it, and how large it is, as the page counts.
        var picture: CGRect?
        var at = Date.now
        /// What a code in that picture says.
        var code: Task<String?, Never>?
        var said: String?
    }
    @ObservationIgnored private(set) var grip: Grip?
    /// The same place as `touch`, in the view that holds the page.
    @ObservationIgnored var spot = CGPoint.zero
    /// The first of two taps on a link: where the page was then.
    @ObservationIgnored private var tapped: (url: URL, page: URL?, at: Date, spot: CGPoint)?
    /// When two taps were last answered: the page and the screen both tell of them.
    @ObservationIgnored private var answered: (url: URL?, at: Date) = (nil, .distantPast)
    /// A single tap has just set a page off that changes by itself; and the tab that two taps opened.
    @ObservationIgnored private var went = Date.distantPast
    @ObservationIgnored private var behind: UUID?
    func landed(_ p: CGPoint) { (spot, grip) = (p, nil); fingers += 1 }
    /// How many came down so far.
    @ObservationIgnored private(set) var fingers = 0

    // MARK: The page's view

    static func settings(secret: Bool) -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = secret ? hidden : .default()
        c.allowsInlineMediaPlayback = true
        c.allowsPictureInPictureMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = Wish.on(Wish.autoplay, false) ? [] : .audio
        c.upgradeKnownHostsToHTTPS = true
        c.preferences.isElementFullscreenEnabled = true
        c.preferences.isFraudulentWebsiteWarningEnabled = true
        // What opens is judged where it's asked for, not by whether there was a tap.
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        let system = UIDevice.current.systemVersion.split(separator: ".").prefix(2).joined(separator: ".")
        c.applicationNameForUserAgent = Phone.on ? "Version/\(system) Mobile/15E148 Safari/604.1" : "Version/\(system) Safari/605.1.15"
        #if targetEnvironment(simulator)
        Bench.adjust(c)
        #endif
        return c
    }

    /// One store for all private tabs, gone when Tsugi closes.
    private static var hidden = WKWebsiteDataStore.nonPersistent()
    static func forget() { hidden = .nonPersistent() }

    /// Makes the page's view if there is none, and brings back what it showed.
    @discardableResult
    func wake(_ settings: WKWebViewConfiguration? = nil) -> WKWebView {
        used = .now
        if let web { if ended { revive() }; return web }
        Pulse.shared.at("ページを起こす")
        let c = settings ?? Self.settings(secret: secret)
        // What is only looked at doesn't begin to sound by itself.
        if scouting != nil { c.websiteDataStore = .nonPersistent() }
        if hovering || scouting != nil { c.mediaTypesRequiringUserActionForPlayback = .audio }
        // A window's settings come with its opener's line to the app. Each tab gets its own.
        c.userContentController = WKUserContentController()
        c.userContentController.addScriptMessageHandler(Ear(tab: self), contentWorld: .tsugi, name: "tsugi")
        let web = PageView(frame: CGRect(x: 0, y: 0, width: 1000, height: 1000), configuration: c)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.isFindInteractionEnabled = true
        web.scrollView.pinchGestureRecognizer?.addTarget(self, action: #selector(pinch))
        web.isOpaque = false
        web.scrollView.keyboardDismissMode = .interactive
        let pull = UIRefreshControl()
        pull.addAction(UIAction { [weak self, weak pull] _ in
            guard let self, let pull else { return }
            if (self.web as? PageView)?.held == true { pull.endRefreshing() } else { Task { await self.refresh(pull) } }
        }, for: .valueChanged)
        pull.tintColor = UIColor(white: 0.72, alpha: 1)
        web.scrollView.refreshControl = pull
        web.tab = self
        web.addGestureRecognizer(FilmPull(web))
        let ask = Selector(("_setInputDelegate:"))
        if web.responds(to: ask) { web.perform(ask, with: typist) }
        dress(web)
        watching = [
            web.observe(\.estimatedProgress) { [weak self] w, _ in MainActor.assumeIsolated { self?.progress = w.estimatedProgress } },
            web.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.loading = w.isLoading } },
            web.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canBack = w.canGoBack } },
            web.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canForward = w.canGoForward } },
            web.observe(\.hasOnlySecureContent) { [weak self] w, _ in MainActor.assumeIsolated { self?.secure = w.hasOnlySecureContent && w.url?.scheme == "https" } },
            web.observe(\.fullscreenState) { w, _ in MainActor.assumeIsolated { if let w = w as? PageView { Cinema.shared.screen(w) } } },
            web.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { self?.named(w) } },
            web.scrollView.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.tasteSoon(); (self?.web as? PageView)?.rest() } },
            web.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { self?.moved(w) } },
        ]
        self.web = web
        made += 1
        if settings == nil {
            if url != nil { waiting = .now }
            if let asleep {
                self.asleep = nil
                Task {
                    await Shield.shared.prepare()
                    guard self.web === web else { return }
                    equip(url)
                    (own, asked) = (url, true)
                    web.interactionState = asleep
                    // What was kept may hold no page at all, for one that was left before it came.
                    try? await Task.sleep(for: .seconds(1))
                    if self.web === web, web.url == nil, !web.isLoading, let url { load(url) }
                }
            } else if let url {
                load(url)
            }
        }
        return web
    }

    /// What of the page's view follows the look.
    func dress(_ view: WKWebView? = nil) {
        guard let web = view ?? web else { return }
        web.allowsBackForwardNavigationGestures = !turner.ours
        // Also for pages that aren't on screen just now.
        web.overrideUserInterfaceStyle = Look.shared.scheme == .light ? .light : .dark
        web.backgroundColor = UIColor(Theme.bottom)
        web.underPageBackgroundColor = UIColor(Theme.bottom)
        tasteSoon()
    }

    /// Lets the page go to save memory. What it showed comes back with `wake`.
    func sleep() {
        guard let web, playing?.playing != true, playing?.small != true, !sounds else { return }
        asleep = web.interactionState as? Data
        drop()
    }

    func drop() {
        watching = []
        web?.stopLoading()
        web?.configuration.userContentController.removeAllScriptMessageHandlers()
        web?.removeFromSuperview()
        web = nil
        waiting = nil
        stage = nil
        playing = nil
        loading = false
        tools = false
        picking = false
    }

    var state: Data? { asleep ?? web?.interactionState as? Data }

    private func named(_ w: WKWebView) {
        guard let t = w.title, !t.isEmpty else { return }
        title = t
        if !secret, let url = w.url { Memory.shared.rename(url, t) }
    }

    private func moved(_ w: WKWebView) {
        guard let new = w.url, new != url, new.scheme != "about" else { return }
        url = new
        gaze = .now + 6
        lighten("ページが変わった")
        // Pages that change their address without loading.
        if !underway, !secret { Memory.shared.visited(new, w.title ?? "") }
        if !underway, narrow { pinched = false; Task { await refit([600, 1500]) } }
        browser.keepSoon()
    }

    func load(_ url: URL) {
        self.url = url
        beyond = nil
        trouble = nil
        settled = false
        own = url
        let web = wakeQuiet()
        Task {
            await Shield.shared.prepare()
            guard self.own == url, self.web === web else { return }
            if web.url == nil { waiting = waiting ?? .now }
            asked = true
            web.load(URLRequest(url: url))
        }
    }

    private func wakeQuiet() -> WKWebView {
        if let web { return web }
        let kept = url
        (asleep, url) = (nil, nil)
        let w = wake()
        url = kept
        return w
    }

    func reload() {
        trouble = nil
        guard let web else { wake(); return }
        if web.url == nil, let url { load(url) } else { web.reload() }
    }

    /// Pulled down at the top. YouTube's lists come anew by themselves: its rows, its small player and
    /// the page stay, and so does the old list until there is another. Everywhere else it is the page.
    private func refresh(_ pull: UIRefreshControl) async {
        guard let web, site == "youtube.com",
              let m = await within(0.4, { try? await web.callAsyncJavaScript("return globalThis.tsugiFresh?.stays()", arguments: [:], in: nil, contentWorld: .tsugi) as? [String: Any] }),
              let stand = web.superview else { reload(); pull.endRefreshing(); return }
        let wide = web.bounds.width, lift = lift * grain
        let top = ((m["top"] as? NSNumber)?.doubleValue ?? 0) * wide + lift, left = ((m["left"] as? NSNumber)?.doubleValue ?? 0) * wide
        // The ring turns a moment longer above; the list itself is covered by what it was.
        pull.endRefreshing()
        try? await Task.sleep(for: .milliseconds(280))
        guard self.web === web, web.superview === stand, let old = web.resizableSnapshotView(from: CGRect(x: left, y: top, width: wide - left, height: max(1, web.bounds.height - top)), afterScreenUpdates: false, withCapInsets: .zero) else { return reload() }
        old.frame = CGRect(x: left, y: top, width: wide - left, height: max(1, web.bounds.height - top))
        old.isUserInteractionEnabled = false
        // The small player goes on in a hole of it.
        if let s = (m["small"] as? [NSNumber])?.map(\.doubleValue), s.count == 4 {
            let hole = CAShapeLayer(), p = UIBezierPath(rect: old.bounds)
            p.append(UIBezierPath(roundedRect: CGRect(x: s[0] * wide - left, y: s[1] * wide + lift - top, width: s[2] * wide, height: s[3] * wide), cornerRadius: 12))
            (hole.path, hole.fillRule) = (p.cgPath, .evenOdd)
            old.layer.mask = hole
        }
        let ring = UIActivityIndicatorView(style: .medium)
        ring.color = pull.tintColor
        ring.center = CGPoint(x: old.bounds.midX, y: 22)
        ring.startAnimating()
        web.addSubview(old)
        old.addSubview(ring)
        let start = Date.now, said = await within(9) { try? await web.callAsyncJavaScript("return await tsugiFresh.go()", arguments: [:], in: nil, contentWorld: .tsugi) as? String } ?? "none"
        if said != "none" { try? await Task.sleep(for: .milliseconds(160)) }
        Pulse.shared.at("一覧を新しくした")
        Diary.shared.note(.fresh, Int(Date.now.timeIntervalSince(start) * 1000), ["new": "新しい一覧", "same": "同じ一覧", "none": "来なかった"][said] ?? said)
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseOut) { old.alpha = 0 } completion: { _ in old.removeFromSuperview() }
        if said == "none" { Browser.shared.say(Notice(kind: .word, words: "新しい一覧を受け取れませんでした。もう一度引くか、上の「読み込み直す」を使ってください")) }
    }

    func back() {
        trouble = nil
        if inner { inner = false; return full(["out": true]) }
        if canBack { if !turner.arrow(-1) { web?.goBack() }; return }
        guard blank, let url else { return }
        // The page stays as it is behind the one for new tabs, and quiet.
        web?.evaluateJavaScript("for(const v of document.querySelectorAll('video,audio'))v.pause()", in: nil, in: .page) { _ in }
        web?.stopLoading()
        withAnimation(.easeOut(duration: 0.2)) { (beyond, self.url, waiting) = (url, nil, nil) }
        browser.keepSoon()
    }
    func forward() {
        trouble = nil
        if empty, let to = beyond {
            guard let web, web.url != nil else { return load(to) }
            withAnimation(.easeOut(duration: 0.2)) { (url, beyond) = (web.url ?? to, nil) }
            title = web.title ?? title
            return browser.keepSoon()
        }
        if !turner.arrow(1) { web?.goForward() }
    }
    /// A favourite, opened from where it was tapped.
    func open(_ url: URL, from place: CGRect) { if !turner.open(url, from: CGPoint(x: place.midX, y: place.midY), size: place.width / 2) { load(url) } }

    // MARK: Guarding the page

    /// Puts rules and scripts in place for the page about to load.
    private func equip(_ url: URL?) {
        guard let web else { return }
        Pulse.shared.at("広告の仕掛け")
        let c = web.configuration.userContentController
        let site = ShieldCore.site(url), s = Memory.shared.site(site), level = s.level ?? .strong
        c.removeAllUserScripts()
        c.removeAllContentRuleLists()
        guarded = []
        tools = false
        func add(_ code: String, _ world: WKContentWorld, all: Bool = true) {
            c.addUserScript(WKUserScript(source: code, injectionTime: .atDocumentStart, forMainFrameOnly: !all, in: world))
        }
        #if targetEnvironment(simulator)
        if Probe.hears { add(Probe.ears, .page) }
        #endif
        let hands = ShieldCore.json(["twice": Wish.on(Wish.twice, true), "hover": Wish.on(Wish.hover, true), "copy": Wish.on(Wish.copy, true), "open": !Phone.on && s.copy == true] as [String: Any])
        add("globalThis.tsugiHands = \(hands); globalThis.tsugiRush = \(Wish.rush); globalThis.tsugiTune = '\(tune)';", .tsugi)
        hasted = tempo(of: site) != 1
        if hasted {
            add(Shield.shared.script("speed.js").replacingOccurrences(of: "/*TEMPO*/{}", with: ShieldCore.json(["key": tune, "rate": tempo(of: site)] as [String: Any])), .page)
            add("globalThis.tsugiTempo = \(tempo(of: site));", .tsugi)
        }
        add(Shield.shared.script("sound.js").replacingOccurrences(of: "/*TUNE*/''", with: "'\(tune)'"), .page)
        // tube.js has a way of its own to fill a pane.
        if Phone.on || site != "youtube.com" { add(Shield.shared.script("full.js").replacingOccurrences(of: "/*FULL*/{}", with: ShieldCore.json(["key": tune, "on": paned] as [String: Any])), .page) }
        inner = false
        add(Shield.shared.script("video.js"), .tsugi)
        if Wish.songs > 0 || Wish.on(Wish.marked, true) {
            if Wish.songs > 0 { add(Shield.shared.script("hear.js").replacingOccurrences(of: "/*TUNE*/''", with: "'\(tune)'"), .page) }
            add("globalThis.tsugiSkips = " + ShieldCore.json(["key": tune, "songs": Wish.songs > 0, "auto": Wish.songs == 2, "parts": Wish.on(Wish.marked, true), "scout": scouting != nil] as [String: Any]), .tsugi)
            add(Shield.shared.script("skip.js"), .tsugi)
        }
        add(Shield.shared.script("rapid.js"), .tsugi)
        // Before all that hears of taps: it may hold one back for a moment.
        add(Shield.shared.script("hold.js"), .tsugi)
        if site == "youtube.com", Wish.on(Wish.chat, true) { add(Shield.shared.script("chat.js"), .tsugi) }
        add(Shield.shared.script("watch.js"), .tsugi, all: false)
        // WebKit makes only the words larger where it finds a page small. Then they no longer fit.
        add("document.documentElement?.style.setProperty('-webkit-text-size-adjust','100%','important')", .tsugi)
        if !Panes.plain, s.dark ?? UserDefaults.standard.bool(forKey: "browser.dark") {
            add(Shield.shared.script("third/darkreader.js") + "\n;" + Shield.shared.script("dark.js"), .tsugi)
        }
        if site == "youtube.com", Wish.on(Wish.tube, true) { add("globalThis.tsugiStage = true; globalThis.tsugiPip = \(Wish.on(Wish.pip, true));", .tsugi, all: false); add(Shield.shared.script("tube.js"), .tsugi, all: false) }
        if url?.scheme == "https", !MailDesk.shared.boxes.isEmpty { add(Shield.shared.script("code.js"), .tsugi, all: false) }
        let pass = ShieldCore.json(["key": pass])
        for (file, world) in [("passkey.js", WKContentWorld.page), ("passline.js", .tsugi)] { add(Shield.shared.script(file).replacingOccurrences(of: "/*PASS*/{}", with: pass), world, all: false) }
        guard level != .off, let core = Shield.shared.core else { return }
        for r in Shield.shared.rules { c.add(r) }
        let conf = ShieldCore.json(["key": key, "level": level.rawValue, "allowed": s.allowed, "site": site, "hide": s.hidden] as [String: Any])
        add(Shield.shared.script("page.js").replacingOccurrences(of: "/*CONF*/{}", with: conf).replacingOccurrences(of: "/*DOUBLES*/[]", with: core.doubles), .page)
        add(Shield.shared.script("shield.js").replacingOccurrences(of: "/*CONF*/{}", with: conf), .tsugi)
        if site == "youtube.com" || site == "youtube-nocookie.com" { add(Shield.shared.script("youtube.js"), .tsugi) }
        if Phone.on, site == "youtube.com", Wish.on(Wish.tube, true) { add(Shield.shared.script("pocket.js"), .tsugi, all: false) }
        if site == "youtube.com" { add(Shield.shared.script("onward.js"), .tsugi, all: false) }
        if let url { scriptlets(for: url) }
    }

    /// The lists' own code for one address. Every frame gets the scripts of a page, so each looks
    /// first whether it is the one that is meant.
    private func scriptlets(for url: URL) {
        guard let web, let core = Shield.shared.core, url.scheme?.hasPrefix("http") == true, let host = url.host(), guarded.insert(host).inserted else { return }
        let code = core.page(url.absoluteString).script
        guard !code.isEmpty else { return }
        web.configuration.userContentController.addUserScript(WKUserScript(
            source: "if (location.hostname === \(ShieldCore.json(host.lowercased()))) {\n\(code)\n}",
            injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    private func judge(_ to: URL, _ kind: String, fromFrame: Bool, redirect: Bool) -> ShieldCore.Verdict {
        let page = web?.url ?? url
        let s = Memory.shared.site(ShieldCore.site(page))
        var move: [String: Any] = [
            "to": to.absoluteString, "from": page?.absoluteString ?? "", "kind": kind, "from_frame": fromFrame,
            "thin": thin, "redirect": redirect, "level": (s.level ?? .strong).rawValue, "allowed": s.allowed,
        ]
        if let touched, touched.at > .now - 1.5 { move["touched"] = touched.href }
        return ShieldCore.judge(Shield.shared.core, move)
    }

    /// Says that something was stopped, with a way to go there after all.
    private func stopped(_ to: URL, _ why: String) {
        count(["moves": 1])
        guard scouting == nil else { return }
        browser.say(Notice(kind: why == "ad" ? .ad : why == "app" ? .app : .move, place: to.host() ?? to.scheme ?? "", url: to, tab: id))
    }

    func count(_ new: [String: Int]) {
        for (k, n) in new { tally[k, default: 0] += n }
        Memory.shared.count(new.values.reduce(0, +))
    }

    /// The person wants to go there. From now on this site may, if they say so.
    func go(_ to: URL, always: Bool) {
        if always { Memory.shared.change(site) { $0.allowed.append(ShieldCore.site(to)) } }
        if to.scheme?.hasPrefix("http") == true { browser.open(to, secret: secret) } else { UIApplication.shared.open(to) }
    }

    func set(_ level: Level) {
        Memory.shared.change(site) { $0.level = level == .strong ? nil : level }
        wall = false
        equip(url)
        reload()
    }

    // MARK: What shield.js and video.js say

    /// What has to be known before the move that follows is judged.
    fileprivate func noted(_ m: [String: Any], from frame: WKFrameInfo) -> Bool {
        let t = m["t"] as? String
        // At once, because Tsugi may be waiting for it with leaving.
        if t == "float" { floats = m["on"] as? Bool ?? false; return true }
        // Off again only with the next finger that comes down somewhere else.
        if t == "calm" { if frame.isMainFrame, m["on"] as? Bool == true { web?.scrollView.bounces = false }; return true }
        if t == "hands" {
            if frame.isMainFrame, let page = web as? PageView, let all = m["at"] as? [[Double]] {
                let f = (m["film"] as? [NSNumber] ?? []).map(\.doubleValue)
                (page.film, page.moves, page.reels) = (nil, true, m["reels"] as? Bool ?? false)
                if f.count == 5, f.allSatisfy(\.isFinite), f[2] > 0.05, f[3] > 0.05, (0.2...5).contains(f[4]) { page.film = (page.place(CGRect(x: f[0], y: f[1], width: f[2], height: f[3])), f[4]) }
                let c = (m["small"] as? [NSNumber] ?? []).map(\.doubleValue)
                page.corner = c.count == 4 && c.allSatisfy(\.isFinite) && c[2] > 0.03 ? page.place(CGRect(x: c[0], y: c[1], width: c[2], height: c[3])) : nil
                Cinema.shared.changed(page)
                page.hands = all.prefix(4).filter { $0.count == 5 && $0.allSatisfy(\.isFinite) }.map { (CGRect(x: $0[1], y: $0[2], width: $0[3], height: $0[4]), $0[0] == 1) }
            }
            return true
        }
        if t == "grip" {
            guard web?.window != nil else { return true }
            let url = (m["href"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme?.hasPrefix("http") == true ? $0 : nil }
            var g = Grip(url: url, words: String((m["words"] as? String ?? "").prefix(120)))
            if url == nil, let p = (m["pic"] as? [NSNumber])?.map(\.doubleValue), p.count == 4, p.allSatisfy(\.isFinite), p[2] >= 40, p[3] >= 40 { g.picture = CGRect(x: p[0], y: p[1], width: p[2], height: p[3]) }
            grip = g
            guard g.url != nil || g.picture != nil else { return true }
            if let url { if tapped.map({ $0.url == url && $0.at > .now - 0.7 }) != true { tapped = (url, web?.url, .now, spot) } } else { readCode() }
            return true
        }
        guard t == "touch" || t == "page" else { return false }
        if t == "touch" { touched = (m["href"] as? String).map { ($0, .now) } }
        if frame.isMainFrame { thin = m["thin"] as? Bool ?? false }
        return true
    }

    fileprivate func heard(_ m: [String: Any], from frame: WKFrameInfo) async -> Any? {
        spoke = .now
        switch m["t"] as? String {
        case "hello":
            guard let core = Shield.shared.core, let url = m["url"] as? String, url.count < 20_000 else { return nil }
            return core.page(url).rules
        case "names":
            guard let core = Shield.shared.core else { return nil }
            return core.more(m)
        case "ad":
            guard let core = Shield.shared.core, let address = m["url"] as? String, let kind = m["kind"] as? String, let page = web?.url ?? url else { return nil }
            let v = core.check(address, on: page.absoluteString, as: kind)
            if let code = v.instead, code.hasPrefix("data:application/javascript;base64,"), let data = Data(base64Encoded: String(code.dropFirst(35))) {
                _ = try? await web?.evaluateJavaScript(String(decoding: data, as: UTF8.self) + "\n;0", in: frame, contentWorld: .page)
            }
            return ["blocked": v.blocked]
        case "code":
            if frame.isMainFrame { withAnimation(.spring(duration: 0.35)) { asksCode = m["on"] as? Bool ?? false } }
        case "passkey":
            return await PasskeyDesk.shared.hear(m, from: frame, in: self)
        case "window":
            if m["touched"] as? Bool == true, let to = (m["to"] as? String).flatMap(URL.init(string:)) { stopped(to, "elsewhere") }
        case "wall":
            withAnimation(.spring) { wall = true }
        case "count":
            let known = (m["tally"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }.filter { $0.key.count < 12 && (1...500).contains($0.value) }
            count(known)
        case "video":
            guard let s = m["state"] as? [String: Any] else {
                if stage == frame || stage?.request.url == frame.request.url { playing = nil }
                return nil
            }
            func n(_ k: String) -> Double { (s[k] as? NSNumber)?.doubleValue ?? 0 }
            func b(_ k: String) -> Bool { s[k] as? Bool ?? false }
            let new = Playing(playing: b("playing"), rate: n("rate"), time: Int(n("time")), length: Int(n("length")), small: b("small"), full: b("full"), can: b("can"), loop: b("loop"), big: b("big"))
            // A small video beside the one that plays doesn't take its place.
            if let playing, playing.playing, playing.big, !new.playing || !new.big, stage?.request.url != frame.request.url { return nil }
            stage = frame
            if new.big, new.length > 0 { goOn(new); if resume == nil, new.time > 0, let page = web?.url { watched = (Self.film(page), new.time) } }
            if reel != new { reel = new }
            var plain = new
            (plain.time, plain.length) = (0, 0)
            if playing != plain {
                let was = playing?.playing
                playing = plain
                if was != new.playing { browser.conduct() }
            }
        case "onward":
            // onward.js: whether the next Short comes by itself.
            return Wish.on(Wish.onward, false)
        case "pace":
            // The speed the person chose goes on from film to film on this site. Of a private tab
            // nothing is written down.
            if let r = (m["set"] as? NSNumber)?.doubleValue {
                guard (0.1...16).contains(r) else { return nil }
                if secret { pace = r } else { Memory.shared.change(site) { $0.pace = r == 1 ? nil : r } }
                return nil
            }
            return secret ? pace : Memory.shared.site(site).pace ?? 1
        case "film":
            return await stood(m, in: frame)
        case "talk":
            guard frame.isMainFrame else { return nil }
            func n(_ k: String) -> Int { min(999, max(-1, (m[k] as? NSNumber)?.intValue ?? 0)) }
            Diary.shared.note(.talk, n("n"), "\(n("late"))秒、出し方\(n("way") + 1)" + (m["again"] as? Bool == true ? "、頼み直した" : ""))
        case "twice":
            guard Wish.on(Wish.twice, true), web?.window != nil else { return nil }
            let to = (m["href"] as? String).flatMap(URL.init(string:))
            if to != answered.url || answered.at < .now - (to == nil ? 1 : 3) { twice(to) }
        case "lamp":
            // youtube.js: a tap on the film brings no buttons, because the player believes that nothing
            // is on. It is told once more, in its own words, what the film does.
            guard frame.isMainFrame, site == "youtube.com" else { return nil }
            web?.callAsyncJavaScript("const p=document.getElementById('movie_player'),v=p?.querySelector('video');if(v&&!v.paused&&!v.ended&&typeof p.playVideo==='function')p.playVideo()", arguments: [:], in: nil, in: .page) { _ in }
        case "went": went = .now
        case "sole":
            // pocket.js: how much of the page's lower end lies under the home line.
            guard Phone.on, frame.isMainFrame, site == "youtube.com" else { return nil }
            return (web as? PageView)?.sole ?? 0
        case "fold":
            // pocket.js: the film goes on in a corner while YouTube's page shows something else. YouTube
            // ends a film whose page is left; its player doesn't hear that until the corner is empty.
            guard Phone.on, frame.isMainFrame, site == "youtube.com", let web else { return nil }
            let on = m["on"] as? Bool == true
            let code = on ? """
            const p=document.getElementById('movie_player');if(!p||typeof p.getPlayerState!=='function')return false;
            const all=new Set([p]);
            // YouTube's page may speak to the player through an object of its own instead of the element.
            try{for(const k of Object.keys(window._??{})){let o;try{o=window._[k]}catch{continue}if(o&&typeof o==='object'&&typeof o.getPlayerState==='function'&&typeof o.stopVideo==='function')all.add(o)}}catch{}
            const was=[];for(const o of all)for(const n of ['stopVideo','pauseVideo','cancelPlayback','clearVideo','cueVideoById','cueVideoByPlayerVars','cueVideoByUrl','destroy']){if(typeof o[n]!=='function')continue;const d=Object.getOwnPropertyDescriptor(o,n);try{Object.defineProperty(o,n,{value(){},configurable:true,writable:true,enumerable:!!d?.enumerable});was.push([o,n,d])}catch{}}
            p.addEventListener(key,()=>{for(const [o,n,d] of was){delete o[n];if(d)Object.defineProperty(o,n,d)}},{once:true});return true
            """ : "const p=document.getElementById('movie_player');if(!p)return false;p.dispatchEvent(new Event(key));if(stop&&typeof p.stopVideo==='function')p.stopVideo();return true"
            return try? await web.callAsyncJavaScript(code, arguments: ["key": tune + "u", "stop": m["stop"] as? Bool == true], in: nil, contentWorld: .page) as? Bool
        case "turn":
            guard Phone.on, frame.isMainFrame, !paned, web?.window != nil else { return false }
            return PhoneFilm.shared.go(self)
        case "inner":
            let on = m["on"] as? Bool == true, w = (m["w"] as? NSNumber)?.doubleValue ?? 0, h = (m["h"] as? NSNumber)?.doubleValue ?? 0
            guard w.isFinite, h.isFinite, !on || paned else { return nil }
            inner = on
            // In a frame: that frame fills the one around it, and so on up to the page.
            if !frame.isMainFrame, !on || w > 40 && h > 40 { full(on ? ["frame": [w, h]] : ["free": true], but: frame) }
        case "more":
            // A third tap on the same link: the tab behind wasn't meant, and the page goes there itself.
            guard let to = (m["href"] as? String).flatMap(URL.init(string:)), to == answered.url, answered.at > .now - 3 else { return nil }
            (answered, went) = ((nil, .distantPast), .now)
            if let id = behind, let t = browser.tabs.first(where: { $0.id == id }), t.web?.window == nil { browser.close(t) }
            behind = nil
        case "sound":
            sounds = m["on"] as? Bool == true
            browser.conduct()
        case "songs":
            return Songs.shared.heard(m, self)
        case "scout":
            if m["done"] as? Bool == true { scouting?.done = m["good"] as? Bool == true } else if web?.window != nil { Songs.shared.ahead(of: self) }
        case "parts":
            guard frame.isMainFrame, !secret, ShieldCore.site(web?.url) == "youtube.com", let id = m["id"] as? String, id.wholeMatch(of: #/[\w-]{11}/#) != nil else { return nil }
            return await Songs.shared.parts(id)
        case "chat":
            // chat.js: where its window lies over the film, and where it is to come back.
            guard frame.isMainFrame, ShieldCore.site(web?.url) == "youtube.com" else { return nil }
            if m.keys.contains("at") {
                let a = (m["at"] as? [NSNumber] ?? []).map(\.doubleValue)
                (web as? PageView)?.talk = a.count == 4 && a.allSatisfy(\.isFinite) ? CGRect(x: a[0], y: a[1], width: a[2], height: a[3]) : nil
                return nil
            }
            if let s = m["seats"] as? [String: [String: Any]] {
                let sound = s.filter { ["w", "n"].contains($0.key) }.mapValues { one in one.filter { ["x", "y", "w", "h", "o", "min"].contains($0.key) && ($0.value as? NSNumber)?.doubleValue.isFinite == true } }
                UserDefaults.standard.set(sound, forKey: "browser.chat.seats")
                return nil
            }
            return UserDefaults.standard.dictionary(forKey: "browser.chat.seats")
        case "pictures":
            guard frame.isMainFrame else { return nil }
            missed(min(99, max(0, (m["n"] as? NSNumber)?.intValue ?? 0)), (m["one"] as? String).flatMap(URL.init(string:)), Self.said(m["how"]))
        case "live":
            if web?.window != nil { browser.say(Notice(kind: .word, words: "ライブに追いつきました。1倍に戻します")) }
        case "frame":
            if frame.isMainFrame { frames = [] }
            if frames.count < 60 { frames.append(frame) }
            if hushed { await call("tsugiVideo.mute(true)", in: frame) }
            if loud < 1 { await call("tsugiVideo.level(\(loud))", in: frame) }
            if browser.follows(self) { await call("tsugiVideo.mix('ambient')", in: frame) }
            if narrow || paned, frame.isMainFrame { beside() }
        case "stage":
            // The buttons on the film. The page only asks; a tap on something of its own is not enough.
            guard frame.isMainFrame, ShieldCore.site(web?.url) == "youtube.com", web?.window != nil, let to = m["go"] as? String else { return nil }
            Cinema.shared.go(to, self)
        case "press":
            // A finger is on one of the film's buttons: no way of moving the film takes it away.
            if frame.isMainFrame { (web as? PageView)?.pressing = m["on"] as? Bool == true }
        case "round":
            // tube.js: YouTube's own mark of pulling, by the name of its element.
            if frame.isMainFrame, ShieldCore.site(web?.url) == "youtube.com", let name = m["name"] as? String { Diary.shared.note(.fresh, nil, m["mini"] as? Bool == true ? "ページ内の小窓が流れたので留め直した（\(name.prefix(120))）" : "YouTubeの丸い印を消した（\(name.prefix(120))）") }
        case "list":
            if frame.isMainFrame { remember(); filmPage = nil }
        case "opened":
            // tube.js: from the finger on a picture to the film, and to the page around it.
            if frame.isMainFrame, let ms = (m["ms"] as? NSNumber)?.intValue, (0...20000).contains(ms) { Diary.shared.note(.opened, ms, m["what"] as? String == "film" ? "映像" : "題名と一覧") }
        case "chapters":
            guard frame.isMainFrame, ShieldCore.site(web?.url) == "youtube.com", let id = m["id"] as? String, id.wholeMatch(of: #/[\w-]{6,20}/#) != nil else { return nil }
            return await chapters(of: id)
        case "type":
            if frame.isMainFrame { typist.till = .now + 1.5 }
        case "start":
            // youtube.js: the video that was chosen stands still, because it came too late after the
            // tap. What the app runs counts as the person's.
            guard frame.isMainFrame, ShieldCore.site(web?.url) == "youtube.com", web?.window != nil, !hovering, started < .now - 0.8 else { return nil }
            started = .now
            await call("await tsugiStart()", in: frame)
        case "aim":
            guard rapid?.aiming == true, let x = m["x"] as? Double, let y = m["y"] as? Double else { return nil }
            rapid?.aiming = false
            rapid?.at = Rapid.At(frame: frame, x: x, y: y)
            rapid?.spot = touch
            await each("aim(false)")
        case "rapid":
            guard rapid != nil, let n = (m["hits"] as? NSNumber)?.intValue, (0...100).contains(n) else { return nil }
            rapid?.hits += n
        case "picked":
            picked = "\(m["name"] as? String ?? "") \(m["size"] as? String ?? "")"
        default: break
        }
        return nil
    }

    // MARK: Links and pictures under a finger

    /// The first of two taps was on a link.
    var linked: Bool { tapped.map { $0.url != nil && $0.at > .now - 2 } ?? false }
    /// The screen has seen two taps, whether or not the page had time to.
    func doubled(_ p: CGPoint) {
        // A code in a picture, which the page took too long over to count the taps itself.
        if Wish.on(Wish.twice, true), !hovering, rapid == nil, let g = grip, g.url == nil, g.said != nil, answered.url != nil || answered.at < .now - 1 { return twice(nil) }
        guard went < .now - 0.9 else { return }
        guard Wish.on(Wish.twice, true), !hovering, rapid == nil, let t = tapped, t.at > .now - 2, hypot(t.spot.x - p.x, t.spot.y - p.y) < 34, t.url != answered.url || answered.at < .now - 1 else { return }
        twice(t.url)
    }

    /// Two taps: the page stays, and the link opens in a tab behind it. Where the first of the two
    /// has already set the page off, that is taken back.
    var twiced: Bool { answered.at > .now - 1.5 }
    private func twice(_ url: URL?) {
        answered = (url, .now)
        // Taps that took long enough for a long press on a busy device: the tab behind is what was meant.
        if let url, browser.floated?.url == url { browser.unfloat() }
        guard let url else {
            guard let code = grip?.code else { return }
            Task {
                guard let said = await code.value else { return }
                if let to = Codes.link(said) { browser.open(to, secret: secret, behind: true) } else { browser.read = said }
            }
            return
        }
        guard url.scheme?.hasPrefix("http") == true else { return }
        if let web, let t = tapped, t.url == url, t.at > .now - 2 {
            // What is in the list of pages has come already; `web.url` says so before it has.
            if web.backForwardList.currentItem?.url == url, url != t.page, web.canGoBack { web.stopLoading(); web.goBack() } else if web.isLoading { web.stopLoading(); calm(); (underway, began) = (false, nil); equip(t.page) }
            // A page that was let through just before shows up only now.
            else if url != t.page {
                let page = t.page
                Task { [weak self] in
                    for _ in 0..<4 {
                        try? await Task.sleep(for: .milliseconds(200))
                        guard let self, let web = self.web, self.tapped == nil, self.answered.url == url else { return }
                        if web.backForwardList.currentItem?.url == url { if web.canGoBack { web.stopLoading(); web.goBack() }; return }
                        if web.isLoading, web.url == url { web.stopLoading(); self.calm(); (self.underway, self.began) = (false, nil); self.equip(page); return }
                    }
                }
            }
        }
        tapped = nil
        Buzz.hit(.light)
        behind = browser.open(url, secret: secret, behind: true).id
    }

    /// Only a picture that a finger rests on or has just tapped is looked through for a code.
    private func readCode() {
        guard let web, let stand, let r = grip?.picture else { return }
        let k = web.scrollView.zoomScale * web.pageZoom, p = stand.convert(spot, to: web), at = CGPoint(x: r.minX, y: r.minY)
        let whole = CGRect(x: p.x - at.x * k, y: p.y - at.y * k, width: r.width * k, height: r.height * k)
        let box = whole.insetBy(dx: -whole.width * 0.06, dy: -whole.height * 0.06).intersection(web.bounds)
        guard box.width > 30, box.height > 30 else { return }
        let task = Task { () -> String? in
            try? await Task.sleep(for: .milliseconds(90))
            let c = WKSnapshotConfiguration()
            (c.rect, c.afterScreenUpdates) = (box, false)
            let near = CGPoint(x: (p.x - box.minX) / box.width, y: (p.y - box.minY) / box.height)
            if let image = try? await web.takeSnapshot(configuration: c), let cg = image.cgImage, let s = await Codes.read(cg, near: near) { return s }
            // A film isn't in such a picture, and only then the screen itself is looked at.
            guard web.window != nil else { return nil }
            let f = UIGraphicsImageRendererFormat()
            (f.scale, f.opaque) = (2, true)
            let shot = UIGraphicsImageRenderer(size: box.size, format: f).image { _ in web.drawHierarchy(in: CGRect(x: -box.minX, y: -box.minY, width: web.bounds.width, height: web.bounds.height), afterScreenUpdates: false) }
            guard let cg = shot.cgImage else { return nil }
            return await Codes.read(cg, near: near)
        }
        grip?.code = task
        let mine = grip?.at
        Task { let s = await task.value; if grip?.at == mine { grip?.said = s } }
    }

    /// Settings that open pages follow at once.
    func follow() {
        let (rush, two, hover) = (Wish.rush, Wish.on(Wish.twice, true), Wish.on(Wish.hover, true))
        Task { for f in frames { await call("(globalThis.tsugiRush = \(rush), globalThis.tsugiHold?.twice(\(two)), globalThis.tsugiHold?.hover(\(hover)), 0)", in: f) } }
    }
    /// There is more to compare with now.
    func songsAgain() async { for f in frames { await call("(globalThis.tsugiSkip?.again(), 0)", in: f) } }
    /// How fast this whole site goes (speed.js). The plain look doesn't have that.
    private func tempo(of site: String) -> Double { Panes.plain ? 1 : Memory.shared.site(site).tempo.map { min(5, max(0.5, $0)) } ?? 1 }
    var tempo: Double { empty ? 1 : tempo(of: site) }
    /// The page on screen was loaded with a clock of its own.
    @ObservationIgnored private var hasted = false
    func haste(_ r: Double) {
        guard !empty, r != tempo else { return }
        Memory.shared.change(site) { $0.tempo = r == 1 ? nil : r }
        // It has to be there before the page is. From then on it follows at once.
        guard hasted else { return reload() }
        Task { for f in frames { await call("(globalThis.tsugiTempo = \(r), document.dispatchEvent(new CustomEvent('\(tune)t', { detail: \(r) })), globalThis.tsugiVideo?.tempo(\(r)), 0)", in: f) } }
    }
    /// How much of the page's lower end lies under the home line: YouTube's own row keeps off it (pocket.js).
    func soles(_ deep: Double) {
        guard Phone.on, site == "youtube.com" else { return }
        web?.callAsyncJavaScript("globalThis.tsugiSole?.(n)", arguments: ["n": deep], in: nil, in: .tsugi) { _ in }
    }
    /// Everything on this site may be marked and copied.
    func unlock(_ on: Bool) {
        Memory.shared.change(site) { $0.copy = on ? true : nil }
        Task { for f in frames { await call("(globalThis.tsugiHold?.open(\(on)), 0)", in: f) } }
    }

    // MARK: What the menu asks for

    @discardableResult
    func video(_ call: String) async -> Any? {
        try? await web?.callAsyncJavaScript("return await tsugiVideo.\(call)", arguments: [:], in: stage, contentWorld: .tsugi)
    }

    /// The film alone fills the page, or everything is as before. The picture's size, nil without a film.
    /// How large the page says it is, when it was last asked for its film alone. In a frame it is that one.
    @ObservationIgnored private(set) var sheet = CGSize.zero
    func bed(_ on: Bool) async -> CGSize? {
        guard on, let got = await video("bed(true)") as? [NSNumber], got.count == 4 else {
            for f in frames { _ = await call("tsugiVideo.bed(false)", in: f) }
            return nil
        }
        // In a frame: that frame fills the one around it, and so on up to the page.
        var size = (got[2].doubleValue, got[3].doubleValue), here = stage
        sheet = CGSize(width: size.0, height: size.1)
        for _ in 0..<4 {
            guard let f = here, !f.isMainFrame else { break }
            here = nil
            for other in frames where other != f {
                if let up = await call("tsugiVideo.bedFrame(\(size.0),\(size.1))", in: other) as? [NSNumber], up.count == 2 { (size, here) = ((up[0].doubleValue, up[1].doubleValue), other); break }
            }
        }
        return CGSize(width: got[0].doubleValue, height: got[1].doubleValue)
    }

    /// The page goes back to its place among the others.
    func back(to old: UIView?) {
        stand = old
        web?.removeFromSuperview()
        made += 1
    }

    /// Back in its pane without having left the window: whatever changed meanwhile is made up for.
    func returned() { made += 1 }

    @ObservationIgnored private let typist = Typist()
    /// The keyboard was put away: a search field that was opened for it goes, too.
    func typed() { if ShieldCore.site(web?.url) == "youtube.com" { web?.callAsyncJavaScript("globalThis.tsugiTyped?.()", arguments: [:], in: nil, in: .tsugi) { _ in } } }

    /// The page that is left for a film, for when the film is made small or pushed away again.
    private func remember() {
        guard let web, web.window != nil, web.bounds.width > 20 else { return }
        let c = WKSnapshotConfiguration()
        c.afterScreenUpdates = false
        if let p = web as? PageView { c.rect = p.place(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        web.takeSnapshot(with: c) { [weak self] image, _ in if let image { self?.before = image } }
    }

    /// What YouTube shows beside the film.
    func near() async -> [Bed.Near] {
        guard site == "youtube.com", let got = try? await web?.callAsyncJavaScript("return globalThis.tsugiNear ? tsugiNear.list() : []", arguments: [:], in: nil, contentWorld: .tsugi) as? [[String: Any]] else { return [] }
        return got.compactMap { d in
            guard let id = d["id"] as? String, id.wholeMatch(of: #/[\w-]{6,20}/#) != nil, let title = d["title"] as? String else { return nil }
            return Bed.Near(id: id, title: String(title.prefix(200)), by: "", length: d["length"] as? String ?? "", picture: URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"))
        }
    }
    /// The film's chapters, as YouTube's own page holds them. Only read there; what comes is taken for words, numbers and a picture of YouTube's.
    func chapters(of id: String) async -> [[String: Any]] {
        let look = """
            const f=document.querySelector('ytd-watch-flexy'),p=document.querySelector('ytd-player'),tops=[f?.watchNextData,f?.data,f?.__data,f?.playerData,f?.inst,f?.polymerController,document.querySelector('ytd-app')?.data,p?.data,window.ytInitialData].filter(x=>x&&typeof x==='object');
            for(const top of tops){const q=[[top,0]],seen=new Set();let n=0,all=null,mine=false;
            while(q.length&&n++<90000){const [o,d]=q.shift();if(!o||typeof o!=='object'||seen.has(o)||o instanceof Node||o===window)continue;seen.add(o);
            if(o.videoId===id||o.currentVideoId===id)mine=true;
            if(!all&&Array.isArray(o)&&o.length>1&&o[0]?.chapterRenderer)all=o.map(x=>x.chapterRenderer).filter(Boolean);
            if(all&&mine)break;
            if(d<22)for(const k of Object.keys(o)){let v;try{v=o[k]}catch{continue}if(v&&typeof v==='object')q.push([v,d+1])}}
            if(all&&mine)return all.slice(0,200).map(c=>({at:(c.timeRangeStartMillis??0)/1000,name:c.title?.simpleText??(c.title?.runs??[]).map(r=>r.text).join(''),pic:c.thumbnail?.thumbnails?.[0]?.url??''}))}
            return []
            """
        guard let web, let got = await within(3, { try? await web.callAsyncJavaScript(look, arguments: ["id": id], in: nil, contentWorld: .page) as? [[String: Any]] }) else { return [] }
        var last = -1.0
        return got.compactMap { c in
            guard let at = (c["at"] as? NSNumber)?.doubleValue, at.isFinite, at > last, let name = c["name"] as? String, !name.isEmpty else { return nil }
            last = at
            let pic = (c["pic"] as? String).flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" && $0.host() == "i.ytimg.com" ? $0.absoluteString : nil } ?? ""
            return ["at": at, "name": String(name.prefix(120)), "pic": pic]
        }
    }
    func play(near id: String) async { _ = try? await web?.callAsyncJavaScript("tsugiNear.go(id)", arguments: ["id": id], in: nil, contentWorld: .tsugi) }

    func code(_ code: String) async -> Bool { await call("globalThis.tsugiCode ? tsugiCode.fill(\(ShieldCore.json(code))) : false", in: nil) as? Bool ?? false }

    /// What the key for the small window has just been asked for; its look follows the finger, not the film.
    private(set) var shrinking: Bool?
    func shrink() {
        guard shrinking == nil else { return }
        let want = playing?.small != true
        withAnimation(.easeOut(duration: 0.12)) { shrinking = want }
        Task {
            await video("small()")
            // The film says so itself soon after; if it couldn't, the key goes back.
            for _ in 0..<14 { if playing?.small == want { break }; try? await Task.sleep(for: .milliseconds(100)) }
            withAnimation(.easeOut(duration: 0.12)) { shrinking = nil }
        }
    }
    /// It was playing when Tsugi was left, and goes on if it was iOS that stopped it.
    @ObservationIgnored private var going: Date?
    func parting() { going = playing?.playing == true ? .now : nil }
    func rejoin() {
        guard let left = going else { return }
        going = nil
        let back = Date.now
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard UIApplication.shared.applicationState == .active else { return }
            ask("resume(\(Int(left.timeIntervalSince1970 * 1000)),\(Int(back.timeIntervalSince1970 * 1000)))")
        }
    }
    func ask(_ call: String) { web?.callAsyncJavaScript("return await tsugiVideo.\(call)", arguments: [:], in: stage, in: .tsugi) { _ in } }
    /// "inline", "picture-in-picture" or "fullscreen", as the page sees it.
    func mode() async -> String? { await video("mode()") as? String }

    /// Loads the page anew, and a film goes on from where it was.
    func again() {
        let time = reel?.time ?? 0
        guard ShieldCore.site(url) == "youtube.com", time > 5, let url, var c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.path == "/watch" else { return reload() }
        c.queryItems = (c.queryItems ?? []).filter { $0.name != "t" } + [URLQueryItem(name: "t", value: "\(time)s")]
        if let new = c.url { load(new) }
    }

    @discardableResult
    func tool(_ call: String, _ arguments: [String: Any] = [:]) async -> Any? {
        guard let web else { return nil }
        if !tools {
            _ = try? await web.evaluateJavaScript(Shield.shared.script("third/Readability.js") + "\n;" + Shield.shared.script("tools.js") + "\n;0", in: nil, contentWorld: .tsugi)
            tools = true
        }
        return try? await web.callAsyncJavaScript("return await tsugiTools.\(call)", arguments: arguments, in: nil, contentWorld: .tsugi)
    }

    func pick(_ on: Bool) {
        picking = on
        picked = nil
        Task { await tool("pick(on)", ["on": on]) }
    }

    func hidePicked() async {
        guard let s = await tool("take()") as? String, !s.isEmpty else { return }
        Memory.shared.change(site) { if !$0.hidden.contains(s) { $0.hidden.append(s) } }
        picked = nil
        count(["hidden": 1])
    }

    func zoom(_ by: Double) {
        guard let web else { return }
        let z = by == 0 ? 1 : min(3, max(0.5, ((web.pageZoom + by) * 100).rounded() / 100))
        web.pageZoom = z
        Memory.shared.change(site) { $0.zoom = z == 1 ? nil : z }
    }

    /// tube.js: whether the page stands beside others, and how wide it really is on the screen.
    private func beside() {
        let (on, wide) = (paned, narrow ? Int(room.width) : 0)
        Task { await call("globalThis.tsugiPaned?.(\(on), \(wide))", in: nil) }
    }

    // MARK: Sharing the screen

    // One rule for every pane: a page is laid out on a sheet that is as wide as it needs, and the
    // sheet is shown smaller, once, as a whole. So words, pictures and buttons keep to each other
    // exactly as on a whole screen. WebKit's own ways to make a page smaller (its magnification, the
    // page's zoom, larger words on a small page) never come on top of it.

    /// Below this, sites for computers begin to push their parts over each other.
    private var least: Double {
        if Phone.on { return Memory.shared.site(site).mobile == false ? 768 : 320 }
        if Memory.shared.site(site).mobile == true { return 320 }
        return switch site { case "youtube.com": 430; case "pixiv.net": 1000; default: 768 }
    }
    private static let broadest = 1400.0
    /// What pages of a site turned out to need, and those that are wider than any sheet.
    private static var needs: [String: Double] = [:]
    private static var elastic: Set<String> = []

    /// The sheet for a room of this size.
    func sheet(for room: CGSize, narrow: Bool) -> CGSize {
        guard narrow, room.width > 0 else { return room }
        let w = max(room.width, min(Self.broadest, max(least, Self.needs[host] ?? 0))).rounded()
        return CGSize(width: w, height: (room.height * w / room.width).rounded())
    }

    /// Points of the sheet to one of the screen.
    var grain: Double { narrow && room.width > 0 ? (web.map { Double($0.bounds.width) } ?? room.width) / room.width : 1 }

    /// Something of the page fills its pane (full.js).
    @ObservationIgnored private(set) var inner = false
    private func full(_ m: [String: Any], but: WKFrameInfo? = nil) {
        let said = ShieldCore.json(ShieldCore.json(m))
        for f in frames where f != but { Task { await call("(document.dispatchEvent(new CustomEvent('\(tune)i', { detail: \(said) })), 0)", in: f) } }
    }

    #if targetEnvironment(simulator)
    var stood: String { "\(paned ? 1 : 0) \(frames.count) \(inner ? 1 : 0)" }
    #endif

    /// For a page that isn't on screen yet.
    func place(_ room: CGSize, narrow: Bool) {
        (self.room, self.narrow) = (room, narrow)
        web?.bounds.size = sheet(for: room, narrow: narrow)
    }

    /// While the line between two pages is pulled there is so much more of this one below, already drawn. The
    /// page itself doesn't know: for it that part is covered, as by a bar.
    @ObservationIgnored private(set) var reach = 0.0
    private func tall(_ s: CGSize, _ room: CGSize) -> CGSize { CGSize(width: s.width, height: (s.height + reach * (room.width > 0 ? s.width / room.width : 1)).rounded()) }

    private func spread() {
        // Elsewhere for a while (watching lying down) it has the size of that place.
        guard let web, room.width > 0, stand == nil || web.superview === stand else { return }
        let new = tall(sheet(for: room, narrow: narrow), room)
        guard web.bounds.size != new else { return }
        Pulse.shared.at("ページの大きさ")
        web.bounds.size = new
        stand?.setNeedsLayout()
        stand?.layoutIfNeeded()
    }

    /// Gives the page a new size once. What was being read stays in sight.
    func resize(_ room: CGSize, narrow: Bool, reach more: Double = 0) async {
        let same = more == reach
        reach = more
        guard let web, room.width > 0, room != self.room || narrow != self.narrow || web.bounds.size != tall(sheet(for: room, narrow: narrow), room) else { return }
        // Only more or less of it kept ready.
        if !same, more > 0, room == self.room, narrow == self.narrow { return spread() }
        sizing += 1
        let mine = sizing, turn = !narrow && !self.narrow
        (self.room, self.narrow) = (room, narrow)
        // The page hears of its room together with its new size, not before: a Short would otherwise be
        // laid out twice, once for a size that it doesn't have yet.
        if !empty { sized = .now }
        defer { if site == "youtube.com" { beside() } }
        if web.bounds.width == sheet(for: room, narrow: narrow).width || empty { return spread() }
        // Turning the iPad is WebKit's own business, but for the magnification that it keeps.
        if turn {
            let s = web.scrollView, close = s.zoomScale > s.minimumZoomScale * 1.02
            spread()
            if !close { try? await Task.sleep(for: .milliseconds(300)); if mine == sizing { whole() } }
            return
        }
        await within(0.2) { await self.tool("keep()") as? Bool }
        guard mine == sizing else { return }
        spread()
        if site == "youtube.com" { beside() }
        pinched = false
        try? await Task.sleep(for: .milliseconds(140))
        guard mine == sizing else { return }
        whole()
        await fit()
        if mine == sizing { await within(0.3) { await self.tool("settle()") as? Bool } }
        if narrow { await refit([700, 1500]) } else { try? await Task.sleep(for: .milliseconds(400)); if mine == sizing { whole() } }
    }

    /// WebKit lays a page for wide screens out as wide as it needs and shows it smaller. When the
    /// room changes under it, it keeps the old magnification, and a part of the page is cut off.
    @discardableResult
    private func whole() -> Double {
        guard let web, web.bounds.width > 0 else { return 1 }
        let s = web.scrollView
        if !pinched, !s.isZooming, s.zoomScale > s.minimumZoomScale * 1.002 { s.show(at: s.minimumZoomScale) }
        // The other way round: made small for a page that was wide while it loaded, and still small
        // though all of the page fits by now.
        if !pinched, !s.isZooming, s.zoomScale < 0.99, s.zoomScale > 0.05, s.contentSize.width / s.zoomScale <= web.bounds.width * 1.02 {
            s.minimumZoomScale = max(s.minimumZoomScale, 0.99)
            s.show(at: 1)
        }
        // How much wider the page is than its sheet. Shown smaller by WebKit it fills it exactly.
        return pinched || s.isZooming ? 1 : max(Double(s.contentSize.width / web.bounds.width), s.zoomScale < 0.99 ? Double(1 / s.zoomScale) : 1)
    }
    @objc private func pinch(_ g: UIGestureRecognizer) { if g.state == .began { pinched = true } }

    /// Looks whether the page needs a wider sheet, and gives it one. Pages that are always a bit
    /// wider than what they get keep the first.
    private func fit() async {
        let mine = sizing, at = host
        // A Short fits into any width; with each new sheet it would be laid out once more.
        guard let web, narrow, !Self.elastic.contains(at), web.pageZoom <= 1.01, !(at.hasSuffix("youtube.com") && web.url?.path().hasPrefix("/shorts/") == true) else { return }
        let first = Self.needs[at]
        var before = 0.0, late = 0, turn = -1
        while turn < 5 {
            turn += 1
            guard mine == sizing, !pinched, host == at, let m = await tool("fit()") as? [String: Any],
                  let have = (m["have"] as? NSNumber)?.doubleValue, let need = (m["need"] as? NSNumber)?.doubleValue, mine == sizing, host == at, have > 0 else { return }
            var over = max(need / have, whole())
            let was = Double(web.bounds.width), tight = over <= 1.02 && m["tight"] as? Bool == true
            if tight { over = 1.1 }
            guard over > 1.02 else { return }
            // A busy page is laid out late, and until then it seems to need what it had before: YouTube
            // kept the width of the whole screen that way, in every pane. So it is asked again.
            if !tight {
                for _ in 0..<(at.hasSuffix("youtube.com") ? 3 : 1) {
                    try? await Task.sleep(for: .milliseconds(380))
                    guard mine == sizing, !pinched, host == at, let m = await tool("fit()") as? [String: Any],
                          let have = (m["have"] as? NSNumber)?.doubleValue, let need = (m["need"] as? NSNumber)?.doubleValue, mine == sizing, have > 0 else { return }
                    over = min(over, max(need / have, whole()))
                    guard over > 1.02 else { return }
                }
            }
            // No better than before: the page may only not have been laid out yet, on its new sheet.
            if turn > 0, !tight, over > before - 0.01, late < 3 {
                (late, turn) = (late + 1, turn - 1)
                try? await Task.sleep(for: .milliseconds(300))
                continue
            }
            late = 0
            if turn > 0, !tight, over > before - 0.01 || turn == 5 {
                Self.needs[at] = first
                Self.elastic.insert(at)
                return spread()
            }
            // YouTube's pages are given the shape of any pane (tube.js); more than this they never need.
            let most = at.hasSuffix("youtube.com") ? max(560, room.width) : Self.broadest
            guard was < most - 1 else { return }
            before = over
            Self.needs[at] = min(most, (was * over).rounded(.up))
            spread()
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Pages that put themselves together piece by piece are looked at again.
    private func refit(_ waits: [Int]) async {
        let mine = sizing
        for w in waits {
            try? await Task.sleep(for: .milliseconds(w))
            guard mine == sizing, narrow, !pinched else { return }
            whole()
            await fit()
            if mine == sizing { await full() }
        }
    }

    /// Laid out into its sheet by now, but still shown as small as it was needed before that:
    /// YouTube then stood in a narrow pane at less than half its size.
    private func full() async {
        guard let web, narrow, !pinched, host.hasSuffix("youtube.com") else { return }
        let s = web.scrollView, mine = sizing
        guard !s.isZooming, s.zoomScale < 0.99, let m = await tool("fit()") as? [String: Any],
              let have = (m["have"] as? NSNumber)?.doubleValue, let need = (m["need"] as? NSNumber)?.doubleValue,
              mine == sizing, !pinched, need <= have * 1.02, have < Double(web.bounds.width) * 1.02 else { return }
        s.minimumZoomScale = min(1, max(s.minimumZoomScale, 0.99))
        s.show(at: 1)
        Pulse.shared.at("ページの大きさ")
    }

    /// A page that hangs doesn't hold up the screen.
    @discardableResult
    func within<T: Sendable>(_ seconds: Double, _ work: @escaping @MainActor () async -> T?) async -> T? {
        await withCheckedContinuation { (done: CheckedContinuation<T?, Never>) in
            var open = true
            let end: @MainActor (T?) -> Void = { value in if open { open = false; done.resume(returning: value) } }
            Task { @MainActor in end(await work()) }
            Task { @MainActor in try? await Task.sleep(for: .seconds(seconds)); end(nil) }
        }
    }

    // MARK: Sound

    /// Of all pages that sound at once one leads; iOS would stop the others if they didn't say
    /// that they play along.
    func mix(_ type: String) { Task { for f in frames { await call("tsugiVideo.mix('\(type)')", in: f) } } }

    /// Gets the site's picture where there is none yet.
    private func look() async {
        let host = host
        guard icon == nil, !host.isEmpty, let offers = await tool("icons()") as? [String], self.host == host else { return }
        let found = await Icons.shared.find(host, offers, keep: !secret)
        if self.host == host, let found { icon = found }
    }

    /// False where the page's sound can't be made quieter.
    @discardableResult
    func level(_ x: Double) async -> Bool {
        loud = min(1, max(0, x))
        if (loud == 0) != hushed { hush(loud == 0) }
        return await levels()
    }
    /// Whether that works for what plays here.
    func levels() async -> Bool {
        var did = false
        for f in frames { if await call("tsugiVideo.level(\(max(0.01, loud)))", in: f) as? Bool == true { did = true } }
        return did
    }

    func hush(_ on: Bool) {
        hushed = on
        Task { for f in frames { await call("tsugiVideo.mute(\(on))", in: f) } }
    }

    @discardableResult
    private func call(_ code: String, in frame: WKFrameInfo?) async -> Any? {
        try? await web?.callAsyncJavaScript("return \(code)", arguments: [:], in: frame, contentWorld: .tsugi)
    }

    // MARK: Tapping

    private func each(_ code: String) async { for f in frames { await call("tsugiRapid.\(code)", in: f) } }

    func tapping(_ on: Bool) {
        if let r = rapid, !on {
            rapid = nil
            Task { await each("aim(false)"); await each("hold(false)"); if let f = r.at?.frame { await call("tsugiRapid.stop()", in: f) } }
        } else if on, rapid == nil {
            rapid = Rapid(rate: min(50, max(1, UserDefaults.standard.object(forKey: "rapid.rate") as? Int ?? 10)))
            aim()
        }
    }

    func aim() {
        rapid?.on = false
        rapid?.hold = false
        rapid?.aiming = true
        Task { await each("hold(false)"); await each("aim(true)") }
    }

    func press(_ on: Bool) {
        guard let r = rapid, let at = r.at else { return }
        rapid?.on = on
        Task { await call(on ? "tsugiRapid.go(\(at.x),\(at.y),\(r.rate))" : "tsugiRapid.stop()", in: at.frame) }
    }

    func hold(_ on: Bool) {
        guard let r = rapid else { return }
        rapid?.on = false
        rapid?.aiming = false
        rapid?.hold = on
        if on { rapid?.spot = nil }
        Task { await each("aim(false)"); await each("hold(\(on),\(r.rate))") }
        if !on { aim() }
    }

    func pace(_ rate: Int) {
        guard let old = rapid?.rate, old != rate else { return }
        rapid?.rate = rate
        UserDefaults.standard.set(rate, forKey: "rapid.rate")
        Task { await each("rate(\(rate))") }
    }

    func snap() async {
        guard let web, web.bounds.width > 10, url != nil else { return }
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = 520
        let lift = lift * grain
        if lift > 0 { c.rect = CGRect(x: 0, y: lift, width: web.bounds.width, height: web.bounds.height - lift) }
        c.afterScreenUpdates = false
        guard var image = try? await web.takeSnapshot(configuration: c) else { return }
        // Asked for before the page was painted it is one even colour: then once more, and rather the
        // picture from before than none.
        if image.blank {
            if web.window != nil {
                try? await Task.sleep(for: .milliseconds(250))
                c.afterScreenUpdates = true
                if self.web === web, let again = await within(1.5, { try? await web.takeSnapshot(configuration: c) }) { image = again }
            }
            if image.blank, picture != nil { return }
        }
        // The film itself isn't in such a picture: it is put into its place.
        if playing != nil, let f = await within(0.5, { await self.film(web) }) {
            let size = image.size, r = CGRect(x: f.at[0] * size.width, y: f.at[1] * size.width, width: f.at[2] * size.width, height: f.at[3] * size.width)
            let page = image
            image = UIGraphicsImageRenderer(size: size, format: { $0.scale = page.scale; $0.opaque = true; return $0 }(UIGraphicsImageRendererFormat())).image { _ in
                page.draw(at: .zero)
                f.image.draw(in: r)
            }
        }
        if self.web === web { picture = image }
    }

    /// The film of this page as it stands, and where such a picture lies on the screen.
    func film() async -> Still? { guard let web else { return nil }; return await within(0.6) { await self.film(web) } }
    func screen(_ at: [Double]) -> CGRect? {
        guard let web, web.window != nil, at.count == 4 else { return nil }
        let w = Double(web.bounds.width), top = lift * grain
        return web.convert(CGRect(x: at[0] * w, y: top + at[1] * w, width: at[2] * w, height: at[3] * w), to: nil)
    }
    struct Still: Sendable { var at: [Double]; var image: UIImage }
    private func film(_ web: WKWebView) async -> Still? {
        guard let m = await call("tsugiVideo.still()", in: nil) as? [String: Any], let at = (m["at"] as? [NSNumber])?.map(\.doubleValue), at.count == 4, at.allSatisfy(\.isFinite),
              let s = m["src"] as? String, s.count < 2_000_000, let d = Data(base64Encoded: s), let image = UIImage(data: d) else { return nil }
        return Still(at: at, image: image)
    }
}

extension Tab {
    /// Once the page stands still. While it moves, the blur alone shows its colours.
    func tasteSoon() {
        guard lift > 0, tasting == nil else { return }
        tasting = Task { [weak self] in
            // Not while the page moves: having it painted once more for this holds up each time what the
            // finger does. The blur follows by itself.
            try? await Task.sleep(for: .milliseconds(140))
            while let self, web?.scrollView.isDragging == true || web?.scrollView.isDecelerating == true { try? await Task.sleep(for: .milliseconds(200)) }
            await self?.taste()
            self?.tasting = nil
        }
    }

    /// At the top of a page there is nothing of it behind the bar yet: its upper edge goes on there.
    /// What stands at the page's upper edge: 1 for a row of its own that stays there, 2 for a picture
    /// or a film, 0 for anything else, and the page's ground. After its place behind the bar has changed
    /// WebKit tells of such a row as standing higher by that much, until the page is laid out again.
    private static let edge = """
        (()=>{let n=0,m=0;for(const k of [.06,.3,.5,.7,.94]){const f=document.elementFromPoint(innerWidth*k,2);if(!f)continue;
        if(f.closest('video,img,canvas,iframe,picture,.html5-video-player')||f.querySelector?.(':scope>video,:scope>img'))m++;
        for(let e=f;e;e=e.parentElement??e.getRootNode().host){const p=getComputedStyle(e).position;if(p==='fixed'||p==='sticky'&&scrollY>2&&e.getBoundingClientRect().top<3){const r=e.getBoundingClientRect();if(r.height<innerHeight*.6&&r.width>innerWidth*.5)n++;break}}}
        if(n<3&&scrollY>2)for(const e of [...document.querySelectorAll('header,nav,[role=banner],body>*,body>*>*')].slice(0,160)){const s=getComputedStyle(e);if(s.position!=='fixed'&&s.position!=='sticky'||s.visibility==='hidden'||+s.opacity<.1)continue;
        const r=e.getBoundingClientRect(),t=s.transform==='none'?0:new DOMMatrix(s.transform).f;if(r.top<-4&&r.top>-LIFT-6&&t>-4&&!(parseFloat(s.top)<-4)&&r.height>20&&r.height<innerHeight*.6&&r.width>innerWidth*.5){n=3;break}}
        let c=null;for(const e of [document.body,document.documentElement,document.querySelector('ytd-app')]){const v=e&&getComputedStyle(e).backgroundColor.match(/[\\d.]+/g)?.map(Number);if(v&&(v.length<4||v[3]>.9)){c=v;if(e!==document.body||c)break}}
        const y=document.querySelector('ytd-app');if(y){const d=document.documentElement.hasAttribute('dark');c=d?[15,15,15]:[255,255,255]}
        c??=getComputedStyle(document.documentElement).colorScheme.includes('dark')&&matchMedia('(prefers-color-scheme: dark)').matches?[18,18,18]:[255,255,255];
        const g=globalThis.tsugiLift?.(LIFT);
        return [n>=3?1:m>=2?2:0,c[0],c[1],c[2],...(g===undefined?[]:[g?0:1])]})()
        """
    private func taste(again: Bool = false) async {
        let lift = lift * grain
        guard let web, lift > 0, web.window != nil, web.url != nil, web.bounds.width > 20, web.bounds.height > lift + 40 else { return }
        tasted = .now
        let said = await within(0.4) { (try? await web.evaluateJavaScript(Self.edge.replacingOccurrences(of: "LIFT", with: "\(Int(lift))"), in: nil, contentWorld: .tsugi)) as? [NSNumber] }
        // A page that is busy keeps the colour it has until it answers, and so does one whose row is
        // just on its way to another place: it is asked once more.
        guard self.web === web, said != nil || roof == nil else { return }
        if said?.first?.intValue == 0, roof?.solid == true, !again, !web.scrollView.isDragging, !web.scrollView.isDecelerating {
            try? await Task.sleep(for: .milliseconds(420))
            return await taste(again: true)
        }
        let kind = said?.first?.intValue ?? 0
        let ground = said.flatMap { $0.count >= 4 ? UIColor(red: $0[1].doubleValue / 255, green: $0[2].doubleValue / 255, blue: $0[3].doubleValue / 255, alpha: 1) : nil }
        let top = web.scrollView.contentOffset.y <= -lift + 2
        let new: Roof
        // YouTube's row and its pages are one colour, which it says itself. The red line it shows there
        // while it goes to another page is no colour to take over.
        // What passes behind it is seen there, in one piece with YouTube's own row, which is glass, too.
        if let ground, kind == 2 || ShieldCore.site(web.url) == "youtube.com" { new = Roof(ground, solid: said!.count < 5 || said![4].intValue == 1, was: roof) } else {
            let now = (said ?? []).map(\.intValue), y = web.scrollView.contentOffset.y.rounded()
            // Nothing has moved since the last time: every quarter of a minute is enough.
            if roof != nil, painted.said == now, painted.y == y, painted.at > .now - 15 { return }
            painted = (.now, now, y)
            let c = WKSnapshotConfiguration(), high = kind == 1 || top ? 3 * grain : 36 * grain
            c.rect = CGRect(x: 0, y: lift, width: web.bounds.width, height: high)
            c.afterScreenUpdates = false
            guard let image = try? await web.takeSnapshot(configuration: c), self.web === web, let mean = UIColor(mean: image) else { return }
            new = kind == 1 || top ? Roof(mean, solid: true, was: roof) : Roof(mean.calmed(0.25).mixed(ground ?? mean, 0.6), solid: false, was: roof)
        }
        if roof != new { roof = new }
        web.scrollView.refreshControl?.tintColor = UIColor(white: new.bright ? 0.36 : 0.74, alpha: 1)
        let under = new.solid ? new.color : ground ?? new.color
        web.underPageBackgroundColor = under
        // A page that isn't opaque shows this one there.
        web.backgroundColor = under
        stand?.backgroundColor = under
    }
}

extension WKContentWorld {
    /// Where Tsugi's scripts live. The line to the app exists only here.
    static let tsugi = WKContentWorld.world(name: "tsugi")
}

/// Hears the scripts, without keeping the tab alive.
private final class Ear: NSObject, WKScriptMessageHandlerWithReply {
    weak var tab: Tab?
    init(tab: Tab) { self.tab = tab }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.world == .tsugi, let tab, let m = message.body as? [String: Any] else { return replyHandler(nil, nil) }
        let frame = message.frameInfo
        if tab.noted(m, from: frame) { return replyHandler(nil, nil) }
        Task { @MainActor in replyHandler(await tab.heard(m, from: frame) ?? NSNull(), nil) }
    }
}

// MARK: - Where a page may go

extension Tab: WKNavigationDelegate {
    func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let to = action.request.url else { return (.cancel, preferences) }
        // New windows are judged when they're made.
        guard let target = action.targetFrame else { return (.allow, preferences) }
        await Shield.shared.prepare()
        if !target.isMainFrame {
            // Other apps aren't opened from inside a frame.
            if let scheme = to.scheme?.lowercased(), !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) { return (.cancel, preferences) }
            if level != .off { scriptlets(for: to) }
            return (.allow, preferences)
        }
        let kind = switch action.navigationType {
        case .linkActivated: "link"
        case .formSubmitted, .formResubmitted: "form"
        case .backForward: "back"
        case .reload: "reload"
        default: meant(to) ? "typed" : "script"
        }
        if let s = scouting, to.host() != s.page.host() { return (.cancel, preferences) }
        // The first of two taps, told of only after the second was answered.
        if kind == "link", to == answered.url, answered.at > .now - 1.6 { return (.cancel, preferences) }
        if kind != "typed" {
            // For addresses the app opens there is no source, whatever the type says.
            let source = action.value(forKey: "sourceFrame") as? WKFrameInfo
            let fromFrame = source.map { !$0.isMainFrame && ShieldCore.site(URL(string: "https://\($0.securityOrigin.host)")) != ShieldCore.site(web.url) } ?? false
            switch judge(to, kind, fromFrame: fromFrame, redirect: redirected(action)) {
            case .allow: break
            case .ask:
                browser.say(Notice(kind: .app, place: to.scheme ?? "", url: to, tab: id))
                return (.cancel, preferences)
            case .stop(let why):
                stopped(to, why)
                return (.cancel, preferences)
            }
        }
        if action.shouldPerformDownload { return (.download, preferences) }
        if to.scheme?.hasPrefix("http") == true, !same(to, web.url) || kind == "reload" { equip(to) }
        let s = Memory.shared.site(ShieldCore.site(to))
        preferences.preferredContentMode = s.mobile == true ? .mobile : s.mobile == false ? .desktop : .recommended
        #if targetEnvironment(simulator)
        if Demo.pad, s.mobile == nil { preferences.preferredContentMode = .desktop }
        #endif
        web.pageZoom = s.zoom ?? 1
        if kind != "back", !same(to, web.url) { turner.leaving() }
        ahead = to.scheme == "https" && (action.request.httpMethod ?? "GET") == "GET" ? to : nil
        return (.allow, preferences)
    }

    /// Whether this is the address Tsugi itself has just asked for. WebKit writes some of them
    /// differently ("https://a.jp" becomes "https://a.jp/"), so the first question after asking is
    /// about it as long as the host fits.
    private func meant(_ to: URL) -> Bool {
        guard let own else { return false }
        defer { asked = false }
        return own == to || asked && own.host()?.lowercased() == to.host()?.lowercased()
    }

    /// Only the part behind the # differs: the page stays.
    private func same(_ a: URL, _ b: URL?) -> Bool {
        guard let b, a.fragment() != nil else { return false }
        return a.absoluteString.split(separator: "#").first == b.absoluteString.split(separator: "#").first
    }

    /// Whether the server sent this one on. WebKit knows; without its word, a step taken before
    /// the page has begun counts as one.
    private func redirected(_ action: WKNavigationAction) -> Bool {
        if action.responds(to: NSSelectorFromString("_isRedirect")) { return action.value(forKey: "_isRedirect") as? Bool ?? false }
        return underway
    }

    func webView(_ web: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let http = response.response as? HTTPURLResponse, response.isForMainFrame,
           http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true { return .download }
        // A page that is quicker than a second tap waits for that one: it would come down on the new page.
        // While the answer is on its way the time passes anyway.
        if response.isForMainFrame, response.canShowMIMEType, Wish.on(Wish.twice, true), let t = tapped, t.at.timeIntervalSinceNow > -0.36 { try? await Task.sleep(for: .seconds(0.36 + t.at.timeIntervalSinceNow)) }
        return response.canShowMIMEType ? .allow : .download
    }

    func webView(_ web: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { if scouting != nil { download.cancel(); return }; browser.loads.take(download) }
    func webView(_ web: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { if scouting != nil { download.cancel(); return }; browser.loads.take(download) }

    func webView(_ web: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        underway = true
        began = .now
        trouble = nil
    }

    func webView(_ web: WKWebView, didCommit navigation: WKNavigation!) {
        (web as? PageView)?.hands = []
        underway = false
        began = nil
        own = nil
        waiting = nil
        pinched = false
        retried = nil
        calm()
        asksCode = false
        turner.landed = true
        web.scrollView.bounces = true
        (tally, wall, thin, translated, readable, picking, picked) = ([:], false, false, false, false, false, nil)
        (playing, stage, touched, dialogs, tools) = (nil, nil, nil, 0, false)
        rapid = nil
        sounds = false
        (web as? PageView)?.talk = nil
        browser.conduct()
        let was = host
        url = web.url ?? url
        if host != was || icon == nil { icon = secret ? nil : Icons.shared.known(host) }
        if narrow { spread() }
        if !secret, let url { Memory.shared.visited(url, web.title ?? "") }
        browser.keepSoon()
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        tasteSoon()
        Task { try? await Task.sleep(for: .seconds(1.5)); tasteSoon() }
        Task {
            readable = await tool("readable()") as? Bool ?? false
            await look()
            // Some pages put themselves together after they have loaded.
            if narrow { await refit([10, 1500, 2500]) }
        }
    }

    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }

    private func failed(_ error: Error) {
        underway = false
        began = nil
        own = nil
        calm()
        let e = error as NSError
        // Stopped by the person, by the shield or because it became a download.
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        waiting = nil
        if e.domain == "WebKitErrorDomain", [102, 204, 104].contains(e.code) { settled = true; return }
        trouble = switch e.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed: "インターネットにつながっていません。"
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: "このサイトは見つかりませんでした。アドレスを確かめてください。"
        case NSURLErrorTimedOut: "サイトから返事がありません。少し待ってからもう一度試してください。"
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorSecureConnectionFailed, NSURLErrorClientCertificateRejected:
            "接続の安全が確かめられないので、開くのをやめました。偽のサイトかもしれません。"
        default: "ページを開けませんでした。"
        }
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) {
        playing = nil
        floats = false
        mute = nil
        Diary.shared.note(.ended)
        // iOS ends pages that need too much memory, most of all those nobody is looking at. Such a
        // one is loaded again when it's wanted; reloading all of them would only end the next.
        guard UIApplication.shared.applicationState == .active, browser.seen.contains(where: { $0 === self }) else { ended = true; return }
        ends = ends.filter { $0 > .now - 60 } + [.now]
        if ends.count > 3 { ends = []; waiting = nil; trouble = "このページは\(Phone.word)のメモリを使いすぎて、続けて終わってしまいました。"; return }
        revive()
    }

    /// A page whose process has ended shows nothing. WebKit only reloads one that had already come.
    private func revive() {
        again("\(Phone.word)がページを終わらせた")
        ended = false
        waiting = .now
        if web?.url == nil { if let url { load(url) } } else { web?.reload() }
    }

    /// Looks after a page on screen: every way it could stay empty without anybody noticing ends here.
    func tend() {
        guard !empty, trouble == nil, !settled, let web, Shield.shared.ready else { idle = 0; return }
        // A site may turn from bright to dark without being scrolled.
        if lift > 0, web.window != nil, !ProcessInfo.processInfo.isLowPowerModeEnabled, tasted < .now - 4 { tasteSoon() }
        if ended { return revive() }
        // Taken from its place by one that has gone.
        if web.window == nil { made += 1 }
        listen()
        if let at = gaze, at < .now, !gazing { look() }
        if let since = began, since < .now - 5, underway, web.isLoading { weigh() }
        if let since = began, since < .now - (blamed == .inside ? 7 : 12), underway, web.isLoading, let ahead, retried != ahead { retried = ahead; fetchAnew(ahead, since) }
        guard web.url == nil, !web.isLoading, let url, url.scheme != "about" else { idle = 0; return }
        idle += 1
        if idle == 2 { load(url) } else if idle > 4 { idle = 0; waiting = nil; trouble = "ページを開けませんでした。" }
    }

    // MARK: Standing still

    /// video.js: the film doesn't go on. Whichever frame it came from, only numbers count.
    private func stood(_ m: [String: Any], in frame: WKFrameInfo) async -> Any? {
        func n(_ k: String) -> Int { min(999, max(-1, (m[k] as? NSNumber)?.intValue ?? 0)) }
        if let on = m["wait"] as? Bool {
            if on { weigh(what: m["what"] as? String == "page" ? "ページの中の移動" : m["what"] as? String == "short" ? "ショート" : "動画", film: n("ready") > 2 || n("ahead") >= 1) } else { calm() }
            if !on { return nil }
        }
        var how = "残り\(n("ahead"))秒、準備\(n("ready"))、通信\(n("net"))"
        if n("err") > 0 { how += "、エラー\(n("err"))" }
        if let r = (m["rate"] as? NSNumber)?.doubleValue, r != 1 { how += "、\(r.formatted(.number.precision(.fractionLength(0...2))))倍" }
        if m["live"] as? Bool == true { how += "、ライブ" }
        if m["ad"] as? Bool == true { how += "、広告の途中" }
        if m["paused"] as? Bool == true { how += "、始められていない" }
        if m["ring"] as? Bool == true { how += "、丸が回っている" }
        if m["what"] as? String == "short" { how += "、ショート" }
        if paned { how += "、分割中" }
        if n("built") > 0 { how += "、作り直し\(n("built"))回" }
        how += n("sent") < 0 ? "、映像はまだ届いていない" : "、最後に届いたのは\(n("sent"))秒前" + (n("status") > 0 ? "(\(n("status")))" : "")
        how += "、触ってから\(n("touched"))秒、止めた広告\(min(999, stopped))"
        if m["told"] as? Bool == true { Diary.shared.note(.told, nil, how); return nil }
        if m["went"] as? Bool == true { Diary.shared.note(.filmWent, n("n")); return nil }
        if m["gave"] as? Bool == true { Diary.shared.note(.filmStayed, nil, how); return nil }
        guard let step = m["step"] as? String else { return nil }
        Diary.shared.note(.film, n("n"), (step == "open" ? "プレーヤーを開き直す。" : step == "line" ? "通信をつなぎ直して、ページを開き直す。" : "") + how)
        switch step {
        case "open":
            if slow != nil { slow = .mending }
            guard frame.isMainFrame, ShieldCore.site(web?.url) == "youtube.com" else { return false }
            // YouTube's own player is told to open the same film at the same place. Only YouTube's own
            // world knows it; nothing of Tsugi's goes there but this line.
            let code = """
            (()=>{const short=location.pathname.match(/^\\/shorts\\/([\\w-]{6,20})/),p=document.getElementById(short?'shorts-player':'movie_player'),id=short?short[1]:new URLSearchParams(location.search).get('v');
            if(!id||typeof p?.loadVideoById!=='function')return false;
            const live=!!p.getVideoData?.()?.isLive,at=Number(p.getCurrentTime?.())||0;
            p.loadVideoById(live||at<2?{videoId:id}:{videoId:id,startSeconds:at});return true})()
            """
            return (try? await web?.evaluateJavaScript(code, in: nil, contentWorld: .page)) as? Bool ?? false
        case "line":
            // Once for a film. If it stands still again soon after, it isn't up to this.
            guard let web, let page = web.url, mended.map({ $0.at < .now - 180 || $0.page != Self.film(page) }) ?? true else { return false }
            mended = (Self.film(page), .now)
            if slow != nil { slow = .mending }
            _ = await Wire.anew(web.configuration.websiteDataStore)
            guard self.web === web, web.url == page else { return false }
            let at = n("at") < 999 ? n("at") : (m["at"] as? NSNumber)?.intValue ?? 0
            if ShieldCore.site(page) == "youtube.com", page.path() == "/watch", m["live"] as? Bool != true, at > 5, var parts = URLComponents(url: page, resolvingAgainstBaseURL: false) {
                parts.queryItems = (parts.queryItems ?? []).filter { $0.name != "t" && $0.name != "start" } + [URLQueryItem(name: "t", value: "\(at)s")]
                load(parts.url ?? page)
            } else { again("動画が進まない"); reload() }
            return true
        default: return nil
        }
    }
    /// The person says that it stands still: that is written down, and it is set going again at once.
    func stuck() {
        Task {
            guard let web else { reload(); return }
            slow = .mending
            defer { calm() }
            // What there is to see comes first: a film may well go on without being seen.
            let twice = cried > .now - 180, s = await sight()
            cried = .now
            if let s { Diary.shared.note(.sight, nil, (s.sure ? "画像\(s.pictures)枚のうち\(s.flat)枚が描かれていない" + (s.film == true ? "、動画も一色。" : s.film == false ? "、動画は見えている。" : "。") : "") + s.how) }
            if twice || s.map({ $0.sure && ($0.film == true || $0.pictures > 2 && $0.flat == $0.pictures) }) == true {
                Diary.shared.note(.told, nil, twice ? "続けて2回" : "見えていない")
                _ = await Wire.anew(web.configuration.websiteDataStore)
                return anew("「いま止まってる」が押された")
            }
            if var m = await within(1.5, { await self.video("how()") as? [String: Any] }), let stage, playing?.playing != true || (m["ready"] as? NSNumber)?.intValue ?? 0 < 3 {
                m["told"] = true
                _ = await stood(m, in: stage)
                (m["told"], m["step"], m["n"]) = (nil, "open", 1)
                if stage.isMainFrame, await stood(m, in: stage) as? Bool == true { try? await Task.sleep(for: .seconds(4)); if playing?.playing == true { return } }
                m["step"] = "line"
                mended = nil
                if await stood(m, in: stage) as? Bool == true { return }
            } else { Diary.shared.note(.told, nil, web.isLoading ? "ページを読み込み中" : "動画は無い") }
            _ = await Wire.anew(web.configuration.websiteDataStore)
            again("「いま止まってる」が押された")
            reload()
        }
    }

    /// Before Tsugi opens a page anew by itself: why, for the notes, and where its film was. The same
    /// film goes on from there; without this a Short was gone.
    private func again(_ why: String) {
        Diary.shared.note(.again, nil, why + (playing == nil ? "" : playing?.playing == true ? "、再生中" : "、動画は止まっていた") + (sized > .now - 20 ? "、大きさを変えたすぐあと" : ""))
        if let was = watched, let page = web?.url ?? url, was.page == Self.film(page), was.at > 2 { resume = (was.page, was.at, .now) }
    }
    /// The page is back: its film goes to where it was.
    private func goOn(_ new: Playing) {
        guard let r = resume else { return }
        guard r.since > .now - 60, let page = web?.url, Self.film(page) == r.page else { resume = nil; return }
        guard new.length > r.at + 3 else { if new.length > 0 { resume = nil }; return }
        resume = nil
        if new.time < r.at - 3 { Task { await video("seek(\(r.at))") } }
    }

    private static func film(_ u: URL) -> String { u.path() + (URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value ?? "") }

    /// Whose fault it is that nothing comes. Said only while one waits.
    enum Slow: Equatable { case looking, line, site, inside, mending
        var words: String {
            switch self {
            case .looking: "読み込みが止まっています。調べています"
            case .line: "回線が遅いみたいです"
            case .site: "サイト側の返事が遅いみたいです"
            case .inside: "Tsugi側で止まっています。直しています"
            case .mending: "つなぎ直しています"
            }
        }
    }

    /// Two very small questions, one to Apple and one to the site: how long do they take?
    private func weigh(what: String = "ページ", film full: Bool? = nil) {
        guard weighing == nil, let host = (web?.url ?? url)?.host(), let door = URL(string: "https://\(host)/favicon.ico") else { return }
        if slow == nil { slow = .looking }
        weighing = Task {
            defer { weighing = nil }
            async let one = Wire.takes(URL(string: "https://captive.apple.com/hotspot-detect.html")!)
            async let two = Wire.takes(door)
            let (net, site) = await (one, two)
            guard !Task.isCancelled, slow != nil else { return }
            let new: Slow = net == nil || net! > 2 ? .line : site == nil || site! > 3 ? .site : full != false ? .inside : .looking
            if new != blamed {
                blamed = new
                func ms(_ t: Double?) -> String { t.map { "\(Int($0 * 1000))ミリ秒" } ?? "返事なし" }
                Diary.shared.note(.slow, nil, "\(what)。\(new.words)（ほかの通信\(ms(net))、このサイト\(ms(site))）")
            }
            if slow != .mending || new == .line { withAnimation(.easeOut(duration: 0.25)) { slow = new } }
        }
    }
    private func calm() {
        weighing?.cancel()
        (weighing, blamed) = (nil, nil)
        if slow != nil { withAnimation(.easeOut(duration: 0.25)) { slow = nil } }
    }

    /// The page has been awaited for long. If its server answers the iPad, the fault is in here.
    private func fetchAnew(_ aim: URL, _ since: Date) {
        Task {
            guard let host = aim.host(), let door = URL(string: "https://\(host)/favicon.ico"), await Wire.answers(door), let web, underway, began == since else { return }
            _ = await Wire.anew(web.configuration.websiteDataStore)
            guard underway, began == since else { return }
            if slow != nil { slow = .mending }
            Diary.shared.note(.page, Int(Date.now.timeIntervalSince(since)))
            resume = nil
            load(aim)
        }
    }

    /// Back from the Home screen: what was asked before doesn't count.
    func rouse() { (asking, mute) = (false, nil); gaze = .now + 4; if began != nil { began = .now } }

    /// A page that is busy for ever takes no tap. WebKit waits for it without end; Tsugi makes
    /// it anew. One that has put a question to the person is quiet for a good reason.
    private func listen() {
        // Something of it still speaks: a film that plays says so every second.
        if browser.question != nil || web?.isLoading == true || spoke > .now - 6 { mute = nil; return }
        if let since = mute {
            guard since < .now - 40 else { return }
            mute = nil
            Diary.shared.note(.silent, Int(Date.now.timeIntervalSince(since)))
            if ends.count < 3 { ends.append(.now); anew("ページが返事をしない") }
            return
        }
        guard !asking, let web else { return }
        asking = true
        let start = Date.now
        // Answered or not, only the first two seconds count as prompt.
        Task {
            try? await Task.sleep(for: .seconds(2))
            if asking, self.web === web, UIApplication.shared.applicationState == .active { mute = start }
        }
        web.evaluateJavaScript("1", in: nil, in: .tsugi) { [weak self] _ in
            guard let self else { return }
            if let since = mute, since < .now - 4 { Diary.shared.note(.silent, Int(Date.now.timeIntervalSince(since))) }
            (asking, mute) = (false, nil)
        }
    }

    /// The page in a process of its own that is new, too: what draws its pictures and films starts
    /// from nothing, as it does when Tsugi is opened anew. A mere reload keeps the old one, and so
    /// may a new view, because WebKit puts a site's last process by for the next page of that site.
    private func anew(_ why: String) {
        again(why)
        asleep = web?.interactionState as? Data
        let end = NSSelectorFromString("_killWebContentProcess")
        if let web, web.responds(to: end) { web.navigationDelegate = nil; web.perform(end) }
        drop()
        (asking, blind) = (false, 0)
        gaze = .now + 8
        Diary.shared.note(.renewed)
        wake()
    }

    // MARK: Is it there, and is it seen?

    /// watch.js: numbers of the pictures on the screen and of the film.
    private static func said(_ how: Any?) -> String {
        let n = ((how as? [Any]) ?? []).prefix(8).map { min(9_999_999, max(-1, ($0 as? NSNumber)?.intValue ?? 0)) }
        guard n.count >= 4 else { return "" }
        return "画像は届いた\(n[0])、途中\(n[1])、失敗\(n[2])、番地なし\(n[3])" + (n.count == 8 ? "、動画は準備\(n[4])、幅\(n[5])、映像\(n[6])枚、\(n[7])秒" : "")
    }

    @ObservationIgnored private var lighting: Task<Void, Never>?
    private struct Sight { var how = "", pictures = 0, flat = 0, film: Bool?, sure = false }

    /// Looks at the screen where the page says that pictures are, and whether anything but one colour
    /// is there. Nothing of it is kept but how many. Without words that can be seen nothing is concluded.
    private func sight() async -> Sight? {
        guard let web, web.window != nil, web.bounds.width > 100, UIApplication.shared.applicationState == .active,
              let m = await within(1.5, { (try? await web.callAsyncJavaScript("return globalThis.tsugiSight?.()", arguments: [:], in: nil, contentWorld: .tsugi)) as? [String: Any] }), self.web === web else { return nil }
        func boxes(_ k: String) -> [CGRect] { ((m[k] as? [[NSNumber]]) ?? []).prefix(8).compactMap { $0.count == 4 ? CGRect(x: $0[0].doubleValue, y: $0[1].doubleValue, width: $0[2].doubleValue, height: $0[3].doubleValue) : nil } }
        let wide = (m["wide"] as? NSNumber)?.doubleValue ?? 0
        guard wide > 50 else { return nil }
        var s = Sight(how: Self.said(m["how"]))
        let pictures = boxes("pictures"), words = boxes("words"), film = (m["film"] as? [NSNumber]).flatMap { $0.count == 4 ? CGRect(x: $0[0].doubleValue, y: $0[1].doubleValue, width: $0[2].doubleValue, height: $0[3].doubleValue) : nil }
        guard !words.isEmpty, pictures.count > 2 || film != nil else { return s }
        let size = web.bounds.size, k = size.width / wide, top = lift * grain, small = 0.5
        let f = UIGraphicsImageRendererFormat()
        (f.scale, f.opaque, f.preferredRange) = (1, true, .standard)
        let shot = UIGraphicsImageRenderer(size: CGSize(width: size.width * small, height: size.height * small), format: f).image { _ in
            web.drawHierarchy(in: CGRect(x: 0, y: 0, width: size.width * small, height: size.height * small), afterScreenUpdates: false)
        }
        guard let all = shot.cgImage else { return s }
        /// One colour, but for what the shrinking leaves.
        func flat(_ r: CGRect) -> Bool? {
            let box = CGRect(x: r.minX * k * small, y: (r.minY * k + top) * small, width: r.width * k * small, height: r.height * k * small).integral.intersection(CGRect(x: 0, y: 0, width: all.width, height: all.height))
            let n = 12
            guard box.width > 6, box.height > 3, let part = all.cropping(to: box), let to = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            to.interpolationQuality = .none
            to.draw(part, in: CGRect(x: 0, y: 0, width: n, height: n))
            guard let raw = to.data else { return nil }
            let px = UnsafeRawBufferPointer(start: raw, count: n * n * 4)
            return (0..<3).allSatisfy { c in let v = (0..<n * n).map { px[$0 * 4 + c] }; return Int(v.max()!) - Int(v.min()!) < 9 }
        }
        s.sure = words.contains { flat($0) == false }
        let seen = pictures.compactMap(flat)
        (s.pictures, s.flat, s.film) = (seen.count, seen.filter { $0 }.count, film.flatMap(flat))
        return s
    }

    /// Nothing on the whole page but one colour, as the screen shows it. Asked of the screen and not of the
    /// page, which in such a case believes that all is well. A dark scene never fills a page to its last line.
    private func blank(_ web: WKWebView) -> Bool {
        let b = web.bounds, top = lift * grain, w = 72, h = 54
        guard b.width > 100, b.height > top + 100 else { return false }
        let f = UIGraphicsImageRendererFormat()
        (f.scale, f.opaque, f.preferredRange) = (1, true, .standard)
        let k = CGFloat(w) / b.width, size = CGSize(width: CGFloat(w), height: b.height * k)
        let shot = UIGraphicsImageRenderer(size: size, format: f).image { _ in web.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false) }
        let part = CGRect(x: 0, y: (top * k).rounded(.up) + 1, width: CGFloat(w), height: size.height - top * k - 2).integral
        guard let cut = shot.cgImage?.cropping(to: part), let to = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        to.interpolationQuality = .none
        to.draw(cut, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let raw = to.data else { return false }
        let px = UnsafeRawBufferPointer(start: raw, count: w * h * 4)
        return (0..<3).allSatisfy { c in
            var (low, high) = (255, 0)
            for i in 0..<w * h { let v = Int(px[i * 4 + c]); low = min(low, v); high = max(high, v) }
            return high - low < 10
        }
    }

    /// YouTube changes its page under a film that is made small or large, or for another film. Should
    /// nothing be left to see after that, for a whole second, it is put right: first within the page, then
    /// by showing it anew, and at last by opening it again where its film was.
    func lighten(_ after: String) {
        guard ShieldCore.site(web?.url) == "youtube.com" else { return }
        lighting?.cancel()
        lighting = Task { [weak self] in
            var (dark, step, since) = (0, 0, Date.now)
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(330))
                guard !Task.isCancelled, let self, let web = self.web, web.window != nil, !web.isHidden, UIApplication.shared.applicationState == .active, !Bed.shared.on else { return }
                // On its way to another size it belongs to the film alone.
                guard Cinema.shared.stand == .page, blank(web) else {
                    if step > 0, dark > 0 { Diary.shared.note(.again, nil, "真っ暗から戻った（\(step)段目）") }
                    dark = 0
                    continue
                }
                if dark == 0 { since = .now }
                dark += 1
                guard dark >= 3, since < .now - 0.9 else { continue }
                (dark, step) = (0, step + 1)
                let s = web.scrollView
                let how = await within(0.8) { try? await web.callAsyncJavaScript("return globalThis.tsugiMend?.(\(step))??''", arguments: [:], in: nil, contentWorld: .tsugi) as? String } ?? "返事なし"
                Diary.shared.note(.again, nil, "\(after)のあと真っ暗だったので戻す（\(step)段目）。\(how)、位置\(Int(s.contentOffset.y))/\(Int(s.contentSize.height))、倍率\(s.zoomScale.formatted(.number.precision(.fractionLength(0...2))))")
                switch step {
                case 1, 2:
                    // Beyond its end, or not drawn since it came back into its pane.
                    let low = -s.adjustedContentInset.top, high = max(low, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)
                    s.setContentOffset(CGPoint(x: 0, y: min(high, max(low, s.contentOffset.y)) + 1), animated: false)
                    s.setContentOffset(CGPoint(x: 0, y: min(high, max(low, s.contentOffset.y - 1))), animated: false)
                    if step == 2, let stand = web.superview as? PageHost.Stand { web.removeFromSuperview(); stand.insertSubview(web, at: 0); stand.setNeedsLayout(); stand.layoutIfNeeded() }
                case 3: again("真っ暗のまま"); reload(); return
                default: return
                }
            }
        }
    }

    /// Now and then, when the page has stood for a moment: pictures that have come and aren't drawn.
    private func look() {
        guard !Bed.shared.on, let web, !web.isLoading, !web.scrollView.isDragging, !web.scrollView.isDecelerating, sized < .now - 3 else { return }
        (gazing, gaze) = (true, .now + 60)
        Task {
            defer { gazing = false }
            guard let s = await sight(), self.web === web else { return }
            guard s.sure, s.pictures > 2, s.flat == s.pictures else {
                if blind > 0 { Diary.shared.note(.sight, nil, "画像は見えている。" + s.how) }
                blind = 0
                return
            }
            blind += 1
            gaze = .now + 3
            // Twice in a row, so that nothing is concluded from a page that is just being drawn.
            guard blind > 1 else { return }
            Diary.shared.note(.sight, nil, "届いた画像\(s.pictures)枚がどれも描かれていない" + (s.film == true ? "、動画も一色" : s.film == false ? "、動画は見えている" : "") + "。" + s.how)
            blind = 0
            guard cure.at < .now - 120 else { return }
            cure = (3, .now, web.url.map(Self.film) ?? "")
            anew("画像が描かれない")
        }
    }

    /// Asks once more for the pictures that aren't there.
    func pictures() async { _ = try? await web?.callAsyncJavaScript("return globalThis.tsugiPictures?.(true)", arguments: [:], in: nil, contentWorld: .tsugi) }

    /// Pictures on the screen that don't come. First the page asks for them once more by itself;
    /// this is called when that hasn't helped, and again every quarter of a minute. Each time one step
    /// further, until it's as if Tsugi had been opened anew. 0: they are all there now.
    private func missed(_ n: Int, _ one: URL?, _ how: String) {
        let page = web?.url.map(Self.film) ?? ""
        if n == 0 { Diary.shared.note(.picturesCame, nil, how); cure.step = 0; return }
        if cure.page != page || cure.at < .now - 300 { cure = (0, .distantPast, page) }
        guard curing == nil, sized < .now - 8, let web, cure.step < 3 else { return }
        if let one {
            // Refused by the shield, or broken at the site: nothing is wrong with the line.
            guard one.scheme == "https", let page = web.url, Shield.shared.core?.check(one.absoluteString, on: page.absoluteString, as: "image").blocked != true else { return }
        }
        Diary.shared.note(.pictures, n, how)
        curing = Task {
            defer { curing = nil }
            if let one { guard await Wire.answers(one, well: true) else { Diary.shared.note(.slow, nil, "画像。画像の置き場所がこの\(Phone.word)に返事をしない"); return } }
            guard self.web === web else { return }
            cure = (cure.step + 1, .now, page)
            // Those without an address aren't up to the line: the page's own script has stopped asking.
            if one != nil, cure.step < 3, await Wire.anew(web.configuration.websiteDataStore) {
                // A film that plays goes on; its pictures are asked for once more.
                // So does one that waits: whoever watches doesn't want to lose it for a few pictures.
                if playing != nil || page.hasPrefix("/shorts") || ShieldCore.site(web.url) == "youtube.com" { await pictures() } else { again("画像が届かない"); reload() }
                return
            }
            guard one != nil || ShieldCore.site(web.url) == "youtube.com" else { return }
            // A film that can be seen isn't taken away for the pictures beside it.
            if playing?.playing == true, await sight()?.film != true { cure.step = 3; return }
            cure.step = 3
            anew("画像が届かない")
        }
    }
}

// MARK: - Windows, dialogs, menus

extension Tab: WKUIDelegate {
    func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let to = action.request.url ?? URL(string: "about:blank")!
        guard scouting == nil else { return nil }
        // A form sent into a new window is a window like any other: ads use that, too.
        let kind = action.navigationType == .linkActivated ? "tab" : "window"
        switch judge(to, kind, fromFrame: false, redirect: false) {
        case .allow: return browser.window(for: self, configuration)
        case .ask: browser.say(Notice(kind: .app, place: to.scheme ?? "", url: to, tab: id))
        case .stop(let why): stopped(to, why)
        }
        return nil
    }

    func webViewDidClose(_ web: WKWebView) { browser.close(self) }

    /// Pages that open one box after another to keep someone there get no more of them.
    private func mayAsk() -> Bool {
        dialogs += 1
        return dialogs <= 4 && browser.current == id
    }

    func webView(_ web: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        guard mayAsk() else { return }
        _ = await browser.ask(Question(host: frame.securityOrigin.host, text: message, kind: .tell))
    }

    func webView(_ web: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        guard mayAsk() else { return false }
        return await browser.ask(Question(host: frame.securityOrigin.host, text: message, kind: .confirm)) != nil
    }

    func webView(_ web: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        guard mayAsk() else { return nil }
        return await browser.ask(Question(host: frame.securityOrigin.host, text: prompt, kind: .text(defaultText ?? "")))
    }

    func webView(_ web: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        guard browser.current == id else { return nil }
        return await Hand.shared.ask(Wanted(host: frame.securityOrigin.host, many: parameters.allowsMultipleSelection))
    }

    func webView(_ web: WKWebView, contextMenuConfigurationForElement element: WKContextMenuElementInfo, completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
        guard let to = element.linkURL, to.scheme?.hasPrefix("http") == true else { return completionHandler(nil) }
        // Tsugi has the link in hand already: nothing of WebKit's beside that.
        if Grab.shared.load != nil { return completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in nil }) }
        // The same long press lifts the link, to be dropped beside the page.
        browser.carry(.link(to, secret: secret))
        completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            return UIMenu(title: to.host() ?? "", children: [
                UIAction(title: "新しいタブで開く", image: UIImage(systemName: "plus.square.on.square")) { _ in self.browser.open(to, secret: self.secret) },
                UIAction(title: "並べて開く", image: UIImage(systemName: "rectangle.split.2x1")) { _ in self.browser.beside(to, secret: self.secret) },
                UIAction(title: "裏で開く", image: UIImage(systemName: "square.stack.3d.down.right")) { _ in self.browser.open(to, secret: self.secret, behind: true) },
                UIAction(title: "プライベートタブで開く", image: UIImage(systemName: "eyeglasses")) { _ in self.browser.open(to, secret: true) },
                UIAction(title: "リンクをコピー", image: UIImage(systemName: "doc.on.doc")) { _ in UIPasteboard.general.url = to },
                UIAction(title: "ブックマークに追加", image: UIImage(systemName: "star")) { _ in if !Memory.shared.marked(to) { Memory.shared.mark(to, "") } },
            ])
        })
    }
}

/// Says yes to the keyboard where Tsugi's own button asked a page for its search field. WebKit asks
/// this before it lets a page have the keyboard, and everywhere else decides by itself.
final class Typist: NSObject {
    var till = Date.distantPast
    /// 0 leaves it to WebKit, 1 lets the keyboard come.
    @objc(_webView:decidePolicyForFocusedElement:) func decide(_ web: WKWebView, _ element: AnyObject) -> Int { MainActor.assumeIsolated { Date.now < till ? 1 : 0 } }
}

private extension UIImage {
    /// One even colour all over.
    var blank: Bool {
        guard let image = cgImage, let c = CGContext(data: nil, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 96, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.draw(image, in: CGRect(x: 0, y: 0, width: 24, height: 24))
        guard let d = c.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        return (0..<576).allSatisfy { i in (0..<3).allSatisfy { abs(Int(d[i * 4 + $0]) - Int(d[$0])) < 4 } }
    }
}
