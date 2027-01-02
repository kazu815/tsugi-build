import Foundation
import SwiftUI

/// How strongly ads are fought on a site.
enum Level: String, Codable, CaseIterable, Identifiable {
    case strong, normal, off
    var id: String { rawValue }
    var name: String { switch self { case .strong: "最強"; case .normal: "ふつう"; case .off: "オフ" } }
    var words: String {
        switch self {
        case .strong: "透明な広告、勝手な移動、記事に混ざった広告まで全部止めます。"
        case .normal: "公開リストにある広告だけを消します。ページが崩れるときに使います。"
        case .off: "このサイトでは何も消しません。"
        }
    }
}

/// What differs from the ordinary on one site.
struct SiteSettings: Codable, Equatable {
    var level: Level?
    var dark: Bool?
    var zoom: Double?
    /// How fast its films play.
    var pace: Double?
    var mobile: Bool?
    /// How fast the whole site goes, clock and all.
    var tempo: Double?
    /// Everything on it may be marked and copied.
    var copy: Bool?
    /// Selectors the person chose to hide.
    var hidden: [String] = []
    /// Sites this one may open.
    var allowed: [String] = []
}

struct Mark: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var url: URL
}

struct Visit: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var url: URL
    var date: Date
    var count = 1
}

/// A way the screen was shared out, with its pages.
struct Band: Codable, Identifiable, Equatable {
    struct Column: Codable, Equatable { var pages: [URL]; var part: Double }
    var id = UUID()
    var name: String
    var columns: [Column]
    var part: Double
    var pages: [URL] { columns.flatMap(\.pages) }
}

struct SavedTab: Codable {
    var id: UUID
    var url: URL?
    var title: String
    var state: Data?
    /// Missing in what older versions kept.
    var pinned: Bool?
}
struct Session: Codable {
    var tabs: [SavedTab] = []
    var current: UUID?
    var panes: Panes?
    var kept: [Panes]?
    var shelf: Shelf?
}

enum SearchEngine: String, CaseIterable, Identifiable {
    case google, duck, yahoo, bing
    var id: String { rawValue }
    var name: String { switch self { case .google: "Google"; case .duck: "DuckDuckGo"; case .yahoo: "Yahoo! JAPAN"; case .bing: "Bing" } }
    func url(_ words: String) -> URL? {
        let base = switch self {
        case .google: "https://www.google.com/search?q="
        case .duck: "https://duckduckgo.com/?q="
        case .yahoo: "https://search.yahoo.co.jp/search?p="
        case .bing: "https://www.bing.com/search?q="
        }
        var plain = CharacterSet.alphanumerics
        plain.insert(charactersIn: "-._~")
        return words.addingPercentEncoding(withAllowedCharacters: plain).flatMap { URL(string: base + $0) }
    }
}

/// What the browser remembers. Files in the app's own folder, kept out of backups; nothing of it
/// is ever sent anywhere.
@MainActor @Observable
final class Memory {
    static let shared = Memory()

    nonisolated static let folder: URL = {
        var url = URL.applicationSupportDirectory.appending(path: "Browser", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }()

    var marks: [Mark] = [] { didSet { save("marks", marks) } }
    /// Pages that are opened together, each in its place.
    var sets: [Band] = [] { didSet { save("sets", sets) } }
    private(set) var visits: [Visit] = [] { didSet { save("visits", visits) } }
    private(set) var sites: [String: SiteSettings] = [:] { didSet { save("sites", sites) } }
    /// How many ads were stopped, altogether and today.
    private(set) var stopped = 0 { didSet { save("stopped", [stopped, today, day]) } }
    private(set) var today = 0
    private var day = 0

    @ObservationIgnored private var writing: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var open = false

    private init() {
        marks = load("marks") ?? [
            Mark(title: "YouTube", url: URL(string: "https://www.youtube.com/")!),
            Mark(title: "Google", url: URL(string: "https://www.google.com/")!),
            Mark(title: "Wikipedia", url: URL(string: "https://ja.wikipedia.org/")!),
        ]
        sets = load("sets") ?? []
        visits = load("visits") ?? []
        sites = load("sites") ?? [:]
        let n: [Int] = load("stopped") ?? [0, 0, 0]
        day = n.count > 2 ? n[2] : 0
        today = n.count > 1 && day == Self.number(.now) ? n[1] : 0
        stopped = n.first ?? 0
        open = true
    }

    private static func number(_ date: Date) -> Int { Int((date.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT())) / 86400) }

    private func load<T: Decodable>(_ name: String) -> T? {
        (try? Data(contentsOf: Self.folder.appending(path: name + ".json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// Written a moment later, so that many changes make one file.
    private func save<T: Encodable>(_ name: String, _ value: T) {
        guard open else { return }
        writing[name]?.cancel()
        writing[name] = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let data = try? JSONEncoder().encode(value) else { return }
            try? data.write(to: Self.folder.appending(path: name + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func count(_ n: Int) {
        let now = Self.number(.now)
        if now != day { (day, today) = (now, 0) }
        today += n
        stopped += n
    }

    // MARK: Sites

    func site(_ name: String) -> SiteSettings { sites[name] ?? SiteSettings() }

    func change(_ name: String, _ how: (inout SiteSettings) -> Void) {
        guard !name.isEmpty else { return }
        var s = site(name)
        how(&s)
        sites[name] = s == SiteSettings() ? nil : s
    }

    func level(_ name: String) -> Level { sites[name]?.level ?? .strong }

    // MARK: History

    func visited(_ url: URL, _ title: String) {
        guard url.scheme?.hasPrefix("http") == true else { return }
        if let i = visits.firstIndex(where: { $0.url == url }) {
            var v = visits.remove(at: i)
            v.date = .now
            v.count += 1
            if !title.isEmpty { v.title = title }
            visits.insert(v, at: 0)
        } else {
            visits.insert(Visit(title: title, url: url, date: .now), at: 0)
            if visits.count > 4000 { visits.removeLast(200) }
        }
    }

    func rename(_ url: URL, _ title: String) {
        guard !title.isEmpty, let i = visits.prefix(40).firstIndex(where: { $0.url == url }), visits[i].title != title else { return }
        visits[i].title = title
    }

    func forget(_ v: Visit) { visits.removeAll { $0.id == v.id }; tidy() }
    func forgetVisits(since date: Date?) { if let date { visits.removeAll { $0.date >= date } } else { visits = []; Songs.shared.wipe() }; tidy() }
    /// The icons of sites nobody remembers go too.
    private func tidy() {
        let open = Browser.shared.tabs.filter { !$0.secret }.map(\.host)
        Icons.shared.prune(Set(open + marks.map { Tab.name($0.url) } + visits.map { Tab.name($0.url) }))
    }

    func marked(_ url: URL?) -> Bool { marks.contains { $0.url == url } }
    func mark(_ url: URL, _ title: String) {
        if marked(url) { marks.removeAll { $0.url == url } } else { marks.append(Mark(title: title.isEmpty ? url.host() ?? "" : title, url: url)) }
    }

    /// Bookmarks first, then the pages seen most and last. Only from this iPad.
    func suggestions(_ words: String) -> [(title: String, url: URL, marked: Bool)] {
        let parts = words.lowercased().split(separator: " ")
        guard !parts.isEmpty else { return [] }
        func fits(_ title: String, _ url: URL) -> Bool {
            let all = (title + " " + url.absoluteString).lowercased()
            return parts.allSatisfy { all.contains($0) }
        }
        var out = marks.filter { fits($0.title, $0.url) }.prefix(3).map { (title: $0.title, url: $0.url, marked: true) }
        let seen = visits.prefix(1500).filter { fits($0.title, $0.url) }
            .sorted { Double($0.count) * 40_000 + $0.date.timeIntervalSince1970 > Double($1.count) * 40_000 + $1.date.timeIntervalSince1970 }
        for v in seen where out.count < 7 && !out.contains(where: { $0.url == v.url }) { out.append((v.title, v.url, false)) }
        return out
    }

    // MARK: Session

    func session() -> Session { load("session") ?? Session() }
    func keep(_ s: Session) { save("session", s) }
}

/// The browser's switches.
enum Wish {
    static let engine = "browser.engine"
    static let autoplay = "browser.autoplay"
    static let restore = "browser.restore"
    static let mix = "browser.mix"
    /// A button by the film that makes it small.
    static let pip = "browser.pip"
    /// YouTube handled the way its app is.
    static let tube = "browser.tube"
    /// At the end of a Short the next one comes by itself.
    static let onward = "browser.onward"
    /// The tabs in a column on the left, and whether it is open.
    static let side = "browser.side"
    static let sideOpen = "browser.sideOpen"
    /// Watching while lying down: videos beside the film, the tongue, how strongly it turns.
    static let near = "browser.bedNear"
    static let tongue = "browser.bedTongue"
    static let lean = "browser.bedLean"
    /// Pages reach up behind the bar.
    static let roof = "browser.roof"
    /// Put away in the plain look, by its own key.
    static let away = "browser.away"
    /// The bar has been put away.
    static let bare = "browser.bare"
    /// A link held down floats over the page; two taps on one open it in a tab behind.
    static let hover = "browser.hover"
    static let twice = "browser.twice"
    /// Words that a page won't let be marked.
    static let copy = "browser.copy"
    /// The chat of a live film as a window over the film.
    static let chat = "browser.chat"
    /// The memo comes out from the right border, below.
    static let memo = "browser.memo"
    /// How much faster a film goes while a finger rests on it. 0: not at all.
    static let rushing = "browser.rush"
    static var rush: Double { if Panes.plain { return 2 }; let r = UserDefaults.standard.object(forKey: rushing) as? Double ?? 2; return (0...5).contains(r) ? r : 2 }
    /// A button where a YouTube film turns to advertising.
    static let marked = "browser.skipMarked"
    /// The songs of series. 0: nothing, 1: a button, 2: passed over by itself.
    static let skipSongs = "browser.skipSongs"
    static var songs: Int { Panes.plain ? 1 : UserDefaults.standard.object(forKey: skipSongs) as? Int ?? 1 }
    /// The next episode may be listened to ahead.
    static let ahead = "browser.skipAhead"
    /// Kept on in the plain look, which doesn't show them; and off, what it leaves out.
    private static let steady: Set = [mix, tube, roof, hover, twice, copy, marked, ahead], without: Set = [pip, side, memo, chat]
    static func on(_ key: String, _ otherwise: Bool) -> Bool { Panes.plain && steady.contains(key) ? true : Panes.plain && without.contains(key) ? false : UserDefaults.standard.object(forKey: key) as? Bool ?? otherwise }
    static var search: SearchEngine { Panes.plain ? .google : SearchEngine(rawValue: UserDefaults.standard.string(forKey: engine) ?? "") ?? .google }
}
