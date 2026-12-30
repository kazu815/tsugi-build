import XCTest

/// Fingers on the real ring, with made-up apps behind it.
@MainActor
final class RingTests: XCTestCase {
    private var app: XCUIApplication!
    private var ring: XCUIElement { app.descendants(matching: .any)["ring"].firstMatch }

    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ demo: String) {
        app = XCUIApplication()
        app.launchArguments = ["-demo", demo, "-spun", "NO", "-steady", "YES"]
        app.launch()
        XCTAssertTrue(ring.waitForExistence(timeout: 90))
    }

    private var runs: String { ring.value as? String ?? "" }

    /// From one point of the ring to another; 0…1 across its frame.
    private func drag(_ a: CGVector, _ b: CGVector, _ speed: Double) {
        ring.coordinate(withNormalizedOffset: a)
            .press(forDuration: 0, thenDragTo: ring.coordinate(withNormalizedOffset: b), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: 0)
    }

    private func flick() { drag(CGVector(dx: 0.22, dy: 0.2), CGVector(dx: 0.86, dy: 0.24), 4000) }

    func test1TouchesDoNotStartIt() {
        open("spin")
        ring.tap()
        ring.press(forDuration: 0.7)
        flick()
        sleep(3)
        drag(CGVector(dx: 0.3, dy: 0.17), CGVector(dx: 0.7, dy: 0.17), 150)
        sleep(2)
        XCTAssertEqual(runs, "0")
        XCTAssertFalse(app.buttons["中止"].exists)
    }

    func test2SpinningStartsItOnce() {
        open("spin")
        sleep(1)
        for _ in 0..<12 {
            flick()
            if app.buttons["中止"].exists { break }
        }
        XCTAssertEqual(runs, "1")
        // Going on with it must not start another one.
        flick(); flick()
        XCTAssertTrue(app.staticTexts["2個のアプリの期限を延ばしました。"].waitForExistence(timeout: 25))
        sleep(4)
        XCTAssertEqual(runs, "1")
        XCTAssertFalse(app.buttons["中止"].exists)
    }

    func test3AFailureSaysWhy() {
        open("failing")
        app.buttons["いま更新する"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 25))
        XCTAssertTrue(app.alerts.firstMatch.staticTexts["Wi-Fiにつないでから、もう一度試してください。"].exists)
        app.alerts.firstMatch.buttons["OK"].tap()
        sleep(2)
        XCTAssertEqual(runs, "1")
    }

    func test4WithoutSetupItOnlyTurns() {
        open("new")
        for _ in 0..<5 { flick() }
        sleep(1)
        XCTAssertEqual(runs, "0")
    }
}
