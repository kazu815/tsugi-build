import SwiftUI

/// The bar on top: where you are, what was stopped, and everything else one tap away.
struct Bar: View {
    @Environment(Browser.self) private var browser
    @Binding var panel: BrowserView.Panel?
    @FocusState.Binding var typing: Bool
    @Binding var text: String
    @Binding var falling: BrowserView.Falling?
    var width: Double
    /// The tabs stand here and not in a column.
    var tabs: Bool
    @AppStorage(Wish.pip) private var pip = true
    private var wide: Bool { width > 620 }
    @AppStorage(Wish.roof) private var dynamic = true

    var body: some View {
        if Theme.skin == .liquid { GlassEffectContainer(spacing: 4) { row(gap: 8) } } else { row(gap: wide ? 6 : 2) }
    }

    private func row(gap: Double) -> some View {
        let tab = browser.tab
        return HStack(spacing: gap) {
            if typing { Spacer(minLength: 0) }
            if !typing, tabs { Strip(falling: $falling, room: width * (wide ? 0.5 : 0.42) - 14).transition(.move(edge: .leading).combined(with: .opacity)) }
            if !typing {
                Button("戻る", systemImage: "chevron.left") { tab?.back() }.disabled(tab?.mayBack != true)
                if wide || tab?.mayForward == true {
                    Button("進む", systemImage: "chevron.right") { tab?.forward() }.disabled(tab?.mayForward != true)
                }
            }
            slab(tab).frame(maxWidth: typing ? 760 : .infinity)
            if typing {
                Button("やめる") { typing = false; browser.typing = false }.font(.body).buttonStyle(.plain).foregroundStyle(Theme.light).padding(.horizontal, 8)
                Spacer(minLength: 0)
            } else {
                if let p = tab?.playing, p.big {
                    if pip, p.can, wide || p.small {
                        let small = tab?.shrinking ?? p.small
                        Button(small ? "小窓から戻す" : "小窓にする", systemImage: small ? "pip.exit" : "pip.enter") { tab?.shrink() }
                            .buttonStyle(Key()).accessibilityIdentifier("pip")
                            .modifier(Still())
                            .transition(.opacity.animation(.easeOut(duration: 0.25)))
                    }
                    Button { toggle(.video) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: p.small ? "pip.fill" : "play.rectangle.fill")
                            if p.rate != 1 { Text(speed(p.rate)).font(.footnote.weight(.heavy).monospacedDigit()) }
                        }
                        .padding(.horizontal, 8)
                    }
                    .buttonStyle(Key(lit: true))
                    .accessibilityLabel("動画の操作")
                    // Its place is there at once and it only fades in. Growing while the bar made room,
                    // it stood in the wrong place and ran together with its neighbour.
                    .modifier(Still())
                    .transition(.opacity.animation(.easeOut(duration: 0.25)))
                }
                Button { panel = nil; browser.overview = true } label: {
                    ZStack {
                        Cut(corner: 6).stroke(lineWidth: 1.8).frame(width: 23, height: 23)
                        Text("\(browser.shown.count)").font(.system(size: 12, weight: .heavy)).monospacedDigit().contentTransition(.numericText())
                    }
                }
                .accessibilityLabel("タブ一覧、\(browser.shown.count)個")
                .accessibilityIdentifier("tabs")
                Button("メニュー", systemImage: "square.grid.2x2.fill") { toggle(.menu) }.buttonStyle(Key(lit: panel == .menu)).accessibilityIdentifier("menu")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(Key())
        .padding(.horizontal, wide ? 14 : 6)
        .padding(.vertical, 7)
        .animation(.spring(duration: 0.38, bounce: 0.18), value: typing)
        .background {
            if dynamic {
                // The page's own colour lies behind it, painted with the page. Over a bright and a dark
                // one at once the words need something of their own.
                if browser.parted { Rectangle().fill(browser.above == .light ? Color.white : .black).opacity(0.4).ignoresSafeArea(edges: .top).allowsHitTesting(false) }
                // Touches stop at the bar.
                Color.clear.contentShape(.rect).onTapGesture {}.accessibilityHidden(true)
            } else { Ledge(secret: browser.secret).ignoresSafeArea(edges: .top) }
        }
        .overlay(alignment: .bottom) { LoadingCrack(progress: tab?.progress ?? 0, active: tab?.loading == true).offset(y: 3) }
    }

    private struct Still: ViewModifier {
        func body(content: Content) -> some View { if Theme.skin == .liquid { content.glassEffectTransition(.identity) } else { content } }
    }

    private func toggle(_ p: BrowserView.Panel) { withAnimation(.spring(duration: 0.35, bounce: 0.2)) { panel = panel == p ? nil : p } }

    private func slab(_ tab: Tab?) -> some View {
        HStack(spacing: 4) {
            if !typing {
                Button { toggle(.shield) } label: { Guard(tab: tab) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("shield")
            } else {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.gold).padding(.leading, 14)
            }
            ZStack {
                TextField("検索またはアドレス", text: $text)
                    .focused($typing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .onSubmit { browser.enter(text); typing = false }
                    .foregroundStyle(Theme.text)
                    .tint(Theme.gold)
                    .opacity(typing ? 1 : 0)
                    .accessibilityIdentifier("address")
                if !typing {
                    HStack(spacing: 6) {
                        if tab?.vpn == true { Image(systemName: Vpn.shared.stand == .down ? "exclamationmark.shield.fill" : "lock.shield.fill").font(.caption).foregroundStyle(Vpn.shared.stand == .down ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(Theme.goldFill)).accessibilityLabel(Vpn.shared.stand == .down ? "VPNが切れています" : "VPN") }
                        if tab?.empty == false, tab?.secure == false { Image(systemName: "lock.open.fill").font(.caption).foregroundStyle(Theme.warning).accessibilityLabel("暗号化されていない接続") }
                        Text(tab?.empty != false ? "検索またはアドレス" : tab!.host)
                            .font(.system(.body, weight: .semibold))
                            .foregroundStyle(tab?.empty != false ? Theme.quiet : Theme.text)
                            .lineLimit(1)
                            .contentTransition(.opacity)
                    }
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .contentShape(.rect)
                    .onTapGesture { begin(tab) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("place")
                }
            }
            if typing {
                if !text.isEmpty { Button("消す", systemImage: "xmark.circle.fill") { text = "" }.buttonStyle(.plain).foregroundStyle(Theme.quiet).padding(.trailing, 12) }
                Button("QRコードを読む", systemImage: "qrcode.viewfinder") { typing = false; browser.typing = false; browser.scanning = true }.font(.system(size: 16, weight: .semibold)).buttonStyle(.plain).foregroundStyle(Theme.gold).frame(width: 42, height: 42).contentShape(.rect).accessibilityIdentifier("qr")
            } else if tab?.empty == false {
                Button(tab?.loading == true ? "止める" : "読み込み直す", systemImage: tab?.loading == true ? "xmark" : "arrow.clockwise") {
                    if tab?.loading == true { tab?.web?.stopLoading() } else { tab?.reload() }
                }
                .font(.system(size: 15, weight: .semibold)).buttonStyle(.plain).foregroundStyle(Theme.quiet)
                .frame(width: 40, height: 42).contentShape(.rect)
                .contentTransition(.symbolEffect(.replace))
            }
        }
        .frame(height: 42)
        .modifier(Slot(typing: typing))
        // A sweep along the slab goes to the next tab.
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            guard !typing, abs(g.translation.width) > 60, abs(g.translation.width) > abs(g.translation.height) * 2 else { return }
            withAnimation(.spring(duration: 0.35)) { browser.step(g.translation.width < 0 ? 1 : -1) }
        })
    }

    private func begin(_ tab: Tab?) {
        text = tab?.url?.absoluteString.removingPercentEncoding ?? ""
        panel = nil
        browser.typing = true
        typing = true
        Task { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) }
    }
}

/// Behind the bar. The glass look has none: its keys float over the picture.
private struct Ledge: View {
    var secret: Bool
    var body: some View {
        if Theme.skin == .liquid { Color(hex: 0x3A1E66).opacity(secret ? 0.35 : 0) } else {
            LinearGradient(colors: !secret ? Theme.bar : Theme.skin == .lumen ? [Color(hex: 0xE9E2F7), Color(hex: 0xE9E2F7)] : [Color(hex: 0x241A33), Color(hex: 0x120D1A)], startPoint: .top, endPoint: .bottom)
        }
    }
}

struct Slot: ViewModifier {
    var typing: Bool
    @Environment(\.crowned) private var crowned
    func body(content: Content) -> some View {
        if Theme.skin == .liquid { content.glassEffect(crowned && !typing ? .clear.interactive() : .regular.interactive(), in: .capsule) } else {
            content
                .background { Cut(corner: 12).fill(crowned ? Color.primary.opacity(typing ? 0.12 : 0.07) : Theme.well) }
                .overlay { Cut(corner: 12).stroke(typing ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.edge.opacity(crowned ? 0.28 : 0.5)), lineWidth: 1) }
                .shadow(color: Theme.aura(typing ? 0.45 : 0), radius: 12)
        }
    }
}

func speed(_ r: Double) -> String { "×" + r.formatted(.number.precision(.fractionLength(0...2))) }

/// The shield with the number of things stopped here.
private struct Guard: View {
    var tab: Tab?
    var body: some View {
        let n = tab?.stopped ?? 0, off = tab.map { !$0.empty && $0.level == .off } ?? false
        HStack(spacing: 4) {
            Image(systemName: off ? "shield.slash" : "shield.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(off ? AnyShapeStyle(Theme.quiet) : AnyShapeStyle(Theme.goldFill))
                .shadow(color: Theme.aura(n > 0 ? 0.8 : 0), radius: 6)
                .symbolEffect(.bounce, value: n)
                .background { Sparks(count: n) }
            if n > 0 {
                Text("\(n)").font(.footnote.weight(.heavy)).monospacedDigit().foregroundStyle(Theme.light)
                    .contentTransition(.numericText(value: Double(n)))
            }
        }
        .padding(.horizontal, 12)
        .frame(minWidth: 44, minHeight: 42)
        .contentShape(.rect)
        .animation(.spring(duration: 0.3), value: n)
        .accessibilityElement()
        .accessibilityLabel(off ? "広告の遮断はオフ" : "このページで\(n)個止めました")
        .accessibilityAddTraits(.isButton)
    }
}

/// Bookmarks and pages seen before that fit what is typed.
struct Suggestions: View {
    @Environment(Browser.self) private var browser
    var text: String
    var chosen: () -> Void

    var body: some View {
        let found = Memory.shared.suggestions(text), plain = text.trimmingCharacters(in: .whitespaces)
        if !found.isEmpty || !plain.isEmpty || UIPasteboard.general.hasURLs { list(found, plain) }
    }

    private func list(_ found: [(title: String, url: URL, marked: Bool)], _ plain: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !plain.isEmpty {
                row("magnifyingglass", plain, Browser.address(plain) == nil ? "\(Wish.search.name)で検索" : "このアドレスを開く") { browser.enter(plain); chosen() }
            }
            ForEach(found, id: \.url) { s in
                row(s.marked ? "star.fill" : "clock", s.title.isEmpty ? s.url.host() ?? "" : s.title, s.url.absoluteString.removingPercentEncoding ?? "") {
                    browser.typing = false
                    browser.tab?.load(s.url)
                    chosen()
                }
            }
            if let words = UIPasteboard.general.hasURLs ? "コピーしたリンクを開く" : nil, plain.isEmpty {
                row("doc.on.clipboard", words, "") { if let u = UIPasteboard.general.url { browser.typing = false; browser.tab?.load(u) }; chosen() }
            }
        }
        .padding(8)
        .frame(maxWidth: 720)
        .panel()
        .padding(.horizontal, 14)
        .animation(.spring(duration: 0.3), value: found.count)
    }

    private func row(_ icon: String, _ title: String, _ under: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Theme.gold).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(Theme.text).lineLimit(1)
                    if !under.isEmpty { Text(under).font(.caption).foregroundStyle(Theme.quiet).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
