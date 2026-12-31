import LocalAuthentication
import SwiftUI
import WebKit

/// One question of a site about a passkey, from the first look to the answer.
@MainActor @Observable
final class PasskeyDesk {
    static let shared = PasskeyDesk()

    struct Ask: Identifiable {
        enum What { case make, use([Keyring.Item]), none }
        let id = UUID()
        var what: What
        var owner: String
        var name = ""
        var secret: Bool
        weak var tab: Tab?
    }
    private(set) var ask: Ask?
    private(set) var busy = false
    @ObservationIgnored private var answer: CheckedContinuation<(LAContext, Keyring.Item?)?, Never>?
    @ObservationIgnored private var proof: LAContext?
    @ObservationIgnored private var ending: Task<Void, Never>?
    /// The page that asked without being touched, so that it can do so only once.
    @ObservationIgnored private var bold: URL?

    /// The answer for passline.js. Who asks is what WebKit says about the frame, not what the page says.
    func hear(_ m: [String: Any], from frame: WKFrameInfo, in tab: Tab) async -> [String: Any] {
        func no(_ e: String) -> [String: Any] { ["error": e] }
        let what = m["what"] as? String
        if what == "stop" { if ask?.tab === tab { reply(nil) }; return [:] }
        let from = frame.securityOrigin
        guard frame.isMainFrame, from.protocol == "https", let web = tab.web, web.url?.scheme == "https", web.url?.host()?.lowercased() == from.host.lowercased() else { return no("NotAllowedError") }
        guard let o = m["options"] as? [String: Any], let challenge = (o["challenge"] as? String).flatMap(Passkey.bytes), (1...4096).contains(challenge.count) else { return no("NotAllowedError") }
        guard let owner = Passkey.owner(o["rp"] as? String, host: from.host, site: { ShieldCore.site(URL(string: "https://\($0)/")) }) else { return no("SecurityError") }
        // Only for the page one is looking at, one at a time, and not again and again by itself.
        guard ask == nil, web.window != nil, UIApplication.shared.applicationState == .active else { return no("NotAllowedError") }
        if m["pressed"] as? Bool != true { if bold == web.url { return no("NotAllowedError") }; bold = web.url }
        guard Keyring.able else {
            Browser.shared.say(Notice(kind: .word, words: "パスキーを使うには、\(Phone.word)にパスコードを設定してください"))
            return no("NotAllowedError")
        }
        let origin = Passkey.origin(from.host, from.port), time = min(600, max(60, ((o["time"] as? NSNumber)?.doubleValue ?? 0) / 1000)), there = web.url

        if what == "create" {
            let algs = (o["algs"] as? [NSNumber] ?? []).map(\.intValue)
            guard algs.contains(-7) else { return no("NotSupportedError") }
            guard o["away"] as? Bool != true, let user = (o["user"] as? String).flatMap(Passkey.bytes), (1...64).contains(user.count) else { return no("NotAllowedError") }
            let but = Set((o["but"] as? [String] ?? []).prefix(200)), name = o["name"] as? String ?? "", shown = o["shown"] as? String ?? ""
            guard let (proof, _) = await wait(Ask(what: .make, owner: owner, name: name.isEmpty ? shown : name, secret: tab.secret, tab: tab), time), tab.web === web, web.url?.host() == there?.host() else { return no("NotAllowedError") }
            // Said only now, so that a page can't find out unasked who has a key.
            if Keyring.all().contains(where: { $0.owner == owner && but.contains($0.id) }) {
                Browser.shared.say(Notice(kind: .word, words: "このサイトのパスキーは、もうTsugiにあります"))
                return no("InvalidStateError")
            }
            do {
                let (item, x, y, der) = try Keyring.make(owner: owner, user: user, name: name, shown: shown, proof)
                let id = Passkey.bytes(item.id) ?? Data(), data = Passkey.data(ownerHash: Keyring.hash(Data(owner.utf8)), verified: true, new: (id, x, y))
                return ["id": item.id, "client": Passkey.text(Passkey.client("webauthn.create", challenge: challenge, origin: origin)), "data": Passkey.text(data), "object": Passkey.text(Passkey.object(data)), "key": Passkey.text(der)]
            } catch {
                Browser.shared.say(Notice(kind: .word, words: "パスキーを保存できませんでした"))
                return no("NotAllowedError")
            }
        }

        let only = Set((o["only"] as? [String] ?? []).prefix(200)), mine = Keyring.all().filter { $0.owner == owner && (only.isEmpty || only.contains($0.id)) }
        guard let (proof, chosen) = await wait(Ask(what: mine.isEmpty ? .none : .use(mine), owner: owner, secret: tab.secret, tab: tab), time), let item = chosen, tab.web === web, web.url?.host() == there?.host() else { return no("NotAllowedError") }
        let data = Passkey.data(ownerHash: Keyring.hash(Data(owner.utf8)), verified: true), client = Passkey.client("webauthn.get", challenge: challenge, origin: origin)
        guard let sign = try? Keyring.sign(item, data + Keyring.hash(client), proof) else {
            Browser.shared.say(Notice(kind: .word, words: "このパスキーは使えなくなっています。別の方法でログインして、作り直してください"))
            return no("NotAllowedError")
        }
        return ["id": item.id, "client": Passkey.text(client), "data": Passkey.text(data), "sign": Passkey.text(sign), "user": Passkey.text(item.user)]
    }

    private func wait(_ a: Ask, _ seconds: Double) async -> (LAContext, Keyring.Item?)? {
        withAnimation(.spring(duration: 0.35)) { ask = a }
        ending = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled, ask?.id == a.id { reply(nil) } }
        return await withCheckedContinuation { answer = $0 }
    }

    private func reply(_ r: (LAContext, Keyring.Item?)?) {
        ending?.cancel()
        if r == nil { proof?.invalidate() }
        (proof, busy) = (nil, false)
        withAnimation(.easeOut(duration: 0.2)) { ask = nil }
        answer?.resume(returning: r)
        answer = nil
    }

    func cancel() { reply(nil) }

    /// The person agreed: now they prove who they are.
    func go(_ item: Keyring.Item?) {
        guard let a = ask, !busy else { return }
        busy = true
        let c = LAContext()
        proof = c
        Task {
            let words = item == nil ? "\(a.owner)のパスキーを作ります" : "\(a.owner)にログインします"
            #if targetEnvironment(simulator)
            let fine = true
            #else
            // Its sheet makes Tsugi step back for a moment; no film is to go into a small window for that.
            Floating.shared.hold = true
            let fine = (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: words)) == true
            Floating.shared.hold = false
            #endif
            _ = words
            guard ask?.id == a.id else { return }
            if fine { reply((c, item)) } else { busy = false }
        }
    }
}

struct PasskeySheet: View {
    var ask: PasskeyDesk.Ask
    private var desk: PasskeyDesk { .shared }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Label(title, systemImage: "person.badge.key.fill").font(.headline)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ask.owner).font(.title3.weight(.bold)).foregroundStyle(Theme.gold).lineLimit(2).textSelection(.enabled)
                    if !ask.name.isEmpty { Text(ask.name).font(.subheadline).lineLimit(1) }
                }
                switch ask.what {
                case .make:
                    words("この\(Phone.word)のTsugiだけに保存します。Tsugiを消すと使えなくなるので、元のログイン方法も残しておいてください。")
                    if ask.secret { words("プライベートタブを閉じても、このパスキーは残ります。") }
                    buttons("\(Keyring.way)で作る") { desk.go(nil) }
                case .use(let list):
                    if list.count == 1, let one = list.first {
                        Text(one.words).font(.subheadline)
                        buttons("\(Keyring.way)でログイン") { desk.go(one) }
                    } else {
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(list) { i in
                                    Button { desk.go(i) } label: { HStack { Text(i.words).lineLimit(1); Spacer(); Image(systemName: "chevron.right") }.padding(.horizontal, 14).frame(minHeight: 48) }.buttonStyle(Slab(lit: false, corner: 12))
                                }
                            }
                        }
                        .frame(maxHeight: 260).fixedSize(horizontal: false, vertical: true)
                        buttons(nil) {}
                    }
                case .none:
                    words("このサイトのパスキーは、まだTsugiにありません。パスワードなどでログインしてから、サイトの設定でパスキーを追加すると、次から使えます。iCloudに入っているパスキーは使えません。")
                    buttons(nil) {}
                }
            }
            .disabled(desk.busy)
            .padding(24)
            .frame(maxWidth: 460)
            .panel()
            .padding(24)
        }
        .transition(.scale(scale: 0.92).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("passkey")
    }

    private var title: String { if case .make = ask.what { "パスキーを作る" } else { "パスキーでログイン" } }
    private func words(_ s: String) -> some View { Text(s).font(.subheadline).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }
    private func buttons(_ go: String?, _ f: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button(go == nil ? "閉じる" : "やめる") { desk.cancel() }.buttonStyle(StoneButton()).accessibilityIdentifier("passno")
            if let go { Button(go, action: f).buttonStyle(GoldButton()).accessibilityIdentifier("passyes") }
        }
    }
}

/// In the settings: what is there, and taking it away.
struct PasskeyList: View {
    @State private var all = Keyring.all()
    @State private var leaving: Keyring.Item?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if all.isEmpty { Text("サイトの設定でパスキーを追加すると、ここに並びます。").font(.footnote).foregroundStyle(Theme.quiet) }
            ForEach(all) { i in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.owner).lineLimit(1)
                        Text("\(i.words)　\(i.made.formatted(.dateTime.year().month().day().locale(Locale(identifier: "ja_JP"))))").font(.caption).foregroundStyle(Theme.quiet).lineLimit(1)
                    }
                    Spacer()
                    Button("削除") { leaving = i }.buttonStyle(StoneButton())
                }
            }
            Text("鍵はこの\(Phone.word)の中だけにあり、取り出せません。Tsugiを消すと使えなくなります。").font(.footnote).foregroundStyle(Theme.quiet)
        }
        .confirmationDialog("\(leaving?.owner ?? "")のパスキーを削除", isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, titleVisibility: .visible, presenting: leaving) { i in
            Button("削除", role: .destructive) { Keyring.forget(i.id); all = Keyring.all() }
        } message: { _ in Text("元に戻せません。別の方法でログインできることを確かめてからにしてください。") }
    }
}
