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
