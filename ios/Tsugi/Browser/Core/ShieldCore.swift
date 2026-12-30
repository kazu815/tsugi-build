import Foundation

/// The filter engine in Rust: texts in, texts out. It never touches the network, and it knows
/// nothing of the part that signs apps.
final class ShieldCore: @unchecked Sendable {
    private let engine: OpaquePointer
    /// Code that stands in for ad scripts, for page.js.
    let doubles: String

    init?(folder: URL) {
        guard let p = tsugi_shield_open(folder.path(percentEncoded: false)) else { return nil }
        engine = p
        doubles = Self.take(tsugi_shield_doubles(p))
    }

    deinit { tsugi_shield_close(engine) }

    private static func take(_ p: UnsafeMutablePointer<CChar>?) -> String {
        guard let p else { return "" }
        defer { tsugi_shield_free(p) }
        return String(cString: p)
    }

    static func json(_ value: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])).map { String(decoding: $0, as: UTF8.self) } ?? "null"
    }

    private static func object(_ text: String) -> Any? {
        try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
    }

    /// Turns the lists in a folder into what this engine and WebKit read. Takes a second or two.
    static func build(_ folder: URL) throws {
        let said = object(take(tsugi_shield_build(folder.path(percentEncoded: false)))) as? [String: Any]
        if said?["rules"] == nil { throw CocoaError(.fileReadCorruptFile) }
    }

    struct Page {
        /// For shield.js, without the script.
        var rules: [String: Any]
        var script: String
    }

    func page(_ url: String) -> Page {
        var all = Self.object(Self.take(tsugi_shield_page(engine, url))) as? [String: Any] ?? [:]
        let script = all.removeValue(forKey: "script") as? String ?? ""
        return Page(rules: all, script: script)
    }

    func more(_ names: [String: Any]) -> Any {
        Self.object(Self.take(tsugi_shield_more(engine, Self.json(names)))) ?? [String]()
    }

    func check(_ url: String, on page: String, as kind: String) -> (blocked: Bool, instead: String?) {
        let v = Self.object(Self.take(tsugi_shield_check(engine, url, page, kind))) as? [String: Any]
        return (v?["blocked"] as? Bool ?? false, v?["instead"] as? String)
    }

    enum Verdict: Equatable { case allow, stop(why: String), ask }

    static func judge(_ core: ShieldCore?, _ move: [String: Any]) -> Verdict {
        let v = object(take(tsugi_shield_move(core?.engine, json(move)))) as? [String: Any]
        switch v?["do"] as? String {
        case "allow": return .allow
        case "ask": return .ask
        default: return .stop(why: v?["why"] as? String ?? "")
        }
    }

    /// example.co.jp of https://www.example.co.jp/x
    static func site(_ url: URL?) -> String {
        guard let url else { return "" }
        return take(tsugi_shield_site(url.absoluteString))
    }
}
