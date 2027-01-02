import XCTest

/// The plain look, and an iPhone's row of tabs in the others.
@MainActor
class PlainBase: XCTestCase {
    private static let file = "/tmp/tsugi-shots/watch.txt"
    func start(_ open: String, more: String = "", skin: String = "plain", phone: Bool) -> XCUIApplication {
        XCUIDevice.shared.orientation = phone ? .portrait : .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        try? FileManager.default.removeItem(atPath: Self.file)
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "watch", "-steady", "YES", "-browser.bare", "NO", "-browser.away", "NO", "-browser.side", "NO", "-skin", skin, "-more", more, "-open", open.hasPrefix("http") ? open : "http://127.0.0.1:8099/" + open]
        app.launch()
        if open.hasPrefix("http") { sleep(40); return app }
        XCTAssert(wait("at", "/" + (open.split(separator: "?").first.map(String.init) ?? ""), 280)); sleep(more.isEmpty ? 2 : 5)
        // A simulated machine sometimes says at first that there is no net.
        for _ in 0..<3 { let b = app.buttons["もう一度試す"].firstMatch; if b.exists { print("note no net"); b.tap(); sleep(4) } }
        return app
    }
    /// On the slow simulated iPad a picture can take minutes, and then the test ends with it.
    func shot(_ name: String) { if only.map({ $0 != name }) ?? false { return }; try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/plain-\(name).png")) }
    nonisolated(unsafe) static var chosen: String?
    var only: String? { Self.chosen }
    func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    var lines: [[String]] { ((try? String(contentsOfFile: Self.file, encoding: .utf8)) ?? "").split(separator: "\n").map { $0.split(separator: " ").map(String.init) } }
    func now(_ k: String, _ n: Int = 1) -> String { lines.last.flatMap { l in l.firstIndex(of: k).flatMap { l.indices.contains($0 + n) ? l[$0 + n] : nil } } ?? "" }
    func wait(_ k: String, _ v: String, _ s: Double = 12) -> Bool { let end = Date.now + s; while Date.now < end { if now(k) == v { return true }; usleep(200_000) }; print("note", k, "is", now(k), "not", v); return false }
    func point(_ app: XCUIApplication, _ f: CGRect, _ x: Double = 0.5, _ y: Double = 0.5) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + f.width * x, dy: f.minY + f.height * y)) }
    func tabs(_ app: XCUIApplication, _ id: String = "plaintab") -> [XCUIElement] { app.buttons.matching(identifier: id).allElementsBoundByIndex }

    /// The rows go and come only by their key, and what one reads stays where it is.
    func rows(_ phone: Bool) {
        let app = start("drift", more: "stone,head", phone: phone), all = app.windows.firstMatch.frame, hide = any(app, "plainhide")
        XCTAssert(hide.waitForExistence(timeout: 10)); shot("page")
        point(app, all, 0.5, 0.75).press(forDuration: 0.05, thenDragTo: point(app, all, 0.5, 0.45), withVelocity: 400, thenHoldForDuration: 0.3); sleep(2)
        XCTAssertEqual(now("away"), "0"); XCTAssert(any(app, "plainbar").exists, "reading on doesn't hide it")
        let was = now("still"), at = hide.frame.midY
        hide.tap(); XCTAssert(wait("away", "1")); sleep(1); shot("away")
        XCTAssertFalse(any(app, "plainbar").exists); XCTAssertEqual(now("still"), was, "nothing moves"); XCTAssertEqual(hide.frame.midY, at, accuracy: 1, "the same place")
        hide.tap(); XCTAssert(wait("away", "0")); sleep(1); XCTAssertEqual(now("still"), was, "nothing moves back")
        print("note still", was, now("still"))
        hide.tap(); XCTAssert(wait("away", "1")); hide.tap(); XCTAssert(wait("away", "0"))
        any(app, "plus").tap(); sleep(2); XCTAssertFalse(hide.exists); shot("start"); XCTAssertEqual(now("tabs"), "4")
    }

    /// Everything opens with one tap while the page goes on moving, and stays open.
    func taps(_ phone: Bool, split: Bool) {
        let app = start("drift?1", more: "stone", phone: phone), all = app.windows.firstMatch.frame
        if split {
            pull(app, tabs(app)[1], phone ? point(app, all, 0.5, 0.7) : point(app, all, 0.9, 0.5)); XCTAssert(wait("panes", "2"), "beside each other"); sleep(1)
            // The film's page is the one in use again.
            tabs(app)[0].tap(); XCTAssert(wait("at", "/drift"))
        }
        for (key, sheet) in [("place", "address"), ("deck", "meter"), ("menu", "menu")] {
            let k = any(app, key); XCTAssert(k.waitForExistence(timeout: 12), key); k.tap(); XCTAssert(wait("sheet", sheet, 6), sheet)
            let y = now("still"); sleep(2); XCTAssertEqual(now("sheet"), sheet, "stays open"); XCTAssert(moved(y), "the page went on")
            shot((split ? "split-" : "") + sheet)
            // A finger on the page shuts it.
            point(app, all, phone ? 0.3 : 0.1, phone ? 0.2 : 0.42).tap(); XCTAssert(wait("sheet", "-", 6), "shut again")
        }
        // The same right after a hard push of the page.
        let k = any(app, "menu").frame
        for _ in 0..<2 { point(app, all, 0.4, phone ? 0.4 : 0.8).press(forDuration: 0.01, thenDragTo: point(app, all, 0.4, phone ? 0.1 : 0.3), withVelocity: 3000, thenHoldForDuration: 0) }
        point(app, k).tap(); XCTAssert(wait("sheet", "menu", 6), "while it coasts"); sleep(1); XCTAssertEqual(now("sheet"), "menu")
        point(app, all, phone ? 0.3 : 0.1, phone ? 0.2 : 0.42).tap(); XCTAssert(wait("sheet", "-", 6))
        let hide = any(app, "plainhide"); hide.tap(); XCTAssert(wait("away", "1", 6)); hide.tap(); XCTAssert(wait("away", "0", 6))
        tabs(app).last?.tap(); XCTAssert(wait("at", "/stone", 8), "a tab")
    }

    /// A slow machine writes its line late, so it is given time.
    func moved(_ y: String) -> Bool { for _ in 0..<12 { if now("still") != y { return true }; sleep(1) }; return false }

    func pull(_ app: XCUIApplication, _ tab: XCUIElement, _ to: XCUICoordinate, _ name: String = "") {
        let f = tab.frame
        point(app, f).press(forDuration: 0.03, thenDragTo: to, withVelocity: 600, thenHoldForDuration: 0.8)
    }

    /// Those in the group of a split, and the others.
    func inside(_ app: XCUIApplication) -> [XCUIElement] { let g = any(app, "plaingroup").frame; return tabs(app).filter { g.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }.sorted { $0.frame.minX < $1.frame.minX } }
    func free(_ app: XCUIApplication) -> [XCUIElement] { let g = any(app, "plaingroup").frame; return tabs(app).filter { !g.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }.sorted { $0.frame.minX < $1.frame.minX } }

    /// Side by side by pulling tabs, and out of it again in three ways.
    func split(_ phone: Bool) {
        let app = start("head", more: "stone,links,late", phone: phone), all = app.windows.firstMatch.frame
        pull(app, tabs(app)[1], phone ? point(app, all, 0.5, 0.2) : point(app, all, 0.92, 0.5)); XCTAssert(wait("panes", "2")); sleep(10); XCTAssertEqual(Double(now("still")) ?? -1, Double(now("inset")) ?? 0, accuracy: 2, "nothing empty above the page"); shot("two")
        if !phone {
            pull(app, free(app)[0], point(app, all, 0.8, 0.9)); XCTAssert(wait("panes", "3")); sleep(1)
            pull(app, free(app)[0], point(app, all, 0.2, 0.9)); XCTAssert(wait("panes", "4")); sleep(1); shot("four")
        }
        print("note group", any(app, "plaingroup").frame, tabs(app).map { Int($0.frame.minX) })
        // The name in use once more: out with it.
        let on = tabs(app).first { $0.isSelected }; on?.tap(); XCTAssert(wait("sheet", "group", 6)); shot("name")
        if !phone { any(app, "plainleave").tap(); XCTAssert(wait("panes", "3")) } else { point(app, all, 0.3, 0.3).tap(); sleep(1) }
        // Pulled out onto the row.
        let n = phone ? 2 : 3, row = any(app, "plus").frame
        XCTAssertEqual(now("panes"), "\(n)"); let one = (phone ? tabs(app)[0] : inside(app)[0]).frame
        point(app, one).press(forDuration: 0.03, thenDragTo: point(app, all, 0.5, phone ? 0.55 : 0.4), withVelocity: 500, thenHoldForDuration: 0.2); sleep(1)
        print("note swapped", now("panes"))
        let group = any(app, "plaingroup").frame, name = tabs(app).map(\.frame).filter { group.contains(CGPoint(x: $0.midX, y: $0.midY)) }.min { $0.minX < $1.minX } ?? one
        point(app, name).press(forDuration: 0.03, thenDragTo: point(app, CGRect(x: group.maxX + 60, y: one.midY, width: 1, height: 1)), withVelocity: 200, thenHoldForDuration: 0.3)
        sleep(1); print("note out", now("panes"), row); shot("out"); XCTAssertEqual(now("panes"), "\(n - 1)", "out of the group")
        if now("panes") == "1" { pull(app, tabs(app)[1], phone ? point(app, all, 0.5, 0.2) : point(app, all, 0.92, 0.5)); XCTAssert(wait("panes", "2")) }
        any(app, "plainend").tap(); XCTAssert(wait("panes", "1")); XCTAssertEqual(now("tabs"), "4", "all of them are still there"); sleep(1); shot("end")
    }

    /// What the one key holds, and another look and back.
    func menu(_ phone: Bool) {
        let app = start("head", more: "stone", phone: phone)
        any(app, "place").tap(); sleep(1); any(app, "plainmark").tap(); sleep(1); any(app, "menu").tap()
        XCTAssert(any(app, "plainmenu").waitForExistence(timeout: 6)); XCTAssertEqual(now("sheet"), "menu"); sleep(1); shot("menu")
        for (key, name) in [("ブックマーク", "marks"), ("履歴", "visits"), ("ダウンロード", "loads"), ("設定", "settings")] {
            app.buttons[key].firstMatch.tap(); XCTAssert(any(app, "plainup").waitForExistence(timeout: 5), key); usleep(500_000); shot(name)
            if name != "settings" { any(app, "plainup").tap(); usleep(500_000) }
        }
        app.buttons["パスキー"].firstMatch.tap(); sleep(1); any(app, "plainup").tap(); sleep(1)
        any(app, "plainskins").tap(); sleep(1); shot("skins"); any(app, "skin-lumen").tap(); XCTAssert(wait("skin", "lumen")); sleep(2)
        XCTAssertFalse(any(app, "plainbar").exists); XCTAssertEqual(now("tabs"), "2"); shot("lumen")
        if phone { XCTAssert(any(app, "phonetabs").exists) }
    }

    /// The old looks on an iPhone: the tabs stand there as well, and one pulled up shares the screen.
    func old(_ skin: String) {
        let app = start("head", more: "stone,links", skin: skin, phone: true), all = app.windows.firstMatch.frame
        XCTAssert(any(app, "phonetabs").waitForExistence(timeout: 8)); shot("old-" + skin)
        let t = tabs(app, "phonetab"); XCTAssertGreaterThan(t.count, 1)
        pull(app, t[1], point(app, all, 0.5, 0.2)); XCTAssert(wait("panes", "2")); sleep(1); shot("old-split-" + skin)
    }
}

extension PlainBase {
    /// How fast a game really goes, one that counts by the clock and one that counts its frames, and back at once.
    func tempo(_ phone: Bool, _ page: String = "tempo") {
        let app = start(page, skin: "obsidian", phone: phone), game = page != "tempo"; sleep(2)
        func real(_ s: UInt32) -> [Double] {
            func at() -> [Double] { guard let l = lines.last(where: { $0.contains("n") }), let i = l.firstIndex(of: "n"), l.count > i + 3 else { return [0, 0, 0, 0] }; return [Double(l[0]) ?? 0, Double(l[i + 1]) ?? 0, Double(l[i + 2]) ?? 0, Double(l[i + 3]) ?? 0] }
            let a = at(); sleep(s); let b = at(), t = max(1, b[0] - a[0]); return [(b[1] - a[1]) / t * 10, (b[2] - a[2]) / t, (b[3] - a[3]) / t]
        }
        print("note tempo 1", real(8))
        for r in ["5", "2"] {
            any(app, "menu").tap(); let k = app.buttons["サイトの速さ、×" + r].firstMatch; XCTAssert(k.waitForExistence(timeout: 10)); sleep(1); if r == "5", !game { shot("haste-menu") }; k.tap(); sleep(1)
            if any(app, "menupanel").exists || k.exists { any(app, "menu").tap() }; sleep(4)
            let v = real(10); print("note tempo", r, v); if !game { XCTAssertEqual(v[1], Double(r)!, accuracy: Double(r)! * 0.15, "by the clock") }; if r == "5", !game { shot("haste") }
        }
        any(app, "hastemark").tap(); sleep(3); let v = real(8); print("note tempo back", v); if !game { XCTAssertEqual(v[1], 1, accuracy: 0.15) }
    }
}

extension PlainBase {
    /// While the line between two pages is pulled there is page everywhere, and what one reads doesn't move.
    func pulling(_ phone: Bool) {
        // (The plain look has no line to pull.)
        let app = start("drift", more: phone ? "stone" : "", skin: "obsidian", phone: phone), all = app.windows.firstMatch.frame
        if phone { pull(app, tabs(app, "phonetab")[1], point(app, all, 0.5, 0.2)) } else {
            any(app, "menu").tap(); let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '画面を分ける'")).firstMatch; XCTAssert(b.waitForExistence(timeout: 10)); b.tap()
        }
        XCTAssert(wait("panes", "2")); sleep(6)
        for away in phone ? [CGVector(dx: 0, dy: -130), CGVector(dx: 0, dy: 130)] : [CGVector(dx: -230, dy: 0), CGVector(dx: 230, dy: 0)] {
            let g = any(app, "grip").frame, n = lines.count; print("note grip", g)
            point(app, g).press(forDuration: 0.1, thenDragTo: point(app, CGRect(x: g.midX + away.dx, y: g.midY + away.dy, width: 1, height: 1)), withVelocity: 140, thenHoldForDuration: 1); sleep(2)
            func of(_ k: String) -> [Int] { lines.suffix(max(1, lines.count - n)).compactMap { l in l.lastIndex(of: k).flatMap { Int(l[$0 + 1]) } } }
            print("note pull", away.dx, away.dy, "cover", of("cover").min() ?? -999, "reach", of("reach").max() ?? 0, "high", Set(of("high")).sorted())
            XCTAssertGreaterThanOrEqual(of("cover").min() ?? -999, -1, "nothing empty"); XCTAssertEqual(of("reach").last, 0)
            if phone, away.dy < 0 { XCTAssertGreaterThan(of("reach").max() ?? 0, 50, "more of it is ready") }
        }
        shot("pulled")
    }
    /// The full screen stays in its pane, asked for in either way.
    func fullInside(_ phone: Bool) {
        let app = start("box", more: "stone", skin: phone ? "obsidian" : "plain", phone: phone), all = app.windows.firstMatch.frame, name = phone ? "phonetab" : "plaintab"
        pull(app, tabs(app, name)[1], phone ? point(app, all, 0.5, 0.8) : point(app, all, 0.92, 0.5)); if phone, !wait("panes", "2") { pull(app, tabs(app, name)[1], point(app, all, 0.5, 0.2)) }; XCTAssert(wait("panes", "2")); sleep(4)
        for name in ["箱を全画面", "動画を全画面"] {
            let b = app.webViews.buttons[name].firstMatch; XCTAssert(b.waitForExistence(timeout: 10)); b.tap(); sleep(3); shot("full-" + (name.hasPrefix("箱") ? "box" : "film"))
            print("note full fill", now("fill"), now("fill", 2), now("fill", 3), "paned", now("fill", 4), "frames", now("fill", 5), "inner", now("fill", 6), "panes", now("panes"), app.webViews.firstMatch.frame)
            XCTAssert(wait("inner", "1", 6), name); if phone { XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "panehead").count, 2, "both panes are there") }
            let out = app.webViews.buttons[name.hasPrefix("箱") ? name : "全画面を終わる"].firstMatch
            if out.exists { out.tap() } else { XCTFail("no way out"); return }
            XCTAssert(wait("inner", "0", 6), "and back")
        }
    }
    /// The page anew, with one tap in the field.
    func again(_ phone: Bool) {
        let app = start("head", phone: phone), k = any(app, "plainagain"); XCTAssert(k.waitForExistence(timeout: 8)); sleep(2); shot("again")
        let f = k.frame, p = any(app, "place").frame; XCTAssert(p.insetBy(dx: -1, dy: -2).contains(f), "in the field \(f) \(p)"); k.tap(); sleep(3); XCTAssertEqual(now("sheet"), "-", "no typing"); XCTAssertEqual(now("at"), "/head")
    }
}

final class PlainTests: PlainBase {
    func testPull() { pulling(false) }
    func testFull() { fullInside(false) }
    func testAgain() { again(false) }
    func test1Rows() { rows(false) }
    func test2Taps() { taps(false, split: false) }
    func test3Split() { Self.chosen = "four"; defer { Self.chosen = nil }; split(false) }
    func test4Menu() { menu(false) }
    func test5SplitTaps() { taps(false, split: true) }
}
final class PlainPhoneTests: PlainBase {
    func test1Rows() { rows(true) }
    func test2Taps() { taps(true, split: false) }
    func test3Split() { split(true) }
    func test4Menu() { menu(true) }
    func test5SplitTaps() { taps(true, split: true) }
    func test6Old() { old("obsidian") }
    func test7Old() { old("liquid") }
    func testLumen() { old("lumen") }
    func testComb() { old("comb") }
    func test8Tempo() { tempo(true) }
    func testPull() { pulling(true) }
    func testFull() { fullInside(true) }
    func testAgain() { again(true) }
    /// With the bars away the page reaches the very end of the screen, and a row of its own stands there.
    func testSole() {
        for skin in ["obsidian", "plain"] {
            let app = start("foot", more: "stone", skin: skin, phone: true); shot("sole-" + skin + "-with")
            if skin == "plain" { any(app, "plainhide").tap() } else { Fingers.tear(app, any(app, "phonetabs").frame) }
            sleep(6); XCTAssertFalse(any(app, "menu").exists, skin); shot("sole-" + skin)
            let row = app.webViews.staticTexts["ショート"].firstMatch.frame, all = app.windows.firstMatch.frame; print("note row", skin, row, all); XCTAssertGreaterThan(row.maxY, all.maxY - 62, "at the end"); XCTAssertLessThan(row.maxY, all.maxY - 30, "over the home line")
            if skin == "plain" { any(app, "plainhide").tap() } else { let y = 0.93; app.coordinate(withNormalizedOffset: CGVector(dx: 0.003, dy: y)).press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: y)), withVelocity: 700, thenHoldForDuration: 0.1) }
            sleep(2); XCTAssert(any(app, "menu").exists, "back"); let now = app.webViews.staticTexts["ショート"].firstMatch.frame; print("note row back", now); XCTAssertLessThan(now.maxY, any(app, "menu").frame.minY, "above the bars again")
        }
    }
    /// A real one, only its numbers: it counts 30 times a second.
    func test9Real() { tempo(true, "https://orteil.dashnet.org/cookieclicker/") }
}
