import AppIntents

/// "Open in Tsugi" for the Shortcuts app, and with it for every share sheet. A free Apple ID may
/// not make an app the iPad's own browser, so this is the way here from other apps.
struct OpenPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Tsugiで開く"
    static let description = IntentDescription("リンクをTsugiのブラウザで開きます。")
    static let openAppWhenRun = true

    @Parameter(title: "リンク") var url: URL

    @MainActor
    func perform() async throws -> some IntentResult {
        if ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            Browser.shared.signer = false
            Browser.shared.overview = false
            Browser.shared.open(url, secret: false)
        }
        return .result()
    }
}
