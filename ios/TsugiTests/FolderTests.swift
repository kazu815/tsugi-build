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
}
