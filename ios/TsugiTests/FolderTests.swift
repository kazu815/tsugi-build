import XCTest

/// Folders of tabs, and whether an extension runs.
@MainActor
final class FolderTests: XCTestCase {
    private func start(_ show: String) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "browser", "-show", show, "-steady", "YES"]
        app.launch()
        return app
    }
    private let place = URL(filePath: "/tmp/tsugi-shots")
    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: place.appending(path: name + ".png"))
    }

    func test1AnExtensionRuns() throws {
        let file = place.appending(path: "trial.txt")
        try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        _ = start("trial")
        for _ in 0..<90 where !FileManager.default.fileExists(atPath: file.path) { sleep(2) }
        sleep(2)
        shot("trial")
        let said = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(said.split(separator: "\n").filter { $0.hasPrefix("動いた") }.count, 6, said)
    }

    func test2TheRow() {
        let app = start("folders")
        let folders = app.descendants(matching: .any).matching(identifier: "folder")
        XCTAssertTrue(folders.firstMatch.waitForExistence(timeout: 60))
        sleep(4)
        shot("folders-row")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "フォルダ、動画素材")).firstMatch.tap()
        sleep(2)
        shot("folders-open")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "フォルダ、ニュース")).firstMatch.exists)
    }

    /// Held long and let go over an empty place, a tab is outside of its folder.
    func test4Out() {
        let app = start("shelf")
        let folder = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "フォルダ、動画素材")).firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 60)); sleep(14)
        let before = folder.label, rail = app.descendants(matching: .any)["rail"].firstMatch.frame
        // The row under the folder's own is its first tab, whatever its page is called by now.
        let tab = CGRect(x: 40, y: folder.frame.maxY + 6, width: 120, height: 40)
        print("note out", before, rail, folder.frame)
        let zero = app.coordinate(withNormalizedOffset: .zero)
        zero.withOffset(CGVector(dx: tab.midX - 20, dy: tab.midY)).press(forDuration: 0.65, thenDragTo: zero.withOffset(CGVector(dx: rail.maxX - 30, dy: rail.maxY - 170)), withVelocity: 500, thenHoldForDuration: 1)
        sleep(3); shot("folders-out")
        print("note out after", folder.label)
        XCTAssertNotEqual(before, folder.label, "one less in the folder")
    }

    func test3TheColumn() {
        let app = start("shelf")
        let inner = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "フォルダ、ニュース")).firstMatch
        XCTAssertTrue(inner.waitForExistence(timeout: 60))
        sleep(4)
        shot("folders-column")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "フォルダ、動画素材")).firstMatch.tap()
        sleep(1)
        XCTAssertFalse(inner.exists, "what is in a shut folder is not to be seen")
        shot("folders-shut")
    }

    /// The cross on a card closes that page and nothing else: all pages stay in sight.
    func test5Cross() {
        let app = start("shelf"); sleep(20)
        app.descendants(matching: .any)["tabs"].firstMatch.tap()
        XCTAssertTrue(app.buttons["完了"].waitForExistence(timeout: 20)); sleep(5)
        let crosses = app.buttons.matching(NSPredicate(format: "label == '閉じる'"))
        let n = crosses.count
        print("note cross", n, crosses.firstMatch.frame)
        crosses.firstMatch.tap(); sleep(4); shot("cross")
        print("note cross after", crosses.count, app.buttons["完了"].exists)
        XCTAssertTrue(app.buttons["完了"].exists); XCTAssertEqual(crosses.count, n - 1)
    }
}
