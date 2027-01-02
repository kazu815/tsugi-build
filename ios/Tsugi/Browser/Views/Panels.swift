import SwiftUI

/// The video's controls: a ring for the speed, up to five times, and the small window.
struct VideoDeck: View {
    var tab: Tab
    var form = Form.stack
    @State private var pulled: Double?
    @State private var shown = false
    @State private var hint = false
    @Environment(\.carry) private var carry
    static let stops = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3, 3.5, 4, 4.5, 5]

    var body: some View {
        let p = tab.reel ?? Playing()
        // Beside each other when the iPad lies on its side, so that the film stays in sight.
        let way = form == .wide ? AnyLayout(HStackLayout(spacing: 26)) : AnyLayout(VStackLayout(spacing: 18))
        Group {
            if form == .dial { alone(p) } else {
                Fitting {
                    way {
                        dial(p).frame(width: 240, height: 240).padding(.vertical, form == .wide ? -8 : 0).arrive(0, shown)
                        VStack(spacing: 18) { keys(p) }
                    }
                    .padding(20)
                    .modifier(Bearer())
                }
                .panel()
            }
        }
        .onAppear { shown = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck")
    }

    /// Small, only the ring is left. Its middle stops the film, two taps there set the speed back,
    /// and pulled there it moves.
    private func alone(_ p: Playing) -> some View {
        dial(p).frame(width: 240, height: 240)
            .background { Circle().fill(Theme.skin == .lumen ? Color.white.opacity(0.92) : Theme.bottom.opacity(0.86)).shadow(color: .black.opacity(0.4), radius: 14, y: 4) }
            .overlay(alignment: .center) {
                Circle().fill(.clear).frame(width: 128, height: 128).contentShape(Circle())
                    .onTapGesture(count: 2) { set(1) }
                    .onTapGesture { run("toggle()") }
                    .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global).onChanged { carry.move($0.translation) }.onEnded { carry.done($0.translation) })
                    .accessibilityLabel(p.playing ? "止める" : "再生")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("middle")
            }
            .overlay(alignment: .bottom) { Image(systemName: p.playing ? "pause.fill" : "play.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.light).padding(.bottom, 26).allowsHitTesting(false) }
            .overlay(alignment: .bottom) {
                if hint {
                    Text("真ん中を押すと停止、2回押すと×1。引くと動きます").font(.footnote.weight(.medium)).foregroundStyle(Theme.text)
                        .padding(.horizontal, 14).padding(.vertical, 9).panel().fixedSize().offset(y: 46).transition(.opacity).allowsHitTesting(false)
                }
            }
            .task {
                let key = "browser.dialHint", n = UserDefaults.standard.integer(forKey: key)
                guard n < 2 else { return }
                UserDefaults.standard.set(n + 1, forKey: key)
                withAnimation { hint = true }
                try? await Task.sleep(for: .seconds(5))
                withAnimation { hint = false }
            }
    }

    @ViewBuilder private func keys(_ p: Playing) -> some View {
            HStack(spacing: 8) {
                ForEach([1.0, 1.5, 2, 3, 5], id: \.self) { r in
                    Button { set(r) } label: {
                        Text(speed(r)).font(.subheadline.weight(.heavy).monospacedDigit())
                            .foregroundStyle(p.rate == r ? Theme.gold : Theme.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(Slab(lit: p.rate == r, corner: 10))
                }
            }
            .arrive(1, shown)
            HStack(spacing: 4) {
                Button("10秒戻る", systemImage: "gobackward.10") { run("skip(-10)") }
                Button(p.playing ? "止める" : "再生", systemImage: p.playing ? "pause.fill" : "play.fill") { run("toggle()") }.font(.title2)
                Button("10秒進む", systemImage: "goforward.10") { run("skip(10)") }
                Spacer()
                Button("繰り返す", systemImage: "repeat") { run("loop()") }.buttonStyle(Key(lit: p.loop))
                if !Phone.on { Button("寝ながらモード", systemImage: "bed.double.fill") { Bed.shared.toggle() }.buttonStyle(Key(lit: Bed.shared.on)) }
                Button("全画面", systemImage: "arrow.up.left.and.arrow.down.right") { run("full()") }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(Key())
            .arrive(2, shown)
            Button { tab.shrink() } label: {
                let small = tab.shrinking ?? p.small
                Label(small ? "小窓から戻す" : "小窓で再生", systemImage: small ? "pip.exit" : "pip.enter").frame(maxWidth: .infinity)
            }
            .buttonStyle(GoldButton())
            .disabled(!p.can)
            .arrive(3, shown)
            if tab.short { Onward().arrive(4, shown) }
    }

    private func run(_ call: String) { Task { await tab.video(call) } }
    private func set(_ r: Double) { run("rate(\(r))") }

    // The scale isn't even: half the ring is for speeds up to two.
    private static func part(_ r: Double) -> Double { r <= 2 ? (r - 0.25) / 1.75 * 0.55 : 0.55 + (r - 2) / 3 * 0.45 }
    private static func rate(_ part: Double) -> Double { part <= 0.55 ? 0.25 + part / 0.55 * 1.75 : 2 + (part - 0.55) / 0.45 * 3 }

    private func dial(_ p: Playing) -> some View {
        let r = pulled ?? p.rate, at = min(1, max(0, Self.part(r)))
        return ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(Theme.skin == .lumen || Theme.skin == .liquid ? Color.primary.opacity(0.10) : Color.black.opacity(0.6), style: StrokeStyle(lineWidth: 26)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * at).stroke(AngularGradient(colors: Theme.skin == .obsidian ? [Theme.gold.opacity(0.5), Theme.gold, Theme.light, Theme.ember] : [Theme.gold.opacity(0.45), Theme.gold], center: .center, startAngle: .degrees(0), endAngle: .degrees(270)), style: StrokeStyle(lineWidth: 20))
                .rotationEffect(.degrees(135))
                .shadow(color: Theme.aura(0.35 + 0.5 * at), radius: 6 + 14 * at)
            ForEach(Self.stops, id: \.self) { s in
                let whole = s == s.rounded()
                Rectangle().fill(s <= r ? Theme.ink : Theme.quiet).frame(width: whole ? 3 : 1.5, height: whole ? 15 : 8)
                    .offset(y: -107)
                    .rotationEffect(.degrees(-135 + 270 * Self.part(s)))
            }
            // The needle, cut like the stones.
            Triangle().fill(Theme.light).frame(width: 17, height: 15).shadow(color: Theme.aura(1), radius: 5)
                .offset(y: -80).rotationEffect(.degrees(-135 + 270 * at))
            VStack(spacing: 2) {
                Text(speed(r)).font(Theme.digits(46)).foregroundStyle(Theme.goldFill)
                    .contentTransition(.numericText(value: r)).minimumScaleFactor(0.6).lineLimit(1)
                Text(clock(p)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.quiet)
            }
            .frame(width: 150)
        }
        .padding(13)
        .animation(.spring(duration: 0.3, bounce: 0.2), value: at)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            let a = atan2(g.location.x - 120, 120 - g.location.y) * 180 / .pi
            guard hypot(g.location.x - 120, g.location.y - 120) > 34 else { return }
            let raw = Self.rate(min(1, max(0, (a + 135) / 270)))
            let new = Self.stops.min { abs($0 - raw) < abs($1 - raw) } ?? 1
            if new != pulled { pulled = new; set(new) }
        }.onEnded { _ in
            Task { try? await Task.sleep(for: .milliseconds(500)); pulled = nil }
        })
        .accessibilityElement()
        .accessibilityLabel("再生速度")
        .accessibilityValue(speed(r))
        .accessibilityAdjustableAction { way in
            let i = Self.stops.firstIndex { $0 >= r } ?? 3
            set(Self.stops[min(Self.stops.count - 1, max(0, i + (way == .increment ? 1 : -1)))])
        }
    }

    private func clock(_ p: Playing) -> String {
        func f(_ s: Int) -> String { s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
        return p.length > 0 ? "\(f(p.time)) / \(f(p.length))" : p.playing ? "ライブ" : "--:--"
    }
}

/// By the speed of a Short: whether the next one comes by itself when it has run to its end.
struct Onward: View {
    @AppStorage(Wish.onward) private var on = false
    var body: some View {
        Toggle("終わったら次のショートへ", isOn: $on).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).tint(Theme.gold).frame(minHeight: 32).accessibilityIdentifier("onward")
    }
}

private struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addLines([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY - 4), CGPoint(x: r.minX, y: r.maxY)])
        p.closeSubpath()
        return p
    }
}

/// What was stopped on this page, and how strongly this site is guarded.
struct ShieldPanel: View {
    @Environment(Browser.self) private var browser
    var tab: Tab
    var form = Form.stack
    var close: () -> Void
    @State private var shown = false

    private static let kinds: [(String, String, String)] = [
        ("blocked", "読み込みを止めた広告と追跡", "antenna.radiowaves.left.and.right.slash"),
        ("hidden", "消した広告の場所", "rectangle.dashed"),
        ("sheets", "取り除いた透明な広告", "square.on.square.dashed"),
        ("covers", "取り除いた全画面や帯の広告", "rectangle.inset.filled"),
        ("tricks", "取り除いた偽の画面", "exclamationmark.triangle"),
        ("windows", "止めたポップアップ", "macwindow.badge.plus"),
        ("moves", "止めた勝手な移動", "arrow.uturn.backward"),
        ("walls", "消した広告ブロックの確認画面", "hand.raised.slash"),
        ("video", "飛ばした動画広告", "forward.end.alt"),
    ]

    var body: some View {
        Group {
            if form == .small { small } else if form == .wide {
                Fitting {
                    HStack(alignment: .top, spacing: 28) {
                        VStack(alignment: .leading, spacing: 16) { count }.frame(maxWidth: .infinity, alignment: .leading)
                        Rectangle().fill(Theme.edge.opacity(0.5)).frame(width: 1)
                        VStack(alignment: .leading, spacing: 18) { doing }.frame(width: 370)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(24)
                    .modifier(Bearer())
                }
            } else {
                Fitting { VStack(alignment: .leading, spacing: 18) { count; doing }.padding(22).modifier(Bearer()) }
            }
        }
        .panel()
        .onAppear { shown = true }
        .accessibilityIdentifier("shieldpanel")
    }

    /// The number, how strongly this site is guarded, and what is left over taken away by hand.
    private var small: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Numeral(text: "\(tab.stopped)", height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tab.empty ? "このページで" : tab.host).font(.footnote.weight(.semibold)).lineLimit(1)
                    Text("止めた数").font(.caption2).foregroundStyle(Theme.quiet)
                }
                Spacer(minLength: 0)
            }
            if !tab.empty {
                HStack(spacing: 6) {
                    ForEach(Level.allCases) { l in
                        Button { tab.set(l); close() } label: { Text(l.name).font(.footnote.weight(.bold)).foregroundStyle(tab.level == l ? Theme.gold : Theme.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44) }
                            .buttonStyle(Slab(lit: tab.level == l, corner: 10))
                            .accessibilityAddTraits(tab.level == l ? .isSelected : [])
                    }
                }
                Button { close(); tab.pick(true) } label: { Label("物を選んで消す", systemImage: "scissors").font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(Slab(corner: 10))
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 22, leading: 14, bottom: 12, trailing: 14))
        .modifier(Bearer())
        .frame(height: Small.size.height)
    }

    @ViewBuilder private var count: some View {
                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Numeral(text: "\(tab.stopped)", height: 58).shadow(color: Theme.aura(0.5), radius: 10)
                    Text("このページで\n止めた数").font(.footnote).foregroundStyle(Theme.quiet)
                }
                .arrive(0, shown)
                ForEach(Array(Self.kinds.filter { tab.tally[$0.0, default: 0] > 0 }.enumerated()), id: \.element.0) { i, k in
                    HStack {
                        Label(k.1, systemImage: k.2).font(.subheadline)
                        Spacer()
                        Text("\(tab.tally[k.0, default: 0])").font(.subheadline.weight(.heavy).monospacedDigit()).foregroundStyle(Theme.gold)
                    }
                    .arrive(i + 1, shown)
                }
                if form == .wide, tab.stopped == 0 { Text("このページでは、まだ止める物がありません。").font(.subheadline).foregroundStyle(Theme.quiet).arrive(1, shown) }
    }

    @ViewBuilder private var doing: some View {
        let shield = Shield.shared, level = tab.level, hidden = Memory.shared.site(tab.site).hidden
                if !tab.empty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tab.host).font(.headline).lineLimit(1)
                        HStack(spacing: 8) {
                            ForEach(Level.allCases) { l in
                                Button { tab.set(l); close() } label: {
                                    Text(l.name).font(.subheadline.weight(.bold)).foregroundStyle(level == l ? Theme.gold : Theme.text)
                                        .frame(maxWidth: .infinity, minHeight: 46)
                                }
                                    .buttonStyle(Slab(lit: level == l, corner: 11))
                                    .accessibilityAddTraits(level == l ? .isSelected : [])
                            }
                        }
                        Text(level.words).font(.footnote).foregroundStyle(Theme.quiet)
                    }
                    .arrive(6, shown)
                    HStack {
                        Button("物を選んで消す") { close(); tab.pick(true) }
                        if !hidden.isEmpty { Button("\(hidden.count)個を戻す") { Memory.shared.change(tab.site) { $0.hidden = [] }; tab.set(level); close() } }
                    }
                    .buttonStyle(StoneButton())
                    .arrive(7, shown)
                }
                Divider().overlay(Theme.edge)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("広告の一覧").font(.subheadline.weight(.semibold))
                        Text(shield.renewing ? "新しくしています…" : shield.date.map { "\($0.formatted(.relative(presentation: .named).locale(Locale(identifier: "ja_JP"))))の物" } ?? "準備中").font(.caption).foregroundStyle(Theme.quiet)
                    }
                    Spacer()
                    Button("新しくする") { Task { await shield.renew() } }.buttonStyle(StoneButton()).disabled(shield.renewing || !shield.ready)
                }
                .arrive(8, shown)
                if let p = shield.problem { Text(p).font(.footnote).foregroundStyle(Theme.warning) }
    }
}

/// As tall as what's in it, and scrolling only where that is too much for the window.
struct Fitting<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }
}

/// How loud this tab is, whatever makes the sound in it.
private struct Loudness: View {
    var tab: Tab
    @State private var fixed = false
    var body: some View {
        HStack(spacing: 10) {
            Button(tab.hushed ? "音を戻す" : "音を消す", systemImage: tab.hushed ? "speaker.slash.fill" : "speaker.wave.2.fill") { if tab.hushed, tab.loud == 0 { Task { await tab.level(1) } } else { tab.hush(!tab.hushed) } }
                .labelStyle(.iconOnly).buttonStyle(Key(lit: tab.hushed)).accessibilityIdentifier("tabhush")
            if fixed { Text("このサイトの音量は変えられません。消すことはできます。").font(.footnote).foregroundStyle(Theme.quiet).frame(maxWidth: .infinity, alignment: .leading) } else {
                Slider(value: Binding { tab.loud } set: { x in Task { await tab.level(x) } }, in: 0...1).tint(Theme.gold).accessibilityLabel("このタブの音量").accessibilityIdentifier("tabloud")
                Text("\(Int((tab.loud * 100).rounded()))").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Theme.text).frame(width: 36, alignment: .trailing)
            }
        }
        .task(id: tab.noisy) { fixed = tab.noisy ? await !tab.levels() : false }
    }
}

/// The whole site faster or slower: its clock, its games, its films.
private struct Haste: View {
    var tab: Tab
    static let stops = [0.5, 1, 1.5, 2, 3, 5]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hare.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(tab.tempo == 1 ? Theme.text : Theme.gold).frame(width: 30).accessibilityHidden(true)
                ForEach(Self.stops, id: \.self) { r in
                    Button { tab.haste(r) } label: { Text(speed(r)).font(.footnote.weight(.bold).monospacedDigit()).foregroundStyle(tab.tempo == r ? Theme.gold : Theme.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 42) }
                        .buttonStyle(Slab(lit: tab.tempo == r, corner: 10)).accessibilityLabel("サイトの速さ、\(speed(r))").accessibilityAddTraits(tab.tempo == r ? .isSelected : []).accessibilityIdentifier("haste-\(r.formatted())")
                }
            }
            Text("サイトの速さ。ゲームも動画も、中の時計ごと変わります。対戦ゲームでは、利用停止になる恐れがあります。").font(.caption).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Says that the site goes at a speed of its own; a tap sets it right.
struct HasteMark: View {
    var tab: Tab
    var body: some View {
        if tab.tempo != 1 {
            Button { tab.haste(1) } label: {
                HStack(spacing: 6) { Image(systemName: "hare.fill").font(.system(size: 11, weight: .bold)); Text(speed(tab.tempo)).font(.footnote.weight(.bold).monospacedDigit()); Image(systemName: "xmark").font(.system(size: 9, weight: .black)).opacity(0.7) }
                    .foregroundStyle(.white).padding(.horizontal, 12).frame(height: 30).background(.black.opacity(0.6), in: .capsule).padding(8).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel("サイトの速さ\(speed(tab.tempo))。×1に戻す").accessibilityIdentifier("hastemark")
        }
    }
}

/// About as large as one of YouTube's preview pictures.
enum Small { static let size = CGSize(width: 330, height: 206) }

struct MenuPanel: View {
    enum Act: CaseIterable { case mark, marks, visits, loads, find, read, translate, dark, pick, mobile, bare, bed, rapid, copy, memo, scan, band, beside, library, settings, signer }
    @Environment(Browser.self) private var browser
    @Environment(Model.self) private var model
    var tab: Tab
    var form = Form.stack
    var close: () -> Void
    var act: (Act) -> Void
    @State private var shown = false

    var body: some View {
        Group {
            if form == .small { small } else if form == .wide {
                Fitting {
                    HStack(alignment: .top, spacing: 20) {
                        VStack(spacing: 14) { page }.frame(width: 410)
                        Rectangle().fill(Theme.edge.opacity(0.5)).frame(width: 1)
                        lines
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(18)
                    .modifier(Bearer())
                }
            } else {
                Fitting { VStack(spacing: 14) { page; Divider().overlay(Theme.edge); lines }.padding(16).modifier(Bearer()) }
            }
        }
        .panel()
        .onAppear { shown = true }
        .accessibilityIdentifier("menupanel")
    }

    /// Everything the large one has, as small keys: what is used most is in sight, the rest below it.
    private var small: some View {
        let s = Memory.shared.site(tab.site), here = !tab.empty, dark = s.dark ?? UserDefaults.standard.bool(forKey: "browser.dark")
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                tile("新しいタブ", "plus") { close(); browser.open(nil) }
                if Phone.on { tile("ブックマーク", Memory.shared.marked(tab.url) ? "star.fill" : "star", lit: Memory.shared.marked(tab.url)) { act(.marks) } } else { tile("ブックマーク", Memory.shared.marked(tab.url) ? "star.fill" : "star", lit: Memory.shared.marked(tab.url), on: here) { act(.mark) } }
                tile("検索", "text.magnifyingglass", on: here) { act(.find) }
                tile("画面を分ける", "rectangle.split.2x1") { act(.beside) }
                if browser.panes?.split == true { tile("並びを保存", "square.grid.2x2") { act(.band) } }
                if Phone.on { tile("ダウンロード", "arrow.down.circle") { act(.loads) } } else { tile("メモ", "note.text", lit: Memo.shared.open) { act(.memo) } }
                tile("QRコード", "qrcode.viewfinder") { act(.scan) }
                if !Phone.on { tile("コピー可に", "doc.on.doc", lit: s.copy == true, on: here) { act(.copy) } }
                tile("速さ \(speed(tab.tempo))", "hare.fill", lit: tab.tempo != 1, on: here) { tab.haste(tab.tempo == 1 ? 2 : tab.tempo == 2 ? 3 : tab.tempo == 3 ? 5 : 1) }
                tile("連打", "bolt.fill", lit: tab.rapid != nil, on: here) { act(.rapid) }
                if !Phone.on { tile("寝ながら", "bed.double.fill", lit: Bed.shared.on) { act(.bed) } }
                tile(tab.translated ? "原文" : "日本語に", "character.bubble", lit: tab.translated, on: here) { act(.translate) }
                if !Phone.on {
                    tile("バーを隠す", "arrow.up.to.line", on: here) { act(.bare) }
                    tile("読みやすく", "text.justify.left", lit: tab.readable, on: here) { act(.read) }
                }
                tile("暗くする", "moon.fill", lit: dark, on: here) { act(.dark) }
                tile("いま止まってる", "exclamationmark.arrow.circlepath", on: here) { close(); tab.stuck() }
                if !Phone.on { tile("選んで消す", "scissors", on: here) { act(.pick) } }
                if Phone.on { tile("PC版", "desktopcomputer", lit: s.mobile == false, on: here) { act(.mobile) } } else { tile("モバイル", "iphone", lit: s.mobile == true, on: here) { act(.mobile) } }
                tile("プライベート", "eyeglasses") { close(); browser.open(nil, secret: true) }
                if Phone.on { tile("履歴", "clock") { act(.visits) } } else { tile("履歴など", "books.vertical") { act(.library) } }
                tile("設定", "gearshape") { act(.settings) }
                tile("署名", "signature") { act(.signer) }
            }
            .padding(EdgeInsets(top: 0, leading: 12, bottom: 12, trailing: 12))
        }
        .scrollIndicators(.visible)
        .padding(.top, 22)
        .frame(height: Small.size.height)
        .clipShape(Cut(corner: 22))
    }

    private func tile(_ title: String, _ icon: String, lit: Bool = false, on: Bool = true, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(lit ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.text)).frame(height: 22)
                Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(lit ? Theme.gold : Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
        }
        .buttonStyle(Slab(lit: lit, corner: 11))
        .disabled(!on).opacity(on ? 1 : 0.35)
        .accessibilityLabel(title)
    }

    /// What can be done with this page.
    @ViewBuilder private var page: some View {
        let s = Memory.shared.site(tab.site), here = !tab.empty
        let dark = s.dark ?? UserDefaults.standard.bool(forKey: "browser.dark")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: form == .tall ? 2 : 4), spacing: 10) {
                    if Phone.on {
                        // Two rows: what is here is used, the rest has a place of its own or needs none.
                        item(0, .marks, "ブックマーク", Memory.shared.marked(tab.url) ? "star.fill" : "star", lit: Memory.shared.marked(tab.url), on: true)
                        item(1, .find, "ページ内検索", "text.magnifyingglass", on: here)
                        item(2, .loads, "ダウンロード", "arrow.down.circle", on: true)
                        item(3, .translate, tab.translated ? "原文に戻す" : "日本語に", "character.bubble", lit: tab.translated, on: here)
                        item(4, .dark, "暗くする", "moon.fill", lit: dark, on: here)
                        item(5, .mobile, "PC版で表示", "desktopcomputer", lit: s.mobile == false, on: here)
                        item(6, .scan, "QRコード", "qrcode.viewfinder", on: true)
                        item(7, .rapid, tab.rapid == nil ? "連打" : "連打をやめる", "bolt.fill", lit: tab.rapid != nil, on: here)
                    } else {
                        item(0, .mark, "ブックマーク", Memory.shared.marked(tab.url) ? "star.fill" : "star", lit: Memory.shared.marked(tab.url), on: here)
                        item(1, .find, "ページ内検索", "text.magnifyingglass", on: here)
                        item(2, .read, "読みやすく", "text.justify.left", lit: tab.readable, on: here)
                        item(3, .translate, tab.translated ? "原文に戻す" : "日本語に", "character.bubble", lit: tab.translated, on: here)
                        item(4, .dark, "暗くする", "moon.fill", lit: dark, on: here)
                        item(5, .pick, "選んで消す", "scissors", on: here)
                        item(6, .mobile, "モバイル表示", "iphone", lit: s.mobile == true, on: here)
                        item(7, .bare, "バーを隠す", "arrow.up.to.line", on: here)
                        item(8, .copy, "コピー可にする", "doc.on.doc", lit: s.copy == true, on: here)
                        item(8, .memo, "メモ", "note.text", lit: Memo.shared.open, on: true)
                        item(8, .scan, "QRコード", "qrcode.viewfinder", on: true)
                        item(8, .rapid, tab.rapid == nil ? "連打" : "連打をやめる", "bolt.fill", lit: tab.rapid != nil, on: here)
                    }
                }
                if here { Loudness(tab: tab).arrive(8, shown); Haste(tab: tab).arrive(8, shown) }
                HStack(spacing: 10) {
                    Button("小さく", systemImage: "textformat.size.smaller") { tab.zoom(-0.1) }
                    Button("\(Int((s.zoom ?? 1) * 100))%") { tab.zoom(0) }.font(.subheadline.weight(.heavy).monospacedDigit()).frame(minWidth: 60)
                    Button("大きく", systemImage: "textformat.size.larger") { tab.zoom(0.1) }
                    Spacer()
                    if let url = tab.url { ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("共有") }
                }
                .labelStyle(.iconOnly).buttonStyle(Key()).disabled(!here)
                .arrive(8, shown)
    }

    private var lines: some View {
                VStack(spacing: 2) {
                    line(9, "新しいタブ", "plus") { close(); browser.open(nil) }
                    line(10, "プライベートタブ", "eyeglasses") { close(); browser.open(nil, secret: true) }
                    if !tab.empty { line(11, "いま止まってる", "exclamationmark.arrow.circlepath", note: "記録して立て直す") { close(); tab.stuck() } }
                    if !Phone.on { line(11, Bed.shared.on ? "寝ながらモードを終わる" : "寝ながらモード", "bed.double.fill", note: Bed.shared.on ? nil : "顔の向きに合わせる") { act(.bed) } }
                    line(11, "画面を分ける", "rectangle.split.2x1", note: Phone.on ? "2つまで" : "最大4つ") { act(.beside) }
                    if browser.panes?.split == true { line(11, "いまの並びを保存", "square.grid.2x2", note: "1回で開き直せる") { act(.band) } }
                    if !Memory.shared.sets.isEmpty { SetRow(done: close).padding(.horizontal, 8).padding(.vertical, 4).arrive(11, shown) }
                    if Phone.on { line(11, "履歴", "clock") { act(.visits) } } else { line(11, "ブックマーク・履歴・ダウンロード", "books.vertical") { act(.library) } }
                    line(12, "ブラウザの設定", "gearshape") { act(.settings) }
                    line(13, "アプリの期限（署名）", "signature", note: model.status.soonest.map { $0.left > 0 ? "残り\($0.days)日" : "期限切れ" }) { act(.signer) }
                }
    }

    private func item(_ i: Int, _ a: Act, _ title: String, _ icon: String, lit: Bool = false, on: Bool) -> some View {
        Button { act(a) } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(lit ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.text)).frame(height: 26)
                Text(title).font(.caption2.weight(.medium)).foregroundStyle(lit ? Theme.gold : Theme.text).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 74)
        }
        .buttonStyle(Slab(lit: lit, corner: 14))
        .disabled(!on).opacity(on ? 1 : 0.35)
        .arrive(i, shown)
    }

    private func line(_ i: Int, _ title: String, _ icon: String, note: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Theme.gold).frame(width: 26)
                Text(title)
                Spacer()
                if let note { Text(note).font(.footnote).foregroundStyle(Theme.quiet) }
            }
            .padding(.horizontal, 8).frame(minHeight: 46).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .arrive(i, shown)
    }
}
