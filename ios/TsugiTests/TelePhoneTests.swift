import XCTest

/// YouTube on an iPhone, with a page of our own that is built like YouTube's.
@MainActor
final class TelePhoneTests: XCTestCase {
    private var said: [String] { ((try? String(contentsOfFile: "/tmp/tsugi-shots/tele.txt", encoding: .utf8)) ?? "").split(separator: " ").map(String.init) }
    private func shot(_ name: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/tele-\(name).png")) }
    private var path: String { said.count > 1 ? said[1] : "-" }
    /// Left, top, width and height of the player, in the page.
    private var box: [Int] { said.count > 5 ? said[2...5].compactMap { Int($0) } : [] }
    private func note(_ s: String) { print("note", s, said.joined(separator: " ")) }

    func test1Film() {
        XCUIDevice.shared.orientation = .portrait
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/tele.txt")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "tele", "-steady", "YES", "-browser.bare", "NO"]
        app.launch()
        let web = app.webViews.firstMatch
        XCTAssert(web.waitForExistence(timeout: 90))
        for _ in 0..<40 where !path.hasPrefix("/tele") { sleep(1) }
        sleep(2); note("list"); shot("list")
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { let f = web.frame, top = f.minY < 20 ? 59 : f.minY; return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + x, dy: top + y)) }
        let wide = Double(web.frame.width)
        at(wide / 2, 400).tap(); sleep(4); note("film")
        XCTAssert(path.hasPrefix("/watch"), "opened"); XCTAssertEqual(box.count > 1 ? box[1] : -1, 0, "at the very top")
        at(wide / 2, 60).tap(); sleep(1); note("one tap"); XCTAssert(said.contains("fadein"), "the buttons come with one tap"); shot("keys")
        at(wide / 2, 60).tap(); sleep(1); note("another"); XCTAssertFalse(said.contains("fadein"), "and go with the next")
        // Pulled down: small, and the list is back.
        at(wide / 2, 90).press(forDuration: 0.03, thenDragTo: at(wide / 2 + 30, 420), withVelocity: 900, thenHoldForDuration: 0); sleep(3); note("small"); shot("small")
        XCTAssert(path.hasPrefix("/tele"), "the list"); XCTAssert(box.count == 4 && box[2] < Int(wide * 0.7) && box[1] > 200, "\(box)"); XCTAssert(said.contains("plays"), "it goes on")
        web.swipeUp(velocity: .slow); sleep(2); note("scrolled"); let was = box
        guard was.count == 4, was[2] > 40 else { return XCTFail("no small film") }
        let mid = at(Double(was[0] + was[2] / 2), Double(was[1]) + Double(was[3]) * 0.6)
        mid.press(forDuration: 0.03, thenDragTo: at(40, 200), withVelocity: 800, thenHoldForDuration: 0.1); sleep(2); note("moved"); XCTAssert(box.count == 4 && box[0] < 20 && box[1] < 300, "\(box)"); shot("moved")
        at(Double(box[0] + box[2] / 2), Double(box[1]) + Double(box[3]) * 0.6).tap(); sleep(3); note("large again")
        XCTAssert(path.hasPrefix("/watch"), "its page"); XCTAssertEqual(box.count > 1 ? box[1] : -1, 0)
        // Pulled up: sideways and alone; down again, and it is over.
        at(wide / 2, 170).press(forDuration: 0.03, thenDragTo: at(wide / 2, 20), withVelocity: 900, thenHoldForDuration: 0); sleep(4); note("sideways"); shot("flat")
        let alone = app.descendants(matching: .any)["phonefilm"].firstMatch
        XCTAssert(alone.exists, "alone"); XCTAssertGreaterThan(app.frame.width, app.frame.height, "sideways")
        let f = app.frame
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).doubleTap(); usleep(200_000); shot("leap"); sleep(1); note("ten on")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.03, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)), withVelocity: 900, thenHoldForDuration: 0); sleep(4); note("upright"); shot("back")
        XCTAssertFalse(alone.exists); XCTAssertLessThan(app.frame.width, f.width, "upright again")
        // The arrow does the same as pulling.
        if !said.contains("fadein") { at(wide / 2, 60).tap(); sleep(1) }; note("keys"); at(26, 26).tap(); sleep(3); note("by the arrow"); XCTAssert(path.hasPrefix("/tele"), "the list")
        guard box.count == 4 else { return }
        at(Double(box[0] + box[2]) - 20, Double(box[1]) + 20).tap(); sleep(2); note("closed"); XCTAssertEqual(box.count > 2 ? box[2] : -1, 0, "gone")
    }
}
