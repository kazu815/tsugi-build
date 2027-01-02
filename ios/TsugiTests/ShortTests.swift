import XCTest

/// Shorts of our own in YouTube's place: pushed off from the middle, the next one by itself, and the
/// window with the speed.
@MainActor
class ShortBase: XCTestCase {
    private var said: [String] { ((try? String(contentsOfFile: "/tmp/tsugi-shots/short.txt", encoding: .utf8)) ?? "").split(separator: " ").map(String.init) }
    private func now(_ k: String) -> String { let s = said; return s.firstIndex(of: k).flatMap { s.indices.contains($0 + 1) ? s[$0 + 1] : nil } ?? "-" }
    private func until(_ s: Double, _ is_: () -> Bool) -> Bool { let end = Date.now + s; while Date.now < end { if is_() { return true }; usleep(200_000) }; return is_() }
    private func shot(_ name: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/short-\(name).png")) }

    func all(_ phone: Bool, _ skin: String) {
        XCUIDevice.shared.orientation = phone ? .portrait : .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/short.txt")
        let app = XCUIApplication()
        // As it may have been left: small, and somewhere else.
        app.launchArguments = ["-demo", "browser", "-show", "short", "-steady", "YES", "-browser.bare", "NO", "-skin", skin]
        app.launch()
        func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        XCTAssert(until(200) { now("at").hasPrefix("/shorts/") && now("playing") == "true" }, "\(said)"); sleep(3); print("note start", said.joined(separator: " "))
        // Off, it stays where it is.
        let first = now("at"); sleep(7); XCTAssertEqual(now("at"), first, "stays")
        // The window with the speed.
        func open() { if phone || skin == "plain" { any("deck").tap() } else { app.buttons["動画の操作"].firstMatch.tap() } }
        open(); sleep(2); shot("meter-" + skin)
        let deck = app.buttons["×2"].firstMatch; XCTAssert(deck.waitForExistence(timeout: 8), "with its keys")
        if phone { XCTAssertFalse(any("resize").exists, "as large as it is"); XCTAssertFalse(any("carry").exists, "where it is") }
        else if skin != "plain" {
            // As small as on the picture it still has its keys; only much smaller is the ring alone.
            let corner = any("resize"), d = any("carry").frame, at = corner.frame, from = corner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: d.midX + 145 - at.midX, dy: d.minY + 340 - at.midY))); sleep(2); shot("meter-small"); XCTAssert(app.buttons["×2"].exists, "keys at this size")
        }
        let key = app.switches["onward"].firstMatch; XCTAssert(key.waitForExistence(timeout: 5), "the switch")
        key.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1); XCTAssertEqual(now("onward"), "true"); shot("meter-on")
        XCTAssert(until(45) { now("at") != first }, "the next one"); print("note next", said.joined(separator: " "))
        if any("shut").exists { any("shut").tap() } else { open() }; sleep(1)
        // From the middle to the right: gone. Up and down is YouTube's.
        let w = app.webViews.firstMatch.frame
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: w.minX + w.width * x, dy: w.minY + w.height * y)) }
        at(0.5, 0.45).press(forDuration: 0.03, thenDragTo: at(0.56, 0.45), withVelocity: 200, thenHoldForDuration: 0.3); sleep(2); XCTAssert(now("at").hasPrefix("/shorts/"), "a little is not enough")
        at(0.5, 0.45).press(forDuration: 0.03, thenDragTo: at(0.95, 0.47), withVelocity: 1100, thenHoldForDuration: 0)
        XCTAssert(until(8) { !now("at").hasPrefix("/shorts/") }, "pushed off: \(said)"); print("note off", said.joined(separator: " ")); shot("off")
    }
}
final class ShortTests: ShortBase {
    func test1Pad() { all(false, "obsidian") }
}
final class ShortPhoneTests: ShortBase {
    func test1Phone() { all(true, "liquid") }
    func test2Plain() { all(true, "plain") }
}
