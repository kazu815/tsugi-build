import Foundation
import JavaScriptCore
import Network
import SwiftUI
import WebKit

/// The lists in force: compiled for WebKit, opened for the engine, renewed when they're old.
@MainActor @Observable
final class Shield {
    static let shared = Shield()

    private(set) var rules: [WKContentRuleList] = []
    private(set) var core: ShieldCore?
    /// 0...1 while the rules are compiled, which happens once for each new set of lists.
    private(set) var progress = 0.0
    private(set) var ready = false
    /// When the lists in force were fetched.
    private(set) var date: Date?
    private(set) var renewing = false
    private(set) var problem: String?

    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var soon = false
    @ObservationIgnored private var scripts: [String: String] = [:]

    nonisolated static let web = Bundle.main.resourceURL!.appending(path: "Web", directoryHint: .isDirectory)
    nonisolated private static let own = Memory.folder.appending(path: "Shield", directoryHint: .isDirectory)

    /// A script from the app itself.
    func script(_ name: String) -> String {
        #if targetEnvironment(simulator)
        if Probe.without(name) { return "" }
        #endif
        if let s = scripts[name] { return s }
        let s = (try? String(contentsOf: Self.web.appending(path: name), encoding: .utf8)) ?? ""
        scripts[name] = s
        return s
    }

    /// Returns when pages can be loaded behind the shield.
    func prepare() async {
        if ready { return }
        if preparing == nil {
            preparing = Task {
                // The newer of what came with the app and what was fetched since.
                let new = Self.fit && Self.stamp(Self.own) > Self.stamp(Self.web) ? Self.own : Self.web, old = new == Self.web ? Self.own : Self.web
                // Compiling takes a minute or more, in which no page could open. If the older ones
                // are still compiled, they do until the newer ones are.
                if await !compiled(new), await compiled(old), await use(old) {
                    preparing = nil
                    Task { try? await Task.sleep(for: .seconds(20)); if await use(new) { keep() } }
                    return
                }
                if await !use(new), new != Self.web { _ = await use(Self.web) }
                preparing = nil
                keep()
            }
        }
        await preparing?.value
    }

    /// Whether every rule of this folder lies ready in WebKit's store.
    private func compiled(_ folder: URL) async -> Bool {
        let stamp = Self.stamp(folder), known = Set(await WKContentRuleListStore.default()?.availableIdentifiers() ?? [])
        let n = (0..<20).count(where: { FileManager.default.fileExists(atPath: folder.appending(path: "rules-\($0).json").path(percentEncoded: false)) })
        return stamp > 0 && n > 0 && (0..<n).allSatisfy { known.contains("tsugi-\(stamp)-\($0)") }
    }

    /// Those that came with this Tsugi are gone once the next one is put over it. A copy lets that
    /// one open pages at once.
    private func keep() {
        guard ready, !Self.fit || Self.stamp(Self.web) > Self.stamp(Self.own) else { return }
        Task.detached(priority: .background) {
            let files = FileManager.default, new = URL.temporaryDirectory.appending(path: "shield-\(UUID().uuidString)", directoryHint: .isDirectory)
            do {
                try files.createDirectory(at: new, withIntermediateDirectories: true)
                for name in try files.contentsOfDirectory(atPath: Self.web.path(percentEncoded: false)) where Self.data(name) {
                    try files.copyItem(at: Self.web.appending(path: name), to: new.appending(path: name))
                }
                try "\(Self.form)".write(to: new.appending(path: "form.txt"), atomically: true, encoding: .utf8)
                try? files.removeItem(at: Self.own)
                try files.moveItem(at: new, to: Self.own)
            } catch { try? files.removeItem(at: new) }
        }
    }
    nonisolated private static func data(_ name: String) -> Bool { ["engine.dat", "resources.json", "stamp.txt", "lists.json"].contains(name) || name.hasPrefix("rules-") }

    /// Raised whenever Tsugi turns the lists into rules differently. Rules that an older Tsugi made
    /// from newer lists give way to those that came with this one.
    nonisolated static let form = 2
    nonisolated private static var fit: Bool { (try? String(contentsOf: own.appending(path: "form.txt"), encoding: .utf8)) == "\(form)" }

    nonisolated private static func stamp(_ folder: URL) -> Int {
        (try? String(contentsOf: folder.appending(path: "stamp.txt"), encoding: .utf8)).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
    }

    private func use(_ folder: URL) async -> Bool {
        let stamp = Self.stamp(folder)
        guard let store = WKContentRuleListStore.default(),
              let core = await Task.detached(operation: { ShieldCore(folder: folder) }).value else { return false }
        var lists: [WKContentRuleList] = []
        let files = (0..<20).map { folder.appending(path: "rules-\($0).json") }.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
        progress = 0
        for (i, file) in files.enumerated() {
            let name = "tsugi-\(stamp)-\(i)"
            if let known = try? await store.contentRuleList(forIdentifier: name) {
                lists.append(known)
            } else {
                let text = await Task.detached { try? String(contentsOf: file, encoding: .utf8) }.value
                do {
                    guard let text, let made = try await store.compileContentRuleList(forIdentifier: name, encodedContentRuleList: text) else { return false }
                    lists.append(made)
                } catch {
                    problem = "広告の一覧を読み込めませんでした。"
                    return false
                }
            }
            withAnimation(.easeOut(duration: 0.4)) { progress = Double(i + 1) / Double(files.count) }
        }
        guard !lists.isEmpty else { return false }
        self.core = core
        rules = lists
        date = stamp > 0 ? Date(timeIntervalSince1970: Double(stamp)) : nil
        ready = true
        let kept = Set(lists.compactMap(\.identifier))
        for old in await store.availableIdentifiers() ?? [] where old.hasPrefix("tsugi-") && !kept.contains(old) {
            try? await store.removeContentRuleList(forIdentifier: old)
        }
        return true
    }

    // MARK: Renewal

    /// Once a day, on a connection that costs nothing.
    func renewIfOld() {
        guard ready, !renewing, !soon, date.map({ $0 < .now - 20 * 3600 }) ?? true else { return }
        // It takes a lot of memory and work, and just now the person wants to see a page.
        soon = true
        Task {
            try? await Task.sleep(for: .seconds(60))
            soon = false
            if UIApplication.shared.applicationState == .active, !Browser.shared.tabs.contains(where: { $0.playing?.playing == true }) { renewNow() }
        }
    }

    private func renewNow() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            monitor.cancel()
            guard path.status == .satisfied, !path.isExpensive, !path.isConstrained else { return }
            Task { @MainActor in await Shield.shared.renew() }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    /// Fetches the lists and uBlock Origin's scriptlets anew. The old ones stay in force until
    /// the new ones are ready; without a connection nothing changes.
    func renew() async {
        guard !renewing else { return }
        renewing = true
        problem = nil
        defer { renewing = false }
        do {
            let new = try await Renewal.fetch()
            try? FileManager.default.removeItem(at: Self.own)
            try FileManager.default.moveItem(at: new, to: Self.own)
            if await !use(Self.own) { _ = await use(Self.web) }
        } catch {
            problem = "新しい一覧を受け取れませんでした。今の一覧のまま使えます。"
        }
    }
}

/// Gets everything `tools/shield-data.mjs` gets, on the iPad.
private enum Renewal {
    struct List: Decodable { var file: String; var own: Bool?; var urls: [String]? }

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        return URLSession(configuration: c)
    }()

    static func text(_ urls: [URL]) async throws -> String {
        var last: Error = URLError(.badServerResponse)
        for url in urls {
            do {
                let (data, answer) = try await session.data(from: url)
                guard (answer as? HTTPURLResponse)?.statusCode == 200, let s = String(data: data, encoding: .utf8) else { continue }
                return s
            } catch { last = error }
        }
        throw last
    }

    /// A list may be spread over several files next to it.
    static func whole(_ urls: [URL], depth: Int = 0) async throws -> String {
        let text = try await text(urls)
        guard depth < 3, text.contains("\n!#include ") else { return text }
        var out: [Substring] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let name = line.wholeMatch(of: #/!#include\s+([\w.\-]+)\s*/#)?.1 {
                let more = try await whole(urls.compactMap { URL(string: String(name), relativeTo: $0)?.absoluteURL }, depth: depth + 1)
                out.append(Substring(more))
            } else {
                out.append(line)
            }
        }
        return out.joined(separator: "\n")
    }

    nonisolated static func fetch() async throws -> URL {
        let files = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: "shield-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let index = Shield.web.appending(path: "lists.json")
        let lists = try JSONDecoder().decode([List].self, from: Data(contentsOf: index))
        try files.copyItem(at: index, to: folder.appending(path: "lists.json"))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for l in lists {
                let place = folder.appending(path: l.file)
                if l.own == true {
                    try files.copyItem(at: Shield.web.appending(path: l.file), to: place)
                    continue
                }
                let urls = (l.urls ?? []).compactMap(URL.init(string:))
                group.addTask {
                    let s = try await whole(urls)
                    // An error page or half a list would only do harm.
                    guard s.utf8.count > 20_000 else { throw URLError(.cannotParseResponse) }
                    try s.write(to: place, atomically: true, encoding: .utf8)
                }
            }
            try await group.waitForAll()
        }
        try await scriptlets().write(to: folder.appending(path: "resources.json"), atomically: true, encoding: .utf8)
        try await Task.detached(priority: .utility) {
            try ShieldCore.build(folder)
            for l in lists { try? files.removeItem(at: folder.appending(path: l.file)) }
        }.value
        try "\(Int(Date.now.timeIntervalSince1970))".write(to: folder.appending(path: "stamp.txt"), atomically: true, encoding: .utf8)
        try "\(Shield.form)".write(to: folder.appending(path: "form.txt"), atomically: true, encoding: .utf8)
        return folder
    }

    /// assemble.js runs in a JavaScriptCore of its own, with nothing of the app within its reach.
    nonisolated private static func scriptlets() async throws -> String {
        let base = URL(string: "https://raw.githubusercontent.com/gorhill/uBlock/master/src/")!
        let code = try String(contentsOf: Shield.web.appending(path: "assemble.js"), encoding: .utf8)
        func run(_ name: String, _ arguments: [Any]) -> String? {
            let context = JSContext()!
            context.evaluateScript(code)
            let out = context.objectForKeyedSubscript(name)?.call(withArguments: arguments)
            return context.exception == nil && out?.isString == true ? out?.toString() : nil
        }
        var got: [String: String] = [:]
        var wanted: Set<String> = ["js/resources/scriptlets.js", "js/redirect-resources.js"]
        while !wanted.isEmpty {
            let round = wanted
            try await withThrowingTaskGroup(of: (String, String).self) { group in
                for name in round { group.addTask { (name, try await text([base.appending(path: name)])) } }
                for try await (name, s) in group { got[name] = s }
            }
            wanted = []
            for name in round {
                guard let list = run("tsugiImports", [name, got[name] ?? ""]), let names = try? JSONDecoder().decode([String].self, from: Data(list.utf8)) else { throw CocoaError(.fileReadCorruptFile) }
                wanted.formUnion(names.filter { got[$0] == nil })
            }
            if got.count > 400 { throw CocoaError(.fileReadCorruptFile) }
        }
        guard let all = run("tsugiAssemble", [got]), all.count > 100_000 else { throw CocoaError(.fileReadCorruptFile) }
        return all
    }
}
