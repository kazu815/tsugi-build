import Network
import UIKit
import WebKit

/// WebKit fetches everything for all pages through one process of its own. Now and then that gets
/// stuck: pictures or whole pages never come although the iPad is online, loading again doesn't
/// help, and only a new start of Tsugi did. Here only that part is started anew.
@MainActor
enum Wire {
    private static var last: (at: Date, way: Int) = (.distantPast, 0)
    static let stop = NSSelectorFromString("_terminateNetworkProcess")

    /// Whether the iPad itself gets an answer from there. Nothing of the person goes along: no
    /// cookies, and nothing is kept.
    static func answers(_ url: URL, well: Bool = false) async -> Bool {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 5
        c.httpCookieStorage = nil
        c.urlCache = nil
        var r = URLRequest(url: url)
        r.httpMethod = "HEAD"
        let session = URLSession(configuration: c)
        defer { session.invalidateAndCancel() }
        guard let answer = (try? await session.data(for: r))?.1 as? HTTPURLResponse else { return false }
        return !well || answer.statusCode < 400
    }

    /// How many seconds an answer takes; nil if none comes within five.
    static func takes(_ url: URL) async -> Double? {
        let start = Date.now
        return await answers(url) ? Date.now.timeIntervalSince(start) : nil
    }

    /// First its connections are thrown away. If that was done a moment ago and didn't help, the
    /// whole process is, which the person may notice where a site forgets who they are when closed.
    /// False: there is nothing left to try for now.
    static func anew(_ store: WKWebsiteDataStore) async -> Bool {
        let hard = last.way == 1 && last.at > .now - 90
        guard hard || last.at < .now - 90 else { return false }
        if hard {
            guard store.responds(to: stop) else { return false }
            store.perform(stop)
        } else {
            // They are made anew whenever the way to the net changes. This way is for a place that
            // doesn't exist, and is taken back at once.
            var none = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: 9))
            none.matchDomains = ["tsugi.invalid"]
            none.allowFailover = true
            let old = store.proxyConfigurations
            store.proxyConfigurations = old + [none]
            try? await Task.sleep(for: .milliseconds(80))
            store.proxyConfigurations = old
        }
        last = (.now, hard ? 2 : 1)
        Diary.shared.note(.line, last.way)
        try? await Task.sleep(for: .milliseconds(300))
        // All pages share the line. What the others were just fetching has been cut off, too.
        for t in Browser.shared.seen { Task { try? await Task.sleep(for: .seconds(1)); await t.pictures() } }
        return true
    }
}
