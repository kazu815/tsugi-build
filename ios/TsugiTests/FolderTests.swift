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
        let app = start("trial")
        let steps = app.descendants(matching: .any).matching(identifier: "trialstep")
        for _ in 0..<40 where steps.count < 6 { sleep(2) }
        let said = steps.allElementsBoundByIndex.map(\.label)
        shot("trial")
        try said.joined(separator: "\n").write(to: place.appending(path: "trial.txt"), atomically: true, encoding: .utf8)
        XCTAssertEqual(said.filter { $0.hasPrefix("動いた") }.count, 6, said.joined(separator: " | "))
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
