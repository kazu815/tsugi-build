import XCTest

/// Away to the Home screen while a film plays, and back.
@MainActor
final class AwayTests: XCTestCase {
    /// Two minutes of a film with Tsugi left three times. After each return it can be touched at once.
    func testALongFilm() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let file = URL(filePath: "/tmp/tsugi-shots/long.txt")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "long", "-steady", "YES"]
        app.launch()
        let menu = app.descendants(matching: .any)["menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        sleep(20)
        for i in 1...3 {
            XCUIDevice.shared.press(.home)
            sleep(6)
            app.activate()
            sleep(1)
            menu.tap()
            sleep(2)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/long-\(i).png"))
            XCTAssertTrue(app.descendants(matching: .any)["menupanel"].firstMatch.waitForExistence(timeout: 6), "touched after return \(i)")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).tap()
            sleep(12)
        }
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: file.path) { sleep(2) }
        let said = try String(contentsOf: file, encoding: .utf8)
        let n = said.split(whereSeparator: { !$0.isNumber }).prefix(3).compactMap { Int($0) }
        XCTAssertGreaterThan(n[0], 60, said)
        XCTAssertLessThan(n[1], n[0] / 8, said)
    }

    /// WebKit's clear window for a film was left over all of Tsugi: nothing could be touched any more.
    func testTsugiCanBeTouchedAfterComingBack() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "stuck", "-steady", "YES"]
        app.launch()
        let place = app.descendants(matching: .any)["place"].firstMatch, address = app.descendants(matching: .any)["address"].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 40))
        sleep(12)
        place.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // On a slow Mac the window isn't there yet, and the tap goes through.
        _ = address.waitForExistence(timeout: 2)
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.activate()
        sleep(3)
        place.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        address.typeText("http://127.0.0.1:8099/stone\n")
        XCTAssertTrue(app.webViews.staticTexts["黒曜石"].firstMatch.waitForExistence(timeout: 20))
    }
}
