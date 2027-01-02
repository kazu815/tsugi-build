import QuickLook
import SwiftUI
import WebKit

/// Bookmarks, history and downloads.
struct Library: View {
    var flat = false
    /// What is shown first.
    var first = Part.marks
    @Environment(Browser.self) private var browser
    @Environment(\.dismiss) private var dismiss
    enum Part: String, CaseIterable { case marks = "ブックマーク", visits = "履歴", loads = "ダウンロード"
        var icon: String { switch self { case .marks: "star.fill"; case .visits: "clock"; case .loads: "arrow.down.circle" } }
    }
    @State private var chosen: Part?
    private var part: Part { get { chosen ?? first } nonmutating set { chosen = newValue } }
    @FocusState private var typing: Bool
    @State private var words = ""
    @State private var clearing = false
    @State private var look: URL?

    var body: some View {
        let memory = Memory.shared
        NavigationStack {
            let way = flat ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            way {
                if flat {
                    VStack(spacing: 10) {
                        ForEach(Part.allCases, id: \.self) { p in
                            Button { part = p } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: p.icon).frame(width: 24)
                                    Text(p.rawValue).font(.subheadline.weight(.semibold))
                                    Spacer(minLength: 0)
                                }
                                .foregroundStyle(part == p ? Theme.gold : Theme.text).padding(.horizontal, 14).frame(minHeight: 50)
                            }
                            .buttonStyle(Slab(lit: part == p, corner: 12))
                            .accessibilityAddTraits(part == p ? .isSelected : [])
                        }
                    }
                    .frame(width: 210).padding(.leading, 20).padding(.top, 18)
                } else {
                    Picker("", selection: Binding { part } set: { part = $0 }) { ForEach(Part.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).padding(16)
                }
                VStack(spacing: 0) {
                    if part == .visits { Seek(hint: "履歴を検索", words: $words, typing: $typing).padding(.horizontal, 16).padding(.top, flat ? 18 : 0).padding(.bottom, 10) }
                    List {
                        switch part {
                        case .marks:
                            if Phone.on, let t = browser.tab, let url = t.url {
                                let has = memory.marked(url)
                                Button { memory.mark(url, t.title) } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: has ? "star.slash" : "plus").fontWeight(.bold).foregroundStyle(Theme.gold).frame(width: 26)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(has ? "ブックマークから外す" : "このページを追加").fontWeight(.semibold)
                                            Text(t.title.isEmpty ? t.host : t.title).font(.caption).foregroundStyle(Theme.quiet).lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .frame(minHeight: 50).contentShape(.rect)
                                }
                                .buttonStyle(.plain).accessibilityIdentifier("markthis")
                            }
                            ForEach(memory.marks) { m in row(m.title, m.url.host() ?? "", "star.fill") { go(m.url) } }
                                .onDelete { memory.marks.remove(atOffsets: $0) }
                                .onMove { memory.marks.move(fromOffsets: $0, toOffset: $1) }
                        case .visits:
                            let found = memory.visits.filter { words.isEmpty || ($0.title + $0.url.absoluteString).localizedCaseInsensitiveContains(words) }.prefix(600)
                            ForEach(days(Array(found)), id: \.0) { day, visits in
                                Section(day) {
                                    ForEach(visits) { v in row(v.title.isEmpty ? v.url.absoluteString : v.title, v.url.host() ?? "", "clock") { go(v.url) } }
                                        .onDelete { for i in $0 { memory.forget(visits[i]) } }
                                }
                            }
                        case .loads:
                            ForEach(browser.loads.all) { l in
                                HStack {
                                    Button { if l.state == .done { look = l.file } } label: {
                                        HStack(spacing: 14) {
                                            Image(systemName: l.state == .failed ? "exclamationmark.triangle" : "doc.fill").foregroundStyle(Theme.gold).frame(width: 26)
                                            VStack(alignment: .leading, spacing: 5) {
                                                Text(l.name).lineLimit(1)
                                                if l.state == .running { ProgressView(value: l.fraction).tint(Theme.gold) }
                                                if l.state == .failed { Text("受け取れませんでした").font(.caption).foregroundStyle(Theme.warning) }
                                            }
                                            Spacer()
                                        }
                                        .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                    if let f = l.file, l.state == .done { ShareLink(item: f) { Image(systemName: "square.and.arrow.up") }.buttonStyle(.borderless) }
                                }
                                .frame(minHeight: 48)
                            }
                            .onDelete { let all = browser.loads.all; for i in $0 { browser.loads.remove(all[i]) } }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .scrollContentBackground(.hidden)
                    .hushing()
                    .overlay { if none { Text(part == .marks ? Phone.on ? "まだブックマークはありません。" : "メニューの星で、開いているページを入れられます。" : part == .visits ? "まだ履歴はありません。" : "受け取ったファイルがここに並びます。「ファイル」アプリのTsugiの中にもあります。").foregroundStyle(Theme.quiet).multilineTextAlignment(.center).padding(40) } }
                }
            }
            .background { Backdrop().ignoresSafeArea() }
            .navigationTitle(part.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("閉じる") { dismiss() } }
                if part == .visits { ToolbarItem(placement: .topBarTrailing) { Button("消去") { clearing = true } } }
                if part == .marks { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
            }
            .confirmationDialog("履歴を消去", isPresented: $clearing, titleVisibility: .visible) {
                Button("この1時間", role: .destructive) { memory.forgetVisits(since: .now - 3600) }
                Button("今日", role: .destructive) { memory.forgetVisits(since: Calendar.current.startOfDay(for: .now)) }
                Button("全部", role: .destructive) { memory.forgetVisits(since: nil) }
            }
        }
        .quickLookPreview($look)
        .foregroundStyle(Theme.text)
        .tint(Theme.gold)
    }

    private var none: Bool {
        switch part { case .marks: Memory.shared.marks.isEmpty; case .visits: Memory.shared.visits.isEmpty; case .loads: browser.loads.all.isEmpty }
    }

    private func go(_ url: URL) {
        guard !Hush.shared.took() else { return }
        dismiss()
        browser.open(url)
    }

    private func days(_ v: [Visit]) -> [(String, [Visit])] {
        var out: [(String, [Visit])] = []
        for one in v {
            let day = one.date.formatted(.dateTime.month().day().weekday().locale(Locale(identifier: "ja_JP")))
            if out.last?.0 == day { out[out.count - 1].1.append(one) } else { out.append((day, [one])) }
        }
        return out
    }

    private func row(_ title: String, _ under: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Theme.gold).frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).lineLimit(1)
                    Text(under).font(.caption).foregroundStyle(Theme.quiet).lineLimit(1)
                }
                Spacer()
            }
            .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.skin == .lumen ? .white : Theme.skin == .liquid ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.62) : Color.black.opacity(0.35))
    }
}

struct Settings: View {
    var flat = false
    @Environment(Browser.self) private var browser
    @AppStorage(Wish.engine) private var engine = SearchEngine.google.rawValue
    @AppStorage(Wish.autoplay) private var autoplay = false
    @AppStorage(Wish.tube) private var tube = true
    @AppStorage(Wish.pip) private var pip = true
    @AppStorage(Wish.restore) private var restore = true
    @State private var diary = false
    @AppStorage(Wish.mix) private var mix = true
    @AppStorage(Wish.side) private var side = false
    @AppStorage(Wish.roof) private var dynamic = true
    @AppStorage(Wish.hover) private var hover = true
    @AppStorage(Wish.marked) private var marked = true
    @AppStorage(Wish.skipSongs) private var songs = 1
    @AppStorage(Wish.ahead) private var ahead = true
    @State private var wiped = false
    @AppStorage(Wish.twice) private var twice = true
    @AppStorage(Wish.copy) private var copy = true
    @AppStorage(Wish.chat) private var chat = true
    @AppStorage(Wish.memo) private var memo = true
    @AppStorage(Wish.rushing) private var rush = 2.0
    @AppStorage(Wish.near) private var near = true
    @AppStorage(Wish.tongue) private var tongue = true
    @AppStorage("browser.dark") private var dark = false
    @State private var clearing = false
    @State private var cleared = false

    var body: some View {
        Sheet(title: "ブラウザの設定", width: flat ? 860 : 560) {
            if flat {
                HStack(alignment: .top, spacing: 40) {
                    VStack(alignment: .leading, spacing: 20) { looks }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 20) { keeping }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else { looks; keeping }
        }
        .confirmationDialog("全部のサイトからログアウトします。", isPresented: $clearing, titleVisibility: .visible) {
            Button("消す", role: .destructive) {
                Task {
                    await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
                    cleared = true
                }
            }
        }
    }

    @ViewBuilder private var looks: some View {
            section("テーマ") { SkinPicker() }
            section("検索") {
                Picker("検索に使うサイト", selection: $engine) { ForEach(SearchEngine.allCases) { Text($0.name).tag($0.rawValue) } }.pickerStyle(.menu)
            }
            section("動画") {
                Toggle("小窓にするボタンを出す", isOn: $pip)
                Toggle("YouTubeをアプリ版に近い操作にする", isOn: $tube)
                Toggle("いくつものタブの音を同時に鳴らす", isOn: $mix)
                Toggle("音の出る自動再生を許す（新しいタブから）", isOn: $autoplay)
                Picker("動画の長押し（押している間だけ）", selection: $rush) { Text("使わない").tag(0.0); ForEach([1.5, 2, 2.5, 3, 4, 5], id: \.self) { Text("\($0.formatted())倍").tag($0) } }.pickerStyle(.menu)
                    .onChange(of: rush) { browser.tabs.forEach { $0.follow() } }
                Toggle("YouTubeのライブの全画面に、チャットの窓を出す（次に開いたページから）", isOn: $chat)
            }
            section("動画を飛ばす") {
                Toggle("YouTubeの案件の間、スキップボタンを出す", isOn: $marked)
                Text("みんなが登録した区間を使います（[SponsorBlock](https://sponsor.ajay.app)のデータ、CC BY-NC-SA 4.0）。問い合わせには、動画の番号を変換した物の頭4文字だけを送り、どの動画かは送りません。登録のない動画では出ません。").font(.footnote).foregroundStyle(Theme.quiet)
                Picker("アニメなどのOPとED", selection: $songs) { Text("ボタンを出す").tag(1); Text("自動で飛ばす").tag(2); Text("使わない").tag(0) }.pickerStyle(.menu)
                if songs > 0 {
                    Text("2つの話に共通する、60秒から115秒の曲を音で見つけます。保護された動画では使えません。YouTubeでは、3つの話で約90秒の同じ曲が流れた時だけ出します。音は保存せず、比べるための特徴だけをこの\(Phone.word)の中に置きます。").font(.footnote).foregroundStyle(Theme.quiet)
                    Toggle("1話目から出せるように、次の話を裏で調べる（Wi-Fiの時だけ、YouTube以外）", isOn: $ahead)
                    Button(wiped ? "消しました" : "覚えた曲と、出さないサイトを忘れる") { Songs.shared.wipe(); wiped = true }.buttonStyle(StoneButton()).disabled(wiped)
                }
                Text("次に開いたページから変わります。").font(.footnote).foregroundStyle(Theme.quiet)
            }
            section("リンクとメモ") {
                Toggle("リンクの長押しで、ページを浮かせて見る", isOn: $hover).onChange(of: hover) { browser.tabs.forEach { $0.follow() } }
                Text(hover ? "長押ししたままタブバーへ運ぶと、別のタブで開きます。QRコードの絵も、リンクと同じに扱えます。" : "長押しすると、前と同じメニューが出ます。タブバーへは運べません。").font(.footnote).foregroundStyle(Theme.quiet)
                Toggle("リンクを2回押すと、別のタブで裏に開く", isOn: $twice).onChange(of: twice) { browser.tabs.forEach { $0.follow() } }
                Toggle("コピーを止めているページでも、文章を選べるようにする（次に開いたページから）", isOn: $copy)
                Toggle("右の縁の下のほうから引いて、メモを出す", isOn: $memo)
            }
            if !Phone.on {
            section("寝ながらモード") {
                Toggle("動画だけを合わせ、空いた所に関連動画を出す", isOn: $near).onChange(of: near) { Bed.shared.stop() }
                Text(near ? "オフにすると、ページも検索もボタンも、ブラウザの画面全体が寝た向きに合います。" : "ブラウザの画面全体が寝た向きに合います。").font(.footnote).foregroundStyle(Theme.quiet)
                Toggle("ベロを1秒出して操作する", isOn: $tongue)
                Text("目を開けて出すと10秒戻り、目を閉じて出すと関連動画の一番上を再生します。引っ込めれば取り消せます。").font(.footnote).foregroundStyle(Theme.quiet)
                Stepper("傾きの強さ \(Bed.shared.strength)", value: Binding { Bed.shared.strength } set: { Bed.shared.strength = $0 }, in: 0...10)
                Text("顔はこの\(Phone.word)の中だけで読みます。カメラの映像は、保存も送信もしません。").font(.footnote).foregroundStyle(Theme.quiet)
            }
            }
            section("表示") {
                Toggle("ダイナミックタブバー（サイトの色をバーの後ろまで広げる）", isOn: $dynamic)
                if !Phone.on { Toggle("タブを左に縦に並べる", isOn: $side) }
                Toggle("どのサイトも暗くする", isOn: $dark)
                Toggle("前に開いていたタブを戻す", isOn: $restore)
            }
    }

    @ViewBuilder private var keeping: some View {
        let shield = Shield.shared
            section("広告の一覧") {
                Text("1日1回、Wi-Fiで自動で新しくなります。YouTubeなどで広告が出るようになったら、手で新しくすると直ることがあります。").font(.subheadline).foregroundStyle(Theme.quiet)
                HStack {
                    Button(shield.renewing ? "新しくしています…" : "今すぐ新しくする") { Task { await shield.renew() } }.buttonStyle(StoneButton()).disabled(shield.renewing || !shield.ready)
                    if let d = shield.date { Text(d.formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier: "ja_JP")))).font(.footnote).foregroundStyle(Theme.quiet) }
                }
                if let p = shield.problem { Text(p).font(.footnote).foregroundStyle(Theme.warning) }
            }
            section("パスキー") { PasskeyList() }
            section("メールのコード") { MailBoxes() }
            section("記録") {
                Text("履歴、ブックマーク、タブはこの\(Phone.word)の中だけに置き、どこにも送りません。").font(.subheadline).foregroundStyle(Theme.quiet)
                Button(cleared ? "消しました" : "Cookieとサイトのデータを消す") { clearing = true }.buttonStyle(StoneButton()).disabled(cleared)
            }
            section("不具合の記録") {
                Text("固まった時や読み込みが止まった時に、何が起きて、どう直したかをこの\(Phone.word)の中だけに残します。サイトの名前やアドレスは入りません。").font(.subheadline).foregroundStyle(Theme.quiet)
                let log = Diary.shared
                HStack {
                    Button(diary ? "閉じる" : "見る（\(log.all.count)件）") { withAnimation { diary.toggle() } }.buttonStyle(StoneButton()).disabled(log.all.isEmpty)
                    if !log.all.isEmpty {
                        ShareLink(item: log.text) { Text("書き出す") }.buttonStyle(StoneButton())
                        Button("消す") { log.forget(); diary = false }.buttonStyle(StoneButton())
                    }
                }
                if diary { Text(log.recent).font(.footnote).foregroundStyle(Theme.quiet).textSelection(.enabled) }
            }
            section("拡張機能（試し）") { TrialCard() }
            section("使わせてもらっている物") {
                Text("広告の一覧：uBlock Origin、EasyList、AdGuard、Peter Lowe。仕組み：adblock-rust（Brave）、uBlock Originのスクリプト。暗い表示：Dark Reader。読みやすい表示：Readability（Mozilla）。").font(.footnote).foregroundStyle(Theme.quiet)
            }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.bold()).foregroundStyle(Theme.light)
            content()
        }
        .padding(.bottom, 10)
    }
}

struct Article { var title: String; var by: String; var site: String; var body: String; var url: URL? }

/// An article by itself. The page's text is shown with scripts switched off.
struct Reader: View {
    @Environment(Browser.self) private var browser
    @Environment(\.dismiss) private var dismiss
    @AppStorage("reader.size") private var size = 19.0
    var article: Article

    var body: some View {
        NavigationStack {
            Text_(article: article, size: size) { url in dismiss(); browser.open(url) }
                .ignoresSafeArea(edges: .bottom)
                .background(Theme.bottom)
                .navigationTitle(article.site)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("閉じる") { dismiss() } }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("小さく", systemImage: "textformat.size.smaller") { size = max(14, size - 1) }
                        Button("大きく", systemImage: "textformat.size.larger") { size = min(34, size + 1) }
                    }
                }
        }
        .tint(Theme.gold)
    }

    private struct Text_: UIViewRepresentable {
        var article: Article
        var size: Double
        var open: (URL) -> Void

        final class Eyes: NSObject, WKNavigationDelegate {
            var open: (URL) -> Void
            init(_ open: @escaping (URL) -> Void) { self.open = open }
            func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
                if action.navigationType == .linkActivated {
                    if let u = action.request.url, u.scheme?.hasPrefix("http") == true { open(u) }
                    return .cancel
                }
                return .allow
            }
        }

        func makeCoordinator() -> Eyes { Eyes(open) }

        func makeUIView(context: Context) -> WKWebView {
            let c = WKWebViewConfiguration()
            c.websiteDataStore = .nonPersistent()
            c.defaultWebpagePreferences.allowsContentJavaScript = false
            for r in Shield.shared.rules { c.userContentController.add(r) }
            let web = WKWebView(frame: .zero, configuration: c)
            web.navigationDelegate = context.coordinator
            web.isOpaque = false
            web.backgroundColor = UIColor(Theme.bottom)
            return web
        }

        func updateUIView(_ web: WKWebView, context: Context) {
            let key = "\(size)"
            guard web.accessibilityHint != key else { return }
            web.accessibilityHint = key
            // Paper, or the dark of the looks; the lines and links in the look's colour.
            let light = Look.shared.scheme == .light, gold = Theme.skin == .obsidian
            let c = light ? (back: "#ffffff", text: "#1c1f26", head: "#11141b", quiet: "#5d6473", mark: "#1f3bff", box: "#f1f3f8", line: "#c3c9d6")
                : gold ? (back: "#0a0c10", text: "#e9e6de", head: "#ffe7a3", quiet: "#a3a9b8", mark: "#f0b849", box: "#14171f", line: "#4a5163")
                : (back: "#080b11", text: "#e4e9f1", head: "#f4f8ff", quiet: "#94a1b5", mark: "#6fbcff", box: "#121823", line: "#33415a")
            func plain(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;") }
            web.loadHTMLString("""
            <!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: http: data:; media-src https: http:; style-src 'unsafe-inline'">
            <style>
            body{background:\(c.back);color:\(c.text);font:\(size)px/1.9 "Hiragino Mincho ProN",serif;margin:0 auto;max-width:42em;padding:2em 1.4em 6em;-webkit-text-size-adjust:none;overflow-wrap:break-word}
            h1{font:800 1.7em/1.35 -apple-system;color:\(c.head);margin:.6em 0 .3em}.by{color:\(c.quiet);font:.8em -apple-system;padding-bottom:1.4em;border-bottom:1px solid \(c.mark)66;margin-bottom:1.6em}
            h2,h3{font-family:-apple-system;color:\(c.head)}a{color:\(c.mark)}img,video{max-width:100%;height:auto;border-radius:4px}pre{overflow-x:auto;background:\(c.box);padding:1em}
            blockquote{border-left:3px solid \(c.mark);margin-left:0;padding-left:1.2em;color:\(c.quiet)}figure{margin:1.6em 0}figcaption{font-size:.8em;color:\(c.quiet)}table{border-collapse:collapse}td,th{border:1px solid \(c.line);padding:.4em}
            </style><h1>\(plain(article.title))</h1><div class="by">\(plain([article.site, article.by].filter { !$0.isEmpty }.joined(separator: "　")))</div>\(article.body)</html>
            """, baseURL: article.url)
        }
    }
}

/// One press, and what came of it.
struct TrialCard: View {
    var body: some View {
        let t = Trial.shared
        VStack(alignment: .leading, spacing: 10) {
            Text("Tsugiで拡張機能が動くかを、自作の小さい拡張機能で確かめます。開いているタブには触りません。").font(.subheadline).foregroundStyle(Theme.quiet)
            Button(t.busy ? "試しています…" : "試す") { Task { await t.run() } }.buttonStyle(StoneButton()).disabled(t.busy).accessibilityIdentifier("trial")
            ForEach(t.steps) { s in
                Label { Text(s.words.isEmpty ? s.name : "\(s.name)：\(s.words)").font(.footnote).foregroundStyle(Theme.text) } icon: {
                    Image(systemName: s.good ? "checkmark.circle.fill" : "xmark.circle").foregroundStyle(s.good ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.warning))
                }
                .labelStyle(.titleAndIcon)
                .accessibilityElement(children: .ignore).accessibilityLabel((s.good ? "動いた：" : "動かない：") + s.name + (s.words.isEmpty ? "" : "（\(s.words)）")).accessibilityIdentifier("trialstep")
            }
        }
    }
}
