import SwiftUI
import Translation
import WebKit

/// Tsugi's first screen: a browser. Everything else opens over it.
struct BrowserView: View {
    enum Panel: Equatable { case shield, menu, video }
    enum Page: String, Identifiable { case marks, visits, loads, library, settings, reader; var id: String { rawValue } }

    @State private var browser = Browser.shared
    @Environment(Model.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var panel: Panel?
    @State private var page: Page?
    @State private var text = ""
    @State private var article: Article?
    @State private var falling: Falling?
    @State private var translation: TranslationSession.Configuration?
    @FocusState private var typing: Bool
    @State private var sideways = false
    @AppStorage(Wish.side) private var column = false
    @AppStorage(Wish.roof) private var dynamic = true
    @State private var ledge = 0.0
    /// How high the keyboard stands.
    @State private var board = 0.0
    @AppStorage(Wish.sideOpen) private var columnOpen = true

    struct Falling: Identifiable { let id = UUID(); var image: UIImage?; var frame: CGRect }

    var body: some View {
        GeometryReader { space in
            let wide = space.size.width > 620, flat = space.size.flat, side = Side(on: column && Theme.skin != .plain && !browser.bare && !Phone.on, open: columnOpen, in: space.size.width)
            let high = max(0, space.frame(in: .global).minY), alone = PhoneFilm.shared.tab != nil, low = space.safeAreaInsets.bottom
            let even = Theme.skin == .plain, sill = even ? PlainLayer.height(start: browser.start, lying: browser.lying) : Phone.height(browser.lying, low)
            // With the bars away the page has the screen down to its lower edge; only the home line's place is said to it.
            let foot = !Phone.on || alone || browser.bare ? 0 : sill + low, sole = Phone.on && !alone && browser.bare ? low : 0, colored = dynamic || even, over = even ? sill : ledge
            ZStack(alignment: .top) {
                if Theme.skin == .liquid { Wall().ignoresSafeArea() } else { Theme.bottom.ignoresSafeArea() }
                // Held sideways, the page's colour goes on beside it.
                if Phone.on, !alone, !(even && browser.panes?.split == true), let c = browser.tab.flatMap({ $0.empty ? nil : $0.roof?.color }) { Color(c).ignoresSafeArea() }
                VStack(spacing: 0) {
                    if even { if !browser.bare, !Phone.on { Color.clear.frame(height: sill) } } else if !browser.bare, !Phone.on {
                        Bar(panel: $panel, typing: $typing, text: $text, falling: $falling, width: space.size.width, tabs: side.width == 0)
                            .environment(\.colorScheme, browser.above ?? Look.shared.scheme)
                            .environment(\.crowned, browser.above != nil)
                            .opacity(Tear.shared.on ? 0 : 1).animation(nil, value: Tear.shared.on)
                            .onGeometryChange(for: Double.self, of: { $0.size.height }) { ledge = $0 }
                            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { Tear.shared.zone = CGRect(x: 0, y: 0, width: $0.width, height: $0.maxY) }
                            .transition(.asymmetric(insertion: Tear.shared.quiet ? .identity : .opacity.combined(with: .offset(y: -10)), removal: .identity))
                            // The page lies behind it. Said inside the bar it doesn't count out here.
                            .zIndex(2)
                    }
                    ZStack(alignment: .topLeading) {
                        // From the very top of the screen: how far that is only the screen itself knows.
                        content(side.width > 0 ? space.size.width - side.taken : nil, foot, alone ? 0 : browser.bare || Phone.on ? (colored || !Phone.on ? high : 0) : (colored || Tear.shared.on) && over > 0 ? over + high : 0)
                            .environment(\.sole, sole)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.leading, side.taken)
                        // Opened over the page, a tap beside it shuts it.
                        if side.over { Color.black.opacity(Theme.skin == .lumen ? 0.12 : 0.25).ignoresSafeArea(edges: .bottom).onTapGesture { withAnimation(.spring(duration: 0.38, bounce: 0.12)) { columnOpen = false } }.transition(.opacity).accessibilityHidden(true) }
                        if side.width > 0 {
                            Rail(falling: $falling, side: side).transition(.move(edge: .leading))
                                .background(alignment: .bottom) { if let c = beside { Color(c).frame(width: side.width).padding(.top, -ledge - high).ignoresSafeArea(edges: .bottom).allowsHitTesting(false).animation(.easeInOut(duration: 0.32), value: c) } }
                                .environment(\.colorScheme, beside == nil ? Look.shared.scheme : browser.above ?? Look.shared.scheme)
                                .environment(\.crowned, beside != nil)
                        }
                    }
                }
                .scaleEffect(browser.overview ? 0.88 : 1)
                .opacity(browser.overview ? 0 : 1)
                .allowsHitTesting(!browser.overview)
                .accessibilityHidden(browser.overview)
                if browser.bare, !even, !Phone.on { marks }
                if !Phone.on, !even, typing || browser.typing { typed }
                if let t = PhoneFilm.shared.tab { PhoneFilmKeys(tab: t) { panel = .video }.transition(.opacity) }
                if even, !alone { PlainLayer(size: space.size, low: low) } else if Phone.on, !browser.bare, !alone, !browser.overview { PhoneBar(panel: $panel, typing: $typing, text: $text, low: low)
                    .opacity(Tear.shared.on ? 0 : 1).animation(nil, value: Tear.shared.on)
                    .transition(.asymmetric(insertion: Tear.shared.quiet ? .identity : .opacity.combined(with: .offset(y: 30)), removal: .identity))
                    .zIndex(typing ? 3 : 0) }
                if panel != nil, panel != .video { shade }
                panels(wide, flat, space.size, low)
                if browser.overview { TabsView(falling: $falling).transition(.scale(scale: 1.12).combined(with: .opacity)) }
                ForEach(falling.map { [$0] } ?? []) { f in Shatter(image: f.image, frame: f.frame) { falling = nil }.ignoresSafeArea() }
                Torn().ignoresSafeArea()
                TearHands().allowsHitTesting(false)
                CinemaView().ignoresSafeArea()
                if let t = browser.floated { HoverView(tab: t, room: room(space.size, low, alone), flat: flat).id(t.id).transition(.scale(scale: 0.86).combined(with: .opacity)) }
                MemoEdge().frame(width: 0, height: 0)
                if Memo.shared.open { MemoView(room: room(space.size, low, alone), flat: flat, lid: max(0, board - low)).opacity(Memo.shared.ducked ? 0 : 1).transition(.move(edge: .trailing)) }
                Notices().padding(.bottom, Phone.on && !browser.bare && !alone ? sill : 0)
                if Bed.shared.stage == nil { VStack { Spacer(); Gauge() }.padding(.bottom, 40).frame(maxWidth: .infinity) }
                if let t = Bed.shared.stage { BedView(tab: t).id(t.id).transition(.opacity) }
                if let said = browser.read {
                    Color.black.opacity(0.4).ignoresSafeArea().onTapGesture { browser.read = nil }.transition(.opacity)
                    Said(text: said) { browser.read = nil }.padding(20).frame(maxHeight: .infinity).transition(.scale(scale: 0.92).combined(with: .opacity))
                }
                GrabView().ignoresSafeArea()
                if let q = browser.question { Asking(question: q).id(q.id) }
                if let a = PasskeyDesk.shared.ask { PasskeySheet(ask: a).id(a.id) }
                if let w = Hand.shared.wanted { HandOver(wanted: w, flat: flat).id(w.id) }
            }
            .animation(.spring(duration: 0.42, bounce: 0.14), value: browser.overview)
            .animation(Tear.shared.sudden ? nil : .spring(duration: 0.4), value: browser.bare)
            .animation(.spring(duration: 0.35), value: browser.shown.count > 1)
            .animation(.spring(duration: 0.3, bounce: 0.15), value: browser.read)
            .transaction(value: browser.bare) { if Tear.shared.sudden { $0.disablesAnimations = true; $0.animation = nil } }
            .onChange(of: flat, initial: true) { sideways = flat }
            .onChange(of: space.size.width > space.size.height, initial: true) { _, now in browser.lying = Phone.on && now }
            .onChange(of: space.size.width > space.size.height) { _, now in if Phone.on { panel = nil; PhoneFilm.shared.turned(now) } }
        }
        .ignoresSafeArea(.keyboard)
        .statusBarHidden(Cinema.shared.filled || Bed.shared.stage != nil || PhoneFilm.shared.tab != nil)
        .persistentSystemOverlays(Cinema.shared.filled || PhoneFilm.shared.tab != nil ? .hidden : .automatic)
        .modifier(Naming(browser: browser))
        .onChange(of: browser.above ?? Look.shared.scheme, initial: true) { _, now in ClockInk.follow(now) }
        .foregroundStyle(Theme.text)
        .environment(browser)
        .fullScreenCover(isPresented: Binding { browser.scanning } set: { browser.scanning = $0 }) { ScanView().environment(browser) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard Memo.shared.open, let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let all = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.height }.first ?? f.maxY
            withAnimation(.easeOut(duration: 0.24)) { board = max(0, all - f.minY) }
        }
        .onChange(of: typing) { if !typing { browser.typing = false } }
        .onChange(of: browser.current) { panel = nil; typing = false }
        .onChange(of: phase) {
            switch phase {
            case .active: browser.returned(); Bed.shared.away(false); ClockInk.follow(browser.above ?? Look.shared.scheme)
            case .inactive: browser.leaving(); Memo.shared.save()
            case .background: Bed.shared.away(true)
            default: break
            }
        }
        // Something about the signatures needs the person: that screen comes up by itself.
        .onChange(of: model.job != nil || model.notice != nil) { _, now in if now, !browser.signer { browser.signer = true } }
        .fullScreenCover(isPresented: $browser.signer) {
            HomeView().environment(\.closeSigner) { browser.signer = false }
        }
        .sheet(item: $page) { p in
            Group {
                switch p {
                case .library: Library(flat: sideways)
                case .marks: Library(flat: sideways, first: .marks)
                case .visits: Library(flat: sideways, first: .visits)
                case .loads: Library(flat: sideways, first: .loads)
                case .settings: Settings(flat: sideways)
                case .reader: if let article { Reader(article: article) }
                }
            }
            .environment(browser)
            .presentationSizing(Broad(flat: sideways))
        }
        .translationTask(translation) { session in await translate(session) }
        .task {
            await Shield.shared.prepare()
            browser.returned()
            if let t = browser.tab, !t.empty { t.wake() }
            #if targetEnvironment(simulator)
            await Bench.run(browser)
            await Demo.browse(browser, panel: { panel = $0 }, page: { page = $0 })
            #endif
        }
    }

    // MARK: The page

    /// What the column of tabs lies on: the colour of the page at its side.
    private var beside: UIColor? { dynamic ? browser.upper.first.flatMap { $0.empty ? nil : $0.roof?.color } : nil }

    private func content(_ room: Double?, _ foot: Double, _ roof: Double) -> some View { PanesView(room: room, roof: roof, foot: foot, grounded: !dynamic && Theme.skin != .plain && !browser.bare && !Tear.shared.on) { text = ""; browser.typing = true; typing = true } }

    /// Where the bar went: two short lines at the upper borders. A sweep from there brings it back,
    /// a tap does, too.
    private var marks: some View {
        // On YouTube's pages the one at the left isn't to be seen. It is there all the same.
        HStack {
            mark.opacity(ShieldCore.site(browser.upper.first?.url) == "youtube.com" ? 0.011 : 1)
            Spacer()
            mark
        }
        .padding(.top, 34)
        .transition(.opacity.animation(.easeOut(duration: 0.3).delay(0.35)))
    }
    private var mark: some View {
        Button { Tear.shared.back() } label: {
            Capsule().fill(Theme.goldFill).frame(width: 3, height: 44).opacity(0.75).shadow(color: .black.opacity(0.5), radius: 2)
                .frame(width: 18, height: 60).contentShape(.rect)
        }
        .accessibilityLabel("バーを出す")
        .accessibilityIdentifier("mark")
    }

    private var typed: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(Theme.skin == .lumen ? 0.2 : Theme.skin == .liquid ? 0.12 : 0.55).ignoresSafeArea().padding(.top, 58).onTapGesture { typing = false; browser.typing = false }
            Suggestions(text: text) { typing = false }.padding(.top, 66)
        }
        .transition(.opacity)
    }

    @ViewBuilder private var shade: some View {
        Color.black.opacity(Theme.skin == .lumen ? 0.16 : Theme.skin == .liquid ? 0.12 : 0.35).ignoresSafeArea().onTapGesture { withAnimation(.easeOut(duration: 0.2)) { panel = nil } }
            .transition(.opacity)
            .accessibilityLabel("閉じる")
            .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private func panels(_ wide: Bool, _ flat: Bool, _ size: CGSize, _ low: Double) -> some View {
        let close = { withAnimation(.easeOut(duration: 0.2)) { panel = nil } }
        if let tab = browser.tab, let panel {
            let top: CGFloat = browser.bare || Phone.on ? 10 : 64
            let room = CGRect(x: 10, y: top, width: max(100, size.width - 20), height: max(100, size.height - top - 12 - (Phone.on && !browser.bare && PhoneFilm.shared.tab == nil ? Phone.height(browser.lying, low) : 0)))
            // On an iPhone they come up from the row below and are as wide as the screen, or go beside.
            let tall = Phone.on && size.height > size.width, stack = { (w: Double, h: Double) in CGSize(width: tall ? room.width : w, height: h) }
            Group {
                switch panel {
                case .shield:
                    Floater(name: "shield", forms: forms([.wide: CGSize(width: 780, height: 330), .stack: stack(370, 480), .small: Small.size]), room: room, flat: flat, home: Phone.on ? .bottom : .topLeading, content: { ShieldPanel(tab: tab, form: $0, close: close) })
                case .menu:
                    Floater(name: "menu", forms: forms([.wide: CGSize(width: 780, height: 440), .stack: stack(430, 640), .tall: CGSize(width: 270, height: 780), .small: Small.size]), room: room, flat: flat, home: Phone.on ? .bottomTrailing : .topTrailing, content: { MenuPanel(tab: tab, form: $0, close: close, act: act) })
                case .video:
                    // Sideways a film stands above; its controls go below it. The page stays in reach
                    // while they are open, so they have a key of their own to be shut.
                    Floater(name: "video", forms: forms([.wide: CGSize(width: 680, height: 290), .stack: stack(370, 560), .dial: CGSize(width: 240, height: 240)]), room: room, flat: flat, home: flat || Phone.on ? .bottomTrailing : .topTrailing, fixed: Phone.on, close: close, content: { VideoDeck(tab: tab, form: $0) })
                }
            }
            .transition(.scale(scale: 0.8, anchor: Phone.on ? .bottom : panel == .shield ? .topLeading : flat && panel == .video ? .bottomTrailing : .topTrailing).combined(with: .opacity))
        }
    }

    /// The wide ones don't fit on an iPhone.
    private func forms(_ all: [Form: CGSize]) -> [Form: CGSize] { Phone.on ? all.filter { $0.key != .wide } : all }

    /// Where windows over the page may stand: below the bar, above an iPhone's row.
    private func room(_ size: CGSize, _ low: Double, _ alone: Bool) -> CGRect {
        let even = Theme.skin == .plain, sill = even ? PlainLayer.height(start: browser.start, lying: browser.lying) : Phone.height(browser.lying, low)
        let top: CGFloat = browser.bare || Phone.on ? 8 : even ? sill + 8 : 62, end: CGFloat = Phone.on && !browser.bare && !alone ? sill + 6 : 10
        return CGRect(x: 8, y: top, width: max(200, size.width - 16), height: max(200, size.height - top - end))
    }

    // MARK: The menu's doings

    private func act(_ a: MenuPanel.Act) {
        guard let tab = browser.tab else { return }
        withAnimation(.easeOut(duration: 0.2)) { panel = nil }
        switch a {
        case .mark: if let url = tab.url { let had = Memory.shared.marked(url); Memory.shared.mark(url, tab.title); browser.say(Notice(kind: .word, words: had ? "ブックマークから外しました" : "ブックマークに入れました")) }
        case .find: tab.web?.findInteraction?.presentFindNavigator(showingReplace: false)
        case .read:
            Task {
                let a = await tab.tool("read()") as? [String: Any]
                guard let body = a?["body"] as? String else { return browser.say(Notice(kind: .word, words: "このページは読みやすい形にできませんでした")) }
                article = Article(title: a?["title"] as? String ?? tab.title, by: a?["by"] as? String ?? "", site: tab.host, body: body, url: tab.url)
                page = .reader
            }
        case .translate:
            if tab.translated {
                tab.translated = false
                Task { await tab.tool("original()") }
            } else if translation == nil {
                translation = .init(source: nil, target: Locale.Language(identifier: "ja"))
            } else {
                translation?.invalidate()
            }
        case .dark:
            let now = Memory.shared.site(tab.site).dark ?? UserDefaults.standard.bool(forKey: "browser.dark")
            Memory.shared.change(tab.site) { $0.dark = !now }
            tab.set(tab.level)
        case .pick: tab.pick(true)
        case .rapid: withAnimation(.spring(duration: 0.4, bounce: 0.25)) { tab.tapping(tab.rapid == nil) }
        case .beside: browser.beside(nil)
        case .mobile:
            Memory.shared.change(tab.site) { $0.mobile = Phone.on ? ($0.mobile == false ? nil : false) : ($0.mobile == true ? nil : true) }
            tab.reload()
        case .bare: Tear.shared.alone()
        case .bed: Bed.shared.toggle()
        case .copy:
            let on = Memory.shared.site(tab.site).copy != true
            tab.unlock(on)
            browser.say(Notice(kind: .word, words: on ? "このサイトでは、どこでも選んでコピーできます" : "コピーの扱いを元に戻しました"))
        case .memo: Memo.shared.show(!Memo.shared.open)
        case .scan: browser.scanning = true
        case .band: browser.keepSet()
        case .library: page = .library
        case .marks: page = .marks
        case .visits: page = .visits
        case .loads: page = .loads
        case .settings: page = .settings
        case .signer: browser.signer = true
        }
    }

    /// On the iPad itself; the first time iPadOS asks to fetch the language.
    private func translate(_ session: TranslationSession) async {
        guard let tab = browser.tab, let got = await tab.tool("gather()") as? [String: Any], let texts = got["texts"] as? [String], !texts.isEmpty else { return }
        let from = (got["from"] as? NSNumber)?.intValue ?? 0
        browser.say(Notice(kind: .word, words: "翻訳しています"))
        do {
            try await session.prepareTranslation()
            for start in stride(from: 0, to: texts.count, by: 40) {
                let part = Array(texts[start..<min(start + 40, texts.count)])
                let done = try await session.translations(from: part.enumerated().map { .init(sourceText: $0.element, clientIdentifier: "\($0.offset)") })
                var out = part
                for d in done { if let i = d.clientIdentifier.flatMap(Int.init), out.indices.contains(i) { out[i] = d.targetText } }
                await tab.tool("put(from, list)", ["from": from + start, "list": out])
                tab.translated = true
            }
        } catch {
            browser.say(Notice(kind: .word, words: "翻訳できませんでした"))
        }
    }
}

struct Waiting: View {
    var tab: Tab
    var since: Date
    var body: some View {
        TimelineView(.periodic(from: since, by: 0.5)) { time in
            let gone = time.date.timeIntervalSince(since), shield = Shield.shared
            VStack(spacing: 18) {
                if !shield.ready, shield.problem == nil {
                    Text("広告を止める準備をしています。終わりしだい開きます").font(.headline)
                    LoadingCrack(progress: max(0.06, shield.progress), active: true).frame(maxWidth: 320)
                } else if gone > 8 {
                    Text("\(tab.host)から返事がまだありません").font(.headline)
                    Button("もう一度試す") { tab.waiting = .now; tab.reload() }.buttonStyle(GoldButton())
                }
            }
            .multilineTextAlignment(.center).padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(Theme.light)
    }
}

/// The page couldn't be opened.
struct Trouble: View {
    var text: String
    var again: () -> Void
    var body: some View {
        VStack(spacing: 22) {
            Emblem(size: 90)
            Text(text).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            Button("もう一度試す", action: again).buttonStyle(GoldButton())
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Backdrop(walled: true).ignoresSafeArea() }
    }
}

/// The site insists on ads. What can be done about it, in one tap.
struct WallBanner: View {
    var tab: Tab
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("このサイトは広告ブロックを見つけたようです").font(.headline)
                Spacer()
                Button("閉じる", systemImage: "xmark") { withAnimation { tab.wall = false } }.labelStyle(.iconOnly).foregroundStyle(Theme.quiet)
            }
            Text("確認の画面は消しました。まだ見られないときは、このサイトだけ弱められます。").font(.subheadline).foregroundStyle(Theme.quiet)
            HStack {
                Button("このサイトだけ弱める") { tab.set(.normal) }
                Button("このサイトではオフ") { tab.set(.off) }
            }
            .buttonStyle(StoneButton())
        }
        .padding(18)
        .frame(maxWidth: 560)
        .panel()
        .padding(14)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityIdentifier("wall")
    }
}

/// Choosing something on the page to hide for good.
struct PickBar: View {
    var tab: Tab
    var body: some View {
        HStack(spacing: 10) {
            Text(tab.picked ?? "消したい物をタップ").font(.subheadline.weight(.semibold)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Button("狭く", systemImage: "minus.magnifyingglass") { Task { await tab.tool("closer()") } }.disabled(tab.picked == nil)
            Button("広く", systemImage: "plus.magnifyingglass") { Task { await tab.tool("wider()") } }.disabled(tab.picked == nil)
            Button("消す") { Task { await tab.hidePicked() } }.buttonStyle(GoldButton()).disabled(tab.picked == nil)
            Button("終わる") { tab.pick(false) }.buttonStyle(StoneButton())
        }
        .labelStyle(.iconOnly)
        .buttonStyle(Key())
        .padding(14)
        .frame(maxWidth: 620)
        .panel()
        .padding(14)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

private struct Notices: View {
    @Environment(Browser.self) private var browser
    @State private var pull = 0.0

    var body: some View {
        VStack {
            Spacer()
            if let n = browser.notice {
                HStack(spacing: 14) {
                    Image(systemName: icon(n.kind)).font(.title3.weight(.bold)).foregroundStyle(Theme.goldFill)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(n)).font(.subheadline.weight(.semibold))
                        if !n.place.isEmpty { Text(n.place).font(.caption).foregroundStyle(Theme.quiet).lineLimit(1) }
                    }
                    if let undo = n.undo { Button("元に戻す") { browser.quiet(); undo() }.buttonStyle(StoneButton()).accessibilityIdentifier("undo") }
                    if n.kind != .word {
                        Spacer(minLength: 8)
                        Button("開く") { go(n, false) }.buttonStyle(StoneButton())
                        if n.kind == .move {
                            Button("いつも許可") { go(n, true) }.buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(Theme.quiet).frame(minHeight: 44)
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: n.kind == .word ? nil : 560)
                .panel()
                .padding(14)
                .offset(y: max(0, pull))
                .gesture(DragGesture().onChanged { pull = $0.translation.height }.onEnded { if $0.translation.height > 24 { browser.quiet() }; pull = 0 })
                .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
                .id(n.id)
                .accessibilityIdentifier("notice")
            }
        }
    }

    private func go(_ n: Notice, _ always: Bool) {
        browser.quiet()
        if let url = n.url { (browser.tabs.first { $0.id == n.tab } ?? browser.tab)?.go(url, always: always) }
    }

    private func icon(_ k: Notice.Kind) -> String {
        switch k { case .ad: "shield.fill"; case .move: "arrow.uturn.backward"; case .app: "app.badge"; case .word: "sparkle" }
    }
    private func title(_ n: Notice) -> String {
        switch n.kind {
        case .ad: "広告のページを止めました"
        case .move: "別のサイトへの移動を止めました"
        case .app: "ほかのアプリを開こうとしています"
        case .word: n.words
        }
    }
}

private struct Asking: View {
    @Environment(Browser.self) private var browser
    var question: Question
    @State private var text = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text(question.host).font(.footnote.weight(.semibold)).foregroundStyle(Theme.gold)
                ScrollView { Text(question.text).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 260).fixedSize(horizontal: false, vertical: true)
                if case .text(let first) = question.kind {
                    TextField("", text: $text).textFieldStyle(.roundedBorder).onAppear { text = first }
                }
                HStack {
                    Spacer()
                    if case .tell = question.kind {} else { Button("やめる") { browser.reply(nil) }.buttonStyle(StoneButton()) }
                    Button("OK") { browser.reply(text) }.buttonStyle(GoldButton())
                }
            }
            .padding(24)
            .frame(maxWidth: 440)
            .panel()
            .padding(24)
        }
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }
}

extension EnvironmentValues {
    /// Set where the signing screen stands over the browser.
    @Entry var closeSigner: (() -> Void)?
}
