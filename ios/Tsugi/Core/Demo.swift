#if targetEnvironment(simulator)
import Foundation

/// Made-up states for looking at the screens in the simulator, where nothing can be signed.
/// Launch with `-demo home`, `new`, `trouble`, `spin`, `failing`, `working`, `code`, `certificates`, `pairing`, `settings`, `folder`, `picker` or `signin`.
@MainActor
enum Demo {
    static let name = UserDefaults.standard.string(forKey: "demo")
    static var on: Bool { name != nil }
    /// `-window 600x760`: the browser as it is in a window of that size.
    static let window = UserDefaults.standard.string(forKey: "window").map { $0.split(separator: "x").compactMap { Double($0) } }.flatMap { $0.count == 2 ? CGSize(width: $0[0], height: $0[1]) : nil }

    /// `-pad YES`: an iPad's screen, on a simulated iPhone.
    static let pad = UserDefaults.standard.bool(forKey: "pad")

    /// How often a renewal was started, for the tests.
    private(set) static var runs = 0

    /// A renewal that takes some seconds and then works, or doesn't with `-demo failing`.
    static func renew(_ model: Model) async throws {
        runs += 1
        let steps = ["Tsugi：新しい期限を受け取っています", "サンプルゲーム：新しい期限を受け取っています", "\(Phone.word)に接続しています", "仕上げています"]
        for i in 0...60 {
            try await Task.sleep(for: .milliseconds(70))
            model.job?.fraction = Double(i) / 60
            model.job?.detail = steps[min(3, i / 16)]
            if name == "failing", i == 30 {
                throw EngineError(code: "no_wifi", message: "Wi-Fiにつないでから、もう一度試してください。", detail: "")
            }
        }
        let now = Date.now.timeIntervalSince1970
        for i in model.status.apps.indices { model.status.apps[i].expires = now + 6.99 * 86400; model.status.apps[i].problem = nil }
        model.status.last_run = .init(at: now, ok: true, message: "\(model.status.apps.count)個のアプリの期限を延ばしました。", route: "direct")
        model.pretend(worked: true)
    }

    static func apply(to model: Model) -> Bool {
        guard let name else { return false }
        let now = Date.now.timeIntervalSince1970, day = 86400.0
        func app(_ id: String, _ title: String, _ version: String, me: Bool, _ left: Double) -> Status.App {
            Status.App(id: id, name: title, version: version, self: me, expires: now + left * day, renewed: now - (7 - left) * day, installed: true, icon: nil, problem: nil)
        }
        var s = Status()
        s.me = .init(bundle: "com.kazu815.renewer.TEAM123456", app_id: "TEAM123456.com.kazu815.renewer.TEAM123456", team: "TEAM123456", warning: name == "folder" ? "id" : nil)
        s.apps = [app("tsugi", "Tsugi", "1.0", me: true, name == "new" ? 6.9 : 6.8)]
        if name != "new" {
            s.account = .init(email: "sample@example.com", team: "")
            s.pairing = .init(direct: true, loopback: true)
            s.apps.append(app("a", "サンプルゲーム", "0.9.2", me: false, 6.8))
            s.last_run = .init(at: now - 3 * 3600, ok: true, message: "2個のアプリの期限を延ばしました。", route: "direct")
        }
        switch name {
        case "spin", "failing":
            // Three days left, so that the renewal has something to show.
            for i in s.apps.indices { s.apps[i].expires = now + 2.4 * day }
            s.last_run?.at = now - 4 * day
        case "trouble":
            s.apps.append(app("b", "とても長い名前のテスト用サンプルゲーム体験版", "1.10.3", me: false, 1.6))
            s.apps[2].problem = .init(at: now, message: "Wi-Fiにつないでから、もう一度試してください。", detail: "")
            s.last_run = .init(at: now - 2 * day, ok: false, message: "1個のアプリを更新できませんでした。", route: nil)
        case "working":
            model.job = .init(title: "期限の更新", detail: "サンプルゲーム：署名しています", fraction: 0.46, turns: true)
        case "code":
            model.job = .init(title: "サインイン")
            model.prompt = Prompt(id: 1, kind: "code", body: ["sms": false, "choose": false, "retry": false, "numbers": [["id": 1, "label": "•••-••••-••00"]]])
        case "certificates":
            model.job = .init(title: "アプリの追加")
            model.prompt = Prompt(id: 1, kind: "certificates", body: ["certificates": [
                ["serial": "1", "machine": "iloader", "expires": now + 360 * day, "apps": ["Tsugi"]],
                ["serial": "2", "machine": "Sample PC", "expires": now + 200 * day, "apps": [String]()]]])
        case "pairing":
            model.job = .init(title: "ペアリング")
            model.pairing = .code("482915")
        default: break
        }
        model.status = s
        return true
    }
}
#endif
