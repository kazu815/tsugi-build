import Foundation
import Observation

/// What went wrong and what Tsugi did about it, kept on this iPad only: what kind of thing and when.
/// No site, no address, no title. It leaves the iPad only if the person shares it.
@MainActor @Observable
final class Diary {
    static let shared = Diary()

    enum Kind: String, Codable {
        case sheet, busy, silent, renewed, ended, film, filmWent, filmStayed, pictures, picturesCame, line, page, away, lie, face, talk, slow, told, again, aside, sight, fresh, screen, opened
    }
    struct Entry: Codable, Identifiable {
        var at: Date
        var kind: Kind
        var n: Int?
        /// What the main thread was at.
        var what: String?
        var id: Date { at }
        var words: String {
            let n = n ?? 0
            return switch kind {
            case .sheet: "透明な窓がかぶさっていたので外した"
            case .busy: "画面が\(n)秒動けなかった" + (what.map { "（\($0)）" } ?? "")
            case .silent: "ページが\(n)秒返事をしなかった"
            case .renewed: "返事のないページを作り直した"
            case .ended: "ページが\(Phone.word)に終わらせられた"
            case .film: "読み込みで止まった動画をつついた（\(n)回目）" + (what.map { "：" + $0 } ?? "")
            case .filmWent: "止まっていた動画が動き出した（\(n)回目のあと）"
            case .filmStayed: "動画は止まったままだった" + (what.map { "：" + $0 } ?? "")
            case .pictures: "画像が\(n)枚届いていない" + (what.map { "：" + $0 } ?? "")
            case .sight: "画面を見て確かめた：" + (what ?? "")
            case .picturesCame: "画像が届くようになった" + (what.map { "：" + $0 } ?? "")
            case .line: "通信をつなぎ直した（方法\(n)）"
            case .page: "ページが\(n)秒来ないので、もう一度開いた"
            case .lie: "寝ながらモード：" + (what ?? "")
            case .face: "顔を見失ったので、探し直した"
            case .talk: "コメントの欄：" + (n < 0 ? "YouTubeからのお知らせ" : "\(n)件") + (what.map { "（\($0)）" } ?? "")
            case .aside: "ホームへ戻った時の小窓（試作）：" + (what ?? "")
            case .screen: "全画面：" + (what ?? "") + (n > 0 ? "（\(n)ミリ秒）" : "")
            case .fresh: "引いて一覧を新しくした：" + (what ?? "") + (n > 0 ? "、\(n)ミリ秒" : "")
            case .opened: "動画を押してから\(what ?? "")まで：\(n)ミリ秒"
            case .again: "Tsugiがページを開き直した：" + (what ?? "")
            case .told: "「いま止まってる」が押された：" + (what ?? "")
            case .slow: "待たされた：" + (what ?? "")
            case .away: "ホームなどから戻った（\(n)秒）"
            }
        }
    }

    private(set) var all: [Entry]
    @ObservationIgnored private static let key = "browser.diary"
    @ObservationIgnored private var left: Date?

    private init() {
        all = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        // It hung and never came back: the last start ended with it.
        let stuck = UserDefaults.standard.integer(forKey: Pulse.key)
        if stuck > 0 { UserDefaults.standard.removeObject(forKey: Pulse.key); note(.busy, stuck, UserDefaults.standard.string(forKey: Pulse.key + ".at")) }
    }

    func note(_ kind: Kind, _ n: Int? = nil, _ doing: String? = nil) {
        all = (all + [Entry(at: .now, kind: kind, n: n, what: doing)]).suffix(300)
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key)
    }
    func forget() { all = []; UserDefaults.standard.removeObject(forKey: Self.key) }

    func leaving() { left = .now; Pulse.shared.on(false) }
    func returned() {
        if let left, left < .now - 3 { note(.away, Int(Date.now.timeIntervalSince(left))) }
        left = nil
        Pulse.shared.on(true)
    }

    var lines: [String] {
        let f = Date.FormatStyle(locale: Locale(identifier: "ja_JP")).month(.twoDigits).day(.twoDigits).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits)
        return all.map { $0.at.formatted(f) + "  " + $0.words }
    }
    /// As text, to be shown to whoever repairs Tsugi.
    var text: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return "Tsugi " + version + "\n" + lines.joined(separator: "\n")
    }
    /// The newest first, for a look at them.
    var recent: String { lines.suffix(40).reversed().joined(separator: "\n") }
}

/// Knocks at the main thread once a second and measures how long it takes to answer.
final class Pulse: @unchecked Sendable {
    static let shared = Pulse()
    static let key = "browser.stuck"
    private let queue = DispatchQueue(label: "tsugi.pulse")
    private var timer: DispatchSourceTimer?
    private var asked: DispatchTime?
    private var turn = 0
    private var told = false
    private let lock = NSLock()
    private var last: (what: String, at: DispatchTime)?

    /// Left behind before something that could take long, so that a hang can be told apart later.
    func at(_ what: String) { lock.withLock { last = (what, .now()) } }
    private var doing: String? {
        lock.withLock { last.map { $0.what + "から" + String(Int(Double(DispatchTime.now().uptimeNanoseconds - $0.at.uptimeNanoseconds) / 1e9)) + "秒" } }
    }

    func on(_ on: Bool) {
        queue.async { [self] in
            turn += 1
            (asked, told) = (nil, false)
            timer?.cancel()
            timer = nil
            guard on else { return }
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 1, repeating: 1)
            t.setEventHandler { [weak self] in self?.knock() }
            t.resume()
            timer = t
        }
    }

    private func knock() {
        if let asked {
            let late = Int(Double(DispatchTime.now().uptimeNanoseconds - asked.uptimeNanoseconds) / 1e9)
            if late >= 4 { told = true; UserDefaults.standard.set(late, forKey: Self.key); UserDefaults.standard.set(doing, forKey: Self.key + ".at") }
            return
        }
        let mine = turn, start = DispatchTime.now()
        asked = start
        DispatchQueue.main.async { [self] in
            let late = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9
            queue.async { [self] in
                guard mine == turn else { return }
                asked = nil
                if told { told = false; UserDefaults.standard.removeObject(forKey: Self.key) }
            }
            if late >= 2 { MainActor.assumeIsolated { Diary.shared.note(.busy, Int(late.rounded()), self.doing) } }
        }
    }
}
