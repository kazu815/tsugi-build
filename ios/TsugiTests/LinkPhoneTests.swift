import XCTest

/// The link from Safari to Tsugi: switched on in Settings, then a link that comes from outside.
@MainActor
final class LinkPhoneTests: XCTestCase {
    private var said: [String] = []
    private func tell(_ s: String) { print("note", s); said.append(s); try? said.joined(separator: "\n").write(toFile: "/tmp/tsugi-shots/link.txt", atomically: true, encoding: .utf8) }
    private func shot(_ name: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/tsugi-shots/link-\(name).png")) }
    private func find(_ app: XCUIApplication, _ names: [String], _ times: Int = 7) -> XCUIElement? {
        for k in 0..<times {
            for n in names { for q in [app.cells, app.buttons, app.switches, app.staticTexts] { let e = q.matching(NSPredicate(format: "label ==[c] %@ OR label BEGINSWITH[c] %@", n, n + ",")).firstMatch; if e.exists, e.isHittable { return e } } }
            if k > 0 { app.swipeUp(velocity: .slow) }; usleep(700_000)
        }
        return nil
    }
    private func dump(_ app: XCUIApplication, _ name: String) { try? app.debugDescription.write(toFile: "/tmp/tsugi-shots/link-\(name).txt", atomically: true, encoding: .utf8); shot(name) }

    func test1On() {
        XCUIDevice.shared.orientation = .portrait
        try? FileManager.default.createDirectory(atPath: "/tmp/tsugi-shots", withIntermediateDirectories: true)
        let app = XCUIApplication(); app.launchArguments = ["-demo", "home"]; app.launch(); sleep(6); app.terminate()
        let all = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        all.launch(); sleep(5)
        for (step, names) in [("apps", ["アプリ", "Apps"]), ("safari", ["Safari"]), ("list", ["機能拡張", "拡張機能", "Extensions"]), ("ours", ["Tsugiで開く"])] {
            guard let e = find(all, names, step == "ours" ? 5 : 10) else { tell("no \(step)"); dump(all, "no-" + step); return XCTFail(step) }
            e.tap(); sleep(3); tell("went \(step)")
        }
        dump(all, "ours")
        let s = all.switches.firstMatch
        for k in 0..<5 where s.exists && s.value as? String != "1" { if k % 2 == 0 { s.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() } else if s.switches.firstMatch.exists { s.switches.firstMatch.tap() } else { s.tap() }; sleep(3) }
        tell("switch \(s.exists ? "\(s.value ?? "-")" : "none")"); guard s.value as? String == "1" else { dump(all, "no-switch"); return XCTFail("not switched on") }
        if let e = find(all, ["すべてのWebサイト", "その他のWebサイト", "All Websites", "Other Websites"], 4) { e.tap(); sleep(2); if let y = find(all, ["許可", "Allow"], 2) { y.tap(); sleep(2); tell("allowed") }; dump(all, "allow") } else { tell("no permission row"); dump(all, "on") }
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for k in 0..<4 {
            if k == 3 { app.terminate(); sleep(2) }
            let began = Date.now
            XCUIDevice.shared.system.open(URL(string: "http://127.0.0.1:8099/\(["stone", "news", "shop", "head"][k])")!)
            var line = "open \(k)", came = false, asked = 0
            while Date.now < began + 30 {
                if app.state == .runningForeground { came = true; break }
                for a in [safari, board] { for n in ["開く", "Open"] { let b = a.buttons[n].firstMatch; if b.exists, b.isHittable { if asked == 0 { shot("ask\(k)") }; b.tap(); asked += 1; sleep(1) } } }
                usleep(200_000)
            }
            line += " came \(came) after \(String(format: "%.1f", Date.now.timeIntervalSince(began))) asked \(asked)"; sleep(3)
            line += " page \(app.webViews.staticTexts.firstMatch.exists ? app.webViews.staticTexts.firstMatch.label.prefix(20) : "-")"
            tell(line); shot("came\(k)"); if !came { dump(safari, "safari\(k)") }
            XCUIDevice.shared.press(.home); sleep(2)
        }
        safari.activate(); sleep(3); dump(safari, "left")
    }
}
