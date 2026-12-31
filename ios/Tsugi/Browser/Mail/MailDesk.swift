import Foundation
import Network
import Security
import SwiftUI
import WebKit

/// The Gmail accounts whose newest letters Tsugi may look at when the button is pressed. The app
/// password can read all of the mail: it stands in the keychain of this iPad alone and goes nowhere
/// but to Google's mail server.
enum Boxes {
    private static let service = "tsugi.mail"
    private static func query(_ who: String? = nil) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrSynchronizable: false]
        if let who { q[kSecAttrAccount] = who }
        return q
    }
    static func all() -> [String] {
        var q = query()
        q[kSecMatchLimit] = kSecMatchLimitAll
        q[kSecReturnAttributes] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let list = out as? [[CFString: Any]] else { return [] }
        return list.compactMap { $0[kSecAttrAccount] as? String }.sorted()
    }
    static func keep(_ who: String, _ word: String) -> Bool {
        forget(who)
        var q = query(who)
        q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        q[kSecValueData] = Data(word.utf8)
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func forget(_ who: String) { SecItemDelete(query(who) as CFDictionary) }
    private static func word(_ who: String) -> String? {
        var q = query(who)
        q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    /// The letters since then. With a word given, only tries whether it opens the box.
    static func letters(_ who: String, since: Date, trying: String? = nil) async throws -> [Letter] {
        guard let word = trying ?? word(who) else { throw Imap.Trouble.refused }
        // Encrypted from the first byte, and only with a certificate the iPad trusts.
        let line = NWConnection(host: "imap.gmail.com", port: 993, using: .tls)
        let end = Task { try await Task.sleep(for: .seconds(20)); line.cancel() }
        defer { end.cancel(); line.cancel() }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let once = Once()
            line.stateUpdateHandler = { s in
                switch s {
                case .ready: if once.first() { c.resume() }
                case .failed, .waiting, .cancelled: if once.first() { c.resume(throwing: Imap.Trouble.broken) }
                default: break
                }
            }
            line.start(queue: .main)
        }
        var imap = Imap(send: { d in
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                line.send(content: d, completion: .contentProcessed { e in if let e { c.resume(throwing: e) } else { c.resume() } })
            }
        }, more: {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data?, Error>) in
                line.receive(minimumIncompleteLength: 1, maximumLength: 65536) { d, _, _, e in if let d, !d.isEmpty { c.resume(returning: d) } else if let e { c.resume(throwing: e) } else { c.resume(returning: nil) } }
            }
        })
        try await imap.enter(who, word)
        let got = trying == nil ? try await imap.letters(since: since) : []
        await imap.leave()
        return got
    }
}

/// True only the first time. Used from the main queue alone.
private final class Once: @unchecked Sendable {
    private var used = false
    func first() -> Bool { defer { used = true }; return !used }
}

/// Fetches a code when asked to, and puts it into the field. Never sends the form.
@MainActor @Observable
final class MailDesk {
    static let shared = MailDesk()
    struct Found: Identifiable { let id = UUID(); var code: String; var from: String; var domain: String; var box: String; var date: Date; var fits: Bool }

    private(set) var busy = false
    /// To choose from, because the sender isn't the site that is open.
    private(set) var choice: [Found] = []
    private(set) var site = ""
    @ObservationIgnored private var work: Task<Void, Never>?
    private(set) var boxes = Boxes.all()
    func look() { boxes = Boxes.all() }

    func cancel() { work?.cancel(); busy = false; withAnimation { choice = [] } }

    func fetch(for tab: Tab) {
        guard !busy, let url = tab.web?.url, url.scheme == "https" else { return }
        let here = ShieldCore.site(url), say = { (s: String) in Browser.shared.say(Notice(kind: .word, words: s)) }
        guard !Code.money(site: url.host() ?? "") else { return say("お金に関わるサイトのコードは、Tsugiでは入れません。ご自身で入れてください") }
        (busy, site) = (true, here)
        let boxes = boxes
        work = Task {
            defer { busy = false }
            // The letter may still be on its way.
            for turn in 0..<9 {
                if turn > 0 { try? await Task.sleep(for: .seconds(4)) }
                guard !Task.isCancelled else { return }
                var found: [Found] = [], failed: [String] = [], money = false
                await withTaskGroup(of: (String, [Letter]?).self) { g in
                    for b in boxes { g.addTask { (b, try? await Boxes.letters(b, since: .now - 600)) } }
                    for await (b, list) in g {
                        guard let list else { failed.append(b); continue }
                        for l in list {
                            guard let code = Code.find(l) else { continue }
                            if Code.money(site: here, l) { money = true; continue }
                            found.append(Found(code: code, from: l.from, domain: l.domain, box: b, date: l.date, fits: l.genuine && ShieldCore.site(URL(string: "https://\(l.domain)/")) == here))
                        }
                    }
                }
                guard !Task.isCancelled else { return }
                found.sort { $0.date > $1.date }
                if let one = found.first(where: \.fits) { return await put(one, into: tab) }
                if !found.isEmpty { withAnimation(.spring(duration: 0.35)) { choice = Array(found.prefix(4)) }; return }
                if money { return say("お金に関わるコードのようなので、Tsugiでは入れません。メールを見て、ご自身で入れてください") }
                if failed.count == boxes.count { return say("メールを見られませんでした。設定の「メールのコード」を確かめてください") }
            }
            say("この10分に届いたコードは見つかりませんでした")
        }
    }

    func put(_ f: Found, into tab: Tab) async {
        withAnimation(.easeOut(duration: 0.2)) { choice = [] }
        // The page may have become another one meanwhile.
        guard let url = tab.web?.url, url.scheme == "https", ShieldCore.site(url) == site, await tab.code(f.code) else {
            return Browser.shared.say(Notice(kind: .word, words: "コードを入れる欄が見つかりませんでした"))
        }
        Browser.shared.say(Notice(kind: .word, words: "\(f.box)に\(f.domain)から届いたコードを入れました"))
    }
}

/// Appears only where a page asks for a code, and only once an account has been set up.
struct CodeKey: View {
    var tab: Tab
    private var desk: MailDesk { .shared }
    var body: some View {
        if tab.asksCode, !desk.boxes.isEmpty {
            VStack(spacing: 10) {
                if !desk.choice.isEmpty { choose }
                Button { desk.busy ? desk.cancel() : desk.fetch(for: tab) } label: {
                    HStack(spacing: 10) {
                        if desk.busy { ProgressView().tint(Theme.gold) } else { Image(systemName: "envelope.badge.fill") }
                        Text(desk.busy ? "メールを見ています（押すとやめる）" : "メールのコードを入れる")
                    }
                }
                .buttonStyle(GoldButton())
                .accessibilityIdentifier("mailcode")
            }
            .padding(14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("送り主が、開いているサイトと違います").font(.headline)
            Text("開いているサイト：\(desk.site)\n偽のサイトにコードを渡さないよう、合っているか確かめてください。").font(.subheadline).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            ForEach(desk.choice) { f in
                Button { Task { await desk.put(f, into: tab) } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(f.domain).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text("\(f.box)　\(f.date.formatted(.dateTime.hour().minute()))").font(.caption).foregroundStyle(Theme.quiet).lineLimit(1)
                        }
                        Spacer()
                        Text(f.code).font(.headline.monospacedDigit())
                    }
                    .padding(.horizontal, 14).frame(minHeight: 52)
                }
                .buttonStyle(Slab(lit: false, corner: 12))
            }
            HStack { Spacer(); Button("やめる") { desk.cancel() }.buttonStyle(StoneButton()) }
        }
        .padding(18)
        .frame(maxWidth: 480)
        .panel()
    }
}

/// In the settings: the accounts, a new one, taking one away.
struct MailBoxes: View {
    @State private var who = ""
    @State private var word = ""
    @State private var trying = false
    @State private var note: String?
    @Environment(\.dismiss) private var dismiss
    private var desk: MailDesk { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ログインでコードを求められた時に、Gmailに届いたコードを入れるボタンが出ます。押した時だけ、この10分に届いたメールを見ます。メールを消したり、既読にしたり、保存したりはしません。").font(.footnote).foregroundStyle(Theme.quiet)
            ForEach(desk.boxes, id: \.self) { b in
                HStack { Label(b, systemImage: "envelope").lineLimit(1); Spacer(); Button("外す") { Boxes.forget(b); desk.look() }.buttonStyle(StoneButton()) }
            }
            TextField("Gmailのアドレス", text: $who).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
            SecureField("アプリ パスワード（16文字）", text: $word).textFieldStyle(.roundedBorder)
            HStack {
                Button(trying ? "確かめています…" : "つなぐ") { join() }.buttonStyle(GoldButton()).disabled(trying || !who.contains("@") || plain.count != 16)
                Button("アプリ パスワードを作る") { dismiss(); Browser.shared.open(URL(string: "https://myaccount.google.com/apppasswords")!) }.buttonStyle(StoneButton())
            }
            if let note { Text(note).font(.footnote).foregroundStyle(Theme.warning) }
            Text("いつものパスワードではなく、Googleのページで作るTsugi専用のパスワードです。2段階認証がオンのアカウントで作れます。メール全部を読める強い鍵なので、この\(Phone.word)のキーチェーンだけに置きます。使わなくなったら、Googleの同じページで消してください。").font(.footnote).foregroundStyle(Theme.quiet)
        }
        .onAppear { desk.look() }
    }

    private var plain: String { word.filter { !$0.isWhitespace } }
    private func join() {
        let who = who.trimmingCharacters(in: .whitespaces).lowercased(), word = plain
        (trying, note) = (true, nil)
        Task {
            do {
                _ = try await Boxes.letters(who, since: .now, trying: word)
                note = Boxes.keep(who, word) ? nil : "保存できませんでした"
                if note == nil { (self.who, self.word) = ("", "") }
                desk.look()
            } catch Imap.Trouble.refused { note = "Gmailが受け付けませんでした。アドレスとアプリ パスワードを確かめてください" } catch { note = "Gmailにつながりませんでした" }
            trying = false
        }
    }
}
