import XCTest

/// Tsugi on an iPhone, upright and sideways. Pictures only of pages of our own.
@MainActor
final class PhoneTests: XCTestCase {
    private func start(_ show: String, _ more: [String] = [], flat: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = flat ? .landscapeLeft : .portrait
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES", "-browser.bare", "NO"] + more
        app.launch()
        return app
    }
    private func shot(_ name: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/phone-\(name).png")) }
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func test1Row() throws {
        let app = start("phone")
        let row = any(app, "menu")
        // The very first start has the lists to prepare, before any page opens.
        XCTAssert(row.waitForExistence(timeout: 40)); XCTAssert(app.webViews.firstMatch.waitForExistence(timeout: 100)); sleep(9)
        let all = app.windows.firstMatch.frame
        shot("page")
        for id in ["back", "place", "tabs", "menu"] {
            let f = any(app, id).frame
            print("row", id, f)
            XCTAssert(f.minX >= 0 && f.maxX <= all.maxX && f.maxY <= all.maxY - 20 && f.minY > all.height * 0.8, "\(id) \(f)")
            XCTAssertGreaterThan(f.width, 40, id)
        }
        // Reading on doesn't move the row.
        let web = app.webViews.firstMatch, was = any(app, "menu").frame
        web.swipeUp(); sleep(2); XCTAssertEqual(any(app, "menu").frame, was, "it stays"); shot("read"); web.swipeDown(); sleep(1)
        // Two fingers that move apart put it away, and a sweep in from the side brings it back.
        any(app, "phonetabs").pinch(withScale: 4, velocity: 4); sleep(2)
        XCTAssertFalse(any(app, "menu").exists, "torn away"); shot("torn")
        if any(app, "menu").exists { any(app, "menu").tap(); sleep(2); app.buttons["バーを隠す"].firstMatch.tap(); sleep(2); XCTAssertFalse(any(app, "menu").exists, "by the menu") }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.003, dy: 0.93))
        from.press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.93)), withVelocity: 700, thenHoldForDuration: 0.1); sleep(2)
        XCTAssert(any(app, "menu").exists, "back by a sweep"); shot("back")
        if !any(app, "menu").exists { any(app, "mark").tap(); sleep(2); XCTAssert(any(app, "menu").exists, "by its mark") }
        any(app, "menu").tap(); sleep(3); shot("menu")
        let p = any(app, "menupanel").frame
        print("panel", p); XCTAssert(p.minX >= 0 && p.maxX <= all.maxX && p.minY >= 0 && p.maxY <= all.maxY, "\(p)")
    }
    func test2Typing() {
        let app = start("phone")
        XCTAssert(any(app, "place").waitForExistence(timeout: 40)); sleep(8)
        any(app, "place").tap(); sleep(3)
        let f = any(app, "address").frame, k = app.keyboards.firstMatch
        shot("typing"); print("address", f, "keyboard", k.exists ? k.frame : .zero)
        if k.exists, k.frame.height > 100 { XCTAssertLessThan(f.maxY, k.frame.minY + 2, "over the keyboard") }
    }
    func test3Tabs() {
        let done = "/tmp/tsugi-shots/phonetabs.txt"
        try? FileManager.default.removeItem(atPath: done)
        let app = start("phonetabs")
        for _ in 0..<75 where !FileManager.default.fileExists(atPath: done) { sleep(2) }
        sleep(4); shot("tabs")
        let cards = app.scrollViews.buttons.allElementsBoundByIndex.map(\.frame).filter { $0.width > 120 && $0.height > 120 }
        print("cards", cards)
        XCTAssertGreaterThan(Set(cards.map { Int($0.minX) }).count, 1, "two beside each other")
        // Pushed off to the side a card is closed.
        guard let c = cards.first else { return XCTFail("no cards") }
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: c.midX, dy: c.midY + 20))
        from.press(forDuration: 0.02, thenDragTo: from.withOffset(CGVector(dx: -c.width, dy: 4)), withVelocity: .fast, thenHoldForDuration: 0); sleep(3)
        let left = app.scrollViews.buttons.allElementsBoundByIndex.map(\.frame).filter { $0.width > 120 && $0.height > 120 }
        shot("tabs-less"); XCTAssertEqual(left.count, cards.count - 1, "one less")
    }
    func test4Split() {
        let app = start("phonesplit"); sleep(26); shot("split")
        let heads = app.descendants(matching: .any).matching(identifier: "panehead").allElementsBoundByIndex.map(\.frame)
        print("heads", heads); XCTAssertEqual(heads.count, 2)
        if heads.count == 2 { XCTAssertGreaterThan(abs(heads[0].minY - heads[1].minY), 150, "above each other") }
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(5); shot("split-flat")
        let two = app.descendants(matching: .any).matching(identifier: "panehead").allElementsBoundByIndex.map(\.frame)
        print("heads flat", two)
        if two.count == 2 { XCTAssertGreaterThan(abs(two[0].minX - two[1].minX), 150, "beside each other") } else { XCTFail("\(two.count) panes") }
    }
    func test5FilmSideways() {
        let app = start("phonefilm"); sleep(18)
        any(app, "deck").tap(); sleep(3); shot("deck"); any(app, "deck").tap(); sleep(1)
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(5)
        XCTAssert(any(app, "phonefilm").waitForExistence(timeout: 10), "the film alone"); shot("film")
        XCUIDevice.shared.orientation = .portrait; sleep(5); shot("film-back")
        XCTAssertFalse(any(app, "phonefilm").exists)
        XCTAssert(any(app, "menu").exists)
    }
    func test6Screens() {
        let all: [(String, [String], Bool)] = [("start", [], false), ("settings", [], false), ("start", [], true), ("start", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"], false)]
        for (n, one) in all.enumerated() {
            let (show, more, flat) = one
            let app = start(show, more, flat: flat); sleep(9); shot("screen\(n)-\(show)")
            XCTAssertEqual(app.state, .runningForeground)
        }
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication(); app.launchArguments = ["-demo", "home"]; app.launch(); sleep(8); shot("signer")
    }
    func test7Tube() throws {
        let file = URL(filePath: "/tmp/tsugi-shots/phonetube.txt")
        try? FileManager.default.removeItem(at: file)
        _ = start("phonetube")
        for _ in 0..<70 where !FileManager.default.fileExists(atPath: file.path) { sleep(2) }
        print(try String(contentsOf: file, encoding: .utf8))
    }
}
