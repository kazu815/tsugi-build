import XCTest

/// The four looks, one after another, and how pages change in the two that draw it themselves.
/// Runs while the walk is filmed, because what matters here is how it moves.
@MainActor
final class SkinTests: XCTestCase {
    private func shot(_ name: String) {
        let folder = URL(filePath: "/tmp/tsugi-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
    }

    private func start(_ skin: String, _ arguments: [String]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-skin", skin, "-steady", "YES"] + arguments
        app.launch()
        return app
    }

    func test1Looks() {
        for skin in ["liquid", "comb", "lumen"] {
            for show in ["start", "menu", "settings"] {
                _ = start(skin, ["-demo", "browser", "-show", show])
                sleep(show == "menu" ? 9 : 5)
                shot("skin-\(skin)-\(show)")
            }
            _ = start(skin, ["-demo", "home"])
            sleep(4)
            shot("skin-\(skin)-home")
        }
    }

    func test2Turns() {
        for skin in ["liquid", "comb"] {
            let app = start(skin, ["-demo", "browser", "-show", "pair"])
            sleep(11)
            let page = app.windows.firstMatch
            func at(_ x: Double) -> XCUICoordinate { page.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.55)) }
            // Pulled halfway, held, and let go; then half as far, and it goes back.
            at(0.005).press(forDuration: 0.05, thenDragTo: at(0.55), withVelocity: 500, thenHoldForDuration: 1)
            sleep(3)
            shot("turn-\(skin)-back")
            at(0.995).press(forDuration: 0.05, thenDragTo: at(0.85), withVelocity: 300, thenHoldForDuration: 1)
            sleep(2)
            shot("turn-\(skin)-stayed")
            app.buttons["進む"].firstMatch.tap()
            sleep(4)
            shot("turn-\(skin)-arrow")
        }
    }

    /// Changing the look with the settings open changes everything at once and closes nothing.
    func test3Choosing() {
        let app = start("obsidian", ["-demo", "browser", "-show", "settings"])
        let comb = app.buttons["skin-comb"].firstMatch
        XCTAssertTrue(comb.waitForExistence(timeout: 15))
        comb.tap()
        // iPadOS says that the icon has changed.
        let ok = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["OK"].firstMatch
        if ok.waitForExistence(timeout: 3) { ok.tap() } else if app.buttons["OK"].exists { app.buttons["OK"].tap() }
        sleep(1)
        XCTAssertTrue(comb.exists)
        shot("skin-chosen")
    }
}
