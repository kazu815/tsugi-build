import SwiftUI
import UserNotifications

@MainActor @Observable
final class Model {
    static let shared = Model()

    struct Job: Equatable {
        var title: String
        var detail = ""
        var fraction = 0.0
        /// A renewal: the ring turns along.
        var turns = false
    }
    enum PairState: Equatable { case waiting, connected, code(String), retry }
    struct Notice: Identifiable { let id = UUID(); var title: String; var message: String; var detail = "" }

    var status = Status()
    var job: Job?
    var prompt: Prompt?
    var pairing: PairState?
    var notice: Notice?
    var log: [String] = []
    var replacing = false
    /// How the last renewal ended, for the ring.
    private(set) var worked = false

    private var task: Task<Void, Never>?
    /// The renewal behind the browser.
    private var silent: Task<Void, Never>?
    private var tried = Date.distantPast
    private let announcer = Announcer()
    private var seen: Set<String> = []

    private init() {
        log = Journal.read()
        #if targetEnvironment(simulator)
        if Demo.apply(to: self) { return }
        #endif
        _ = Engine.shared.listen { event in
            // Values of JSON only; they aren't touched again on the engine's side.
            nonisolated(unsafe) let event = event
            Task { @MainActor in Model.shared.take(event) }
        }
        Task { await refresh() }
    }

    func refresh() async {
        #if targetEnvironment(simulator)
        if Demo.on { return }
        #endif
        guard let data = try? await Engine.shared.call("status"),
              let status = try? JSONDecoder().decode(Status.self, from: data) else { return }
        self.status = status
        await Reminders.plan(for: status)
    }

    private func take(_ event: [String: Any]) {
        switch event["type"] as? String {
        case "log":
            note(event["text"] as? String ?? "")
        case "progress":
            guard job != nil else { return }
            let steps = ["connect": "\(Phone.word)に接続しています", "profiles": "新しい期限を受け取っています", "sign": "署名しています", "install": "入れています", "done": "仕上げています"]
            let step = steps[event["step"] as? String ?? ""] ?? ""
            job?.detail = (event["app"] as? String).map { "\($0)：\(step)" } ?? step
            job?.fraction = event["fraction"] as? Double ?? 0
        case "prompt":
            prompt = Prompt(id: (event["id"] as? NSNumber)?.uint64Value ?? 0, kind: event["kind"] as? String ?? "", body: event["body"] as? [String: Any] ?? [:])
        case "replacing_self":
            replacing = true
        case "pairing":
            switch event["state"] as? String {
            case "waiting":
                announcer.start(event)
                pairing = .waiting
            case "connected": pairing = .connected
            case "code":
                let code = event["code"] as? String ?? ""
                pairing = .code(code)
                Reminders.show(id: "pairing", title: "ペアリングのコード", body: code)
            default: pairing = .retry
            }
        default: break
        }
    }

    private func note(_ line: String) {
        log.append("\(Date.now.formatted(date: .omitted, time: .standard))  \(line)")
        Journal.write(line)
        if log.count > 400 { log.removeFirst(100) }
    }

    #if targetEnvironment(simulator)
    func pretend(worked: Bool) { self.worked = worked }
    #endif

    func answer(_ value: [String: Any]?) {
        guard let prompt else { return }
        self.prompt = nil
        Engine.shared.answer(prompt.id, value)
    }

    /// Runs a job with the screen kept on and a little time left if the person switches away.
    func run(_ title: String, done: String? = nil, turns: Bool = false, _ work: @escaping () async throws -> Void) {
        guard job == nil else { return }
        job = Job(title: title, turns: turns)
        if turns { worked = false }
        UIApplication.shared.isIdleTimerDisabled = true
        // iOS ends an app whose extra time runs out while it's still held, so it is given back
        // then. The job goes on when the person returns, with a question on the screen or not.
        var background = UIBackgroundTaskIdentifier.invalid
        let release = {
            guard background != .invalid else { return }
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
        background = UIApplication.shared.beginBackgroundTask(withName: title) { release() }
        Journal.write("— \(title)")
        task = Task {
            // The engine does one thing at a time.
            await silent?.value
            do {
                try await work()
                if let done { notice = Notice(title: done, message: "") }
            } catch let error as EngineError {
                if !error.cancelled {
                    note("\(error.message) \(error.detail)")
                    notice = Notice(title: "\(title)が終わりませんでした", message: error.message, detail: error.detail)
                }
            } catch {
                notice = Notice(title: "\(title)が終わりませんでした", message: error.localizedDescription)
            }
            await refresh()
            job = nil
            task = nil
            replacing = false
            UIApplication.shared.isIdleTimerDisabled = false
            Journal.write("— \(title) ・ 終わり")
            release()
        }
    }

    func cancel() {
        if prompt != nil { answer(nil) }
        task?.cancel()
    }

    func renew(force: Bool = true) {
        run("期限の更新", turns: true) {
            #if targetEnvironment(simulator)
            if Demo.on { return try await Demo.renew(self) }
            #endif
            let data = try await Engine.shared.call("renew", ["force": force, "ask": true])
            let result = try JSONDecoder().decode(RenewResult.self, from: data)
            // The ring and the line under it say when all went well.
            self.worked = result.ok
            if result.ok { await Reminders.ask() }
            if !result.ok { self.notice = Notice(title: "一部を更新できませんでした", message: result.message) }
        }
    }

    /// About a day after the last time, and only while Tsugi is open anyway: new dates for the
    /// apps, without a word and without closing anything.
    func renewQuietly() {
        #if targetEnvironment(simulator)
        if Demo.on { return }
        #endif
        guard silent == nil, job == nil, status.ready, status.pending != true, tried < .now - 3600, status.stale else { return }
        tried = .now
        silent = Task {
            // The page the person came for goes first.
            try? await Task.sleep(for: .seconds(6))
            defer { silent = nil }
            guard job == nil else { return }
            var time = UIBackgroundTaskIdentifier.invalid
            let release = {
                guard time != .invalid else { return }
                UIApplication.shared.endBackgroundTask(time)
                time = .invalid
            }
            time = UIApplication.shared.beginBackgroundTask(withName: "quiet") { release() }
            defer { release() }
            do {
                let data = try await Engine.shared.call("renew", ["force": false, "ask": false, "quiet": true])
                let result = try JSONDecoder().decode(RenewResult.self, from: data)
                note("裏での更新：\(result.message)")
                if result.ok { await Reminders.ask() }
            } catch let error as EngineError {
                note("裏での更新：\(error.message) \(error.detail)")
            } catch { note("裏での更新：\(error.localizedDescription)") }
            await refresh()
        }
    }

    private struct Kind: Decodable { var kind: String }

    /// Takes in a file from anywhere: the picker, Tsugi's folder, another app or the PC. `quiet`
    /// says nothing about files it can't use, for those that nobody pointed at.
    func take(_ url: URL, remove: Bool = false, quiet: Bool = false) {
        guard job == nil else {
            if !quiet { notice = Notice(title: "いまは読み込めません", message: "動いている作業が終わってから、もう一度選んでください。") }
            return
        }
        run("ファイルの読み込み") {
            let file = try await Files.bring(url)
            defer { try? FileManager.default.removeItem(at: file) }
            let path = file.path(percentEncoded: false)
            switch try JSONDecoder().decode(Kind.self, from: try await Engine.shared.call("identify", ["path": path])).kind {
            case "pairing":
                try await Engine.shared.call("import_pairing", ["path": path])
                // It's a key to this iPad: one copy is enough.
                if remove { try? FileManager.default.removeItem(at: url) }
                await self.refresh()
                // The first connection also brings up iOS's question about the local network.
                do {
                    try await Engine.shared.call("check_link")
                    self.notice = Notice(title: "接続できました", message: "この\(Phone.word)の準備ができました。")
                } catch let error as EngineError {
                    self.notice = Notice(title: "ファイルは読み込みました", message: "まだ接続を確かめられていません。\(error.message)", detail: error.detail)
                }
            case "ipa":
                if quiet { return }
                guard self.status.ready else {
                    throw EngineError(code: "not_ready", message: "先に、接続用ファイルの読み込みとApple IDのサインインを済ませてください。", detail: "")
                }
                self.job?.title = "アプリの追加"
                try await Engine.shared.call("add_app", ["path": path])
                if remove { try? FileManager.default.removeItem(at: url) }
                self.notice = Notice(title: "\(Phone.word)に入れました", message: "")
            default:
                if quiet { return }
                throw EngineError(code: "unknown_file", message: "接続用ファイルでも、ゲームのIPAでもないようです。", detail: url.lastPathComponent)
            }
        }
    }

    /// A connection file put into Tsugi's folder, from the PC or in Files, is taken in and removed.
    func pickUp() {
        Files.prepare()
        #if targetEnvironment(simulator)
        if Demo.on { return }
        #endif
        // Tsugi replaced itself while it was adding a game: that comes first.
        if job == nil, status.pending == true, status.ready {
            return run("アプリの追加の続き", done: "\(Phone.word)に入れました") { try await Engine.shared.call("resume") }
        }
        guard job == nil, let file = Files.found().first(where: { $0.small && !seen.contains($0.id) }) else { return }
        seen.insert(file.id)
        take(file.url, remove: true, quiet: true)
    }

    func checkLink() {
        run("接続の確認") {
            let data = try await Engine.shared.call("check_link")
            let route = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["route"] as? String
            self.notice = Notice(title: "接続できました", message: route == "direct" ? "VPNなしでつながっています。" : "WireGuard経由でつながっています。")
        }
    }

    func pair() {
        run("ペアリング") {
            defer {
                self.pairing = nil
                self.announcer.stop()
                Reminders.clear(id: "pairing")
            }
            await Reminders.ask()
            try await Engine.shared.call("pair", ["name": "Tsugi"])
            self.notice = Notice(title: "ペアリングできました", message: "WireGuardのトンネルをオンにすると、この\(Phone.word)だけで更新できます。")
        }
    }

    func signIn(email: String, password: String) {
        run("サインイン") {
            let data = try await Engine.shared.call("sign_in", ["email": email, "password": password])
            let same = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["same_team"] as? Bool ?? true
            self.notice = same
                ? Notice(title: "サインインしました", message: "パスワードは保存していません。")
                : Notice(title: "Apple IDが違います", message: "このTsugiは別のApple IDで署名されています。PCで入れたときと同じApple IDでサインインし直してください。違うままだとアプリが2つに分かれます。")
        }
    }

    func signOut() {
        run("サインアウト") { try await Engine.shared.call("sign_out") }
    }

    func forget(_ app: Status.App) {
        run("登録の解除") { try await Engine.shared.call("forget_app", ["id": app.id]) }
    }

    func wireGuardFile() async -> URL? {
        guard let data = try? await Engine.shared.call("wireguard"),
              let config = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["config"] as? String else { return nil }
        let url = URL.temporaryDirectory.appending(path: "Tsugi.conf")
        try? Data(config.utf8).write(to: url)
        return url
    }
}

/// Tells Settings, over Bonjour, that there is something here to pair with.
@MainActor
final class Announcer: NSObject {
    private var service: NetService?

    func start(_ event: [String: Any]) {
        stop()
        guard let type = event["service"] as? String, let name = event["name"] as? String,
              let port = (event["port"] as? NSNumber)?.int32Value, let txt = event["txt"] as? [String: String] else { return }
        let service = NetService(domain: "local.", type: type, name: name, port: port)
        service.setTXTRecord(NetService.data(fromTXTRecord: txt.mapValues { Data($0.utf8) }))
        service.publish()
        self.service = service
    }

    func stop() {
        service?.stop()
        service = nil
    }
}

/// The log on disk, so that what came before a crash can still be read. It holds what the log
/// on the screen does: no password, code or key.
enum Journal {
    private static let queue = DispatchQueue(label: "journal")
    private static var url: URL { Engine.folder.appending(path: "log.txt") }

    static func write(_ line: String) {
        let text = "\(Date.now.formatted(date: .numeric, time: .standard))  \(line)\n"
        queue.async {
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 200_000 {
                let rest = (try? Data(contentsOf: url).suffix(80_000)) ?? Data()
                try? rest.write(to: url, options: .atomic)
            }
            guard let f = try? FileHandle(forWritingTo: url) else { return (try? Data(text.utf8).write(to: url)) ?? () }
            defer { try? f.close() }
            _ = try? f.seekToEnd()
            try? f.write(contentsOf: Data(text.utf8))
        }
    }

    static func read() -> [String] {
        let data = (try? Data(contentsOf: url)) ?? Data()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").suffix(200).map(String.init)
    }
}
