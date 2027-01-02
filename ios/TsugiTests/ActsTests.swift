import XCTest

/// The row of buttons below a film on YouTube's own page, only in numbers and names of its parts.
@MainActor
final class ActsTests: XCTestCase {
    /// A film made small, and the next one opened from the list behind it, with real fingers.
    func test2Mini() {
        XCUIDevice.shared.orientation = .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        for f in ["probe", "aim", "tapped"] { try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/\(f).txt") }
        func read(_ f: String) -> String { (try? String(contentsOfFile: "/tmp/tsugi-shots/\(f).txt", encoding: .utf8)) ?? "" }
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "probe", "-probe", "mini", "-steady", "YES", "-browser.bare", "NO"]
        app.launch(); var did = 0
        let end = Date.now + 260
        while Date.now < end, !read("probe").hasSuffix("done") {
            let a = read("aim").split(separator: " ").compactMap { Int($0) }
            guard a.count == 3, a[0] > did else { usleep(60_000); continue }
            did = a[0]; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: a[1], dy: a[2])).tap()
            try? "\(did) done".write(toFile: "/tmp/tsugi-shots/tapped.txt", atomically: true, encoding: .utf8)
        }
        XCTAssert(read("probe").hasSuffix("done")); print("note mini", did)
    }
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
