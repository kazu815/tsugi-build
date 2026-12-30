import XCTest

/// Only looks: starts Tsugi in one state after the other and takes a picture. Asks for nothing on
/// the screen, which these Macs often don't answer in time.
@MainActor
final class LookTests: XCTestCase {
    func testLooks() {
        XCUIDevice.shared.orientation = .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        for (show, more, wait) in [("film", [], 24), ("bed", ["-lie", "319.454,1268.576,1811.714,0.64279,0.76604,0"], 30), ("menu", [], 20), ("folders", [], 34), ("settings", [], 10)] as [(String, [String], UInt32)] {
            let app = XCUIApplication()
            app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES"] + more
            app.launch()
            sleep(wait)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/look-\(show).png"))
            XCTAssertEqual(app.state, .runningForeground, show)
        }
    }
}
