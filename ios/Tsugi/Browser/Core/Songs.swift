import CryptoKit
import Foundation
import Network
import UIKit
import WebKit

/// What skip.js needs to know about films: the songs episodes of a series have in common, and what others
/// have marked as advertising on YouTube. The songs are kept as prints, from which nothing can be heard
/// again, only on this device, and addresses only as hashes.
@MainActor
final class Songs {
    static let shared = Songs()

    private struct Song: Codable { var id = UUID().uuidString; var kind: String; var bits: String; var films: Set<String>; var used = Date.now }
    private struct Film: Codable { var id: String; var long: Double; var head: String; var tail: String; var at = Date.now }
    private struct Shelf: Codable { var shut = false; var songs: [Song] = []; var films: [Film] = []; var series: [String] = [] }

    private let folder = Memory.folder.appending(path: "Songs", directoryHint: .isDirectory)
    private var shelves: [String: Shelf] = [:]

    private init() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    nonisolated private static func hash(_ s: String, _ n: Int = 24) -> String { String(SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined().prefix(n)) }
    private static func film(_ url: URL) -> String {
        if ShieldCore.site(url) == "youtube.com", let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value { return hash("youtube " + v) }
        return hash(url.absoluteString.components(separatedBy: "#")[0])
    }
    /// The name of a series: what comes before the number of the episode.
    private static func series(_ title: String) -> String? {
        let name = title.prefix { !$0.isNumber && $0 != "第" && $0 != "#" && $0 != "＃" }.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return name.count > 1 ? hash(name, 12) : nil
    }

    private func shelf(_ key: String) -> Shelf {
        if let s = shelves[key] { return s }
        let s = (try? Data(contentsOf: folder.appending(path: key + ".json"))).flatMap { try? JSONDecoder().decode(Shelf.self, from: $0) } ?? Shelf()
        shelves[key] = s
        return s
    }
    private func keep(_ key: String, _ s: Shelf) {
        shelves[key] = s
        let to = folder.appending(path: key + ".json"), folder = folder
        Task.detached(priority: .utility) {
            guard let d = try? JSONEncoder().encode(s) else { return }
            try? d.write(to: to, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            // The places that weren't used for longest go.
            let all = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).sorted { a, b in
                func at(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
                return at(a) > at(b)
            }
            for old in all.dropFirst(30) { try? FileManager.default.removeItem(at: old) }
        }
    }
    func wipe() {
        shelves = [:]
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
    }

    /// A line of skip.js. Private tabs may use what is known and leave nothing behind.
    func heard(_ m: [String: Any], _ tab: Tab) -> Any? {
        guard Wish.songs > 0, let url = tab.scouting?.page ?? tab.web?.url, url.scheme?.hasPrefix("http") == true else { return nil }
        let site = ShieldCore.site(url), place = String((m["c"] as? String ?? "").prefix(200))
        guard !site.isEmpty, site != "youtube.com" || !place.isEmpty else { return nil }
        let key = Self.hash(site + " " + place), me = Self.film(tab.web?.url ?? url), silent = tab.secret && tab.scouting == nil
        var s = shelf(key)
        if m["shut"] as? Bool == true { if !silent { s.shut = true; keep(key, s) }; return true }
        if let f = m["film"] as? [String: Any] {
            guard !silent, let long = (f["long"] as? NSNumber)?.doubleValue, (300...8000).contains(long), let head = f["head"] as? String, let tail = f["tail"] as? String, head.utf8.count < 40_000, tail.utf8.count < 40_000 else { return nil }
            s.films.removeAll { $0.id == me }
            s.films.append(Film(id: me, long: long, head: head, tail: tail))
            s.films = s.films.suffix(10)
            keep(key, s)
            return true
        }
        if let g = m["song"] as? [String: Any] {
            guard !silent, let kind = g["kind"] as? String, ["op", "ed"].contains(kind), let bits = g["bits"] as? String, bits.utf8.count < 8000 else { return nil }
            let song = Song(kind: kind, bits: bits, films: [me, "another"])
            s.songs.append(song)
            s.songs = Array(s.songs.sorted { $0.used > $1.used }.prefix(40))
            keep(key, s)
            return song.id
        }
        if let id = m["again"] as? String {
            guard let i = s.songs.firstIndex(where: { $0.id == id }) else { return false }
            let seen = s.songs[i].films.union([me]).count >= 3
            if !silent {
                if s.songs[i].films.count < 3 { s.songs[i].films.insert(me) }
                s.songs[i].used = .now
                keep(key, s)
            }
            return seen
        }
        if m["good"] as? Bool == true {
            if !silent, let n = Self.series(tab.title), !s.series.contains(n) { s.series = (s.series + [n]).suffix(60); keep(key, s) }
            return nil
        }
        return ["shut": s.shut, "songs": s.songs.map { ["id": $0.id, "kind": $0.kind, "bits": $0.bits, "seen": $0.films.count >= 3] as [String: Any] },
                "films": s.films.map { ["mine": $0.id == me, "long": $0.long, "head": $0.head, "tail": $0.tail] as [String: Any] }] as [String: Any]
    }

    // MARK: Listening ahead

    /// What a page that only listens ahead belongs to, and what came of it.
    final class Scouting { let page: URL; var done: Bool?; init(page: URL) { self.page = page } }

    private let net: NWPathMonitor = { let n = NWPathMonitor(); n.start(queue: .global(qos: .utility)); return n }()
    private var visited: Set<String> = []
    private var busy = false
    /// How far that is, for the tests to read.
    private(set) var stage = "-"

    /// Nobody has heard two episodes yet: the beginning and the end of the next one and of this one are fetched in
    /// pages of their own, that are neither seen nor heard, know none of the person's logins and keep nothing.
    func ahead(of tab: Tab) {
        let path = net.currentPath
        guard Wish.songs > 0, Wish.on(Wish.ahead, true), !busy, !tab.secret, tab.scouting == nil, !tab.hovering, let web = tab.web, let window = web.window, let url = web.url,
              ShieldCore.site(url) != "youtube.com", path.status == .satisfied, !path.isExpensive, !path.isConstrained, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        let me = Self.film(url), s = shelf(Self.hash(ShieldCore.site(url) + " "))
        guard !s.shut, !visited.contains(me), Self.series(tab.title).map(s.series.contains) != true else { return }
        busy = true
        stage = "asked"
        Task {
            defer { busy = false }
            guard let to = (try? await web.callAsyncJavaScript("return globalThis.tsugiSkip?.next() ?? null", arguments: [:], in: nil, contentWorld: .tsugi)) as? String, let next = URL(string: to), next.host() == url.host(), next.scheme?.hasPrefix("http") == true else { return }
            visited.insert(me)
            stage = "next"
            for page in [next, url] {
                // Gone on, closed, or Tsugi isn't on the screen: then it is left.
                guard tab.web === web, web.url == url, UIApplication.shared.applicationState == .active else { return stage = "left" }
                let good = await listen(page, window)
                stage += good ? "+" : "!"
                await tab.songsAgain()
                guard good else { return }
            }
        }
    }
    private func listen(_ page: URL, _ window: UIWindow) async -> Bool {
        let t = Tab(Browser.shared, secret: true), s = Scouting(page: page)
        t.scouting = s
        t.hushed = true
        let view = t.wake(), place = UIView(frame: CGRect(x: 0, y: 0, width: 426, height: 240))
        (place.clipsToBounds, place.isUserInteractionEnabled, place.accessibilityElementsHidden) = (true, false, true)
        view.frame = place.bounds
        place.addSubview(view)
        window.insertSubview(place, at: 0)
        defer { view.removeFromSuperview(); place.removeFromSuperview(); t.drop() }
        t.load(page)
        for _ in 0..<400 where s.done == nil && t.trouble == nil && t.web != nil {
            try? await Task.sleep(for: .milliseconds(500))
            if UIApplication.shared.applicationState == .background { return false }
        }
        return s.done == true
    }

    // MARK: What others have marked

    private var marks: [String: [[String: Any]]] = [:]
    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 10; c.httpCookieStorage = nil; c.urlCache = nil; return URLSession(configuration: c) }()

    /// Advertising that is part of a YouTube film, as SponsorBlock's people have marked it. Only the first four
    /// characters of a hash of the film's name are sent, which thousands of films share; which one it is is sorted out here.
    func parts(_ id: String) async -> [[String: Any]] {
        if let m = marks[id] { return m }
        let hash = Self.hash(id, 64)
        var c = URLComponents(string: "https://sponsor.ajay.app/api/skipSegments/\(hash.prefix(4))")!
        c.queryItems = [URLQueryItem(name: "categories", value: #"["sponsor","intro","outro"]"#), URLQueryItem(name: "actionTypes", value: #"["skip"]"#)]
        guard let url = c.url, let (d, r) = try? await Self.session.data(from: url), let code = (r as? HTTPURLResponse)?.statusCode else { return [] }
        guard code == 200 else { if code == 404 { marks[id] = [] }; return [] }
        struct Found: Decodable { struct Part: Decodable { var segment: [Double]; var category: String; var votes: Int?; var videoDuration: Double? }; var videoID: String; var segments: [Part] }
        guard let all = try? JSONDecoder().decode([Found].self, from: d) else { return [] }
        let out = all.filter { $0.videoID == id }.flatMap(\.segments).compactMap { p -> [String: Any]? in
            guard p.segment.count == 2, p.segment.allSatisfy(\.isFinite), p.segment[1] - p.segment[0] > 2, (p.votes ?? 0) >= 0, let kind = ["sponsor": "ad", "intro": "op", "outro": "ed"][p.category] else { return nil }
            return ["from": p.segment[0], "to": p.segment[1], "kind": kind, "long": p.videoDuration ?? 0]
        }
        if marks.count > 200 { marks = [:] }
        marks[id] = out
        return out
    }
}
