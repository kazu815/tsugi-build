import XCTest

/// Real fingers on YouTube's page for telephones. Only numbers and names of its parts, no pictures.
@MainActor
final class TapPhoneTests: XCTestCase {
    private func start(_ show: String, _ more: [String]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        for f in ["aim", "tapped", "probe"] { try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/\(f).txt") }
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "probe", "-probe", show, "-steady", "YES", "-browser.bare", "NO", "-browser.side", "NO"] + more
        app.launch(); return app
    }
    private func read(_ f: String) -> String { (try? String(contentsOfFile: "/tmp/tsugi-shots/\(f).txt", encoding: .utf8)) ?? "" }
    func test1Built() {
        _ = start("built", []); for _ in 0..<150 where !read("probe").hasSuffix("done") { sleep(2) }
        XCTAssert(read("probe").hasSuffix("done"))
    }
    private func taps(_ name: String, _ n: Int, _ more: [String]) {
        let app = start("taps", more); var did = -1
        let end = Date.now + 330
        while Date.now < end, did < n {
            let a = read("aim").split(separator: " ").compactMap { Int($0) }
            guard a.count == 3, a[0] > did else { usleep(100_000); continue }
            did = a[0]
            let p = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: a[1], dy: a[2])), way = ["one", "two", "again"][did % 3]
            switch way { case "two": p.doubleTap(); case "again": p.tap(); p.tap(); p.tap(); default: p.tap() }
            try? "\(did) \(way)".write(toFile: "/tmp/tsugi-shots/tapped.txt", atomically: true, encoding: .utf8)
        }
        sleep(12); try? read("probe").write(toFile: "/tmp/tsugi-shots/taps-\(name).txt", atomically: true, encoding: .utf8)
        print("note taps", name, read("probe").split(separator: "\n").map { $0.split(separator: "|").prefix(2).joined(separator: " ") }.joined(separator: "; "))
    }
    func test2Taps() { taps("all", 15, []) }
    func test3Without() { taps("nohands", 9, ["-browser.twice", "NO", "-browser.hover", "NO"]) }
}
