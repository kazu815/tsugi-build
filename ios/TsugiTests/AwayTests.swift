import XCTest

/// Away to the Home screen while a film plays, and back.
@MainActor
final class AwayTests: XCTestCase {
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
        XCTAssertFalse(address.waitForExistence(timeout: 2), "the window that was laid over it takes the tap")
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
