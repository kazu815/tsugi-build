import XCTest

/// Real fingers on YouTube's page for telephones. Only numbers and names of its parts, no pictures.
@MainActor
final class TapPhoneTests: XCTestCase {
    private func start(_ show: String, _ more: [String]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        for f in ["aim", "tapped", "probe"] { try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/\(f).txt") }
        let app = XCUIApplication(); if app.state != .notRunning { app.terminate(); sleep(3) }
        app.launchArguments = ["-demo", "browser", "-show", "probe", "-probe", show, "-steady", "YES", "-browser.bare", "NO", "-browser.side", "NO"] + more
        app.launch(); return app
    }
    private func read(_ f: String) -> String { (try? String(contentsOfFile: "/tmp/tsugi-shots/\(f).txt", encoding: .utf8)) ?? "" }
    func test1Built() {
        _ = start("built", []); for _ in 0..<150 where !read("probe").hasSuffix("done") { sleep(2) }
        XCTAssert(read("probe").hasSuffix("done"))
    }
    /// How YouTube's page puts its player away when a film's page is left.
    func test5Code() {
        _ = start("code", ["-words", "_.Vp=;Application.create;player-initialized;fab=;MWEB_STICKY_PLAYER"]); for _ in 0..<100 where !read("probe").hasSuffix("done") { sleep(2) }
        XCTAssert(read("probe").hasSuffix("done"))
    }
    private func taps(_ name: String, _ n: Int, _ more: [String], single: Bool = false) {
        let app = start(single ? "count" : "taps", more); var did = -1
        let end = Date.now + (single ? 75 : 330)
        while Date.now < end, did < n {
            let a = read("aim").split(separator: " ").compactMap { Int($0) }
            guard a.count == 3, a[0] > did else { usleep(100_000); continue }
            did = a[0]
            let p = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: a[1], dy: a[2])), way = single ? "one" : ["one", "two", "again"][did % 3]
            switch way { case "two": p.doubleTap(); case "again": p.tap(); p.tap(); p.tap(); default: p.tap() }
            try? "\(did) \(way)".write(toFile: "/tmp/tsugi-shots/tapped.txt", atomically: true, encoding: .utf8)
        }
        sleep(single ? 4 : 12); try? read("probe").write(toFile: "/tmp/tsugi-shots/taps-\(name).txt", atomically: true, encoding: .utf8)
        print("note taps", name, read("probe").split(separator: "\n").map { $0.split(separator: "|").prefix(2).joined(separator: " ") }.joined(separator: "; "))
    }
    func test2Taps() { taps("all", 15, []) }
    func test3Without() { taps("nohands", 9, ["-browser.twice", "NO", "-browser.hover", "NO"]) }
    /// Single taps only, each time without another part of Tsugi, and at last without all of them.
    func test4Parts() {
        let all = "youtube.js,hold.js,video.js,skip.js,hear.js,rapid.js,watch.js,sound.js,page.js,shield.js,tube.js,chat.js,full.js,passkey.js,passline.js,code.js"
        for (name, w) in [("whole", ""), ("bare", all + ",rest,twice"), ("scripts", all), ("gestures", "rest,twice"), ("youtube", "youtube.js"), ("hold", "hold.js"), ("shield", "shield.js,page.js"), ("video", "video.js,skip.js,hear.js,sound.js")] { taps(name, 30, ["-without", w], single: true) }
    }
}
