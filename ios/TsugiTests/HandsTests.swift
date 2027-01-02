import XCTest

/// What fingers do with links, pictures, films and the memo. The app writes down ten times a second
/// how things stand (Bench.swift, "watch"), because a test can't look while it holds a finger down.
@MainActor
final class HandsTests: XCTestCase {
    private static let file = "/tmp/tsugi-shots/watch.txt"
    private func start(_ open: String? = nil, _ show: String = "watch", phone: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = phone ? .portrait : .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        try? FileManager.default.removeItem(atPath: Self.file)
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES", "-browser.bare", "NO", "-browser.side", "NO"] + (open.map { ["-open", $0] } ?? [])
        app.launch()
        return app
    }
    private func shot(_ name: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/hands-\(name).png")) }
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func named(_ app: XCUIApplication, _ start: String) -> XCUIElement { let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch; _ = b.waitForExistence(timeout: 8); return b }
    private var lines: [[String]] { ((try? String(contentsOfFile: Self.file, encoding: .utf8)) ?? "").split(separator: "\n").map { $0.split(separator: " ").map(String.init) } }
    private func now(_ k: String, _ n: Int = 1) -> String { lines.last.flatMap { l in l.firstIndex(of: k).flatMap { l.indices.contains($0 + n) ? l[$0 + n] : nil } } ?? "" }
    private func wait(_ k: String, _ v: String, _ s: Double = 30) -> Bool { let end = Date.now + s; while Date.now < end { if now(k) == v { return true }; usleep(200_000) }; print("note", k, "is", now(k), "not", v); return false }
    private func point(_ app: XCUIApplication, _ f: CGRect, _ x: Double = 0.5, _ y: Double = 0.5) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + f.width * x, dy: f.minY + f.height * y)) }

    func test1Links() { links(phone: false) }
    func links(phone: Bool) {
        let app = start(phone: phone)
        XCTAssert(wait("at", "/links", 280)); let one = app.webViews.links["緑の段のページへ"].firstMatch
        XCTAssert(one.waitForExistence(timeout: 30)); sleep(3)
        let f = one.frame
        // Held and let go: the page floats.
        point(app, f).press(forDuration: 1.1)
        XCTAssert(wait("hover", "/head", 20), "floats"); sleep(3); shot("hover"); XCTAssertEqual(now("tabs"), "1")
        any(app, "hoverout").coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).tap(); XCTAssert(wait("hover", "-", 10), "a tap beside it shuts it")
        // Two taps: in a tab behind.
        point(app, f).doubleTap(); XCTAssert(wait("tabs", "2", 15), "two taps"); sleep(2); XCTAssertEqual(now("at"), "/links", "this page stays")
        let soft = app.webViews.links["中で変わるリンク"].firstMatch.frame
        point(app, soft).tap(); sleep(2); let n = now("film", 4); point(app, soft).doubleTap(); XCTAssert(wait("tabs", "3", 15)); XCTAssertEqual(now("film", 4), n, "a page that changes by itself doesn't")
        // Carried to the tabs.
        shot("before-carry"); print("note scroll", lines.first { $0.contains("scroll") }.map { l in l.firstIndex(of: "scroll").map { l[$0 + 1] + " " + l[$0 + 2] } ?? "" } ?? "", now("scroll"), now("scroll", 2))
        let goal = phone ? any(app, "tabs").frame : any(app, "plus").frame
        point(app, f).press(forDuration: 3, thenDragTo: point(app, goal, 0.2), withVelocity: 300, thenHoldForDuration: 1.2)
        XCTAssert(wait("tabs", "4", 15), "carried"); XCTAssertEqual(now("at"), "/links")
        print("note grabbed", Set(lines.compactMap { l in l.firstIndex(of: "grab").map { l[$0 + 1] } }))
        // And what was asked for becomes a tab from the window.
        point(app, f).press(forDuration: 1.1); XCTAssert(wait("hover", "/head", 20)); sleep(1); any(app, "hovertab").tap()
        XCTAssert(wait("tabs", "5", 10)); XCTAssert(wait("at", "/head", 10)); shot("links-end")
    }

    /// A code on the page is as good as a link.
    func test2Code() { code(phone: false) }
    func code(phone: Bool) {
        let app = start(phone: phone); XCTAssert(wait("at", "/links", 150)); let soft = app.webViews.links["中で変わるリンク"].firstMatch
        XCTAssert(soft.waitForExistence(timeout: 30)); sleep(4)
        let p = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 120, dy: soft.frame.maxY + 170))
        shot("code")
        p.press(forDuration: 3); XCTAssert(wait("hover", "/head", 20), "a code floats"); sleep(1)
        any(app, "hovershut").tap(); XCTAssert(wait("hover", "-", 10))
        p.doubleTap(); XCTAssert(wait("tabs", "2", 15), "two taps on a code")
    }

    func test3Film() {
        let app = start("http://127.0.0.1:8099/film"); XCTAssert(wait("at", "/film", 150)); sleep(8)
        let w = app.webViews.firstMatch.frame
        point(app, w, 0.5, 0.35).press(forDuration: 2.5); sleep(2)
        let rates = lines.compactMap { l in l.firstIndex(of: "film").map { l[$0 + 1] } }
        print("note rates", rates.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } })
        XCTAssert(rates.contains("2"), "twice as fast under the finger"); XCTAssertEqual(now("film"), "1", "and back")
    }

    func test4Memo() {
        var app = start(); XCTAssert(wait("at", "/links", 150)); sleep(3)
        let w = app.windows.firstMatch.frame
        func pull() { point(app, w, 0.998, 0.72).press(forDuration: 0.05, thenDragTo: point(app, w, 0.7, 0.72), withVelocity: 900, thenHoldForDuration: 0.1) }
        pull(); XCTAssert(any(app, "memo").waitForExistence(timeout: 8), "out from the border")
        let words = any(app, "memowords"); words.tap(); sleep(2); app.typeText("kaimono"); sleep(1); shot("memo-words")
        any(app, "memoshot").tap(); sleep(3)
        XCTAssert(any(app, "memopicture").waitForExistence(timeout: 8), "the screen is in it"); XCTAssertEqual(now("memo"), "3"); shot("memo")
        any(app, "memoaway").tap(); sleep(1); XCTAssertFalse(any(app, "memo").exists)
        pull(); XCTAssert(any(app, "memopicture").waitForExistence(timeout: 8), "it stays")
        app.terminate(); app = start(nil, "start"); sleep(8); pull()
        XCTAssert(any(app, "memopicture").waitForExistence(timeout: 8), "and stays after Tsugi was closed"); shot("memo-again")
    }

    /// A picture in the memo goes when it is held and "消す" is pressed, comes back once, and goes by the keyboard.
    func test7Drop() { drop(phone: false) }
    func drop(phone: Bool) {
        let app = start(phone: phone); XCTAssert(wait("at", "/links", 200)); sleep(3)
        let w = app.windows.firstMatch.frame
        point(app, w, 0.998, 0.72).press(forDuration: 0.05, thenDragTo: point(app, w, 0.7, 0.72), withVelocity: 900, thenHoldForDuration: 0.1)
        XCTAssert(any(app, "memo").waitForExistence(timeout: 8))
        let words = any(app, "memowords"); words.tap(); sleep(2); app.typeText("kaimono"); sleep(1)
        let had = Int(now("memo")) ?? 0
        any(app, "memoshot").tap(); sleep(3); let picture = any(app, "memopicture"); XCTAssert(picture.waitForExistence(timeout: 8)); XCTAssertEqual(now("memo"), "\(had + 2)")
        picture.press(forDuration: 0.9); let out = any(app, "memodrop"); XCTAssert(out.waitForExistence(timeout: 5), "held, it can be wiped away"); sleep(1); shot("memo-held")
        out.tap(); XCTAssert(wait("memo", "\(had)", 5), "gone"); XCTAssertFalse(picture.exists); XCTAssert((any(app, "memowords").value as? String ?? "").contains("kaimono"), "the words stay")
        let back = app.buttons["元に戻す"].firstMatch; XCTAssert(back.waitForExistence(timeout: 5)); back.tap(); XCTAssert(picture.waitForExistence(timeout: 5), "taken back"); sleep(2)
        let after = app.descendants(matching: .any).matching(identifier: "memowords").allElementsBoundByIndex.last!; after.tap(); sleep(2); app.typeText(XCUIKeyboardKey.delete.rawValue); sleep(1)
        XCTAssertFalse(picture.exists, "the keyboard wipes it away, too")
    }

    /// The sound of a game, the menu with its volume, and the sheet that reads codes.
    func test5Sound() { sound(phone: false) }
    func sound(phone: Bool) {
        let app = start("http://127.0.0.1:8099/hum", phone: phone); XCTAssert(wait("at", "/hum", 150)); sleep(3)
        point(app, app.webViews.firstMatch.frame, 0.3, 0.3).tap(); _ = wait("noisy", "1", 10)
        // A machine without loudspeakers interrupts every sound; then there is nothing to be heard.
        let mute = app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'interrupted'")).firstMatch.exists; XCTAssert(mute || now("noisy") == "1", "it is heard that it sounds")
        print("note sound", now("noisy"), mute ? "no loudspeaker" : ""); shot("hum"); any(app, "menu").tap(); sleep(4); shot("hum-menu"); let loud = app.sliders["このタブの音量"].firstMatch; XCTAssert(loud.waitForExistence(timeout: 8)); sleep(1)
        loud.adjust(toNormalizedSliderPosition: 0.3); sleep(1); shot("loud")
        named(app, "QRコード").tap(); XCTAssert(any(app, "scanphoto").waitForExistence(timeout: 15)); sleep(2); shot("scan"); any(app, "scanshut").tap()
    }

    /// Two pages beside each other, kept and opened again with one tap.
    func test8Set() { set(phone: false) }
    func set(phone: Bool) {
        let app = start("http://127.0.0.1:8099/stone", phone: phone); XCTAssert(wait("at", "/stone", 150)); sleep(3)
        any(app, "menu").tap(); named(app, "画面を分ける").tap(); XCTAssert(wait("panes", "2", 15)); sleep(5)
        any(app, "menu").tap(); let keep = named(app, "いまの並びを保存"); XCTAssert(keep.waitForExistence(timeout: 8)); keep.tap(); sleep(2)
        if phone { any(app, "menu").tap(); named(app, "新しいタブ").tap() } else { any(app, "plus").tap() }; XCTAssert(wait("panes", "1", 10)); sleep(3); shot("sets")
        let set = any(app, "set"); XCTAssert(set.waitForExistence(timeout: 8)); set.tap()
        XCTAssert(wait("panes", "2", 15), "together again"); print("note sets", now("tabs")); sleep(2); shot("set-open")
    }

    /// The opening of an episode, from the first one on: what lies ahead is listened to in a page nobody sees.
    func test9Song() { song(phone: false) }
    func song(phone: Bool) {
        let app = start("http://127.0.0.1:8099/series/ep/1", phone: phone); XCTAssert(wait("at", "/series/ep/1", 150))
        let end = Date.now + 130; while Date.now < end, ["", "0"].contains(now("parts")) { usleep(300_000) }; XCTAssertNotEqual(now("parts"), "0", "found while the first one plays"); shot("song-ahead"); print("note song", lines.last?.joined(separator: " ") ?? "")
        XCTAssertEqual(now("tabs"), "1"); shot("song")
        // Its button comes with the song, over the lower part of the film.
        XCTAssert(wait("skip", "go", 90)); shot("song-button")
        let go = app.webViews.buttons["OPを飛ばす"].firstMatch; XCTAssert(go.waitForExistence(timeout: 5)); go.tap(); sleep(2)
        print("note after", now("time")); XCTAssertGreaterThan(Double(now("time")) ?? 0, 136); XCTAssertEqual(now("skip"), "back")
    }

    /// Real pages, only in numbers: how YouTube hands over its sound, and what SponsorBlock says of a film.
    func testAReal() { real(phone: false) }
    func real(phone: Bool) {
        _ = start("https://www.youtube.com/watch?v=HeQX2HjkcNo", phone: phone); sleep(50)
        print("note real", now("ahead"), now("heard"), now("heard", 2), now("heard", 3), "parts", now("parts"), "marks", now("marks"))
        _ = start("https://hlsjs.video-dev.org/demo/", phone: phone); sleep(45)
        print("note hls", now("heard"), now("heard", 2), now("heard", 3))
    }

    /// A real live film: its chat over the full screen. Only numbers, no pictures.
    func test7Live() {
        let app = start("https://www.youtube.com/results?search_query=live+news&sp=EgJAAQ%253D%253D"); sleep(45)
        let card = app.webViews.links.matching(NSPredicate(format: "label CONTAINS[c] 'live' OR label CONTAINS 'ライブ'")).allElementsBoundByIndex.first { $0.frame.height > 60 && $0.frame.minY > 120 && $0.isHittable }
        print("note card", card?.frame ?? .zero); card?.tap(); sleep(25)
        print("note at", now("at"), "film", now("film"), now("film", 2))
        let w = app.webViews.firstMatch.frame
        point(app, w, 0.3, 0.25).tap(); sleep(1)
        let full = app.webViews.buttons["全画面"].firstMatch; print("note full", full.exists, full.exists ? full.frame : .zero)
        if full.exists { full.tap() }; sleep(14)
        print("note chat", lines.last?.joined(separator: " ") ?? "")
        let l = lines.last ?? []; XCTAssertGreaterThan(l.firstIndex(of: "chat").map { l.count - $0 } ?? 0, 3, "a window for the chat")
    }
}

/// The same on an iPhone.
@MainActor
final class HandsPhoneTests: XCTestCase {
    func test7Drop() { HandsTests().drop(phone: true) }
    func test1Links() { HandsTests().links(phone: true) }
    func test2Code() { HandsTests().code(phone: true) }
    func test5Sound() { HandsTests().sound(phone: true) }
    func test8Set() { HandsTests().set(phone: true) }
    func test9Song() { HandsTests().song(phone: true) }
    func testAReal() { HandsTests().real(phone: true) }
}
