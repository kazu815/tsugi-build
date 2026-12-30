import XCTest

/// Taps for the made-up sites (shield/bench). The app says where; real fingers are only had here.
@MainActor
final class BenchTests: XCTestCase {
    private func get(_ what: String) async -> String {
        guard let (data, _) = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:8099/bench/\(what)")!) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func testSites() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-bench", "8099", "-steady", "YES"]
        app.launch()
        let zero = app.coordinate(withNormalizedOffset: .zero)
        var last = "", end = Date.now + 420, at = "", moved = Date.now
        while Date.now < end {
            // One that is stuck for long won't get anywhere.
            let now = await get("at") + "\(await get("result").count)"
            if now != at { at = now; moved = .now } else if moved.timeIntervalSinceNow < -70 { break }
            let tap = await get("tap")
            if tap != last, !tap.isEmpty {
                last = tap
                let n = tap.split(separator: " ").compactMap { Double($0) }
                if n.count == 3 {
                    zero.withOffset(CGVector(dx: n[1], dy: n[2])).tap()
                    var r = URLRequest(url: URL(string: "http://127.0.0.1:8099/bench/tapped")!)
                    r.httpMethod = "POST"
                    r.httpBody = Data("\(Int(n[0]))".utf8)
                    _ = try? await URLSession.shared.data(for: r)
                }
            }
            if await get("result").contains("\nend\n") { end = .distantPast }
            try await Task.sleep(for: .milliseconds(120))
        }
        let bad = await get("result").split(separator: "\n").filter { $0.hasPrefix("NG") }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) not as they should be")
        XCTAssertEqual(end, .distantPast, "didn't get through, stuck at \(at)")
    }
}
