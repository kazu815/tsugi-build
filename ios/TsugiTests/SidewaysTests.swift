import XCTest

/// Every screen with the iPad on its side, turned while something is open, and in small windows.
/// The pictures go to /tmp/tsugi-shots on the Mac.
@MainActor
final class SidewaysTests: XCTestCase {
    private let folder = URL(filePath: "/tmp/tsugi-shots")

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
    }

    private func start(_ show: String, _ more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES"] + more
        app.launch()
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Nothing may stick out of the window.
    private func inside(_ e: XCUIElement, _ app: XCUIApplication, _ window: CGSize? = nil, line: UInt = #line) {
        let all = app.frame, w = window ?? all.size
        let room = CGRect(x: all.midX - w.width / 2, y: all.midY - w.height / 2, width: w.width, height: w.height).insetBy(dx: -1, dy: -1)
        XCTAssertTrue(e.exists && room.contains(e.frame), "\(e.frame) isn't in \(room)", line: line)
    }

    func test1Sideways() {
        XCUIDevice.shared.orientation = .landscapeLeft
        for (show, wait) in [("start", 5), ("strip", 14), ("tabs", 25), ("film", 7), ("shield", 13), ("menu", 9), ("settings", 4), ("library", 4)] {
            let app = start(show)
            sleep(UInt32(wait))
            XCTAssertGreaterThan(app.frame.width, app.frame.height)
            for id in ["deck", "shieldpanel", "menupanel"] where any(app, id).exists { inside(any(app, id), app) }
            shot("side-\(show)")
        }
    }

    /// Turned with the menu open, then back.
    func test2Turning() {
        XCUIDevice.shared.orientation = .portrait
        let app = start("film")
        XCTAssertTrue(any(app, "deck").waitForExistence(timeout: 20))
        for (i, way) in [UIDeviceOrientation.landscapeRight, .portrait].enumerated() {
            XCUIDevice.shared.orientation = way
            sleep(2)
            XCTAssertTrue(any(app, "deck").exists)
            inside(any(app, "deck"), app)
            shot("turn-\(i)")
        }
    }

    func test3Windows() {
        XCUIDevice.shared.orientation = .landscapeLeft
        for (show, size) in [("start", CGSize(width: 900, height: 560)), ("start", CGSize(width: 380, height: 700)), ("menu", CGSize(width: 580, height: 480)), ("shield", CGSize(width: 900, height: 420)), ("film", CGSize(width: 560, height: 520))] {
            let app = start(show, ["-window", "\(Int(size.width))x\(Int(size.height))"])
            sleep(show == "shield" ? 13 : show == "menu" ? 9 : 6)
            for id in ["deck", "shieldpanel", "menupanel"] where any(app, id).exists { inside(any(app, id), app, size) }
            shot("window-\(show)-\(Int(size.width))")
        }
    }

    func test4Upload() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = start("upload")
        let input = app.webViews.buttons.firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        input.tap()
        let file = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '見本のメモ'")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 8))
        shot("side-upload")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'renamed'")).firstMatch.exists)
        file.tap()
        XCTAssertTrue(app.webViews.staticTexts["届いた：見本のメモ.txt 6"].waitForExistence(timeout: 8))
    }
}
