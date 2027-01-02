import XCTest

/// The row of buttons below a film on YouTube's own page, only in numbers and names of its parts.
@MainActor
final class ActsTests: XCTestCase {
    func test1Row() {
        XCUIDevice.shared.orientation = .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        let file = "/tmp/tsugi-shots/probe.txt"; try? FileManager.default.removeItem(atPath: file)
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "probe", "-probe", "acts", "-steady", "YES", "-browser.bare", "NO"]
        app.launch()
        func said() -> String { (try? String(contentsOfFile: file, encoding: .utf8)) ?? "" }
        for _ in 0..<110 where !said().hasSuffix("done") { sleep(2) }
        XCTAssert(said().hasSuffix("done")); print("note acts", said().prefix(900).replacingOccurrences(of: "\n", with: " // "))
    }
}
