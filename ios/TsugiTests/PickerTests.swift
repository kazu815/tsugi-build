import XCTest

/// The file picker all the way: a file is picked, copied and looked into. The only file at hand is
/// the note Tsugi leaves in its folder, so what has to come back is that it's of no use. That it
/// works here says little about an app that a PC has signed, which is why sharing comes first.
@MainActor
final class PickerTests: XCTestCase {
    func testThePickerHandsAFileOver() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "picker", "-steady", "YES"]
        app.launch()
        func thing(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        let note = thing("ここにファイルを置いて")
        if !note.waitForExistence(timeout: 15) {
            for name in ["Browse", "On My iPad", "Tsugi"] where thing(name).exists && !note.exists { thing(name).tap(); sleep(2) }
        }
        if !note.exists { print(app.debugDescription) }
        XCTAssertTrue(note.exists)
        note.tap()
        for name in ["Open", "開く"] where app.buttons[name].exists { app.buttons[name].tap() }
        XCTAssertTrue(app.alerts.staticTexts["接続用ファイルでも、ゲームのIPAでもないようです。"].waitForExistence(timeout: 20))
    }
}
