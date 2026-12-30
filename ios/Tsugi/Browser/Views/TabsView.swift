import SwiftUI

/// All tabs as plates of stone. A closed one breaks.
struct TabsView: View {
    @Environment(Browser.self) private var browser
    @Binding var falling: BrowserView.Falling?
    @State private var shown = false
    @State private var frames: [UUID: CGRect] = [:]

    var body: some View {
        GeometryReader { space in stones(space.size.flat) }
        .background { Backdrop(walled: true).ignoresSafeArea() }
        .task {
            shown = true
            await browser.tab?.snap()
        }
    }

    private func stones(_ flat: Bool) -> some View {
        VStack(spacing: 0) {
            header
            if browser.shown.isEmpty {
                Spacer()
                VStack(spacing: 18) {
                    Image(systemName: "eyeglasses").font(.system(size: 54)).foregroundStyle(Theme.goldFill)
                    Text("プライベートタブは、履歴もCookieも残しません。").foregroundStyle(Theme.quiet)
                    Button("プライベートタブを開く") { browser.open(nil, secret: true); browser.overview = false }.buttonStyle(GoldButton())
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: flat ? 250 : 220, maximum: 380), spacing: 20)], spacing: 24) {
                        ForEach(Array(browser.shown.enumerated()), id: \.element.id) { i, t in card(t, i, flat) }
                    }
                    .padding(22)
                    .animation(.spring(duration: 0.45, bounce: 0.22), value: browser.shown.map(\.id))
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ForEach([false, true], id: \.self) { s in
                Button { withAnimation(.spring(duration: 0.35)) { browser.secret = s } } label: {
                    Label(s ? "プライベート" : "タブ", systemImage: s ? "eyeglasses" : "square.on.square").labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                        .foregroundStyle(browser.secret == s ? Theme.gold : Theme.quiet)
                        .padding(.horizontal, 14).frame(height: 44)
                }
                .buttonStyle(Slab(lit: browser.secret == s, corner: 11))
            }
            Spacer()
            Button("閉じたタブを戻す", systemImage: "arrow.uturn.backward") { browser.reopen(); browser.overview = false }.disabled(browser.closed.isEmpty)
            Button("新しいタブ", systemImage: "plus") { browser.open(nil); browser.overview = false }.accessibilityIdentifier("newtab")
            Button("完了") { finish() }.buttonStyle(GoldButton()).labelStyle(.titleOnly)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(Key())
        .padding(.horizontal, 20).padding(.vertical, 10)
    }

    private func finish() {
        if browser.tab?.secret != browser.secret {
            if let t = browser.shown.last { browser.show(t) } else if let t = browser.tab { browser.secret = t.secret }
        }
        browser.overview = false
    }

    private func card(_ t: Tab, _ i: Int, _ flat: Bool) -> some View {
        Button { browser.show(t); browser.overview = false } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    SiteIcon(tab: t, size: 18)
                    if browser.band(t.id) != nil { Image(systemName: "rectangle.split.2x1.fill").font(.caption2).foregroundStyle(Theme.gold).accessibilityLabel("分割") }
                    if let f = browser.shelf.folder(browser.shelf.place[t.id]) { Label(f.name, systemImage: "folder.fill").font(.caption2.weight(.bold)).foregroundStyle(Theme.gold).lineLimit(1).fixedSize() }
                    if t.pinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Theme.gold).accessibilityLabel("固定") }
                    Text(t.title.isEmpty ? (t.empty ? "新しいタブ" : t.host) : t.title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 34)
                }
                .padding(.leading, 14).frame(height: 40)
                Color.clear.aspectRatio(flat ? 1.42 : 1.18, contentMode: .fit)
                    .overlay(alignment: .top) {
                        if let p = t.picture { Image(uiImage: p).resizable().scaledToFill() } else {
                            ZStack {
                                Theme.skin == .liquid ? Color.clear : Theme.bottom
                                if let url = t.url { Tile(title: "", url: url, size: 64) } else { Emblem(size: 70) }
                            }
                        }
                    }
                    .clipped()
            }
            .clipShape(Cut(corner: 18))
            .modifier(Lit(on: t.id == browser.current))
        }
        .buttonStyle(Slab(lit: t.id == browser.current, corner: 18))
        .overlay(alignment: .topTrailing) {
            Button(t.pinned ? "固定を外す" : "閉じる", systemImage: t.pinned ? "pin.slash" : "xmark") { if t.pinned { withAnimation(.spring) { browser.pin(t, false) } } else { smash(t) } }
                .labelStyle(.iconOnly).font(.system(size: 13, weight: .black)).foregroundStyle(Theme.light)
                .frame(width: 44, height: 40).contentShape(.rect)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames[t.id] = $0 }
        .contextMenu {
            TabMenu(tab: t, close: { smash(t) })
        }
        .draggable(t.id.uuidString)
        .dropDestination(for: String.self) { ids, _ in
            if let id = ids.first.flatMap(UUID.init) { withAnimation(.spring) { browser.move(id, before: t.id) } }
            return true
        }
        .scrollTransition(.interactive, axis: .vertical) { v, phase in
            v.rotation3DEffect(.degrees(phase.value * -14), axis: (x: 1, y: 0, z: 0), perspective: 0.5).scaleEffect(1 - abs(phase.value) * 0.07)
        }
        .arrive(i, shown)
        .transition(.asymmetric(insertion: .scale.combined(with: .opacity), removal: .identity))
    }

    private func smash(_ t: Tab) {
        if let f = frames[t.id] { falling = .init(image: t.picture, frame: f) }
        browser.close(t)
    }
}

private struct Lit: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View { content.shadow(color: Theme.aura(on ? 0.55 : 0), radius: 16) }
}
