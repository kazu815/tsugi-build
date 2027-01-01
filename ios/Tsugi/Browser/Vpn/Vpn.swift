import Foundation
import Network
import Security
import SwiftUI
import WebKit

/// The person's own VPN, for tabs that are opened for it and for nothing else. Signing, the lists and
/// all other tabs go as always. Such tabs have a place of their own for what sites keep, and from
/// its first moment on that place knows only the way through the tunnel: when the tunnel is gone,
/// nothing loads, and nothing goes around it.
@MainActor @Observable
final class Vpn {
    static let shared = Vpn()
    enum Stand: Equatable { case off, connecting, up, down }

    private(set) var stand = Stand.off
    /// The name of the file it was set up with. None: there is none yet.
    private(set) var name: String?
    /// What came of comparing where one seems to be.
    private(set) var seen: String?
    private(set) var asking = false
    var set: Bool { name != nil }

    @ObservationIgnored private var port: UInt16 = 0
    @ObservationIgnored private let user = UUID().uuidString, pass = UUID().uuidString + UUID().uuidString
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private(set) var rule: WKContentRuleList?
    private static let service = "tsugi.vpn", title = "browser.vpn.name"

    private init() { if Self.load() != nil { name = UserDefaults.standard.string(forKey: Self.title) ?? "VPN" } }

    /// Where VPN tabs keep their logins. Until the tunnel has a door it points to one that is never open.
    @ObservationIgnored private(set) lazy var store: WKWebsiteDataStore = {
        #if targetEnvironment(simulator)
        let s = Bench.on ? WKWebsiteDataStore.nonPersistent() : WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6F1D2C0A-7C55-4E0B-9B0E-5A0C7E21B7A1")!)
        #else
        let s = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6F1D2C0A-7C55-4E0B-9B0E-5A0C7E21B7A1")!)
        #endif
        s.proxyConfigurations = [way(port == 0 ? 1 : port)]
        return s
    }()
    private func way(_ port: UInt16) -> ProxyConfiguration {
        var p = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!))
        p.applyCredential(username: user, password: pass)
        p.allowFailover = false
        return p
    }

    // MARK: The file

    enum Trouble: Error { case words(String) }
    func take(_ file: URL) throws {
        let open = file.startAccessingSecurityScopedResource()
        defer { if open { file.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: file), d.count < 20_000, let text = String(data: d, encoding: .utf8) else { throw Trouble.words("このファイルは読めませんでした。") }
        try take(text, file.deletingPathExtension().lastPathComponent)
    }
    func take(_ text: String, _ title: String) throws {
        let bad = text.withCString { tsugi_veil_check($0) }
        guard bad == 0 else {
            throw Trouble.words(switch bad {
            case -1: "WireGuardの設定ファイルではないか、秘密の鍵が入っていません。作ったファイルを、そのまま選んでください。"
            case -2: "ファイルに、端末の番地（Address）がありません。"
            case -3: "ファイルに、つなぐ先の鍵（PublicKey）がありません。"
            case -4: "ファイルに、つなぐ先（Endpoint）がありません。"
            default: "ファイルの中の鍵を読めませんでした。"
            })
        }
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service, kSecAttrAccount: "conf", kSecAttrSynchronizable: false]
        SecItemDelete(q as CFDictionary)
        let new = q.merging([kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, kSecValueData: Data(text.utf8)]) { $1 }
        guard SecItemAdd(new as CFDictionary, nil) == errSecSuccess else { throw Trouble.words("キーチェーンに入れられませんでした。") }
        UserDefaults.standard.set(title, forKey: Self.title)
        halt()
        (name, seen) = (title, nil)
    }
    private static func load() -> String? {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "conf", kSecAttrSynchronizable: false, kSecReturnData: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    /// The file, its key and what sites kept in VPN tabs.
    func forget() {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service, kSecAttrSynchronizable: false] as [CFString: Any] as CFDictionary)
        UserDefaults.standard.removeObject(forKey: Self.title)
        halt()
        (name, seen) = (nil, nil)
        let s = store
        Task { await s.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) }
    }

    // MARK: The tunnel

    /// Before a VPN tab loads anything. False: there is no way, and then nothing is loaded.
    func ready() async -> Bool {
        if stand == .off {
            guard let conf = Self.load() else { return false }
            let was = port, got = conf.withCString { c in user.withCString { u in pass.withCString { p in tsugi_veil_start(c, u, p, was) } } }
            guard got > 0 else { return false }
            port = UInt16(got)
            // The same door as before needs no word: what is open there goes on.
            if port != was { store.proxyConfigurations = [way(port)] }
            stand = .connecting
            watch()
        }
        if rule == nil {
            // What iOS fetches for a film all by itself, beside WebKit, would go around the tunnel.
            rule = try? await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "tsugi.vpn", encodedContentRuleList: #"[{"trigger":{"url-filter":"\\.m3u8","resource-type":["media"]},"action":{"type":"block"}}]"#)
        }
        for _ in 0..<65 where stand == .connecting { look(); if stand == .connecting { try? await Task.sleep(for: .milliseconds(200)) } }
        return stand == .up
    }

    private func look() {
        let new: Stand = switch tsugi_veil_state() { case 0: .connecting; case 1: .up; case 2: .down; default: .off }
        guard new != stand else { return }
        let was = stand
        withAnimation(.easeOut(duration: 0.25)) { stand = new }
        if new == .down, was == .up { Browser.shared.say(Notice(kind: .word, words: "VPNが切れました。VPNのタブは止めています（ふつうの回線には切り替えていません）")) }
        if new == .up, was == .down { Browser.shared.say(Notice(kind: .word, words: "VPNがまたつながりました")) }
    }
    private func watch() {
        watching?.cancel()
        watching = Task {
            var idle = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                look()
                // No tab needs it any more.
                let b = Browser.shared, used = asking || (b.tabs + [b.floated].compactMap { $0 }).contains { $0.vpn && $0.web != nil }
                idle = used ? 0 : idle + 1
                if idle > 30 { halt(); return }
            }
        }
    }
    private func halt() {
        watching?.cancel()
        watching = nil
        tsugi_veil_stop()
        stand = .off
    }
    /// iOS shuts the door of an app that sleeps. It opens again at the same place.
    func returned() {
        guard stand != .off, !tsugi_veil_open() else { return }
        stand = .off
        Task { _ = await ready() }
    }

    // MARK: Where one seems to be

    /// Asks one public page twice, once each way, which country it sees. Only when the person presses.
    func compare() {
        guard !asking else { return }
        asking = true
        seen = nil
        Task {
            defer { asking = false }
            func place(_ c: URLSessionConfiguration) async -> String? {
                c.timeoutIntervalForRequest = 12
                let s = URLSession(configuration: c)
                defer { s.invalidateAndCancel() }
                guard let (d, _) = try? await s.data(from: URL(string: "https://www.cloudflare.com/cdn-cgi/trace")!), let t = String(data: d, encoding: .utf8) else { return nil }
                func line(_ k: String) -> String? { t.split(separator: "\n").first { $0.hasPrefix(k + "=") }.map { String($0.dropFirst(k.count + 1)) } }
                guard let ip = line("ip") else { return nil }
                let land = line("loc").flatMap { Locale(identifier: "ja_JP").localizedString(forRegionCode: $0) } ?? "不明"
                return "\(land)（\(ip)）"
            }
            guard await ready() else { seen = "VPNにつながりませんでした。ファイルが新しいか、ネットにつながっているかを確かめてください。"; return }
            let inside = URLSessionConfiguration.ephemeral
            inside.proxyConfigurations = [way(port)]
            async let a = place(.ephemeral)
            async let b = place(inside)
            let (plain, through) = await (a, b)
            guard let through else { seen = "VPNを通して、ページを開けませんでした。"; return }
            seen = plain == through ? "VPNを通しても、同じ場所に見えています。\(through)" : "ふだん：\(plain ?? "不明")\nVPN：\(through)"
        }
    }

    /// For pages in VPN tabs, before anything of theirs runs: calls from browser to browser and names
    /// fetched ahead would show where the person really is.
    static let guardian = """
    (()=>{const none={value:undefined,writable:false,configurable:false,enumerable:false};
    for(const n of ['RTCPeerConnection','webkitRTCPeerConnection','RTCDataChannel','RTCIceTransport','RTCDtlsTransport','WebTransport'])try{Object.defineProperty(window,n,none)}catch{}
    const P=HTMLMediaElement.prototype,can=P.canPlayType;P.canPlayType=new Proxy(can,{apply:(f,s,a)=>/mpegurl/i.test(String(a[0]))?'':Reflect.apply(f,s,a)});
    const m=document.createElement('meta');m.httpEquiv='x-dns-prefetch-control';m.content='off';document.documentElement?.append(m);m.remove()})();
    """
}

/// In the settings.
struct VpnCard: View {
    @State private var picking = false
    @State private var wrong: String?
    @State private var leaving = false
    private var vpn: Vpn { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("自分で用意したWireGuardの設定ファイル（.conf）を選ぶと、「VPNのタブ」だけがそこを通ります。ふつうのタブと署名は通りません。ログインは、VPNのタブで別になります。").font(.subheadline).foregroundStyle(Theme.quiet)
            if let name = vpn.name {
                HStack(spacing: 10) {
                    Image(systemName: vpn.stand == .down ? "exclamationmark.shield.fill" : "lock.shield.fill").foregroundStyle(vpn.stand == .down ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(Theme.goldFill))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(words).font(.caption).foregroundStyle(Theme.quiet)
                    }
                }
                .accessibilityElement(children: .combine).accessibilityIdentifier("vpnstand")
                HStack {
                    Button(vpn.asking ? "調べています…" : "つながるか確かめる") { vpn.compare() }.buttonStyle(StoneButton()).disabled(vpn.asking).accessibilityIdentifier("vpncheck")
                    Button("ほかのファイルにする") { picking = true }.buttonStyle(StoneButton())
                }
                if let s = vpn.seen { Text(s).font(.footnote).foregroundStyle(Theme.text).textSelection(.enabled) }
                Text("確かめる時は、cloudflare.comに、どこの国から見えるかを2回たずねます。").font(.footnote).foregroundStyle(Theme.quiet)
                Button("VPNの設定を消す") { leaving = true }.buttonStyle(StoneButton())
            } else {
                Button("ファイルから選ぶ") { picking = true }.buttonStyle(StoneButton()).accessibilityIdentifier("vpnpick")
                Text("鍵の入ったファイルなので、人に渡さないでください。中身は、この\(Phone.word)のキーチェーンだけに入れます。").font(.footnote).foregroundStyle(Theme.quiet)
            }
            if let wrong { Text(wrong).font(.footnote).foregroundStyle(Theme.warning).accessibilityIdentifier("vpnwrong") }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { got in
            guard let f = try? got.get() else { return }
            do { try vpn.take(f); wrong = nil } catch Vpn.Trouble.words(let w) { wrong = w } catch { wrong = "このファイルは読めませんでした。" }
        }
        .confirmationDialog("VPNの設定と、VPNのタブのログインを消します。", isPresented: $leaving, titleVisibility: .visible) {
            Button("消す", role: .destructive) { Browser.shared.tabs.filter(\.vpn).forEach { Browser.shared.close($0) }; vpn.forget() }
        }
    }
    private var words: String {
        switch vpn.stand { case .off: "使う時につながります"; case .connecting: "つないでいます"; case .up: "つながっています"; case .down: "切れています。つなぎ直しを続けています" }
    }
}
