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
        await tell("result", "end")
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
        // What an earlier run switched on doesn't stay.
        for w in [Wish.side, Wish.sideOpen] where show != "rail" && show != "shelf" { UserDefaults.standard.removeObject(forKey: w) }
        switch show {
        case "page": open(stone)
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
