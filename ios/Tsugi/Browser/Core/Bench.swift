#if targetEnvironment(simulator)
import Foundation
import Network
import WebKit

/// The made-up sites of shield/bench, run in the app itself. Launch with `-bench PORT` while
/// server.py listens there. A test outside does the taps, so that they are real ones.
@MainActor
enum Bench {
    static let port = UInt16(UserDefaults.standard.integer(forKey: "bench"))
    static var on: Bool { port != 0 }
    static var said: [String] = []
    /// Whether the mark for a drop is on the screen, whatever the browser thinks.
    static var mark = false
    private static let store = WKWebsiteDataStore.nonPersistent()

    static func adjust(_ c: WKWebViewConfiguration) {
        guard on else { return }
        store.proxyConfigurations = [ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: .init(rawValue: port)!))]
        c.websiteDataStore = store
        c.upgradeKnownHostsToHTTPS = false
        c.mediaTypesRequiringUserActionForPlayback = []
    }

    struct Case: Decodable {
        var kind, name, at: String
        var gone, flat, js, title: String?
        var wait, wait_after: Double?
        var tap, wall: Bool?
        var windows: Int?
    }

    private static func tell(_ what: String, _ text: String) async {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/bench/\(what)")!)
        r.httpMethod = "POST"
        r.httpBody = Data(text.utf8)
        _ = try? await URLSession.shared.data(for: r)
    }

    static func run(_ browser: Browser) async {
        guard on, let (data, _) = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/bench/cases")!),
              let cases = try? JSONDecoder().decode([Case].self, from: data) else { return }
        await tell("at", "\(cases.count) cases")
        await Shield.shared.prepare()
        for (i, c) in cases.enumerated() {
            let t = Tab(browser)
            browser.bench(t)
            said = []
            await tell("at", "\(i) \(c.at)")
            t.load(URL(string: "http://" + c.at + (c.at.contains("/") ? "" : "/"))!)
            for _ in 0..<60 { try? await Task.sleep(for: .milliseconds(100)); if t.web?.url != nil, t.web?.isLoading == false { break } }
            try? await Task.sleep(for: .seconds(c.wait ?? 0.8))
            if c.tap == true {
                let box = t.web?.convert(CGPoint(x: 300, y: 250), to: nil) ?? .zero
                await tell("tap", "\(i) \(box.x) \(box.y)")
                for _ in 0..<80 { try? await Task.sleep(for: .milliseconds(100)); if await tapped(i) { break } }
                try? await Task.sleep(for: .seconds(c.wait_after ?? 0.6))
            }
            // What must keep working may take its time: over https first, then without.
            if c.kind == "壊さないこと", let js = c.js {
                for _ in 0..<25 { if (try? await t.web?.evaluateJavaScript("!!(\(js))")) as? Bool == true { break }; try? await Task.sleep(for: .milliseconds(400)) }
            }
            var bad: [String] = []
            func check(_ js: String, _ what: String) async {
                let r = try? await t.web?.evaluateJavaScript("(()=>{try{return !!(\(js))}catch(e){return String(e)}})()")
                if r as? Bool != true { bad.append("\(what): \(r ?? "nothing")") }
            }
            if let s = c.gone { await check("!document.querySelector('\(s)')", "still there") }
            if let s = c.flat { await check("(e=>!e||e.getClientRects().length===0)(document.querySelector('\(s)'))", "still takes room") }
            if let js = c.js { await check(js, "check") }
            if let title = c.title, t.web?.title != title { bad.append("title \(t.web?.title ?? "")") }
            let windows = browser.tabs.count - 1
            if windows != c.windows ?? 0 { bad.append("\(windows) windows") }
            if t.wall != (c.wall ?? false) { bad.append("wall \(t.wall)") }
            if c.kind != "壊さないこと", t.web?.url?.host() == "casino-offer.com" { bad.append("went to the ad") }
            await tell("result", "\(bad.isEmpty ? "OK" : "NG")  \(c.kind)：\(c.name)" + (bad.isEmpty ? "" : "   <- \(bad.joined(separator: "; "))  said \(said)  tally \(t.tally)"))
        }
        await films(browser)
        for way in [2, 3, 5] { await shorts(browser, way) }
        await tell("result", "end")
    }

    /// A Short goes on while the line between the pages is moved, and when there are more pages or fewer.
    private static func shorts(_ browser: Browser, _ way: Int) async {
        let t = Tab(browser)
        browser.bench(t)
        // Its own site can only be had over https, so the made-up page is put there by the app itself.
        let there = URL(string: "https://www.youtube.com/shorts/s3?way=\(way)")!
        guard let (page, _) = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/reels-page")!) else { return }
        t.load(URL(string: "about:blank")!)
        try? await Task.sleep(for: .seconds(1))
        t.web?.loadSimulatedRequest(URLRequest(url: there), responseHTML: String(decoding: page, as: UTF8.self))
        for _ in 0..<24 { try? await Task.sleep(for: .milliseconds(250)); if (try? await t.web?.evaluateJavaScript("v.readyState")) as? Int ?? 0 > 2 { break } }
        _ = try? await t.web?.evaluateJavaScript("addEventListener('resize',()=>{window.sizes=(window.sizes||0)+1});0")
        try? await Task.sleep(for: .seconds(2))
        func look() async -> String { ((try? await t.web?.evaluateJavaScript("[location.pathname,sent,v.paused].join()")) as? String) ?? "nothing" }
        func at() async -> Double { ((try? await t.web?.evaluateJavaScript("v.currentTime")) as? NSNumber)?.doubleValue ?? -1 }
        func sizes() async -> Int { ((try? await t.web?.evaluateJavaScript("window.sizes||0")) as? NSNumber)?.intValue ?? -1 }
        let was = await look()
        browser.beside(URL(string: "http://ok-player.com/")!)
        try? await Task.sleep(for: .seconds(3))
        let split = await look(), before = await sizes(), from = await at()
        let w = t.stand?.window?.bounds.size ?? CGSize(width: 1180, height: 820)
        for i in 0..<20 {
            guard var p = browser.panes else { break }
            p.pull(.upright, to: CGPoint(x: w.width * (i % 2 == 0 ? 0.32 : 0.66), y: 300), in: w); browser.pull(p)
            try? await Task.sleep(for: .milliseconds(i < 12 ? 350 : 1100))
        }
        try? await Task.sleep(for: .seconds(2))
        let pulled = await look(), after = await sizes()
        browser.beside(URL(string: "http://ok-player.com/")!)
        try? await Task.sleep(for: .seconds(3))
        let three = await look()
        browser.alone(t)
        try? await Task.sleep(for: .seconds(3))
        let alone = await look(), to = await at()
        if was == "nothing" { await tell("result", "      \((try? await t.web?.evaluateJavaScript("location.href+' '+document.title+' '+document.body.innerText.slice(0,80)")) ?? "no page")") }
        await tell("result", "\(Set([was, split, pulled, three, alone]).count == 1 && was != "nothing" ? "OK" : "NG")  ショート：割合を20回、枠を増やして戻しても同じ1本（形\(way)） \(was) / \(split) / \(pulled) / \(three) / \(alone)、大きさは\(after - before)回、時間 \(from)→\(to)")
    }

    /// Speed and the small window, with a real film and its sound.
    private static func films(_ browser: Browser) async {
        let t = Tab(browser)
        browser.bench(t)
        t.load(URL(string: "http://ok-player.com/")!)
        for _ in 0..<60 { try? await Task.sleep(for: .milliseconds(250)); if (try? await t.web?.evaluateJavaScript("v.readyState")) as? Int ?? 0 > 2 { break } }
        _ = try? await t.web?.evaluateJavaScript("v.muted=false;v.play();0")
        try? await Task.sleep(for: .seconds(2))
        await tell("result", "\(t.playing?.playing == true ? "OK" : "NG")  動画：見つけて再生 \(String(describing: t.playing))")
        func now() async -> Double { ((try? await t.web?.evaluateJavaScript("v.currentTime")) as? NSNumber)?.doubleValue ?? -1 }
        for r in [0.5, 2, 3, 5] {
            await t.video("rate(\(r))")
            try? await Task.sleep(for: .milliseconds(700))
            let a = await now(), start = Date.now
            try? await Task.sleep(for: .seconds(2))
            let real = (await now() - a) / Date.now.timeIntervalSince(start)
            await tell("result", "\(abs(real - r) < r * 0.2 ? "OK" : "NG")  動画：\(r)倍速、実測 \(String(format: "%.2f", real))")
            _ = try? await t.web?.evaluateJavaScript("v.currentTime=1;0")
        }
        await t.video("rate(1)")
        let did = await t.video("small(true)")
        try? await Task.sleep(for: .seconds(3))
        await tell("result", "\(t.playing?.small == true ? "OK" : "NG")  動画：小窓で再生 \(String(describing: did)) \(String(describing: t.playing))")
        await t.video("small(false)")
        // WebKit's line to the net, cut and made anew: once gently, once whole.
        for way in 1...2 {
            let did = await Wire.anew(t.web!.configuration.websiteDataStore)
            let code = "try { return (await fetch('/stone?' + Math.random())).ok } catch { return false }"
            var came = false
            for _ in 0..<8 where !came { came = (try? await t.web?.callAsyncJavaScript(code, arguments: [:], in: nil, contentWorld: .page)) as? Bool ?? false; if !came { try? await Task.sleep(for: .seconds(1)) } }
            await tell("result", "\(did && came ? "OK" : "NG")  通信：つなぎ直しても使える（方法\(way)、頼めた \(did)、\(t.web!.configuration.websiteDataStore.responds(to: Wire.stop) ? "止められる" : "止められない")）")
        }
        // Nothing of Tsugi's is within a page's reach, in any frame.
        let seen = try? await t.web?.evaluateJavaScript("[typeof tsugiVideo, typeof tsugiTools, !!(window.webkit && webkit.messageHandlers && webkit.messageHandlers.tsugi)].join()")
        await tell("result", "\(seen as? String == "undefined,undefined,false" ? "OK" : "NG")  安全：ページからTsugiに触れられない \(seen ?? "")")
    }

    private static func tapped(_ i: Int) async -> Bool {
        guard let (data, _) = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/bench/tapped")!) else { return false }
        return Int(String(decoding: data, as: UTF8.self)) == i
    }
}

extension Browser {
    /// Only this tab, nothing else.
    func bench(_ t: Tab) {
        for old in tabs { old.drop() }
        replace(with: t)
    }
}
#endif

#if targetEnvironment(simulator)
extension Demo {
    /// `-demo browser -show NAME`: brings the browser into a state worth a picture.
    static func browse(_ browser: Browser, panel: @escaping (BrowserView.Panel) -> Void, page: @escaping (BrowserView.Page) -> Void) async {
        guard name == "browser", !Bench.on, let show = UserDefaults.standard.string(forKey: "show") else { return }
        func open(_ s: String) { browser.tab?.load(URL(string: s)!) }
        // Pictures show only pages of our own (shield/bench/server.py), nobody else's.
        let own = "http://127.0.0.1:8099", film = own + "/film", stone = own + "/stone", news = own + "/news", shop = own + "/shop"
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        func picture(_ name: String) {
            guard let w = browser.tab?.stand?.window ?? Tear.shared.window else { return }
            let f = UIGraphicsImageRendererFormat(); f.scale = 1
            try? UIGraphicsImageRenderer(size: w.bounds.size, format: f).pngData { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: false) }.write(to: URL(filePath: "/tmp/tsugi-shots/\(name).png"))
        }
        // What an earlier run switched on doesn't stay.
        for w in [Wish.side, Wish.sideOpen] where show != "rail" && show != "shelf" { UserDefaults.standard.removeObject(forKey: w) }
        switch show {
        case "page": open(stone)
        case "watch":
            // Opens what the test names and writes down ten times a second how things stand.
            Memo.shared.wipe()
            Stuck.watch()
            open(UserDefaults.standard.string(forKey: "open") ?? own + "/links")
            // More tabs behind the first.
            for p in (UserDefaults.standard.string(forKey: "more") ?? "").split(separator: ",") { await wait(0.3); browser.open(URL(string: own + "/" + p)!, behind: true) }
            let begun = Date.now
            var lines: [String] = []
            while begun > .now - 400 {
                await wait(0.1)
                guard let t = browser.tab else { continue }
                let page = (try? await t.web?.callAsyncJavaScript("const v=document.querySelector('video');return [v?.playbackRate??0,v&&!v.paused?1:0,document.fullscreenElement?1:0,window.turns??0].concat(window.n?.frames?['n',n.frames,Math.round(n.idle*10),n.worker,v?.playbackRate??0]:window.Game?.T?['n',Game.T,0,0]:[]).join(' ')", arguments: [:], in: nil, contentWorld: .page)) as? String ?? "- - - -"
                let chat = (try? await t.web?.callAsyncJavaScript("const h=document.querySelector('[data-tsugi-chat]')?.shadowRoot,b=h?.querySelector('.b'),f=h?.querySelector('iframe');let n=-1;try{n=f?.contentDocument?.querySelectorAll('yt-live-chat-text-message-renderer').length??-1}catch{};return b?[b.hidden?0:1,Math.round(b.offsetWidth),Math.round(b.offsetHeight),n].join(' '):''", arguments: [:], in: nil, contentWorld: .tsugi)) as? String ?? ""
                let song = (try? await t.web?.callAsyncJavaScript("const s=globalThis.tsugiSkip?.state(),v=tsugiVideo.film?.();return 'parts '+(s?.now?.parts.length??0)+' skip '+(s?.mode||'-')+' time '+Math.round(v?.currentTime??0)+' marks '+(s?.marked.parts.length??0)+' heard '+Math.round(s?.now?.long??0)+' '+(s?.now?.count??0)+' '+Math.round(v?.duration||0)+' films '+(s?.films??-1)", arguments: [:], in: nil, contentWorld: .tsugi)) as? String ?? ""
                let fill = (try? await t.web?.callAsyncJavaScript("return [/requestFullscreen/.test(Function.prototype.toString.call(Element.prototype.requestFullscreen||Object))?'theirs':'ours',document.fullscreenEnabled?1:0,window.erred||'-'].join(' ')", arguments: [:], in: nil, contentWorld: .page)) as? String ?? ""
                lines.append("\(Int(Date.now.timeIntervalSince(begun) * 10)) fill \(fill) \(t.stood) tabs \(browser.tabs.count) at \(t.url?.path() ?? "") hover \(browser.floated?.web?.url?.path() ?? "-") film \(page) grab \(Grab.shared.load == nil ? 0 : Grab.shared.carrying ? 2 : 1) memo \(Memo.shared.pieces.count) noisy \(t.noisy ? 1 : 0) panes \(browser.seen.count) \(song) under \(t.fingers) \(t.grip.map { $0.url?.path() ?? ($0.picture == nil ? "nothing" : "picture") } ?? "-") scroll \(Int(t.web?.scrollView.contentOffset.y ?? 0)) \(t.web?.scrollView.zoomScale ?? 0) inset \(Int(t.web?.scrollView.adjustedContentInset.top ?? 0)) \(Int(t.web?.scrollView.contentInset.top ?? 0)) \(Int((t.web as? PageView)?.lift ?? 0)) \(t.web?.scrollView.refreshControl?.isRefreshing == true ? 1 : 0) high \(Int(t.web?.scrollView.contentSize.height ?? 0)) \(Int(t.web?.bounds.height ?? 0)) ahead \(Songs.shared.stage) away \(browser.away ? 1 : 0) sheet \(browser.opened) still \(t.stand.map { Int(($0.convert(CGPoint.zero, to: nil).y - (t.web?.scrollView.contentOffset.y ?? 0)).rounded()) } ?? 0) skin \(Look.shared.skin.rawValue) chat \(chat) cover \(Int(browser.seen.compactMap { t in t.web.flatMap { w in t.stand.map { w.frame.height - $0.bounds.height } } }.min() ?? 0)) reach \(Int(browser.seen.map(\.reach).max() ?? 0)) inner \(t.inner ? 1 : 0) high \(Int(t.stand?.bounds.height ?? 0))")
                try? lines.suffix(900).joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/watch.txt", atomically: true, encoding: .utf8)
            }
        case "stuck":
            open(film); await wait(5)
            if let s = browser.tab?.web?.window?.windowScene { Floating.shared.pretend(s) }
        case "pair": open(stone); await wait(5); open(film)
        case "menu": open(stone); await wait(6); panel(.menu)
        case "shield": open(news); await wait(9); panel(.shield)
        case "tabs":
            open(stone); await wait(4)
            for s in [film, news, shop] { browser.open(URL(string: s)!); await wait(5) }
            await browser.tab?.snap()
            browser.overview = true
        case "film", "strip":
            open(film); await wait(3)
            if show == "film" { await browser.tab?.video("rate(2)"); await wait(1); panel(.video); return }
            browser.open(URL(string: stone)!); await wait(3)
            browser.open(URL(string: news)!); await wait(4)
            if let t = browser.tabs.dropFirst().first { browser.show(t) }
        case "trial":
            page(.settings); await wait(1)
            await Trial.shared.run()
            try? Trial.shared.steps.map { ($0.good ? "動いた：" : "動かない：") + $0.name + ($0.words.isEmpty ? "" : "、" + $0.words) }.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/trial.txt", atomically: true, encoding: .utf8)
        case "folders", "shelf":
            for w in [Wish.side, Wish.sideOpen] { UserDefaults.standard.set(show == "shelf", forKey: w) }
            open(film); await wait(3)
            for s in [stone, news, shop] { browser.open(URL(string: s)!); await wait(3) }
            if browser.tabs.count > 3 {
                browser.wrap(browser.tabs[1]); let f = browser.naming; browser.naming = nil
                if let f { browser.name(f, "動画素材"); browser.put(browser.tabs[2], in: f) }
                browser.wrap(browser.tabs[2]); let g = browser.naming; browser.naming = nil
                if let g { browser.name(g, "ニュース"); browser.dress(g, icon: "s:newspaper.fill", tint: 3) }
                browser.folder(); let h = browser.naming; browser.naming = nil
                if let h { browser.name(h, "ゲーム"); browser.dress(h, icon: "e:🎮", tint: nil); browser.pin(folder: h, true) }
            }
            // For the tests: where everything stands, and in what order.
            let begun = Date.now
            while begun > .now - 400 {
                func box(_ r: CGRect) -> String { "\(Int(r.midX)) \(Int(r.midY)) \(Int(r.width)) \(Int(r.height))" }
                let names = Dictionary(uniqueKeysWithValues: browser.tabs.sorted { $0.id.uuidString < $1.id.uuidString }.enumerated().map { ($1.id, "t\($0)") })
                var lines = browser.tabs.map { t in "\(names[t.id]!) \(browser.shelf.folder(browser.shelf.place[t.id])?.name ?? "-") \((browser.overview ? browser.cards[t.id] : browser.spots[t.id]).map(box) ?? "0 0 0 0")" }
                lines += browser.folds.map { "f \($0.value.node.folder?.name ?? "") \(box($0.value.at))" }
                lines += browser.reels.map { "reel \($0.key) \(box($0.value))" }
                lines.append("held \(Grab.shared.load == nil ? "-" : "yes") landing \(browser.landing == nil ? "-" : "yes") split \(browser.panes?.split == true ? "yes" : "-")")
                try? lines.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/spots.txt", atomically: true, encoding: .utf8)
                await wait(0.15)
            }
        case "rail":
            UserDefaults.standard.set(true, forKey: Wish.side)
            UserDefaults.standard.set(true, forKey: Wish.sideOpen)
            open(film); await wait(3)
            for s in [stone, news, shop] { browser.open(URL(string: s)!); await wait(4) }
            for t in browser.tabs.suffix(2) { browser.pin(t, true) }
            browser.show(browser.tabs[2])
        case "broad":
            // Laid out with all the room first, then beside another one.
            open(own + "/broad"); await wait(5)
            browser.beside(URL(string: stone)!); await wait(1)
        case "split", "split4":
            open(film); await wait(3)
            browser.beside(URL(string: stone)!); await wait(2)
            if show == "split4" {
                browser.beside(URL(string: news)!); await wait(1)
                browser.focus(browser.tabs[0]); browser.beside(nil); await wait(4)
            }
        case "bed": open(film); await wait(4); Bed.shared.start()
        case "panes", "skins":
            // What a finger sets going when it carries a tab over a page and lets go, step by step,
            // and then every page measured: as wide as its pane, whole, with words in their own size.
            var said: [String] = []
            func picture(_ name: String) {
                guard let w = browser.tab?.stand?.window else { return }
                let f = UIGraphicsImageRendererFormat(); f.scale = 1
                try? UIGraphicsImageRenderer(size: w.bounds.size, format: f).pngData { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: false) }.write(to: URL(filePath: "/tmp/tsugi-shots/panes-\(name).png"))
            }
            func measure(_ name: String, _ many: Int) async {
                await wait(5)
                // A slow Mac needs longer to draw them.
                for _ in 0..<10 where browser.seen.contains(where: { $0.loading }) { await wait(1) }
                for t in browser.seen where !t.empty {
                    for _ in 0..<8 { if (await t.tool("fit()") as? [String: Any])?["tight"] as? Bool != true { break }; await wait(1) }
                }
                if browser.landing != nil || browser.carrying { said.append("NG \(name): still carrying") }
                if Bench.mark { said.append("NG \(name): the mark is still on the screen") }
                if browser.seen.count != many { said.append("NG \(name): \(browser.seen.count) panes, not \(many)") }
                for t in browser.seen where !t.empty {
                    guard let web = t.web, let stand = t.stand else { said.append("NG \(name): no page"); continue }
                    let a = web.frame.size, b = stand.bounds.size
                    let m = await t.tool("fit()") as? [String: Any] ?? [:]
                    let have = (m["have"] as? NSNumber)?.doubleValue ?? 0, need = (m["need"] as? NSNumber)?.doubleValue ?? 0
                    let words = (try? await web.evaluateJavaScript("(e=>e?getComputedStyle(e).fontSize:'')(document.getElementById('small'))")) as? String ?? ""
                    let good = abs(a.width - b.width) < 1.5 && abs(a.height - b.height) < 1.5 && need <= have * 1.02 && m["tight"] as? Bool != true && (words.isEmpty || words == "11px") && web.scrollView.zoomScale > 0.99
                    said.append("\(good ? "OK" : "NG") \(name) \(t.title): pane \(Int(b.width)) page \(Int(a.width)) sheet \(Int(web.bounds.width)) need \(Int(need)) of \(Int(have)) tight \(m["tight"] ?? "-") words \(words) zoom \(web.scrollView.zoomScale)")
                }
                picture(name)
            }
            func drop(_ t: Tab, _ at: CGPoint, _ name: String) async {
                guard let on = browser.tab?.stand else { return }
                // The room for all panes, from the first one's upper left corner.
                let whole = on.window?.bounds.size ?? .zero, corner = on.convert(CGPoint.zero, to: nil)
                let size = CGSize(width: whole.width - (browser.panes?.split == true ? 0 : corner.x), height: whole.height - (browser.panes?.split == true ? 0 : corner.y))
                browser.carry(.tab(t.id)); browser.hover(CGPoint(x: size.width * at.x, y: size.height * at.y), in: size)
                await wait(1.2)
                if browser.landing == nil { said.append("NG \(name): no mark while carrying") }
                picture(name + "-carried")
                browser.land()
            }
            if show == "skins" {
                for skin in Skin.allCases {
                    Look.shared.wear(skin); await wait(2)
                    for t in browser.tabs.dropFirst() { browser.close(t) }
                    open(own + "/broad"); await wait(3)
                    let first = browser.tab
                    browser.open(URL(string: own + "/mast")!); await wait(3)
                    if let first { await drop(first, CGPoint(x: 0.93, y: 0.6), skin.rawValue) }
                    await measure(skin.rawValue, 2)
                }
                Look.shared.wear(.obsidian)
            } else { for side in [false, true] {
                UserDefaults.standard.set(side, forKey: Wish.side); UserDefaults.standard.set(side, forKey: Wish.sideOpen)
                let where_ = side ? "column" : "row"
                for t in browser.tabs.dropFirst() { browser.close(t) }
                open(own + "/broad"); await wait(4)
                let first = browser.tab
                browser.open(URL(string: own + "/mast")!); await wait(4)
                if let first { await drop(first, CGPoint(x: 0.93, y: 0.6), where_) }
                await measure(where_ + "-2", 2)
                if side { UserDefaults.standard.set(false, forKey: Wish.sideOpen); await measure(where_ + "-shut", 2) }
                if var p = browser.panes, let w = browser.tab?.stand?.window?.bounds.size { p.pull(.upright, to: CGPoint(x: w.width * 0.36, y: 300), in: w); browser.pull(p); await measure(where_ + "-pulled", 2) }
                browser.beside(URL(string: stone)!); await wait(3)
                browser.beside(URL(string: own + "/mast")!); await measure(where_ + "-4", 4)
                if let t = browser.seen.first { browser.alone(t); await measure(where_ + "-alone", 1) }
            } }
            for w in [Wish.side, Wish.sideOpen] { UserDefaults.standard.removeObject(forKey: w) }
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/panes.txt", atomically: true, encoding: .utf8)
        case "mend":
            // What moves is caught from within, picture by picture: from outside it is over before the
            // first one. In each look: one page with a head of its own, two beside each other, the bar
            // coming apart and back; then every way three can stand, and the panels at their smallest.
            var said: [String] = []
            func snap(_ part: CGRect? = nil) -> UIImage? {
                guard let w = Tear.shared.window ?? browser.tab?.stand?.window else { return nil }
                let r = part ?? w.bounds, f = UIGraphicsImageRendererFormat(); f.scale = 1
                return UIGraphicsImageRenderer(size: r.size, format: f).image { _ in w.drawHierarchy(in: w.bounds.offsetBy(dx: -r.minX, dy: -r.minY), afterScreenUpdates: false) }
            }
            /// One sheet with all of them, one below the other.
            func sheet(_ name: String, _ all: [UIImage?]) {
                let all = all.compactMap(\.self), wide = all.map(\.size.width).max() ?? 1, f = UIGraphicsImageRendererFormat(); f.scale = 1
                let high = all.reduce(0) { $0 + $1.size.height + 4 }
                try? UIGraphicsImageRenderer(size: CGSize(width: wide, height: max(1, high)), format: f).pngData { c in
                    UIColor.magenta.setFill(); c.fill(CGRect(x: 0, y: 0, width: wide, height: high))
                    var y = 0.0
                    for i in all { i.draw(at: CGPoint(x: 0, y: y)); y += i.size.height + 4 }
                }.write(to: URL(filePath: "/tmp/tsugi-shots/mend-\(name).png"))
            }
            func tell(_ s: String) { said.append(s); try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/mend-so-far.txt", atomically: true, encoding: .utf8) }
            func ready() async { await wait(2.5); for _ in 0..<10 where browser.seen.contains(where: { $0.loading }) { await wait(1) }; await wait(1) }
            func top(_ n: Double) -> CGRect { CGRect(x: 0, y: 0, width: Tear.shared.window?.bounds.width ?? 1180, height: n) }
            func colour(_ name: String) {
                for t in browser.seen { tell("\(name) \(t.title): \(t.roof.map { "\($0)" } ?? "none")") }
            }
            for skin in Skin.allCases {
                Look.shared.wear(skin); await wait(1.5)
                for t in browser.tabs.dropFirst() { browser.close(t) }
                open(own + "/head"); await ready()
                browser.tab?.web?.scrollView.setContentOffset(CGPoint(x: 0, y: 300), animated: false); await wait(2.5)
                var one = [snap(top(260))]
                colour(skin.rawValue)
                tell("\(skin.rawValue) \((try? await browser.tab?.web?.evaluateJavaScript("[innerHeight,scrollY,document.querySelector('header').getBoundingClientRect().top,document.elementFromPoint(innerWidth/2,2)?.tagName].join()")) ?? "none")")
                browser.beside(URL(string: shop)!); await ready(); await wait(2)
                one.append(snap(top(260))); colour(skin.rawValue + "-2")
                if let t = browser.seen.first { browser.alone(t); await wait(2) }
                sheet("top-" + skin.rawValue, one)
                // Coming apart under two fingers, let go of, away, and called back.
                let tear = Tear.shared
                var steps: [UIImage?] = []
                tear.begin()
                for d in [2.0, 24, 90, 260] { tear.pull(d); await wait(0.12); steps.append(snap(top(130))) }
                tear.release(0)
                for _ in 0..<5 { await wait(0.1); steps.append(snap(top(130))) }
                await wait(1.2); steps.append(snap(top(130)))
                tell("\(browser.bare && !tear.on ? "OK" : "NG") \(skin.rawValue): the bar is away")
                if tear.call() {
                    for d in [40.0, 200, 420] { tear.come(d); await wait(0.15); steps.append(snap(top(130))) }
                    tear.settle(true)
                    for _ in 0..<3 { await wait(0.1); steps.append(snap(top(130))) }
                    await wait(0.8); steps.append(snap(top(130)))
                } else { tell("NG \(skin.rawValue): it can't be called back") }
                tell("\(!browser.bare && !tear.on ? "OK" : "NG") \(skin.rawValue): the bar is back")
                sheet("tear-" + skin.rawValue, steps)
            }
            Look.shared.wear(.liquid); await wait(1)
            // Three: beside each other on the right, on the left, and the line pulled.
            for (n, second) in [true, false].enumerated() {
                for t in browser.tabs.dropFirst() { browser.close(t) }
                open(own + "/head"); await ready()
                browser.beside(URL(string: news)!); await ready()
                if second { browser.focus(browser.seen[0]) }
                browser.beside(URL(string: shop)!); await ready()
                func check(_ name: String) async {
                    await wait(3)
                    for t in browser.seen { if let web = t.web, let s = t.stand {
                        let good = abs(web.frame.width - s.bounds.width) < 1.5 && abs(web.frame.height - s.bounds.height) < 1.5 && s.window != nil
                        let broken = ((try? await web.evaluateJavaScript("[...document.images].filter(i=>i.complete&&!i.naturalWidth).length")) as? NSNumber)?.intValue ?? -1
                        tell("\(good && broken == 0 && browser.seen.count == 3 ? "OK" : "NG") \(name) \(t.title): pane \(s.bounds.size) page \(web.frame.size) broken \(broken) of \(browser.seen.count)")
                    } }
                }
                await check("three-\(n)")
                sheet("three-\(n)", [snap()])
                if var p = browser.panes, let w = Tear.shared.window?.bounds.size {
                    for x in [0.35, 0.62, 0.45] { p.pull(.upright, to: CGPoint(x: w.width * x, y: 300), in: w); browser.pull(p); await wait(0.4) }
                    await check("three-\(n)-pulled")
                    sheet("three-\(n)-pulled", [snap()])
                }
            }
            if let t = browser.seen.first { browser.alone(t) }
            open(film); await ready()
            for small in [false, true] {
                for (p, name) in [(BrowserView.Panel.menu, "menu"), (.shield, "shield"), (.video, "video")] {
                    if small { Seat(form: p == .video ? .dial : .small, scale: p == .video ? 0.85 : 1).save(name, true) } else { UserDefaults.standard.removeObject(forKey: Seat.key(name, true)) }
                    panel(p); await wait(2); sheet((small ? "small-" : "panel-") + name, [snap()])
                }
            }
            for name in ["menu", "shield", "video"] { UserDefaults.standard.removeObject(forKey: Seat.key(name, true)) }
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/mend.txt", atomically: true, encoding: .utf8)
        case "real":
            // YouTube itself, without an account: only numbers are written down, nothing of what it shows.
            var said: [String] = []
            func tell(_ s: String) { said.append(s); try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/real-so-far.txt", atomically: true, encoding: .utf8) }
            func ask(_ js: String, _ world: WKContentWorld = .page) async -> String {
                do { return "\(try await browser.tab?.web?.callAsyncJavaScript("try{return JSON.stringify(await(async()=>{\(js)})())}catch(e){return 'error '+e}", arguments: [:], in: nil, contentWorld: world) ?? "none")" } catch { return "failed \((error as NSError).code)" }
            }
            func go(_ s: String, _ seconds: Double) async { open(s); await wait(4); for _ in 0..<20 where browser.tab?.loading == true { await wait(1) }; await wait(seconds) }
            let tools = "const D=document,Q=s=>D.querySelector(s),R=s=>{const e=typeof s==='string'?Q(s):s;if(!e)return null;const r=e.getBoundingClientRect();return [r.left,r.top,r.right,r.bottom].map(Math.round)},H=D.documentElement;"
            // Shorts first, in three ways: as always, without the shield, without YouTube's new clothes.
            for way in ["as always", "no shield", "no clothes"] {
                if way == "no shield" { Memory.shared.change("youtube.com") { $0.level = .off } }
                if way == "no clothes" { UserDefaults.standard.set(false, forKey: Wish.tube) }
                for t in browser.tabs.dropFirst() { browser.close(t) }
                browser.open(URL(string: "https://www.youtube.com/shorts")!)
                for _ in 0..<14 { await wait(2); if await ask("return !!document.querySelector('ytd-shorts video')") == "true" { break } }
                tell("shorts \(way) " + (await ask("const D=document;let raw='';try{raw=await(await fetch(location.href)).text()}catch(e){raw='fetch '+e}const js=performance.getEntriesByType('resource').filter(e=>e.initiatorType==='script');return {at:location.pathname,state:D.readyState,here:D.documentElement.outerHTML.length,app:!!D.querySelector('ytd-app'),raw:raw.length,rawApp:raw.includes('<ytd-app'),rawEnd:raw.trimEnd().endsWith('</html>'),status:performance.getEntriesByType('navigation')[0]?.responseStatus,scripts:js.map(e=>[e.name.split('/').pop().slice(0,24),Math.round(e.duration),e.decodedBodySize]).slice(0,14),video:D.querySelectorAll('video').length,masthead:!!D.querySelector('ytd-masthead'),shorts:!!D.querySelector('ytd-shorts'),reels:D.querySelectorAll('ytd-reel-video-renderer').length,tags:[...new Set([...D.querySelectorAll('ytd-shorts *')].map(e=>e.localName).filter(n=>n.includes('-')))].slice(0,40)}")))
                Memory.shared.change("youtube.com") { $0.level = nil }
                UserDefaults.standard.removeObject(forKey: Wish.tube)
            }
            // How the page is built: names of its parts, where the large ones stand, and what YouTube
            // itself says about whether the film may be played.
            let built = tools + "const n={};for(const e of D.querySelectorAll('*'))if(e.localName.includes('-'))n[e.localName]=(n[e.localName]||0)+1;const big=[];for(const e of D.querySelectorAll('body *')){const r=e.getBoundingClientRect();if(r.width*r.height>innerWidth*innerHeight*.12&&r.top<innerHeight&&r.bottom>0&&big.length<46)big.push(e.localName+(e.id?'#'+e.id:'')+(typeof e.className==='string'&&e.className?'.'+e.className.trim().split(/\\s+/).slice(0,2).join('.'):'')+' '+[r.left,r.top,r.right,r.bottom].map(Math.round))}const p=window.ytInitialPlayerResponse?.playabilityStatus;return {at:location.pathname,ready:D.readyState,letters:D.body.innerText.length,play:p?.status,why:(p?.reason||'').slice(0,60),error:[...D.querySelectorAll('#error-screen,ytd-player-error-message-renderer,yt-player-error-message-renderer')].map(e=>e.localName+' '+e.offsetHeight),videos:[...D.querySelectorAll('video')].map(v=>[R(v),v.readyState,v.paused,Math.round(v.currentTime)]),tags:Object.entries(n).sort((a,b)=>b[1]-a[1]).slice(0,60).map(x=>x.join(' ')).join(', '),big}"
            await go("https://www.youtube.com/results?search_query=nature", 6)
            tell("list " + (await ask(tools + "return {at:location.pathname,size:[innerWidth,innerHeight],row:H.getAttribute('data-tsugi-row'),one:H.hasAttribute('data-tsugi-onerow'),head:R('ytd-masthead'),center:Q('ytd-masthead #center')&&getComputedStyle(Q('ytd-masthead #center')).display,chips:D.querySelectorAll('yt-chip-cloud-chip-renderer').length,cloud:R('[data-tsugi-chips]'),find:!!Q('.tsugi-find'),first:R('ytd-video-renderer'),films:D.querySelectorAll('ytd-video-renderer a[href*=\"/watch\"]').length,text:D.body.innerText.length}")))
            let way = await ask(tools + "const a=[...D.querySelectorAll('ytd-video-renderer a#thumbnail,ytd-video-renderer a[href*=\"/watch\"]')].find(a=>a.href);return a?new URL(a.href).searchParams.get('v'):''")
            let id = way.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if id.wholeMatch(of: #/[\w-]{11}/#) != nil {
                await go("https://www.youtube.com/watch?v=" + id, 8)
                let film = tools + "const v=Q('#movie_player video');return {film:H.getAttribute('data-tsugi-film'),head:Q('ytd-masthead')&&getComputedStyle(Q('ytd-masthead')).display,size:[innerWidth,innerHeight],player:R('#movie_player'),title:R('ytd-watch-metadata h1'),right:R('#secondary'),door:!!Q('.tsugi-door'),time:v&&v.currentTime,ready:v&&v.readyState,paused:v&&v.paused,ad:!!Q('.ad-showing')}"
                for _ in 0..<12 { if await ask("return !!document.querySelector('#movie_player video')") == "true" { break }; await wait(2) }
                tell("film built " + (await ask(built)))
                tell("film " + (await ask(film))); await wait(4); tell("film again " + (await ask(film)))
                _ = await ask("tsugiTalk('talk')", .tsugi); await wait(9)
                tell("talk " + (await ask(tools + "const s=Q('#secondary')?.getBoundingClientRect(),t=[...D.querySelectorAll('ytd-comment-thread-renderer')],seen=s?[.15,.4,.7,.9].map(k=>!!D.elementFromPoint(s.left+s.width/2,s.top+(innerHeight-s.top)*k)?.closest('ytd-comments')):[];return {open:Q('[data-tsugi-talk]')?.getAttribute('data-tsugi-talk'),threads:t.length,box:R('ytd-comments'),first:R(t[0]),seen,right:R('#secondary'),player:R('#movie_player')}")))
                _ = await ask("tsugiTalk('about')", .tsugi); await wait(2)
                tell("about " + (await ask(tools + "const s=Q('#secondary')?.getBoundingClientRect();return {box:R('[data-tsugi-talk=open]'),name:Q('[data-tsugi-talk=open]')?.id,letters:Q('[data-tsugi-talk=open]')?.innerText.length,seen:s?[.1,.2].map(k=>!!D.elementFromPoint(s.left+s.width/2,s.top+(innerHeight-s.top)*k)?.closest('#description')):[]}")))
            } else { tell("film: none in the list") }
            await go("https://www.youtube.com/shorts", 6)
            for _ in 0..<12 { if await ask("return !!document.querySelector('ytd-shorts video,ytm-shorts-player video,#shorts-player video')") == "true" { break }; await wait(2) }
            tell("short built " + (await ask(built)))
            let short = tools + "const all=[...D.querySelectorAll('ytd-shorts ytd-reel-video-renderer,ytd-shorts ytd-reel-video-renderer-cow,ytd-shorts .reel-video-in-sequence-new')].map(e=>[Math.round(e.getBoundingClientRect().top),Math.round(e.getBoundingClientRect().height)]).slice(0,5),v=[...D.querySelectorAll('ytd-shorts video')].find(v=>v.offsetHeight>100),b=Q('ytd-shorts #actions,ytd-shorts reel-action-bar-view-model');return {at:location.pathname,film:H.getAttribute('data-tsugi-film'),head:Q('ytd-masthead')&&getComputedStyle(Q('ytd-masthead')).display,size:[innerWidth,innerHeight],all,video:v&&R(v),time:v&&v.currentTime,paused:v&&v.paused,back:!!Q('.tsugi-back'),buttons:b&&R(b),meta:R([...D.querySelectorAll('ytd-shorts yt-reel-metapanel-view-model')].find(e=>e.offsetHeight>10)),zoom:H.style.getPropertyValue('--tsugi-zoom'),scale:Q('ytd-shorts')?.style.scale}"
            tell("short " + (await ask(short)))
            browser.beside(URL(string: stone)!); await wait(4)
            if let t = browser.tabs.first(where: { $0.host.contains("youtube") }) { browser.focus(t) }
            tell("short, two " + (await ask(short)))
            let w = Tear.shared.window?.bounds.size ?? CGSize(width: 1180, height: 820)
            for i in 0..<14 { if var p = browser.panes { p.pull(.upright, to: CGPoint(x: w.width * (i % 2 == 0 ? 0.33 : 0.64), y: 300), in: w); browser.pull(p) }; await wait(i < 8 ? 0.4 : 1.2) }
            await wait(2); tell("short, pulled " + (await ask(short)))
            for x in [0.3, 0.4, 0.5] { if var p = browser.panes { p.pull(.upright, to: CGPoint(x: w.width * x, y: 300), in: w); browser.pull(p) }; await wait(3); tell("short at \(x) " + (await ask(short))) }
            if let t = browser.tab { browser.alone(t) }; await wait(3); tell("short, alone " + (await ask(short)))
            // Without the shield: is a film missing because of it?
            if id.count == 11 {
                Memory.shared.change("youtube.com") { $0.level = .off }
                await go("https://www.youtube.com/watch?v=" + id, 12); tell("film, no shield " + (await ask(built)))
                Memory.shared.change("youtube.com") { $0.level = nil }
            }
            // Three at once, as they stood when pictures were missing.
            await go("https://www.google.com/search?q=mountain", 3)
            browser.beside(URL(string: "https://en.wikipedia.org/wiki/Mountain")!); await wait(5)
            browser.beside(URL(string: "https://www.youtube.com/results?search_query=mountain")!); await wait(12)
            for t in browser.seen {
                let got = try? await t.web?.evaluateJavaScript("(()=>{const a=[...document.images].filter(i=>i.getBoundingClientRect().top<innerHeight&&i.offsetWidth>4);return JSON.stringify([location.hostname,innerWidth,document.documentElement.scrollWidth,a.length,a.filter(i=>i.currentSrc&&i.complete&&!i.naturalWidth).length,document.body.innerText.length])})()")
                // Those without a picture: where from, how large, and whether they come when asked for anew.
                if let web = t.web, let bad = try? await web.callAsyncJavaScript("const a=[...document.images].filter(i=>i.getBoundingClientRect().top<innerHeight&&i.offsetWidth>4&&i.currentSrc&&i.complete&&!i.naturalWidth).slice(0,4),out=[];for(const i of a){const n=new Image();const r=await new Promise(f=>{n.onload=()=>f('loads '+n.naturalWidth);n.onerror=()=>f('fails');setTimeout(()=>f('late'),4000);n.src=i.currentSrc});let u;try{u=new URL(i.currentSrc)}catch{}out.push([u?.protocol,u?.host,u?.protocol==='data:'?i.currentSrc.slice(0,22):'',i.offsetWidth,i.offsetHeight,getComputedStyle(i).visibility,getComputedStyle(i).opacity,r].join(' '))}return out.join(' | ')", arguments: [:], in: nil, contentWorld: .page) { tell("without a picture: \(bad)") }
                tell("three \(got ?? "no answer") pane \(t.stand?.bounds.size ?? .zero) roof \(t.roof.map { "\($0.color.shine) \($0.bright) \($0.solid)" } ?? "none")")
            }
            tell("OK notes " + Diary.shared.text.replacingOccurrences(of: "\n", with: " / "))
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/real.txt", atomically: true, encoding: .utf8)
        case "late":
            // A page as wide as a desktop's at first, and then one that fits: shown at its full size in the end?
            var said: [String] = []
            open(own + "/late"); await wait(1.5); browser.beside(URL(string: stone)!)
            let mine = browser.tabs[0], size = Tear.shared.window?.bounds.size ?? CGSize(width: 1180, height: 820)
            func note(_ name: String) async -> Bool {
                guard let w = mine.web else { return false }
                let wide = (try? await w.evaluateJavaScript("document.documentElement.clientWidth")) as? Double ?? 0, s = w.scrollView
                said.append("\(name) pane \(Int(mine.stand?.bounds.width ?? 0)) sheet \(Int(w.bounds.width)) zoom \(String(format: "%.2f", s.zoomScale)) content \(Int(s.contentSize.width)) page \(Int(wide))")
                return s.zoomScale > 0.98 && abs(wide - Double(w.bounds.width)) < 3
            }
            if var p = browser.panes { p.pull(.upright, to: CGPoint(x: size.width * 0.36, y: 300), in: size); browser.pull(p) }
            for i in 0..<14 { await wait(1); _ = await note("\(i)") }
            for x in [0.62, 0.25, 0.4] {
                if var p = browser.panes { p.pull(.upright, to: CGPoint(x: size.width * x, y: 300), in: size); browser.pull(p) }
                await wait(3.5); let good = await note("at \(Int(x * 100))%"); said[said.count - 1] = (good ? "OK " : "NG ") + said[said.count - 1]
            }
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/late.txt", atomically: true, encoding: .utf8)
        case "narrow":
            // Real YouTube in a narrow pane, second by second: its sheet, its magnification and what is too wide.
            var said: [String] = []
            for (name, address) in [("list", "https://www.youtube.com/results?search_query=nature"), ("film", "https://www.youtube.com/watch?v=aqz-KE-bpKQ")] {
                for t in browser.tabs.dropFirst() { browser.close(t) }
                open(address); await wait(9)
                browser.beside(URL(string: stone)!); await wait(3)
                let mine = browser.tabs[0], size = Tear.shared.window?.bounds.size ?? CGSize(width: 1180, height: 820)
                for x in [0.25, 0.36, 0.62, 0.36] {
                    if var p = browser.panes { p.pull(.upright, to: CGPoint(x: size.width * x, y: 300), in: size); browser.pull(p) }
                    for i in 0..<7 {
                        await wait(i < 4 ? 0.7 : 1.6)
                        guard let w = mine.web else { continue }
                        let js = "(()=>{const h=document.documentElement,c=h.clientWidth,o=[];for(const e of document.querySelectorAll('body *')){const r=e.getBoundingClientRect();if(r.right>c+3&&r.width>8&&r.left<c)o.push([Math.round(r.right),e.tagName.toLowerCase()+(e.id?'#'+e.id:'')])}o.sort((a,b)=>b[0]-a[0]);return [innerWidth,c,h.scrollWidth,document.body.scrollWidth,o.length,o.slice(0,4).map(x=>x.join(' ')).join(', ')].join(' | ')})()"
                        let got = (try? await w.evaluateJavaScript(js)) as? String ?? "no answer", s = w.scrollView
                        said.append("\(name) \(Int(x * 100))% \(i) pane \(Int(mine.stand?.bounds.width ?? 0)) sheet \(Int(w.bounds.width)) zoom \(String(format: "%.2f", s.zoomScale)) least \(String(format: "%.2f", s.minimumZoomScale)) content \(Int(s.contentSize.width)) page \(got)")
                        try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/narrow-so-far.txt", atomically: true, encoding: .utf8)
                    }
                }
            }
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/narrow.txt", atomically: true, encoding: .utf8)
        case "ratio":
            // Two, three and four pages at ten widths each: does every page fit its pane? Numbers only.
            var said: [String] = []
            func tell(_ s: String) { said.append(s); try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/ratio-so-far.txt", atomically: true, encoding: .utf8) }
            let size = Tear.shared.window?.bounds.size ?? CGSize(width: 1180, height: 820)
            // What stands past the right border, but for what lies in a row that can be pushed along.
            let over = "(()=>{let n=0,far=0,who='';for(const e of document.querySelectorAll('button,a,img,video,h1,h2,h3,input,p')){const r=e.getBoundingClientRect();if(r.width<8||r.height<8||r.bottom<0||r.top>innerHeight||r.right<=innerWidth+3||r.left>=innerWidth-2)continue;let p=e.parentElement,ok=false;for(;p&&p!==document.body;p=p.parentElement){const s=getComputedStyle(p),b=p.getBoundingClientRect();if(s.overflowX!=='visible'&&b.right<=innerWidth+3||s.visibility==='hidden'||+s.opacity===0){ok=true;break}}if(ok)continue;n++;if(r.right>far){far=r.right;who=e.localName+'.'+String(e.className).slice(0,30)}}const v=document.querySelector('#movie_player video')?.getBoundingClientRect();return [innerWidth,document.documentElement.scrollWidth,n,Math.round(far-innerWidth),who,v?[v.left,v.top,v.right,v.bottom].map(Math.round).join('/')+' of '+innerHeight:''].join(' ')})()"
            var film = "https://www.youtube.com/watch?v=aqz-KE-bpKQ"
            _ = film.count
            for (name, address) in [("youtube", "https://www.youtube.com/results?search_query=nature"), ("film", film), ("short", "https://www.youtube.com/shorts"), ("google", "https://www.google.com/search?q=mountain"), ("wikipedia", "https://ja.wikipedia.org/wiki/%E5%B1%B1"), ("pixiv", "https://www.pixiv.net/"), ("x", "https://x.com/explore")] {
                for t in browser.tabs.dropFirst() { browser.close(t) }
                open(address); await wait(9)
                browser.beside(URL(string: stone)!); await wait(3)
                let mine = browser.tabs[0]
                func look(_ at: String) async {
                    let got = (try? await mine.web?.evaluateJavaScript(over)) as? String ?? "no answer", b = mine.stand?.bounds.size ?? .zero
                    let n = got.split(separator: " "), wide = n.count > 2 ? (Double(n[1]) ?? 0) / max(1, Double(n[0]) ?? 1) : 9
                    tell("\(b.width >= 319 && b.height >= 200 && wide < 1.02 && n.count > 2 && n[2] == "0" ? "OK" : "??") \(name) \(at) pane \(Int(b.width))x\(Int(b.height)) page \(got)")
                }
                for i in 0..<(name == "youtube" || name == "film" ? 10 : 5) {
                    let x = 0.18 + Double(i) * 0.64 / (name == "youtube" || name == "film" ? 9 : 4)
                    if var p = browser.panes { p.pull(.upright, to: CGPoint(x: size.width * x, y: 300), in: size); browser.pull(p) }
                    await wait(2.6); await look("two \(Int(x * 100))%")
                }
                if name != "youtube", name != "film" { continue }
                browser.focus(mine); browser.beside(URL(string: stone)!); await wait(3)
                for x in [0.3, 0.5, 0.7] { if var p = browser.panes { p.pull(.level(p.columns.firstIndex { $0.tabs.count == 2 } ?? 0), to: CGPoint(x: 100, y: size.height * x), in: size); browser.pull(p) }; await wait(2.4); await look("three \(Int(x * 100))%") }
                browser.focus(browser.tabs[1]); browser.beside(URL(string: stone)!); await wait(3)
                for x in [0.3, 0.7] { if var p = browser.panes { p.pull(.upright, to: CGPoint(x: size.width * x, y: 300), in: size); browser.pull(p) }; await wait(2.4); await look("four \(Int(x * 100))%") }
            }
            film = ""
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/ratio.txt", atomically: true, encoding: .utf8)
        case "awake":
            // Films on pages nobody sees: how many run, and does looking at all tabs start any?
            for _ in 0..<4 { browser.open(URL(string: film)!); await wait(4); _ = try? await browser.tab?.web?.evaluateJavaScript("(()=>{const v=document.querySelector('video');v.loop=true;v.muted=false;v.play();return 0})()"); await wait(2) }
            func count(_ name: String) async -> String {
                var on = 0, plays = 0, signs = 0
                for t in browser.tabs where t.web != nil { on += 1; if (try? await t.web?.evaluateJavaScript("[...document.querySelectorAll('video')].some(v=>!v.paused)")) as? Bool == true { plays += 1 }; if t.playing?.playing == true { signs += 1 } }
                return "\(name): \(browser.tabs.count) tabs, \(on) awake, \(plays) really playing, \(signs) with a sign, \(browser.seen.count) on screen"
            }
            var said = [await count("one page seen")]
            said.append("pictures " + browser.tabs.map { t in t.picture.map { "\(Int($0.size.width))x\(Int($0.size.height)) shine \(Int((UIColor(mean: $0)?.shine ?? -1) * 100))" } ?? "none" }.joined(separator: ", "))
            browser.overview = true; await wait(3); said.append(await count("all tabs")); browser.overview = false; await wait(2); said.append(await count("back"))
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/awake.txt", atomically: true, encoding: .utf8)
        case "glass":
            // The test pulls the page up by itself and measures the bar on the screen's picture.
            open("https://www.youtube.com/results?search_query=nature")
        case "glassfilm":
            open("https://www.youtube.com/watch?v=aqz-KE-bpKQ")
        case "phone":
            open(stone); await wait(4); browser.open(URL(string: news)!)
        case "phonefilm": open(film)
        case "phonetabs":
            open(stone); await wait(3)
            for s in [news, shop, film] { browser.open(URL(string: s)!); await wait(3) }
            for t in browser.tabs { browser.show(t); await wait(4); await t.snap() }
            browser.overview = true
            try? browser.tabs.map { t in t.title + " " + (t.picture.map { "\(Int($0.size.width))x\(Int($0.size.height)) shine \(Int((UIColor(mean: $0)?.shine ?? -1) * 100))" } ?? "none") }.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/phonetabs.txt", atomically: true, encoding: .utf8)
        case "probe": await Probe.run(browser, UserDefaults.standard.string(forKey: "probe") ?? "")
        case "phonesplit": open(film); await wait(3); browser.beside(URL(string: stone)!)
        case "tele":
            // A page built like YouTube's for telephones, put where YouTube's is, with a film of our own.
            guard let (page, _) = try? await URLSession.shared.data(from: URL(string: own + "/tele-page")!) else { return }
            open("about:blank"); await wait(1)
            browser.tab?.web?.loadSimulatedRequest(URLRequest(url: URL(string: "https://m.youtube.com/tele")!), responseHTML: String(decoding: page, as: UTF8.self).replacingOccurrences(of: "'/v.mp4?'", with: "'\(own)/v.mp4?'"))
            await wait(3)
            for k in 0..<600 {
                let js = "const b=document.getElementById('player-container-id'),r=b.getBoundingClientRect(),v=b.querySelector('video'),a=document.querySelector('.tsugi-away');return [location.pathname+location.search,...[r.left,r.top,r.width,r.height].map(Math.round),v.paused?'still':'plays',v.currentTime.toFixed(1),document.getElementById('player-control-overlay').className||'-',a?(a.hasAttribute('off')?'off':'on'):'none',stops,loads.length,full,v.readyState,v.videoWidth].join(' ')"
                let got = (try? await browser.tab?.web?.callAsyncJavaScript(js, arguments: [:], in: nil, contentWorld: .page)) as? String ?? "none"
                let t = browser.tab, w = t?.web as? PageView
                let why = (try? await browser.tab?.web?.callAsyncJavaScript("return String(globalThis.tsugiWhy??'-')", arguments: [:], in: nil, contentWorld: .tsugi)) as? String ?? "none"
                try? "\(k) \(got) | film \(w?.film.map { "\(Int($0.at.minY)) \(Int($0.at.width))" } ?? "-") playing \(t?.playing.map { "\($0.playing) \($0.big)" } ?? "-") stand \(Cinema.shared.stand) turned \(PhoneFilm.shared.tab != nil) why \(why) said \(Cinema.shared.said)".write(toFile: "/tmp/tsugi-shots/tele.txt", atomically: true, encoding: .utf8)
                await wait(0.3)
            }
        case "short":
            UserDefaults.standard.removeObject(forKey: Wish.onward)
            // Shorts of our own where YouTube's are, each sixteen seconds long.
            guard let (page, _) = try? await URLSession.shared.data(from: URL(string: own + "/reels-page")!) else { return }
            open("about:blank"); await wait(1)
            browser.tab?.web?.loadSimulatedRequest(URLRequest(url: URL(string: "https://\(Phone.on ? "m" : "www").youtube.com/shorts/s3")!), responseHTML: String(decoding: page, as: UTF8.self).replacingOccurrences(of: "'http://cdn.video-ima.com/v.mp4?'", with: "'\(own)/brief16.mp4?'"))
            await wait(3)
            for k in 0..<900 {
                let t = browser.tab, w = t?.web as? PageView, p = t?.reel ?? t?.playing
                try? "\(k) at \(t?.web?.url?.path() ?? "-") rate \(p?.rate ?? 0) playing \(p?.playing == true) reels \(w?.reels == true) onward \(Wish.on(Wish.onward, false)) stand \(Cinema.shared.stand) said \(Cinema.shared.said)".write(toFile: "/tmp/tsugi-shots/short.txt", atomically: true, encoding: .utf8)
                await wait(0.25)
            }
        case "phonetube":
            // YouTube's own page for telephones, in numbers.
            var said: [String] = []
            func ask(_ js: String) async -> String { ((try? await browser.tab?.web?.callAsyncJavaScript("try{return JSON.stringify((()=>{\(js)})())}catch(e){return 'error '+e}", arguments: [:], in: nil, contentWorld: .page)) as? String) ?? "no answer" }
            let look = "const D=document,R=s=>{const e=D.querySelector(s);if(!e)return null;const r=e.getBoundingClientRect();return [r.left,r.top,r.right,r.bottom].map(Math.round)},v=D.querySelector('video'),f=[];for(const e of D.querySelectorAll('body *')){const s=getComputedStyle(e);if(s.position==='fixed'&&e.offsetWidth>200&&e.offsetHeight>20&&f.length<8)f.push(e.localName+'.'+String(e.className).slice(0,24)+' '+R0(e))}function R0(e){const r=e.getBoundingClientRect();return [r.top,r.bottom].map(Math.round).join('-')}return {host:location.host,path:location.pathname,size:[innerWidth,innerHeight],wide:D.documentElement.scrollWidth,letters:D.body.innerText.length,pictures:[...D.images].filter(i=>i.naturalWidth>40).length,video:R('video'),time:v&&v.currentTime,paused:v&&v.paused,ad:!!D.querySelector('.ad-showing,.ad-interrupting'),fixed:f}"
            for s in ["https://www.youtube.com/", "https://www.youtube.com/results?search_query=nature", "https://www.youtube.com/watch?v=aqz-KE-bpKQ", "https://www.youtube.com/shorts"] {
                open(s); await wait(14)
                said.append("\(s.suffix(20)) " + (await ask(look)))
                if s.hasSuffix(".com/") || s.hasSuffix("/shorts") {
                    // With the bars away the page reaches the home line: does YouTube's own row keep off it?
                    let low = "const b=document.querySelector('ytm-pivot-bar-renderer'),c=b&&getComputedStyle(b),l=b?.querySelector('.pivot-bar-item-title,[role=tab] span,span'),q=document.createElement('i');q.style.cssText='position:fixed;height:env(safe-area-inset-bottom);width:1px';document.body.append(q);const n=q.offsetHeight;q.remove();return {view:document.querySelector('meta[name=viewport]')?.content,high:innerHeight,env:n,row:b&&[Math.round(b.getBoundingClientRect().top),Math.round(b.getBoundingClientRect().bottom),c.paddingBottom],label:l&&Math.round(l.getBoundingClientRect().bottom),tags:!!document.querySelector('[data-tsugi-tagrow]'),chips:document.querySelectorAll('ytm-feed-filter-chip-bar-renderer,ytm-chip-cloud-chip-renderer').length}"
                    said.append("bars " + (await ask(low)))
                    browser.bare = true; await wait(3); said.append("bare " + (await ask(low))); browser.bare = false; await wait(2)
                }
                if s.contains("watch") { await browser.tab?.video("toggle()"); await wait(6); said.append("after play " + (await ask(look)) + " \(browser.tab?.playing.map { "\($0.playing) \($0.can) \($0.big)" } ?? "none")") }
            }
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/phonetube.txt", atomically: true, encoding: .utf8)
        case "head":
            // A real finger scrolls: does a row that stays really stand where it is seen, also for a tap?
            open(own + "/head"); await wait(6)
            var said: [String] = []
            for _ in 0..<40 {
                let got = try? await browser.tab?.web?.evaluateJavaScript("(()=>{const r=document.querySelector('header').getBoundingClientRect();return [Math.round(scrollY),Math.round(r.top),document.elementFromPoint(innerWidth/2,26)?.localName,document.elementFromPoint(innerWidth/2,80)?.localName].join()})()")
                said.append("\(got ?? "none") \(browser.tab?.roof.map { "\($0.solid) \(Int($0.color.shine * 100))" } ?? "")")
                await wait(0.6)
            }
            try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/head.txt", atomically: true, encoding: .utf8)
        case "long":
            // A film for minutes, with Tsugi left and brought back by the test: does it go on, does
            // the main thread, does the page?
            open(film); await wait(6)
            _ = try? await browser.tab?.web?.evaluateJavaScript("(()=>{const v=document.querySelector('video');v.loop=true;v.play();return 0})()")
            await browser.tab?.video("rate(2)")
            var still = 0, last = -1.0, seen = 0, slow = 0
            for _ in 0..<110 {
                let start = Date.now
                await wait(1)
                guard UIApplication.shared.applicationState == .active else { last = -1; continue }
                if Date.now.timeIntervalSince(start) > 3 { slow += 1 }
                let now = ((try? await browser.tab?.web?.evaluateJavaScript("document.querySelector('video').currentTime")) as? NSNumber)?.doubleValue ?? -1
                seen += 1
                if last >= 0, now == last { still += 1 }
                last = now
            }
            try? "seen \(seen) still \(still) slow \(slow) rate \(browser.tab?.playing?.rate ?? 0)\n\(Diary.shared.text)".write(toFile: "/tmp/tsugi-shots/long.txt", atomically: true, encoding: .utf8)
        case "game":
            open(own + "/game")
        case "library": page(.library)
        case "upload":
            try? FileManager.default.createDirectory(at: Loads.folder, withIntermediateDirectories: true)
            try? Data("見本".utf8).write(to: Loads.folder.appending(path: "見本のメモ.txt"))
            // A key to the iPad must not even be offered.
            try? PropertyListSerialization.data(fromPropertyList: ["private_key": Data([1]), "identifier": "x"], format: .xml, options: 0).write(to: Loads.folder.appending(path: "renamed.txt"))
            browser.loads.look()
            open(own + "/upload")
        case "settings": page(.settings)
        case "typing": browser.typing = true
        default: break
        }
    }
}
#endif
