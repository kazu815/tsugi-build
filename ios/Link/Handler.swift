import SafariServices
import os

/// Takes an address from the script in Safari and opens it in Tsugi. Nothing but web addresses gets through,
/// and nothing is written down.
final class Handler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let said = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        guard let url = (said?["open"] as? String).flatMap(Self.link) else { return Self.say(false, context) }
        if Self.open(url) { Self.note("list yes"); return Self.say(true, context) }
        // What is meant for it; iOS grants it to few kinds of extensions.
        context.open(url) { yes in Self.note("context \(yes)"); Self.say(yes, context) }
    }
    private static func say(_ done: Bool, _ context: NSExtensionContext) {
        let answer = NSExtensionItem()
        answer.userInfo = [SFExtensionMessageKey: ["done": done]]
        context.completeRequest(returningItems: [answer])
    }
    private static func note(_ s: String) {
        #if targetEnvironment(simulator)
        let f = "/tmp/tsugi-shots/link-asked.txt", old = (try? String(contentsOfFile: f, encoding: .utf8)) ?? ""
        try? (old + s + "\n").write(toFile: f, atomically: true, encoding: .utf8)
        #endif
    }

    static func link(_ s: String) -> URL? {
        guard s.count < 8000, let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host()?.isEmpty == false else { return nil }
        var c = URLComponents()
        (c.scheme, c.host) = ("tsugi", "open")
        c.queryItems = [URLQueryItem(name: "url", value: s)]
        // A plus sign would be taken for a space by some.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    /// An extension has no button of its own to open an app with; the system's list of apps does it, where
    /// it lets itself be asked. If not, Safari opens the address, and asks first.
    private static func open(_ url: URL) -> Bool {
        let ask = NSSelectorFromString("defaultWorkspace"), go = NSSelectorFromString("openURL:")
        guard let c = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type, c.responds(to: ask), let w = c.perform(ask)?.takeUnretainedValue() as? NSObject, w.responds(to: go) else { return false }
        typealias Call = @convention(c) (AnyObject, Selector, NSURL) -> Bool
        return unsafeBitCast(w.method(for: go), to: Call.self)(w, go, url as NSURL)
    }
}
