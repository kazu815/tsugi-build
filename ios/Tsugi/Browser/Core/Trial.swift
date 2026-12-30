import SwiftUI
import WebKit

/// Whether extensions run at all in an app signed the way Tsugi is. It uses an extension of its own
/// making, on a page of its own making, out of sight; the open tabs have no part in it.
@MainActor @Observable
final class Trial {
    static let shared = Trial()
    struct Step: Identifiable { var id: String { name }; var name: String; var good: Bool; var words = "" }
    private(set) var steps: [Step] = []
    private(set) var busy = false
    var good: Bool { steps.count == 6 && steps.allSatisfy(\.good) }

    private static let parts = [
        "manifest.json": """
        {"manifest_version":3,"name":"Tsugi trial","version":"1.0","description":"Tsugi's own trial","permissions":["storage"],"host_permissions":["https://example.com/*"],
        "background":{"scripts":["back.js"],"service_worker":"back.js","preferred_environment":["document","service_worker"]},"action":{"default_title":"Trial","default_popup":"popup.html"},
        "content_scripts":[{"matches":["https://example.com/*"],"js":["page.js"],"css":["page.css"],"run_at":"document_end"}]}
        """,
        "page.css": "h1{color:rgb(1,2,3)!important}",
        "page.js": """
        (async()=>{const d=document.documentElement.dataset;d.run='on';
        try{await chrome.storage.local.set({n:7});d.store=(await chrome.storage.local.get('n')).n===7?'on':'no'}catch(e){d.store=String(e)}
        try{d.back=(await chrome.runtime.sendMessage({t:'hi'}))?.t==='hello'?'on':'no'}catch(e){d.back=String(e)}})();
        """,
        "back.js": "chrome.runtime.onMessage.addListener((m,s,r)=>{if(m.t==='hi')r({t:'hello'});return true});",
        "popup.html": "<!doctype html><meta charset=utf-8><title>wait</title><script src=popup.js></script>",
        "popup.js": """
        (async()=>{const a=globalThis.browser??globalThis.chrome;try{const r=await a.runtime.sendMessage({t:'hi'});document.title=r?.t==='hello'?'on':'no '+JSON.stringify(r)}
        catch(e){document.title=[typeof chrome,typeof browser,typeof a?.runtime,typeof a?.runtime?.sendMessage,e].join(' ')}})();
        """,
    ]

    func run() async {
        guard !busy else { return }
        (busy, steps) = (true, [])
        defer { busy = false }
        let folder = URL.temporaryDirectory.appending(path: "trial-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, text) in Self.parts { try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8) }
            let ext = try await WKWebExtension(resourceBaseURL: folder)
            steps.append(Step(name: "拡張機能を読む", good: ext.errors.isEmpty, words: ext.errors.map(\.localizedDescription).joined(separator: " / ")))
            let context = WKWebExtensionContext(for: ext), hub = WKWebExtensionController(configuration: .nonPersistent())
            for p in ext.requestedPermissions { context.setPermissionStatus(.grantedExplicitly, for: p) }
            for m in ext.allRequestedMatchPatterns { context.setPermissionStatus(.grantedExplicitly, for: m) }
            // The page of the trial keeps nothing, and to WebKit such a page is a private one.
            context.hasAccessToPrivateData = true
            try hub.load(context)
            var back = ""
            do { try await context.loadBackgroundContent() } catch { back = error.localizedDescription }
            defer { try? hub.unload(context) }

            let c = WKWebViewConfiguration()
            c.websiteDataStore = .nonPersistent()
            c.webExtensionController = hub
            let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 200), configuration: c)
            let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            web.isUserInteractionEnabled = false
            window?.insertSubview(web, at: 0)
            defer { web.removeFromSuperview() }
            web.loadHTMLString("<!doctype html><meta charset=utf-8><title>trial</title><h1>trial</h1>", baseURL: URL(string: "https://example.com/"))
            var d: [String: String] = [:]
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(250))
                d = (try? await web.evaluateJavaScript("Object.assign({color:getComputedStyle(document.querySelector('h1')).color},document.documentElement.dataset)")) as? [String: String] ?? d
                if d["back"] != nil { break }
            }
            func step(_ name: String, _ key: String, _ want: String = "on") { steps.append(Step(name: name, good: d[key] == want, words: d[key] == want ? "" : d[key] ?? "返事なし")) }
            step("ページの中で動く", "run")
            step("ページの見た目を変える", "color", "rgb(1, 2, 3)")
            step("設定をしまう", "store")
            step("裏で動く部分と話す", "back")
            if !back.isEmpty { steps[steps.count - 1].words += " / " + back }

            var title = ""
            if let small = context.action(for: nil)?.popupWebView {
                for _ in 0..<32 where title != "on" { try? await Task.sleep(for: .milliseconds(250)); title = small.title ?? "" }
                steps.append(Step(name: "押すと開く小さい画面", good: title == "on", words: title == "on" ? "" : title.isEmpty ? "開かない" : title))
            } else { steps.append(Step(name: "押すと開く小さい画面", good: false, words: "画面がない")) }
            if !good { for e in context.errors.prefix(3) { steps[steps.count - 1].words += " / " + e.localizedDescription } }
        } catch {
            steps.append(Step(name: "拡張機能を動かす", good: false, words: error.localizedDescription))
        }
    }
}
