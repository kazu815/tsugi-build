import XCTest

/// Splitting the screen with a finger, two sounds at once, and tapping again and again.
@MainActor
final class SplitTests: XCTestCase {
    private func start(_ show: String) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES"]
        app.launch()
        return app
    }
    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/\(name).png"))
    }
    private func panes(_ app: XCUIApplication) -> [CGRect] { app.descendants(matching: .any).matching(identifier: "panehead").allElementsBoundByIndex.map(\.frame).sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) } }

    /// Waits for as many panes, for up to 20 seconds: this Mac may be slow.
    private func split(_ app: XCUIApplication, _ n: Int, _ note: String) {
        for _ in 0..<20 where panes(app).count != n { sleep(1) }
        XCTAssertEqual(panes(app).count, n, note)
        sleep(3)
    }
    /// Every page is as wide as its pane, and no mark for a drop is left on any.
    private func filled(_ app: XCUIApplication, _ note: String) {
        XCTAssertFalse(app.descendants(matching: .any)["landing"].exists, "\(note): the mark for the drop goes once it has landed")
        let heads = panes(app), pages = app.webViews.allElementsBoundByIndex.map(\.frame).filter { $0.width > 100 }
        print("filled", note, heads, pages)
        for p in pages {
            guard let h = heads.min(by: { abs($0.midX - p.midX) + abs($0.minY - p.minY) < abs($1.midX - p.midX) + abs($1.minY - p.minY) }) else { continue }
            // Before the handle stand two buttons of 44 points, behind it four of 36, or three in a narrow pane.
            let rest = p.width - h.width - 88
            XCTAssert(abs(rest - 144) < 8 || abs(rest - 108) < 8, "\(note): \(p) \(h)")
            XCTAssertEqual(p.minX, h.minX - 88, accuracy: 6, note)
        }
    }

    /// Every arrangement, measured by Tsugi itself: asking for each thing on the screen from
    /// outside takes these Macs too long.
    func test7EveryPaneMeasured() throws { try measured("panes", 16) }
    /// The same drop in each look.
    func test8EveryLook() throws { try measured("skins", 8) }

    /// What was mended after 2.1, picture by picture.
    func test9Mended() throws { try measured("mend", 20, "mend", 300) }

    func testARowThatStays() throws {
        let file = URL(filePath: "/tmp/tsugi-shots/head.txt")
        try? FileManager.default.removeItem(at: file)
        let app = start("head")
        sleep(9)
        for _ in 0..<3 { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))); sleep(3) }
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: file.path) { sleep(2) }
        print(try String(contentsOf: file, encoding: .utf8))
    }

    /// Every width there can be, on real pages. A person reads the numbers.
    func testRatios() throws { try measured("ratio", 20, "ratio", 300) }
    func testLate() throws { try measured("late", 10, "late", 110) }
    func testNarrow() throws { try measured("narrow", 20, "narrow", 180) }
    func testAwake() throws { try measured("awake", 3, "awake", 60) }

    /// How lively the bar is on real YouTube: only the spread of its colours is written down, no picture.
    func testGlass() {
        for (show, x) in [("glass", 0.5), ("glassfilm", 0.86)] {
            let app = start(show); _ = app.webViews.firstMatch.waitForExistence(timeout: 100); sleep(16)
            func spread(_ name: String) {
                guard let image = XCUIScreen.main.screenshot().image.cgImage, let c = CGContext(data: nil, width: 200, height: 140, bitsPerComponent: 8, bytesPerRow: 800, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                c.draw(image, in: CGRect(x: 0, y: 0, width: 200, height: 140))
                let px = UnsafeRawBufferPointer(start: c.data!, count: 800 * 140)
                func row(_ y: Int, _ from: Int, _ to: Int) -> String {
                    let v = (from..<to).map { x in (0..<3).map { Double(px[y * 800 + x * 4 + $0]) } }
                    let mean = (0..<3).map { k in v.reduce(0.0) { $0 + $1[k] } / Double(v.count) }
                    let dev = (v.reduce(0.0) { s, p in s + (0..<3).reduce(0.0) { $0 + pow(p[$1] - mean[$1], 2) } } / Double(v.count * 3)).squareRoot()
                    return "\(mean.map { Int($0) })±\(Int(dev))"
                }
                let (a, b) = show == "glass" ? (20, 190) : (150, 196)
                print("glass", show, name, [1, 3, 10, 14, 18, 24, 40].map { "\($0): " + row($0, a, b) }.joined(separator: "  "))
            }
            spread("top")
            for i in 0..<3 { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.8)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.35))); sleep(2); spread("moved \(i)") }
        }
    }

    /// YouTube itself, in numbers. What it says is read by a person; here it only has to get through.
    func testRealSites() throws { try measured("real", 5, "real", 400) }

    private func measured(_ show: String, _ least: Int, _ name: String = "panes", _ turns: Int = 130) throws {
        let file = URL(filePath: "/tmp/tsugi-shots/\(name).txt")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        _ = start(show)
        for _ in 0..<turns where !FileManager.default.fileExists(atPath: file.path) { sleep(2) }
        let said = try String(contentsOf: file, encoding: .utf8)
        print(said)
        XCTAssertFalse(said.contains("NG"), said)
        XCTAssertGreaterThan(said.split(separator: "\n").count, least - 1, said)
    }

    /// A tab from the row to the right, another one under it, and a line pulled.
    func test1DragATabBeside() {
        let app = start("strip")
        let strip = app.descendants(matching: .any)["strip"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 30))
        sleep(6)
        func carry(_ x: Double, to: CGVector) {
            strip.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).press(forDuration: 1.3, thenDragTo: app.coordinate(withNormalizedOffset: to), withVelocity: 400, thenHoldForDuration: 1.2)
            sleep(2)
        }
        carry(0.06, to: CGVector(dx: 0.93, dy: 0.6))
        split(app, 2, "from the row")
        filled(app, "two from the row")
        shot("split-2")
        XCTAssertTrue(app.descendants(matching: .any)["joint"].exists, "those that share the screen are one plate")
        carry(0.85, to: CGVector(dx: 0.8, dy: 0.93))
        split(app, 3, "a third from the row")
        filled(app, "three from the row")
        let three = panes(app)
        XCTAssertEqual(three.filter { $0.minX > app.frame.midX - 20 }.count, 2, "the right side is cut in two")
        shot("split-3")
        let grip = app.descendants(matching: .any).matching(identifier: "grip").firstMatch
        let before = three[0].width
        grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.5)))
        sleep(2)
        XCTAssertLessThan(panes(app)[0].width, before - 80)
        filled(app, "the line pulled")
        shot("split-pulled")
        // A new tab has the whole screen, and the others come back as they stood.
        let kept = panes(app)
        app.descendants(matching: .any)["plus"].firstMatch.tap()
        sleep(2)
        XCTAssertEqual(panes(app).count, 0)
        shot("split-newtab")
        app.buttons.matching(NSPredicate(format: "label ENDSWITH '、分割'")).firstMatch.tap()
        sleep(3)
        XCTAssertEqual(panes(app).map { $0.width.rounded() }, kept.map { $0.width.rounded() })
        shot("split-again")
    }

    /// A link, lifted out of a page.
    func test2DragALinkBeside() {
        let app = start("page")
        let link = app.webViews.links["火山岩"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30))
        sleep(2)
        link.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.6)), withVelocity: 500, thenHoldForDuration: 0.7)
        sleep(4)
        XCTAssertEqual(panes(app).count, 2)
        shot("split-link")
    }

    func test3FourAndTheSameSiteTwice() {
        let app = start("split4")
        sleep(16)
        split(app, 4, "four")
        filled(app, "four")
        shot("split-4")
    }

    /// A page made for wide screens is to be seen whole when it gets half of the room, and again later.
    func test6AllOfAWidePage() {
        let app = start("broad")
        let end = app.webViews.staticTexts["右のはし"].firstMatch, first = app.webViews.staticTexts["左のはし"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 40))
        XCTAssertTrue(app.descendants(matching: .any)["panehead"].firstMatch.waitForExistence(timeout: 20))
        sleep(6)
        func whole(_ note: String) {
            guard let p = app.webViews.allElementsBoundByIndex.map(\.frame).min(by: { $0.minX < $1.minX }) else { return XCTFail(note) }
            print("whole", note, p, first.frame, end.frame)
            XCTAssertLessThanOrEqual(end.frame.maxX, p.maxX + 2, note)
            XCTAssertGreaterThan(end.frame.maxX, p.maxX - p.width * 0.25, note)
            XCTAssertGreaterThanOrEqual(first.frame.minX, p.minX - 2, note)
        }
        whole("half")
        shot("split-wide")
        let grip = app.descendants(matching: .any).matching(identifier: "grip").firstMatch
        grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.5)))
        sleep(4)
        whole("a third")
        shot("split-wide-third")
        app.buttons["大きくする"].firstMatch.tap()
        sleep(4)
        whole("alone")
        shot("split-wide-alone")
    }

    /// The column of tabs: open, shut, beside a split screen, upright, and back to the row.
    func test5TheColumn() {
        let app = start("rail")
        defer { XCUIDevice.shared.orientation = .landscapeLeft }
        let rail = app.descendants(matching: .any)["rail"].firstMatch, page = app.webViews.firstMatch
        XCTAssertTrue(rail.waitForExistence(timeout: 30))
        sleep(18)
        func beside(_ note: String) {
            for p in app.webViews.allElementsBoundByIndex where p.isHittable { XCTAssertGreaterThan(p.frame.minX, app.frame.minX + 55, note); XCTAssertLessThanOrEqual(p.frame.maxX, app.frame.maxX + 1, note) }
        }
        let wide = page.frame.width
        beside("open")
        shot("rail-open")
        app.buttons["railtoggle"].firstMatch.tap()
        sleep(2)
        XCTAssertGreaterThan(page.frame.width, wide + 100)
        XCTAssertLessThan(rail.frame.width, 80)
        beside("shut")
        shot("rail-shut")
        rail.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).press(forDuration: 1.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.6)), withVelocity: 400, thenHoldForDuration: 1.2)
        split(app, 2, "from the column")
        filled(app, "two from the column")
        beside("split")
        shot("rail-split")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        beside("upright")
        filled(app, "upright")
        app.buttons["railtoggle"].firstMatch.tap()
        sleep(4)
        filled(app, "the column opened")
        shot("rail-upright")
    }

    func test4Tapping() {
        let app = start("game")
        let cookie = app.webViews.buttons.firstMatch
        XCTAssertTrue(cookie.waitForExistence(timeout: 20))
        app.descendants(matching: .any)["menu"].firstMatch.tap()
        app.buttons["連打"].firstMatch.tap()
        sleep(1)
        cookie.tap()
        let go = app.buttons["rapidgo"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5))
        go.tap()
        sleep(4)
        shot("rapid")
        go.tap()
        let n = Int(app.webViews.buttons.firstMatch.label) ?? 0
        XCTAssertTrue((25...70).contains(n), "\(n) in about four seconds at ten a second")
    }
}
