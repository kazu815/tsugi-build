import SwiftUI

/// Tsugi on an iPhone: one row below, within reach of the thumb, and the page behind it.
enum Phone {
    static let on: Bool = {
        if let sample = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sample.hasPrefix("iPhone") }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }.hasPrefix("iPhone")
    }()
    /// The height of the row, without what the home line takes.
    static let row = 54.0
    /// The row of tabs above it. Held sideways they stand in the same row.
    /// The key for a new tab is a little higher than the tabs; above it there is some room to the page.
    static let strip = 42.0, tabs = strip + 5
    /// How far the rows go down into the home line's place. Where there is a home line the corners of the
    /// screen are round; the keys, round as well, still clear them, and end above the line.
    static func sink(_ low: Double, _ lying: Bool) -> Double { lying || low < 30 ? 0 : 21 }
    /// What they cover above the home line's place.
    static func height(_ lying: Bool, _ low: Double) -> Double { (lying ? row : row + tabs) - sink(low, lying) }
    static let word = on ? "iPhone" : "iPad"
}

extension EnvironmentValues {
    /// How far something stands over the lower edge of a pane, the home line's place counted in.
    @Entry var foot = 0.0
    /// How high the home line's place is, where nothing of Tsugi's stands over it.
    @Entry var sole = 0.0
}

/// Back, forward, where you are, the tabs and the menu. It stays while the page is read. Two fingers on it
/// that move apart put it away (Tear.swift), and a sweep in from a lower border brings it back.
struct PhoneBar: View {
    @Environment(Browser.self) private var browser
    @Binding var panel: BrowserView.Panel?
    @FocusState.Binding var typing: Bool
    @Binding var text: String
    /// What lies below the row: the home line's place.
    var low: Double
    @State private var board = 0.0
    @AppStorage(Wish.roof) private var dynamic = true

    var body: some View {
        VStack(spacing: 0) {
            if typing {
                Color.black.opacity(Theme.skin == .lumen ? 0.2 : 0.5).ignoresSafeArea().onTapGesture { typing = false; browser.typing = false }
                    .overlay(alignment: .bottom) { Suggestions(text: text) { typing = false }.padding(.bottom, 8).padding(.top, 60) }
                    .transition(.opacity)
            } else { Spacer(minLength: 0).allowsHitTesting(false) }
            if !typing, !browser.lying { PhoneTabs().frame(height: Phone.strip).padding(.top, Phone.tabs - Phone.strip).padding(.horizontal, 8).background(alignment: .bottom) { veil.padding(.bottom, -Phone.row) }.environment(\.colorScheme, tint).transition(.opacity.combined(with: .offset(y: 20))) }
            Group { if Theme.skin == .liquid { GlassEffectContainer(spacing: 4) { row } } else { row } }
                .background(alignment: .bottom) { if typing || browser.lying { veil } }
                .environment(\.colorScheme, tint)
        }
        // Over the keyboard while an address is typed.
        .padding(.bottom, typing ? max(0, board - low) : -Phone.sink(low, browser.lying))
        .animation(.easeOut(duration: 0.24), value: typing)
        .animation(.easeOut(duration: 0.24), value: board)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let all = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.height }.first ?? f.maxY
            board = max(0, all - f.minY)
        }
    }

    private var tint: ColorScheme { !typing && dynamic ? browser.tab?.roof.map { $0.bright ? .light : .dark } ?? Look.shared.scheme : Look.shared.scheme }

    /// What passes below shows through, as behind the bar on the iPad.
    @ViewBuilder private var veil: some View {
        let roof = browser.tab?.roof, base = dynamic && !typing && browser.tab?.empty == false ? roof?.color : nil
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Color(base ?? UIColor(Theme.stone)).opacity(0.4)
            if browser.secret { Color(hex: 0x3A1E66).opacity(0.35) }
        }
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom) }
        .padding(.top, -10).padding(.bottom, -low).padding(.horizontal, -70)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var row: some View {
        let tab = browser.tab
        return HStack(spacing: Theme.skin == .liquid ? 6 : 2) {
            if !typing {
                Button("戻る", systemImage: "chevron.left") { tab?.back() }.disabled(tab?.mayBack != true).accessibilityIdentifier("back")
                Button("進む", systemImage: "chevron.right") { tab?.forward() }.disabled(tab?.mayForward != true)
                if browser.lying { PhoneTabs().frame(maxWidth: 320) }
            }
            slab(tab)
            if typing {
                Button("やめる") { typing = false; browser.typing = false }.font(.body).buttonStyle(.plain).foregroundStyle(Theme.light).frame(minHeight: 44).padding(.horizontal, 6)
            } else {
                Button { open() } label: {
                    ZStack {
                        Cut(corner: 6).stroke(lineWidth: 1.8).frame(width: 23, height: 23)
                        Text("\(browser.shown.count)").font(.system(size: 12, weight: .heavy)).monospacedDigit()
                    }
                }
                .accessibilityLabel("タブ一覧、\(browser.shown.count)個")
                .accessibilityIdentifier("tabs")
                Button("メニュー", systemImage: "square.grid.2x2.fill") { toggle(.menu) }.buttonStyle(Key(lit: panel == .menu)).accessibilityIdentifier("menu")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(Key())
        .padding(.horizontal, 8)
        .frame(height: Phone.row)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { f in
            browser.row = f
            // The whole of it, down to the lower border of the screen: that is what is torn.
            let all = Tear.shared.window?.bounds ?? .zero, top = f.minY - (browser.lying ? 0 : Phone.tabs) - 10
            if !typing, all.height > 0, top > 0, top < all.height { Tear.shared.zone = CGRect(x: 0, y: top, width: all.width, height: all.height - top) }
        }
        .overlay(alignment: .top) { LoadingCrack(progress: tab?.progress ?? 0, active: tab?.loading == true) }
        .contentShape(.rect)
        .onTapGesture {}
        .transition(.opacity.combined(with: .offset(y: 20)))
    }

    private func slab(_ tab: Tab?) -> some View {
        HStack(spacing: 0) {
            if typing { Image(systemName: "magnifyingglass").foregroundStyle(Theme.gold).padding(.leading, 14).padding(.trailing, 8) } else {
                Button { toggle(.shield) } label: {
                    let off = tab.map { !$0.empty && $0.level == .off } ?? false
                    Image(systemName: off ? "shield.slash" : "shield.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(off ? AnyShapeStyle(Theme.quiet) : AnyShapeStyle(Theme.goldFill))
                        .frame(width: 40, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(tab?.stopped ?? 0 > 0 ? "このページで\(tab?.stopped ?? 0)個止めました" : "広告の遮断").accessibilityIdentifier("shield")
            }
            ZStack {
                TextField("検索またはアドレス", text: $text)
                    .focused($typing)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                    .onSubmit { browser.enter(text); typing = false }
                    .foregroundStyle(Theme.text).tint(Theme.gold)
                    .opacity(typing ? 1 : 0)
                    .accessibilityIdentifier("address")
                if !typing {
                    Text(tab?.empty != false ? "検索" : tab!.host).font(.system(size: 15, weight: .semibold)).foregroundStyle(tab?.empty != false ? Theme.quiet : Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                        .onTapGesture {
                            text = tab?.url?.absoluteString.removingPercentEncoding ?? ""
                            panel = nil
                            browser.typing = true
                            typing = true
                            Task { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) }
                        }
                        .accessibilityAddTraits(.isButton).accessibilityIdentifier("place")
                }
            }
            if typing {
                if !text.isEmpty { Button("消す", systemImage: "xmark.circle.fill") { text = "" }.buttonStyle(.plain).foregroundStyle(Theme.quiet).frame(width: 40, height: 44) }
                Button("QRコードを読む", systemImage: "qrcode.viewfinder") { typing = false; browser.typing = false; browser.scanning = true }.font(.system(size: 16, weight: .semibold)).buttonStyle(.plain).foregroundStyle(Theme.gold).frame(width: 40, height: 44).contentShape(.rect).accessibilityIdentifier("qr")
            } else if let p = tab?.playing, p.big {
                Button("動画の操作", systemImage: p.small ? "pip.fill" : "play.rectangle.fill") { toggle(.video) }.font(.system(size: 15, weight: .semibold)).buttonStyle(.plain).foregroundStyle(Theme.gold)
                    .frame(width: 40, height: 44).contentShape(.rect).accessibilityIdentifier("deck")
            } else if tab?.empty == false {
                Button(tab?.loading == true ? "止める" : "読み込み直す", systemImage: tab?.loading == true ? "xmark" : "arrow.clockwise") { if tab?.loading == true { tab?.web?.stopLoading() } else { tab?.reload() } }
                    .font(.system(size: 14, weight: .semibold)).buttonStyle(.plain).foregroundStyle(Theme.quiet).frame(width: 40, height: 44).contentShape(.rect)
            }
        }
        .frame(height: 44)
        .modifier(Slot(typing: typing))
        // Along it to the next tab, up to all of them.
        .gesture(DragGesture(minimumDistance: 24).onEnded { g in
            guard !typing else { return }
            let (x, y) = (g.translation.width, g.translation.height)
            if y < -40, -y > abs(x) { open() } else if abs(x) > 50, abs(x) > abs(y) * 2 { withAnimation(.spring(duration: 0.35)) { browser.step(x < 0 ? 1 : -1) } }
        })
    }

    private func open() { panel = nil; browser.overview = true }
    private func toggle(_ p: BrowserView.Panel) { withAnimation(.spring(duration: 0.35, bounce: 0.2)) { panel = panel == p ? nil : p } }
}

/// The tabs beside each other, as on the iPad. One pulled up onto the page shares the screen with it.
struct PhoneTabs: View {
    @Environment(Browser.self) private var browser
    @State private var room = 0.0
    @State private var wide = 0.0
    @State private var more = CGSize.zero

    var body: some View {
        let _ = browser.beat
        let rows = browser.rows
        HStack(spacing: 2) {
            ScrollViewReader { way in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(rows, id: \.first?.id) { r in
                            if r.count > 1 { Joint(tabs: r, width: Joint.width(r.count, 176), shut: { browser.close($0) }, frame: { _, _ in }).id(r.first?.id) } else if let t = r.first { chip(t) }
                        }
                    }
                    .onGeometryChange(for: Double.self) { $0.size.width } action: { wide = $0; browser.flowing = wide > room + 1 }
                }
                .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onScrollGeometryChange(for: CGSize.self) { g in CGSize(width: min(40, max(0, g.contentOffset.x)), height: min(40, max(0, g.contentSize.width - g.contentOffset.x - g.containerSize.width))) } action: { more = $1 }
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: more.width)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: more.height)
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { room = $0.width; browser.strand = CGRect(x: $0.minX, y: $0.minY - 4, width: $0.width, height: $0.height + 8); browser.flowing = wide > room + 1 }
                .onChange(of: browser.current, initial: true) { withAnimation(.easeOut(duration: 0.2)) { way.scrollTo(rows.first { $0.contains { $0.id == browser.current } }?.first?.id) } }
            }
            Button("新しいタブ", systemImage: "plus") { browser.open(nil) }.labelStyle(.iconOnly).buttonStyle(Key()).contextMenu { NewMenu() }.accessibilityIdentifier("plus")
        }
        .onDisappear { browser.strand = .zero }
        .accessibilityElement(children: .contain).accessibilityIdentifier("phonetabs")
    }

    private func chip(_ t: Tab) -> some View {
        let on = t.id == browser.current, name = t.title.isEmpty ? t.empty ? "新しいタブ" : t.host : t.title
        return HStack(spacing: 0) {
            Button { browser.show(t) } label: {
                Group {
                    if t.pinned { SiteIcon(tab: t, size: 19).frame(maxWidth: .infinity) } else {
                        HStack(spacing: 6) {
                            if t.noisy { Image(systemName: "speaker.wave.2.fill").font(.caption2).foregroundStyle(Theme.gold) }
                            Text(name).font(.footnote.weight(on ? .bold : .medium)).foregroundStyle(on ? Theme.text : Theme.quiet).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 12)
                    }
                }
                .frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(name + (t.pinned ? "、固定" : "")).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("phonetab")
            if on, !t.pinned {
                Button("閉じる", systemImage: "xmark") { browser.close(t) }.labelStyle(.iconOnly).font(.system(size: 11, weight: .black)).foregroundStyle(Theme.light).frame(width: 34).frame(maxHeight: .infinity).contentShape(.rect).buttonStyle(.plain)
            }
        }
        .frame(width: t.pinned ? 44 : on ? 144 : 108, height: 34)
        .modifier(Chip(on: on))
        .modifier(Handle(tab: t, flat: true, close: { browser.close(t) }, frame: { _ in }))
    }
}

/// Held sideways, an iPhone shows a film that plays alone and as large as it gets.
@MainActor @Observable
final class PhoneFilm {
    static let shared = PhoneFilm()
    private(set) var tab: Tab?
    var keys = true { didSet { if keys { fade() } } }
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var turning: Task<Void, Never>?

    /// Asked for on the film itself: the screen turns without the telephone being turned, and back again
    /// with the key that ends it. Until then a film that stands still comes along as well.
    @ObservationIgnored private var asked = Date.distantPast
    @ObservationIgnored private var forced = false
    private func turn(_ way: UIInterfaceOrientationMask) {
        (Browser.shared.tab?.web?.window?.windowScene ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)?.requestGeometryUpdate(.iOS(interfaceOrientations: way)) { e in
            Diary.shared.note(.screen, nil, "画面を回せなかった（\((e as NSError).code)）")
        }
    }
    func go(_ t: Tab) -> Bool {
        guard Phone.on, tab == nil, Browser.shared.tab === t, Browser.shared.panes?.split != true, let p = t.playing, p.big, let scene = t.web?.window?.windowScene else { return false }
        if scene.effectiveGeometry.interfaceOrientation.isLandscape { asked = .now; turned(true); return true }
        (asked, forced) = (.now, true)
        turn(.landscape)
        return true
    }

    func turned(_ flat: Bool) {
        guard Phone.on else { return }
        turning?.cancel()
        if !flat { forced = false; return shut() }
        guard tab == nil, let t = Browser.shared.tab, Browser.shared.panes?.split != true, !Browser.shared.overview, let p = t.playing, p.big, p.playing || asked > .now - 2, !p.small, !p.full else { return }
        turning = Task {
            guard await t.bed(true) != nil, !Task.isCancelled else { _ = await t.bed(false); return }
            withAnimation(.easeOut(duration: 0.2)) { tab = t }
            keys = true
        }
    }
    /// Another film, or a page without one.
    func moved(_ t: Tab) {
        guard tab === t else { return }
        Task {
            for wait in [0.4, 1.2, 2.5] {
                try? await Task.sleep(for: .seconds(wait))
                guard tab === t else { return }
                if await t.bed(true) != nil { return }
            }
            shut()
        }
    }
    func shut() {
        guard let t = tab else { return }
        withAnimation(.easeOut(duration: 0.2)) { tab = nil }
        Task { _ = await t.bed(false) }
        if forced { forced = false; turn(.portrait) }
    }
    private func fade() {
        fading?.cancel()
        fading = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled, tab?.playing?.playing != false { withAnimation(.easeOut(duration: 0.3)) { keys = false } } }
    }
}

struct PhoneFilmKeys: View {
    var tab: Tab
    var deck: () -> Void
    @State private var pulled: Double?
    private var film: PhoneFilm { .shared }

    /// Set while a finger rests on the film and it goes faster.
    @State private var rush = false

    /// The tap before this one: a second one at the same side goes ten seconds on or back, and each
    /// one more ten more.
    @State private var last: (at: Date, place: CGPoint, keys: Bool) = (.distantPast, .zero, false)
    @State private var leap = 0
    private func tapped(_ at: CGPoint) {
        let wide = Double(tab.web?.window?.bounds.width ?? 800), side = at.x < wide / 3 ? -1 : at.x > wide * 2 / 3 ? 1 : 0
        if side != 0, last.at > .now - 0.34, hypot(at.x - last.place.x, at.y - last.place.y) < 90 {
            film.keys = last.keys
            leap = (leap.signum() == side ? leap : 0) + side * 10
            run("skip(\(side * 10))")
            last = (.now, at, last.keys)
            let now = leap
            Task { try? await Task.sleep(for: .milliseconds(650)); if leap == now { withAnimation(.easeOut(duration: 0.2)) { leap = 0 } } }
            return
        }
        last = (.now, at, film.keys)
        withAnimation(.easeOut(duration: 0.2)) { film.keys.toggle() }
    }

    var body: some View {
        let p = tab.reel ?? Playing()
        ZStack {
            Color.black.opacity(film.keys ? 0.4 : 0.001).ignoresSafeArea().contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tapped($0.location) })
                .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { g in
                    // Down, as on the page below: back to it.
                    if !rush, g.translation.height > 60, g.translation.height > abs(g.translation.width) * 1.3 { film.shut() }
                })
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.42, maximumDistance: 9).sequenced(before: DragGesture(minimumDistance: 0)).onChanged { g in
                    guard case .second(true, _) = g, !rush, Wish.rush > 0, p.playing else { return }
                    rush = true
                    film.keys = false
                    run("haste(true, \(Wish.rush))")
                }.onEnded { _ in if rush { rush = false; run("haste(false)") } })
                .accessibilityLabel("操作を出す").accessibilityAddTraits(.isButton).accessibilityIdentifier("phonefilm")
            if leap != 0 {
                HStack {
                    if leap > 0 { Spacer() }
                    VStack(spacing: 4) { Image(systemName: leap > 0 ? "forward.fill" : "backward.fill").font(.title3); Text("\(abs(leap))秒").font(.footnote.weight(.semibold).monospacedDigit()) }
                        .foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 3).frame(width: 150)
                    if leap < 0 { Spacer() }
                }
                .allowsHitTesting(false).accessibilityIdentifier("phonefilmleap")
            }
            if film.keys {
                VStack {
                    HStack(spacing: 8) {
                        key("ページに戻る", "chevron.down", 20) { film.shut() }.accessibilityIdentifier("phonefilmend")
                        Text(tab.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 8)
                        Button { deck() } label: { Text(speed(p.rate)).font(.subheadline.weight(.heavy).monospacedDigit()).frame(minWidth: 48, minHeight: 44).contentShape(.rect) }.accessibilityLabel("再生速度、\(speed(p.rate))")
                        if p.can { key("小窓で再生", "pip.enter", 19) { tab.shrink() } }
                    }
                    Spacer()
                    HStack(spacing: 60) {
                        key("10秒戻る", "gobackward.10", 30) { run("skip(-10)") }
                        key(p.playing ? "止める" : "再生", p.playing ? "pause.fill" : "play.fill", 44) { run("toggle()") }
                        key("10秒進む", "goforward.10", 30) { run("skip(10)") }
                    }
                    Spacer()
                    if p.length > 0 {
                        HStack(spacing: 12) {
                            Text(clock(Int(pulled ?? Double(p.time))))
                            Slider(value: Binding { pulled ?? Double(p.time) } set: { pulled = $0; film.keys = true }, in: 0...Double(p.length)) { held in
                                guard !held, let to = pulled else { return }
                                Task { await tab.video("seek(\(Int(to)))"); try? await Task.sleep(for: .milliseconds(700)); pulled = nil }
                            }
                            .tint(.red)
                            Text(clock(p.length))
                        }
                        .font(.footnote.monospacedDigit())
                    }
                }
                .buttonStyle(.plain).padding(.horizontal, 10).padding(.vertical, 8)
                .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onChange(of: tab.url) { film.moved(tab) }
    }
    private func key(_ label: String, _ icon: String, _ size: CGFloat, _ f: @escaping () -> Void) -> some View {
        Button { film.keys = true; f() } label: { Image(systemName: icon).font(.system(size: size, weight: .semibold)).frame(width: max(48, size * 1.6), height: max(48, size * 1.6)).contentShape(.rect) }.accessibilityLabel(label)
    }
    private func run(_ call: String) { Task { await tab.video(call) } }
    private func clock(_ s: Int) -> String { s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
}
