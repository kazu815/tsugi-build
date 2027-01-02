import QuickLook
import SwiftUI

// The plain look: a row of tabs, below it where you are, and one key for the rest. On an iPhone both
// rows stand at the lower border.

/// What is open over the page.
enum PlainSheet: Equatable {
    case address, meter, menu, group(UUID)
    var word: String { switch self { case .address: "address"; case .meter: "meter"; case .menu: "menu"; case .group: "group" } }
}

private extension View {
    /// Everything that lies over the page has the same edge and shadow.
    func plainPanel(_ corner: Double) -> some View {
        background { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Theme.panel).shadow(color: .black.opacity(0.22), radius: 22, y: 12) }
            .overlay { RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(Theme.edge, lineWidth: 1).allowsHitTesting(false) }
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
    func plainFill(_ c: Color, _ corner: Double) -> some View { background { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(c) }.contentShape(.rect) }
}

private struct Soft: ButtonStyle {
    @Environment(\.isEnabled) private var able
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(!able ? 0.3 : configuration.isPressed ? 0.5 : 1).contentShape(.rect) }
}

/// The rows, and what opens from them. `low`: the home line's place.
struct PlainLayer: View {
    @Environment(Browser.self) private var browser
    var size: CGSize
    var low: Double
    @State private var sheet: PlainSheet?
    /// How high the keyboard stands.
    @State private var board = 0.0
    @FocusState private var typing: Bool

    static let tabs = 50.0, place = 54.0, foot = 50.0
    /// How high the rows are. An iPhone held sideways has both in one.
    static func height(start: Bool, lying: Bool) -> Double { Phone.on ? start || lying ? tabs + 1 : tabs + foot + 1 : start ? tabs : tabs + place }

    private var high: Double { Self.height(start: browser.start, lying: browser.lying) }

    var body: some View {
        let tab = browser.tab
        ZStack(alignment: Phone.on ? .bottomTrailing : .topTrailing) {
            Color.clear
            // A finger on the page shuts what is open. That the page moves by itself doesn't.
            if let sheet {
                Color.black.opacity(sheet == .meter ? (Look.shared.scheme == .light ? 0.1 : 0.25) : 0.001).ignoresSafeArea()
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in shut() })
                    .accessibilityLabel("閉じる").accessibilityAddTraits(.isButton).accessibilityAction { shut() }.accessibilityIdentifier("plainshade")
                    .transition(.opacity)
            }
            if !browser.bare { PlainBar(sheet: $sheet, low: low, press: toggle).frame(height: high).transition(.move(edge: Phone.on ? .bottom : .top)) }
            if !browser.start { corner }
            if let sheet, let tab { panel(sheet, tab).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: Phone.on ? .bottom : .top))) }
        }
        .frame(width: size.width, height: size.height)
        .foregroundStyle(Theme.text)
        .animation(.easeOut(duration: 0.16), value: sheet)
        .onChange(of: sheet) { browser.opened = sheet?.word ?? "-" }
        .onChange(of: browser.current) { shut() }
        .onChange(of: browser.lying) { shut() }
        .onChange(of: browser.typing) { _, on in if on, sheet != .address, !browser.start { sheet = .address; focus() } }
        .onChange(of: typing) { if !typing { browser.typing = false } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let all = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.height }.first ?? f.maxY
            withAnimation(.easeOut(duration: 0.24)) { board = max(0, all - f.minY) }
        }
    }

    private func shut() { typing = false; browser.typing = false; if sheet != nil { sheet = nil } }
    private func toggle(_ s: PlainSheet) {
        let open = sheet != s
        typing = false
        sheet = open ? s : nil
        // On an iPhone the keyboard comes only once the field itself is touched.
        if open, s == .address, !Phone.on { focus() }
    }
    private func focus() { Task { try? await Task.sleep(for: .milliseconds(60)); typing = true; try? await Task.sleep(for: .milliseconds(60)); UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) } }

    // MARK: Hiding the rows

    /// One small key at the right border puts the rows away and brings them back, always in the same place.
    private var corner: some View {
        let up = Phone.on == browser.bare
        return Button { shut(); withAnimation(.easeOut(duration: 0.22)) { browser.bare.toggle() } } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                .frame(width: 30, height: 44)
                .background { UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12, style: .continuous).fill(Theme.panel) }
                .overlay { UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12, style: .continuous).stroke(Theme.edge, lineWidth: 1) }
                .opacity(0.85)
                // Larger for the finger than for the eye.
                .padding(.leading, 14).padding(.vertical, 4).contentShape(.rect)
        }
        .buttonStyle(Soft())
        .accessibilityLabel(browser.bare ? "バーを出す" : "バーを隠す")
        .accessibilityIdentifier("plainhide")
        .padding(Phone.on ? .bottom : .top, Self.height(start: false, lying: browser.lying) + (Phone.on ? 27 : 8))
    }

    // MARK: What opens

    @ViewBuilder private func panel(_ s: PlainSheet, _ tab: Tab) -> some View {
        let edge = Phone.on ? 10.0 : 14, over = high + 11
        switch s {
        case .address:
            PlainAddress(tab: tab, typing: $typing, split: browser.panes?.split == true, close: shut)
                .frame(maxWidth: 700).padding(.horizontal, edge).frame(maxWidth: .infinity)
                .padding(Phone.on ? .bottom : .top, Phone.on ? max(over, board > 0 ? board - low + 8 : 0) : 46)
        case .meter:
            PlainMeter(tab: tab).frame(maxWidth: Phone.on ? 420 : 320).padding(.horizontal, edge).padding(Phone.on ? .bottom : .top, Phone.on ? over : 108)
        case .menu:
            PlainMenu(room: max(200, size.height - (Phone.on ? over + 24 : 76) - max(0, board - low)), close: shut)
                .padding(.horizontal, edge).padding(Phone.on ? .bottom : .top, Phone.on ? max(over, board > 0 ? board - low + 8 : 0) : 52)
        case .group(let id):
            let at = browser.spots[id] ?? .zero, x = min(max(10, at.minX - 8), max(10, size.width - 220))
            VStack(spacing: 0) {
                Button("分割から外す") { shut(); if let t = browser.tabs.first(where: { $0.id == id }) { browser.leave(t) } }.accessibilityIdentifier("plainleave")
                Button("この画面だけにする") { shut(); browser.unsplit() }.accessibilityIdentifier("plainalone")
            }
            .buttonStyle(Line())
            .padding(6).frame(width: 210).plainPanel(16)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, x)
            .padding(Phone.on ? .bottom : .top, Phone.on ? over : Self.tabs + 4)
        }
    }

    private struct Line: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).padding(.horizontal, 14).plainFill(configuration.isPressed ? Theme.well : .clear, 11)
        }
    }
}

// MARK: - The rows

private struct PlainBar: View {
    @Environment(Browser.self) private var browser
    @Binding var sheet: PlainSheet?
    var low: Double
    var press: (PlainSheet) -> Void
    @State private var row = 0.0
    @State private var wide = 0.0
    /// How much of the row lies outside on each side.
    @State private var more = Ends()
    private struct Ends: Equatable { var left = 0.0, right = 0.0 }

    /// The colour of the page goes on behind the rows on top; words and keys follow it.
    private var roof: Roof? { Phone.on || browser.start || browser.panes?.split == true ? nil : browser.tab?.roof }

    /// On the colour of a page a fixed grey could not be read.
    private var quiet: Color { roof == nil ? Theme.quiet : Theme.text.opacity(0.68) }

    var body: some View {
        let _ = browser.beat
        let start = browser.start, line = Theme.text.opacity(0.14)
        VStack(spacing: 0) {
            if Phone.on { line.frame(height: 1) }
            if Phone.on, browser.lying { HStack(spacing: 4) { tabs; if !start { place.frame(maxWidth: .infinity) } } } else { tabs; if !start { place } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { if !Phone.on, !start { line.frame(height: 1) } }
        .overlay(alignment: Phone.on ? .top : .bottom) {
            if let t = browser.tab, t.loading {
                GeometryReader { s in Rectangle().fill(Theme.text).frame(width: s.size.width * max(0.04, t.progress), height: 2) }.frame(height: 2).animation(.easeOut(duration: 0.3), value: t.progress).allowsHitTesting(false)
            }
        }
        .background { Color(uiColor: roof?.color ?? UIColor(Theme.bottom)).ignoresSafeArea(edges: Phone.on ? [.bottom, .horizontal] : [.top, .horizontal]).animation(.easeInOut(duration: 0.3), value: roof).contentShape(.rect).onTapGesture { sheet = nil } }
        .environment(\.colorScheme, roof.map { $0.bright ? .light : .dark } ?? Look.shared.scheme)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plainbar")
    }

    // MARK: Tabs

    private var tabs: some View {
        let rows = browser.line
        return HStack(spacing: Phone.on ? 0 : 8) {
            ScrollViewReader { way in
                ScrollView(.horizontal) {
                    HStack(spacing: Phone.on ? 6 : 8) {
                        ForEach(rows, id: \.first?.id) { r in if r.count > 1 { group(r) } else if let t = r.first { chip(t) } }
                    }
                    .onGeometryChange(for: Double.self) { $0.size.width } action: { wide = $0; browser.flowing = wide > row + 1 }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onScrollGeometryChange(for: Ends.self) { g in
                    Ends(left: min(40, max(0, g.contentOffset.x)), right: min(40, max(0, g.contentSize.width - g.contentOffset.x - g.containerSize.width)))
                } action: { more = $1 }
                .mask { fade }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { row = $0.width; browser.strand = CGRect(x: $0.minX, y: $0.minY - 6, width: $0.width, height: $0.height + 12); browser.flowing = wide > row + 1 }
                .onChange(of: browser.current, initial: true) { withAnimation(.easeOut(duration: 0.2)) { way.scrollTo(rows.first { $0.contains { $0.id == browser.current } }?.first?.id) } }
            }
            // No wider than the tabs are, so that the key for a new one stands right behind them.
            .frame(maxWidth: Phone.on && !browser.lying ? .infinity : max(44, wide))
            Button { sheet = nil; browser.fresh(secret: false) } label: { Image(systemName: "plus").font(.system(size: 17, weight: .medium)).foregroundStyle(quiet).frame(width: 44, height: 44) }
                .accessibilityLabel("タブを足す").accessibilityIdentifier("plus")
            if !Phone.on || !browser.lying { if !Phone.on { Spacer(minLength: 0) } }
            Button { press(.menu) } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.text).frame(width: 44, height: 44) }
                .accessibilityLabel("メニュー").accessibilityIdentifier("menu")
        }
        .buttonStyle(Soft())
        .padding(.leading, Phone.on ? 12 : 14).padding(.trailing, Phone.on ? 4 : 14)
        .frame(height: PlainLayer.tabs)
    }

    /// Thinner and thinner towards a side where the row goes on.
    private var fade: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: more.left)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: more.right)
        }
    }

    private func name(_ t: Tab) -> String { t.empty ? t.secret ? "プライベート" : "新しいタブ" : t.title.isEmpty ? t.host : t.title }

    private func chip(_ t: Tab) -> some View {
        let on = t.id == browser.current, phone = Phone.on
        return HStack(spacing: 0) {
            Button { sheet = nil; browser.show(t) } label: {
                if t.pinned {
                    SiteIcon(tab: t, size: 20).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .topTrailing) { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(quiet).padding(4) }
                        .contentShape(.rect)
                } else {
                    HStack(spacing: 6) {
                        if t.secret { Image(systemName: "eye.slash").font(.system(size: 12, weight: .medium)) }
                        Text(name(t)).font(.system(size: phone ? 14 : 15, weight: on ? .semibold : .regular)).lineLimit(1)
                    }
                    .foregroundStyle(on ? Theme.text : quiet)
                    .padding(.leading, on ? phone ? 12 : 14 : 8).padding(.trailing, on ? 0 : 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: on ? .leading : .center).contentShape(.rect)
                }
            }
            .buttonStyle(Soft())
            .accessibilityLabel(name(t) + (t.pinned ? "、固定" : ""))
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("plaintab")
            if on, !t.pinned {
                Button { sheet = nil; withAnimation(.easeOut(duration: 0.2)) { browser.close(t) } } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 36).frame(maxHeight: .infinity).contentShape(.rect) }
                    .buttonStyle(Soft()).accessibilityLabel("タブを閉じる").accessibilityIdentifier("plainclose")
            }
        }
        .frame(width: t.pinned ? phone ? 44 : 46 : phone ? on ? 140 : 104 : 168, height: 38)
        .background { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.text.opacity(on ? 0.16 : 0.055)) }
        .contentShape(.rect)
        .contextMenu { menu(t) }
        .modifier(Spot(id: t.id))
        .id(t.id)
    }

    /// Those that share the screen are one: their names beside each other, the one in use strong.
    private func group(_ all: [Tab]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, t in
                let on = t.id == browser.current
                if i > 0 { Theme.text.opacity(0.25).frame(width: 1, height: 30) }
                Button {
                    if on { sheet = sheet == .group(t.id) ? nil : .group(t.id) } else { sheet = nil; if browser.panes?.has(t.id) == true { browser.focus(t) } else { browser.show(t) } }
                } label: {
                    Text(name(t)).font(.system(size: 14, weight: on ? .bold : .regular)).foregroundStyle(on ? Theme.text : quiet).lineLimit(1)
                        .frame(maxWidth: Phone.on ? 92 : all.count > 2 ? 110 : 150).fixedSize(horizontal: true, vertical: false).padding(.horizontal, 14).frame(height: 38).contentShape(.rect)
                }
                .buttonStyle(Soft())
                .accessibilityLabel(name(t) + "、分割").accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("plaintab")
                .modifier(Spot(id: t.id))
            }
        }
        .padding(.horizontal, 4).frame(height: 38)
        .background { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.text.opacity(all.contains { $0.id == browser.current } ? 0.16 : 0.055)) }
        .accessibilityElement(children: .contain).accessibilityIdentifier("plaingroup")
        .id(all.first?.id)
    }

    private struct Spot: ViewModifier {
        var id: UUID
        func body(content: Content) -> some View { content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { Browser.shared.spots[id] = $0 } }
    }

    /// Held down: what has no key of its own in this look.
    @ViewBuilder private func menu(_ t: Tab) -> some View {
        if !t.empty { Button(t.pinned ? "固定を外す" : "固定する", systemImage: t.pinned ? "pin.slash" : "pin") { withAnimation(.easeOut(duration: 0.2)) { browser.pin(t, !t.pinned) } } }
        Button("閉じる", systemImage: "xmark", role: .destructive) { withAnimation(.easeOut(duration: 0.2)) { browser.close(t) } }
    }

    // MARK: Where you are

    private var place: some View {
        let t = browser.tab, split = browser.panes?.split == true, phone = Phone.on, short = phone && split
        return HStack(spacing: phone ? 6 : 14) {
            HStack(spacing: phone ? 6 : 8) {
                round("戻る", "chevron.left", "back") { t?.back() }.disabled(t?.mayBack != true)
                if !short { round("進む", "chevron.right", "forward") { t?.forward() }.disabled(t?.mayForward != true) }
            }
            .frame(maxWidth: phone ? nil : .infinity, alignment: .leading)
            Button { press(.address) } label: {
                HStack(spacing: 9) {
                    if !phone { Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(quiet) }
                    Text(t?.empty != false ? "検索またはアドレス" : t!.host).font(.system(size: phone ? 14 : 15)).foregroundStyle(t?.empty != false ? quiet : Theme.text).lineLimit(1)
                }
                .padding(.horizontal, t?.empty != false ? phone ? 8 : 18 : 40).frame(maxWidth: .infinity).frame(height: phone ? 44 : 42)
                .plainFill(Theme.text.opacity(0.055), 21)
            }
            .buttonStyle(Soft())
            .accessibilityLabel("検索またはアドレス").accessibilityValue(t?.host ?? "").accessibilityIdentifier("place")
            .overlay(alignment: .trailing) { if let t, !t.empty { again(t) } }
            .frame(maxWidth: phone ? .infinity : 560).layoutPriority(1)
            HStack(spacing: phone ? 6 : 8) {
                if let p = t?.playing, p.big {
                    Button { press(.meter) } label: {
                        HStack(spacing: phone ? 5 : 7) {
                            Image(systemName: "gauge.with.dots.needle.50percent").font(.system(size: 17, weight: .medium))
                            Text(speed(t?.reel?.rate ?? p.rate)).font(.system(size: phone ? 14 : 15, weight: .semibold).monospacedDigit())
                        }
                        .padding(.leading, phone ? 9 : 12).padding(.trailing, phone ? 11 : 15).frame(height: phone ? 44 : 42).plainFill(Theme.text.opacity(0.055), 21)
                    }
                    .buttonStyle(Soft()).accessibilityLabel("倍速メーター").accessibilityIdentifier("deck")
                }
                if split {
                    Button { sheet = nil; browser.unsplit() } label: {
                        Text("分割を終わる").font(.system(size: phone ? 13 : 14, weight: .semibold)).padding(.horizontal, phone ? 12 : 16).frame(height: phone ? 44 : 42).plainFill(Theme.text.opacity(0.055), 21)
                    }
                    .buttonStyle(Soft()).accessibilityIdentifier("plainend")
                }
                if !short { PlainShare(tab: t) { Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .medium)).frame(width: phone ? 44 : 42, height: phone ? 44 : 42).background { Circle().fill(Theme.text.opacity(0.055)) }.contentShape(.circle) } }
            }
            .fixedSize()
            .frame(maxWidth: phone ? nil : .infinity, alignment: .trailing)
        }
        .padding(.horizontal, phone ? 12 : 14).padding(.bottom, 6)
        .frame(height: phone ? PlainLayer.foot : PlainLayer.place)
    }

    /// In the field itself, at its end: one tap loads the page anew, or stops it while it loads.
    private func again(_ t: Tab) -> some View {
        Button { sheet = nil; if t.loading { t.web?.stopLoading() } else { t.reload() } } label: {
            Image(systemName: t.loading ? "xmark" : "arrow.clockwise").font(.system(size: 15, weight: .medium)).foregroundStyle(quiet).frame(width: 42, height: 44).contentShape(.rect)
        }
        .buttonStyle(Soft()).accessibilityLabel(t.loading ? "止める" : "読み込み直す").accessibilityIdentifier("plainagain")
    }

    private func round(_ label: String, _ icon: String, _ id: String, _ f: @escaping () -> Void) -> some View {
        let s = Phone.on ? 44.0 : 42
        return Button { sheet = nil; f() } label: { Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: s, height: s).background { Circle().fill(Theme.text.opacity(0.055)) }.contentShape(.circle) }
            .buttonStyle(Soft()).accessibilityLabel(label).accessibilityIdentifier(id)
    }
}

private struct PlainShare<L: View>: View {
    var tab: Tab?
    @ViewBuilder var label: L
    var body: some View {
        Group {
            if let u = tab?.url, tab?.empty == false { ShareLink(item: u) { label } } else { Button {} label: { label }.disabled(true) }
        }
        .buttonStyle(Soft()).accessibilityLabel("共有").accessibilityIdentifier("share")
    }
}

// MARK: - The address

/// A few pages that fit what has been typed so far. The rest is for the key on the keyboard.
private struct PlainFound: View {
    var text: String
    var most: Int
    var go: (URL) -> Void
    var body: some View {
        let found = Array(Memory.shared.suggestions(text).prefix(most))
        if !found.isEmpty {
            VStack(spacing: 0) {
                ForEach(found, id: \.url) { s in
                    Button { go(s.url) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: s.marked ? "bookmark" : "clock").font(.system(size: 14)).foregroundStyle(Theme.quiet).frame(width: 20)
                            Text(s.title.isEmpty ? s.url.host() ?? "" : s.title).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(s.url.host() ?? "").font(.system(size: 13)).foregroundStyle(Theme.quiet).lineLimit(1)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 46).contentShape(.rect)
                    }
                    .buttonStyle(Soft())
                }
            }
        }
    }
}

private struct PlainAddress: View {
    @Environment(Browser.self) private var browser
    var tab: Tab
    @FocusState.Binding var typing: Bool
    var split: Bool
    var close: () -> Void
    @State private var text = ""
    @State private var first = ""

    var body: some View {
        let off = tab.level == .off, marked = Memory.shared.marked(tab.url), short = Phone.on && split
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.quiet)
                TextField("検索またはアドレス", text: $text).focused($typing)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                    .font(.system(size: 16)).tint(Theme.text)
                    .onSubmit { let t = text; close(); browser.enter(t) }
                    .accessibilityIdentifier("address")
                if typing, !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.quiet).frame(width: 36, height: 44).contentShape(.rect) }.buttonStyle(Soft()).accessibilityLabel("消す") }
            }
            .padding(.horizontal, 16).frame(height: 46).background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.well) }
            .overlay { if typing { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.text, lineWidth: 2) } }
            if text != first { PlainFound(text: text, most: 5) { u in close(); tab.load(u) } }
            if text == first {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: short ? 4 : 2), spacing: 8) {
                    if short {
                        tile("進む", "chevron.right") { close(); tab.forward() }.disabled(!tab.mayForward)
                        PlainShare(tab: tab) { face("共有", "square.and.arrow.up") }
                    }
                    if !tab.empty {
                        tile("ブックマーク", marked ? "bookmark.fill" : "bookmark", lit: marked) { if let u = tab.url { Memory.shared.mark(u, tab.title) } }.accessibilityIdentifier("plainmark")
                        tile(off ? "広告を出す" : "広告を止め中", off ? "shield.slash" : "checkmark.shield", lit: !off) { tab.set(off ? .strong : .off) }.accessibilityIdentifier("plainads")
                    }
                }
            }
        }
        .padding(12).plainPanel(18)
        .onAppear { text = tab.url?.absoluteString.removingPercentEncoding ?? ""; first = text }
        .accessibilityElement(children: .contain).accessibilityIdentifier("plainaddress")
    }
    private func tile(_ words: String, _ icon: String, lit: Bool = false, _ f: @escaping () -> Void) -> some View { Button(action: f) { face(words, icon, lit: lit) }.buttonStyle(Soft()) }
    private func face(_ words: String, _ icon: String, lit: Bool = false) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium)).frame(height: 22)
            Text(words).font(.system(size: Phone.on ? 11 : 13)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).frame(height: 64).plainFill(lit ? Theme.stone : Theme.well, 12)
    }
}

// MARK: - The speed

private struct PlainMeter: View {
    var tab: Tab
    @State private var pulled: Double?

    var body: some View {
        let p = tab.reel ?? tab.playing ?? Playing(), r = pulled ?? p.rate, small = tab.shrinking ?? p.small
        VStack(spacing: 10) {
            Dial(rate: r).frame(width: 230, height: 200).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    guard hypot(g.location.x - 115, g.location.y - 110) > 26 else { return }
                    let a = min(135, max(-135, atan2(g.location.x - 115, 110 - g.location.y) * 180 / .pi)), new = ((0.5 + (a + 135) / 270 * 4.5) * 10).rounded() / 10
                    guard new != pulled else { return }
                    if Int(new) != Int(pulled ?? new) { Buzz.tick() }
                    pulled = new
                    set(new)
                }.onEnded { _ in Task { try? await Task.sleep(for: .milliseconds(600)); pulled = nil } })
                .accessibilityElement().accessibilityLabel("再生の速さ").accessibilityValue(speed(r)).accessibilityIdentifier("plaindial")
                .accessibilityAdjustableAction { set(min(5, max(0.5, r + ($0 == .increment ? 0.1 : -0.1)))) }
            HStack(spacing: 6) {
                ForEach([1, 1.5, 2, 3, 5], id: \.self) { v in
                    Button { pulled = nil; set(v) } label: {
                        Text(speed(v)).font(.system(size: 15, weight: .semibold)).foregroundStyle(r == v ? Theme.ink : Theme.text).frame(maxWidth: .infinity).frame(height: 44).plainFill(r == v ? Theme.text : Theme.stone, 11)
                    }
                    .buttonStyle(Soft()).accessibilityAddTraits(r == v ? .isSelected : [])
                }
            }
            Button { tab.shrink() } label: {
                Label(small ? "小窓から戻す" : "小窓で再生", systemImage: small ? "pip.exit" : "pip.enter").font(.system(size: 15)).frame(maxWidth: .infinity).frame(height: 46).plainFill(Theme.stone, 12)
            }
            .buttonStyle(Soft()).disabled(!p.can)
        }
        .padding(18).frame(maxWidth: .infinity).plainPanel(20)
        .accessibilityElement(children: .contain).accessibilityIdentifier("plainmeter")
    }
    private func set(_ r: Double) { Task { await tab.video("rate(\(r))") } }

    private struct Dial: View {
        var rate: Double
        var body: some View {
            Canvas { c, _ in
                let mid = CGPoint(x: 115, y: 110)
                func angle(_ v: Double) -> Double { (-135 + (min(5, max(0.5, v)) - 0.5) / 4.5 * 270) * .pi / 180 }
                func at(_ v: Double, _ r: Double) -> CGPoint { CGPoint(x: mid.x + r * sin(angle(v)), y: mid.y - r * cos(angle(v))) }
                func arc(_ to: Double) -> Path { Path { $0.addArc(center: mid, radius: 88, startAngle: .radians(angle(0.5) - .pi / 2), endAngle: .radians(angle(to) - .pi / 2), clockwise: false) } }
                c.stroke(arc(5), with: .color(Theme.edge.opacity(0.9)), lineWidth: 20)
                c.stroke(arc(max(0.52, rate)), with: .color(Theme.text), lineWidth: 20)
                for v in 1...5 { c.stroke(Path { $0.move(to: at(Double(v), 70)); $0.addLine(to: at(Double(v), 64)) }, with: .color(Theme.text), lineWidth: 2.5) }
            }
            .overlay { Text(speed(rate)).font(.system(size: 46, weight: .bold).monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1).frame(width: 124).offset(y: 10) }
        }
    }
}

// MARK: - The menu

private struct PlainMenu: View {
    enum Page: Equatable { case root, marks, visits, loads, settings, skins, keys }
    @Environment(Browser.self) private var browser
    @Environment(Model.self) private var model
    var room: Double
    var close: () -> Void
    @State private var page = Page.root
    @State private var words = ""
    @State private var clearing = false
    @State private var file: URL?
    @State private var tall = 300.0

    var body: some View {
        VStack(spacing: 0) {
            if page != .root { head }
            ScrollView {
                VStack(spacing: 0) { inside }.padding(page == .root ? 6 : 10).padding(.top, page == .root ? 0 : -10)
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { tall = $0 }
            }
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            .frame(height: min(tall, max(120, room - (page == .root ? 0 : 60))))
        }
        .frame(width: Phone.on ? nil : page == .root ? 250 : 420).frame(maxWidth: Phone.on ? 480 : nil)
        .plainPanel(16)
        .animation(.easeOut(duration: 0.16), value: page)
        .quickLookPreview($file)
        .confirmationDialog("履歴をすべて消しますか？", isPresented: $clearing, titleVisibility: .visible) { Button("すべて消す", role: .destructive) { Memory.shared.forgetVisits(since: nil) } }
        .accessibilityElement(children: .contain).accessibilityIdentifier("plainmenu")
    }

    private var title: String { switch page { case .root: ""; case .marks: "ブックマーク"; case .visits: "履歴"; case .loads: "ダウンロード"; case .settings: "設定"; case .skins: "テーマ"; case .keys: "パスキー" } }
    private var head: some View {
        HStack(spacing: 0) {
            Button { page = page == .skins || page == .keys ? .settings : .root } label: { Image(systemName: "chevron.left").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44) }
                .buttonStyle(Soft()).accessibilityLabel("戻る").accessibilityIdentifier("plainup")
            Text(title).font(.system(size: 17, weight: .bold)).frame(maxWidth: .infinity).padding(.trailing, 44)
        }
        .padding(.horizontal, 10).frame(height: 60)
    }

    @ViewBuilder private var inside: some View {
        let memory = Memory.shared
        switch page {
        case .root:
            item("ブックマーク", "bookmark") { page = .marks }
            item("履歴", "clock") { words = ""; page = .visits }
            item("ダウンロード", "arrow.down.to.line") { browser.loads.look(); page = .loads }
            item("プライベートタブ", "eye.slash") { close(); browser.fresh(secret: true) }
            item("設定", "slider.horizontal.3") { page = .settings }
        case .marks:
            if memory.marks.isEmpty { none("まだありません。ページを開いて検索バーを押すと、入れられます。") }
            ForEach(memory.marks) { m in row(m.title, m.url) { go(m.url) }.contextMenu { Button("外す", systemImage: "trash", role: .destructive) { memory.marks.removeAll { $0.id == m.id } } } }
        case .visits:
            if memory.visits.isEmpty { none("履歴はありません") } else {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.quiet)
                    TextField("履歴をさがす", text: $words).font(.system(size: 16)).textInputAutocapitalization(.never).autocorrectionDisabled().tint(Theme.text)
                }
                .padding(.horizontal, 14).frame(height: 44).background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.stone) }.padding(.horizontal, 4)
                let found = Array(memory.visits.filter { words.isEmpty || ($0.title + $0.url.absoluteString).localizedCaseInsensitiveContains(words) }.prefix(300))
                LazyVStack(spacing: 0) {
                    ForEach(Array(found.enumerated()), id: \.element.id) { i, v in
                        if i == 0 || !Calendar.current.isDate(found[i - 1].date, inSameDayAs: v.date) {
                            Text(day(v.date)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 4)
                        }
                        row(v.title.isEmpty ? v.url.host() ?? "" : v.title, v.url, v.date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "ja_JP")))) { go(v.url) }
                            .contextMenu { Button("消す", systemImage: "trash", role: .destructive) { memory.forget(v) } }
                    }
                }
                Theme.stone.frame(height: 1).padding(.horizontal, 14).padding(.vertical, 8)
                Button { clearing = true } label: { Text("履歴をすべて消す").font(.system(size: 16)).foregroundStyle(Theme.warning).frame(maxWidth: .infinity, minHeight: 50) }.buttonStyle(Soft()).accessibilityIdentifier("plainclear")
            }
        case .loads:
            if browser.loads.all.isEmpty { none("受け取ったファイルがここに並びます。") }
            ForEach(browser.loads.all) { l in
                Button { if l.state == .done { file = l.file } } label: {
                    HStack(spacing: 14) {
                        square { Image(systemName: "doc") }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l.name).font(.system(size: 16)).lineLimit(1)
                            if l.state == .running { ProgressView(value: l.fraction).tint(Theme.text) } else { Text(l.state == .failed ? "受け取れませんでした" : about(l.file)).font(.system(size: 13)).foregroundStyle(l.state == .failed ? Theme.warning : Theme.quiet) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10).contentShape(.rect)
                }
                .buttonStyle(Soft())
                .contextMenu {
                    if let f = l.file, l.state == .done { ShareLink(item: f) { Label("共有", systemImage: "square.and.arrow.up") } }
                    Button("消す", systemImage: "trash", role: .destructive) { browser.loads.remove(l) }
                }
            }
        case .settings:
            next("テーマ", Look.shared.skin.name) { page = .skins }.accessibilityIdentifier("plainskins")
            next("アプリの署名", model.status.soonest.map { $0.left > 0 ? "あと\($0.days)日" : "期限切れ" } ?? "") { close(); browser.signer = true }
            next("パスキー", "") { page = .keys }
        case .skins:
            ForEach(Skin.allCases) { s in
                Button { if s != Look.shared.skin { close() }; Look.shared.wear(s) } label: {
                    HStack { Text(s.name).font(.system(size: 16)); Spacer(); if s == Look.shared.skin { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)) } }
                        .padding(.horizontal, 14).frame(minHeight: 54).contentShape(.rect)
                }
                .buttonStyle(Soft()).accessibilityIdentifier("skin-\(s.rawValue)").accessibilityAddTraits(s == Look.shared.skin ? .isSelected : [])
            }
        case .keys: PasskeyList().padding(.horizontal, 14).padding(.bottom, 8)
        }
    }

    private func go(_ url: URL) { close(); if browser.tab?.empty == true { browser.tab?.load(url) } else { browser.open(url, secret: false) } }

    private func item(_ words: String, _ icon: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 14) { Image(systemName: icon).font(.system(size: 17)).frame(width: 24); Text(words).font(.system(size: 15)); Spacer(minLength: 0) }.padding(.horizontal, 14).frame(minHeight: Phone.on ? 50 : 46).contentShape(.rect)
        }
        .buttonStyle(Soft())
    }
    private func next(_ words: String, _ now: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 10) { Text(words).font(.system(size: 16)); Spacer(minLength: 8); Text(now).font(.system(size: 14)).foregroundStyle(Theme.quiet); Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.quiet) }
                .padding(.horizontal, 14).frame(minHeight: 54).contentShape(.rect)
        }
        .buttonStyle(Soft())
    }
    private func row(_ words: String, _ url: URL, _ at: String = "", _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 14) {
                square { Text(String(Tab.name(url).replacing(#/^(www|m)\./#, with: "").first ?? "?").uppercased()).font(.system(size: 16, weight: .semibold)) }
                Text(words).font(.system(size: 16)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if !at.isEmpty { Text(at).font(.system(size: 14).monospacedDigit()).foregroundStyle(Theme.quiet) }
            }
            .padding(.horizontal, 14).frame(minHeight: 54).contentShape(.rect)
        }
        .buttonStyle(Soft())
    }
    private func square<C: View>(@ViewBuilder _ c: () -> C) -> some View { c().frame(width: 36, height: 36).background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.stone) } }
    private func none(_ words: String) -> some View { Text(words).font(.system(size: 15)).foregroundStyle(Theme.quiet).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 14).padding(.vertical, 40) }
    private func day(_ d: Date) -> String { Calendar.current.isDateInToday(d) ? "今日" : Calendar.current.isDateInYesterday(d) ? "昨日" : d.formatted(.dateTime.month().day().weekday().locale(Locale(identifier: "ja_JP"))) }
    private func about(_ f: URL?) -> String {
        guard let v = try? f?.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { return "" }
        return [v.fileSize.map { Int64($0).formatted(.byteCount(style: .file)) }, v.contentModificationDate.map(day)].compactMap { $0 }.joined(separator: "　")
    }
}

// MARK: - A new tab

/// Where to go, and the places one goes to. Nothing else.
struct PlainStart: View {
    @Environment(Browser.self) private var browser
    @Environment(\.foot) private var foot
    @Environment(\.lift) private var lift
    var tab: Tab
    @State private var text = ""
    @State private var editing: Mark?
    @FocusState private var typing: Bool

    var body: some View {
        let memory = Memory.shared, shield = Shield.shared
        GeometryReader { space in
            let small = space.size.width < 600, short = space.size.height < 420, each = 72.0, gap = small ? 14.0 : 36
            let across = max(1, min(memory.marks.count, Int((min(space.size.width - 48, 720) + gap) / (each + gap))))
            ScrollView {
                VStack(spacing: short ? 24 : small ? 38 : 44) {
                    VStack(spacing: 6) {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass").foregroundStyle(Theme.quiet)
                            TextField("検索またはアドレス", text: $text).focused($typing).font(.system(size: 17)).tint(Theme.text)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                                .onSubmit { browser.focus(tab); browser.enter(text) }
                                .accessibilityIdentifier("search")
                        }
                        .padding(.horizontal, 22).frame(height: 54).background { Capsule().fill(Theme.well) }
                        .overlay { if typing { Capsule().stroke(Theme.text, lineWidth: 2) } }
                        .contentShape(.capsule).onTapGesture { typing = true }
                        if typing, !text.isEmpty { PlainFound(text: text, most: 4) { typing = false; tab.load($0) } }
                    }
                    .frame(maxWidth: 620)
                    if tab.secret { Text("プライベートタブです。見たページは履歴に残りません。").font(.system(size: 15)).foregroundStyle(Theme.quiet).multilineTextAlignment(.center) }
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(each), spacing: gap), count: across), spacing: 20) {
                        ForEach(memory.marks.prefix(24)) { m in
                            Button { browser.focus(tab); tab.load(m.url) } label: {
                                VStack(spacing: 9) {
                                    Text(String((m.title.first { !$0.isWhitespace } ?? Tab.name(m.url).replacing(#/^(www|m)\./#, with: "").first) ?? "?").uppercased()).font(.system(size: 21, weight: .medium)).frame(width: 60, height: 60).background { Circle().fill(Theme.well) }
                                    Text(m.title).font(.system(size: 13)).foregroundStyle(Theme.quiet).lineLimit(1)
                                }
                                .frame(width: each).contentShape(.rect)
                            }
                            .buttonStyle(Soft())
                            .contextMenu {
                                Button("新しいタブで開く", systemImage: "plus.square.on.square") { browser.open(m.url) }
                                Button("名前を変える", systemImage: "pencil") { editing = m }
                                Button("外す", systemImage: "trash", role: .destructive) { withAnimation { memory.marks.removeAll { $0.id == m.id } } }
                            }
                        }
                    }
                    if !shield.ready {
                        if let p = shield.problem { Text(p).font(.system(size: 13)).foregroundStyle(Theme.warning) } else {
                            VStack(spacing: 8) { Text("広告を止める準備をしています（初回と更新のあとだけ）").font(.system(size: 13)).foregroundStyle(Theme.quiet); ProgressView(value: max(0.03, shield.progress)).tint(Theme.text).frame(maxWidth: 240) }
                        }
                    }
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 24).padding(.vertical, 20).padding(.bottom, foot + (short ? 0 : space.size.height * 0.1))
                .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.immediately)
        }
        .background { Theme.bottom.padding(.top, -lift).ignoresSafeArea() }
        .onChange(of: browser.typing) { _, on in if on, browser.current == tab.id { browser.typing = false; typing = true } }
        .alert("名前を変える", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("名前", text: Binding(get: { editing?.title ?? "" }, set: { editing?.title = $0 }))
            Button("やめる", role: .cancel) {}
            Button("変える") { if let e = editing, !e.title.isEmpty, let i = memory.marks.firstIndex(where: { $0.id == e.id }) { memory.marks[i].title = e.title } }
        }
    }
}
