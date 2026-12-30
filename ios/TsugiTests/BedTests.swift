import XCTest

/// Watching while lying down, with made-up eyes: there is no camera in the simulator.
@MainActor
final class BedTests: XCTestCase {
    private func start(_ more: [String]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        // Lying on the side, the head turned by 50 degrees.
        app.launchArguments = ["-demo", "browser", "-show", "bed", "-steady", "YES", "-lie", "319.454,1268.576,1811.714,0.64279,0.76604,0"] + more
        app.launch()
        return app
    }
    private func keep(_ name: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/tsugi-shots/\(name).png"))
    }

    func test1TheFilmAlone() {
        let app = start([])
        func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(any("bed").waitForExistence(timeout: 50))
        XCTAssertTrue(any("near").waitForExistence(timeout: 12))
        keep("bed-keys")
        sleep(6)
        keep("bed-film")
        XCTAssertFalse(any("bedend").exists)
        any("bed").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(any("bedend").waitForExistence(timeout: 3))
        // Where it is drawn, there it is touched: near the upper left corner of the turned film.
        any("bedend").tap()
        sleep(2)
        XCTAssertFalse(any("bed").exists)
        XCTAssertTrue(any("place").isHittable)
        keep("bed-after")
    }

    func test2AllOfTheBrowser() {
        let app = start(["-browser.bedNear", "NO"])
        func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(any("place").waitForExistence(timeout: 40))
        sleep(14)
        keep("bed-whole")
        any("place").tap()
        XCTAssertTrue(any("address").waitForExistence(timeout: 5))
        keep("bed-typing")
        any("address").typeText("http://127.0.0.1:8099/stone\n")
        XCTAssertTrue(app.webViews.staticTexts["黒曜石"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        keep("bed-page")
    }
}
