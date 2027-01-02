import XCTest

/// The row of buttons below a film on YouTube's own page, only in numbers and names of its parts.
@MainActor
class ActsTests: XCTestCase {
    /// Nothing more on an iPad. An iPhone that stands for one needs to be told.
    var more: [String] { [] }

    /// How much there is to see in the middle of the screen: next to nothing where it is all one colour.
    private func life() -> Int {
        guard let c = XCUIScreen.main.screenshot().image.cgImage else { return -1 }
        let w = 48, h = 32, wide = c.width > c.height
        guard let part = c.cropping(to: CGRect(x: 0, y: wide ? Double(c.height) * 0.16 : 0, width: Double(c.width) * (more.isEmpty ? 1 : 0.62), height: Double(c.height) * (wide ? 0.72 : 1))),
              let to = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return -1 }
        to.draw(part, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let raw = to.data else { return -1 }
        let px = UnsafeRawBufferPointer(start: raw, count: w * h), mean = px.reduce(0.0) { $0 + Double($1) } / Double(w * h)
        return Int((px.reduce(0.0) { $0 + pow(Double($1) - mean, 2) } / Double(w * h)).squareRoot() * 10)
    }
    private func mini(_ what: String, _ seconds: Double) {
        XCUIDevice.shared.orientation = .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        for f in ["probe", "aim", "tapped"] { try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/\(f).txt") }
        func read(_ f: String) -> String { (try? String(contentsOfFile: "/tmp/tsugi-shots/\(f).txt", encoding: .utf8)) ?? "" }
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "probe", "-probe", what, "-steady", "YES", "-browser.bare", "NO"] + more
        app.launch(); var did = 0, lives: [String] = [], last = ""
        let end = Date.now + seconds
        while Date.now < end, !read("probe").hasSuffix("done") {
            let a = read("aim").split(separator: " ").compactMap { Int($0) }
            guard a.count == 3, a[0] > did else {
                // What the screen shows beside what the page says of itself.
                let at = read("probe").split(separator: "\n").last.map { $0.split(separator: " ").prefix(3).joined(separator: " ") } ?? "", n = life(), now = "\(at) \(n / 20)"
                if now != last { last = now; lives.append("\(at): \(n)"); try? lives.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/lives.txt", atomically: true, encoding: .utf8) }
                usleep(60_000); continue
            }
            did = a[0]; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: a[1], dy: a[2])).tap()
            try? "\(did) done".write(toFile: "/tmp/tsugi-shots/tapped.txt", atomically: true, encoding: .utf8)
        }
        XCTAssert(read("probe").hasSuffix("done")); print("note \(what)", did)
    }
    /// A film made small, and the next one opened from the list behind it, with real fingers.
    func test2Mini() { mini("mini", 260) }
    /// The same after going back and forth many times.
    func test3Again() { mini("again", 320) }
    /// What lies beside the film comes with one finger, and begins below the bar; and the film's chapters.
    func test4Panels() { mini("panels", 300) }
    /// Tabs taken by a finger that rests: moved about in the column, out of a folder's own window, in the
    /// row on top and on the overview. Pages go on loading meanwhile.
    func test5Carry() {
        XCUIDevice.shared.orientation = .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        struct Spot { var name: String, home: String, x: Double, y: Double, w: Double, h: Double }
        func read() -> [Spot] {
            ((try? String(contentsOfFile: "/tmp/tsugi-shots/spots.txt", encoding: .utf8)) ?? "").split(separator: "\n").compactMap { l in
                let p = l.split(separator: " ").map(String.init), n = p.suffix(4).compactMap(Double.init)
                return p.count == 6 && n.count == 4 ? Spot(name: p[0], home: p[1], x: n[0], y: n[1], w: n[2], h: n[3]) : nil
            }
        }
        func tabs() -> [Spot] { read().filter { $0.name.hasPrefix("t") } }
        func order() -> String { tabs().map { $0.name + "@" + $0.home }.joined(separator: " ") }
        var log: [String] = []
        func say(_ s: String) { log.append(s); print("note carry", s); try? log.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/carry.txt", atomically: true, encoding: .utf8) }
        for show in ["shelf", "folders"] {
            try? FileManager.default.removeItem(atPath: "/tmp/tsugi-shots/spots.txt")
            let app = XCUIApplication()
            app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES", "-browser.bare", "NO"] + more
            app.launch()
            for _ in 0..<90 where tabs().count < 4 { usleep(500_000) }; sleep(2)
            say(show + ": " + order()); XCTAssert(tabs().count >= 4)
            let zero = app.coordinate(withNormalizedOffset: .zero)
            func carry(_ a: Spot, _ x: Double, _ y: Double, rest: Double = 0.34) { zero.withOffset(CGVector(dx: a.x - min(20, a.w / 6), dy: a.y)).press(forDuration: rest, thenDragTo: zero.withOffset(CGVector(dx: x, dy: y)), withVelocity: 500, thenHoldForDuration: 0.25); usleep(700_000) }
            var did = 0
            for i in 0..<10 {
                // One outside of the folders goes to the other end and back.
                let seen = tabs().filter { $0.w > 4 && $0.home == "-" }, old = order()
                guard seen.count > 1, let a = i % 2 == 0 ? seen.first : seen.last, let b = i % 2 == 0 ? seen.last : seen.first else { say("nothing to carry: " + order()); break }
                // Short and long rests: with the long one its menu is out by then.
                carry(a, show == "shelf" ? b.x : b.x + (i % 2 == 0 ? 0.3 : -0.3) * b.w, show == "shelf" ? b.y + (i % 2 == 0 ? 0.3 : -0.3) * b.h : b.y, rest: i % 5 == 4 ? 1.2 : 0.34)
                if order() != old { did += 1 } else { say("didn't move \(i): " + old) }
            }
            say("\(show) moved \(did) of 10"); XCTAssertEqual(did, 10)
            if show == "shelf" {
                app.buttons["railtoggle"].firstMatch.tap(); sleep(2)
                for i in 0..<3 {
                    guard let f = read().first(where: { $0.name == "f" && $0.home == "動画素材" }) else { say("no folder"); break }
                    let old = tabs().filter { $0.home == "動画素材" }.count
                    zero.withOffset(CGVector(dx: f.x, dy: f.y)).tap(); usleep(1_500_000)
                    guard old > 0, let a = tabs().first(where: { $0.home == "動画素材" && $0.w > 100 }) else { say("empty: " + order()); break }
                    // Onto the column, beside it, and over the page.
                    carry(a, i == 0 ? f.x : i == 1 ? f.x + 50 : 600, i == 2 ? 500 : f.y + 120)
                    let now = tabs().filter { $0.home == "動画素材" }.count
                    say("out \(i): \(old) -> \(now): " + order()); XCTAssertEqual(now, old - 1); sleep(1)
                }
                app.descendants(matching: .any)["tabs"].firstMatch.tap(); sleep(3)
                var moved = 0
                for i in 0..<4 {
                    let all = tabs(), old = order()
                    guard all.count > 2 else { break }
                    carry(all[i % 2 == 0 ? 0 : 2], all[i % 2 == 0 ? 2 : 0].x, all[i % 2 == 0 ? 2 : 0].y); if order() != old { moved += 1 }
                }
                say("cards moved \(moved) of 4"); XCTAssertEqual(moved, 4)
            }
            app.terminate()
        }
    }
    func test1Row() {
        XCUIDevice.shared.orientation = .landscapeLeft
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        let file = "/tmp/tsugi-shots/probe.txt"; try? FileManager.default.removeItem(atPath: file)
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", "probe", "-probe", "acts", "-steady", "YES", "-browser.bare", "NO"] + more
        app.launch()
        func said() -> String { (try? String(contentsOfFile: file, encoding: .utf8)) ?? "" }
        for _ in 0..<110 where !said().hasSuffix("done") { sleep(2) }
        XCTAssert(said().hasSuffix("done")); print("note acts", said().prefix(900).replacingOccurrences(of: "\n", with: " // "))
    }
}

/// The same on an iPhone that shows an iPad's screen: a simulated iPad often takes half an hour to start.
@MainActor
final class PadPhoneTests: ActsTests {
    override var more: [String] { ["-pad", "YES"] }
}
