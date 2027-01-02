import XCTest

/// Through the browser as a person would go: type, read, look at the shield, tabs, a film's
/// speed, the signing screen and back.
@MainActor
final class WalkTests: XCTestCase {
    func testWalk() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-steady", "YES", "-spun", "YES"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        func enter(_ s: String) {
            any("place").tap()
            let field = any("address")
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.typeText(s + "\n")
        }
        XCTAssertTrue(any("search").waitForExistence(timeout: 60))
        sleep(3)
        enter("http://127.0.0.1:8099/stone")
        XCTAssertTrue(app.webViews.staticTexts["黒曜石"].firstMatch.waitForExistence(timeout: 40))
        sleep(1)
        any("shield").tap()
        XCTAssertTrue(app.buttons["ふつう"].waitForExistence(timeout: 10))
        sleep(1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.9)).tap()
        any("tabs").tap()
        XCTAssertTrue(any("newtab").waitForExistence(timeout: 10))
        sleep(1)
        any("newtab").tap()
        sleep(1)
        enter("http://127.0.0.1:8099/film")
        let film = app.buttons["動画の操作"]
        XCTAssertTrue(film.waitForExistence(timeout: 25))
        sleep(1)
        film.tap()
        XCTAssertTrue(app.buttons["×2"].waitForExistence(timeout: 10))
        for s in ["×2", "×5"] { app.buttons[s].tap(); sleep(1) }
        // Pulled small, only the ring is left of it.
        // As high as wide: that is what the ring stands for.
        let corner = any("resize"), left = any("deck").frame.minX, top = any("deck").frame.minY
        let from = corner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), at = corner.frame
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: left + 160 - at.midX, dy: top + 160 - at.midY)))
        sleep(1)
        XCTAssertTrue(any("middle").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["×2"].exists)
        any("shut").tap()
        sleep(1)
        XCTAssertFalse(any("deck").exists, "the panel is gone")
        any("tabs").tap()
        sleep(2)
        let crosses = app.buttons.matching(NSPredicate(format: "label == '閉じる'")).allElementsBoundByIndex.map(\.frame)
        print("note crosses", crosses, "done", app.buttons["完了"].exists)
        // XCTest may take the whole card for the key's place; the key itself is at its upper right corner.
        if let c = crosses.first { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: c.maxX - 22, dy: c.minY + 20)).tap() }
        sleep(2)
        app.buttons["完了"].tap()
        any("menu").tap()
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'アプリの期限'")).firstMatch.tap()
        XCTAssertTrue(any("ring").waitForExistence(timeout: 15))
        sleep(2)
        any("tobrowser").tap()
        XCTAssertTrue(any("place").waitForExistence(timeout: 10))
        sleep(1)
    }
}
