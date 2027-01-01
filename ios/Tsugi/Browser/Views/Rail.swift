import SwiftUI

/// A site's picture, or its letter where it has none.
struct SiteIcon: View {
    var tab: Tab
    var size: Double = 24
    var body: some View {
        Group {
            if let i = tab.icon { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().clipShape(.rect(cornerRadius: size * 0.2, style: .continuous)) } else if tab.empty {
                Image(systemName: tab.secret ? "eyeglasses" : "plus.square.dashed").font(.system(size: size * 0.72, weight: .semibold)).foregroundStyle(Theme.quiet)
            } else {
                Text(String(tab.host.first ?? "?").uppercased()).font(.system(size: size * 0.6, weight: .heavy)).foregroundStyle(Theme.gold)
                    .frame(width: size, height: size).background { Cut(corner: size * 0.25).fill(Theme.skin == .liquid ? Color.primary.opacity(0.14) : Theme.stone) }
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if tab.noisy {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: size * 0.34, weight: .bold)).foregroundStyle(Theme.ink).padding(2.5)
                    .background { Circle().fill(Theme.gold) }.offset(x: size * 0.22, y: size * 0.18)
            }
        }
        .overlay(alignment: .topTrailing) { if tab.vpn { VpnMark(size: size * 0.46).offset(x: size * 0.24, y: -size * 0.2) } }
        .accessibilityHidden(true)
    }
}

/// What a long press on the plus offers.
struct NewMenu: View {
    @Environment(Browser.self) private var browser
    var body: some View {
        Button("新しいタブ", systemImage: "plus") { browser.open(nil) }
        Button("新しいフォルダ", systemImage: "folder.badge.plus") { withAnimation(.spring(duration: 0.35)) { browser.folder() } }
        Button("プライベートタブ", systemImage: "eyeglasses") { browser.open(nil, secret: true) }
        if Vpn.shared.set { Button("VPNのタブ", systemImage: "lock.shield") { browser.veiled() } }
    }
}

/// What a long press on a tab offers, wherever the tab stands.
struct TabMenu: View {
    @Environment(Browser.self) private var browser
    var tab: Tab
    var close: () -> Void
    var body: some View {
        Button(tab.pinned ? "固定を外す" : "タブを固定", systemImage: tab.pinned ? "pin.slash" : "pin") { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { browser.pin(tab, !tab.pinned) } }
        if tab.id != browser.current { Button("いまの画面に並べる", systemImage: "rectangle.split.2x1") { browser.beside(tab); browser.overview = false } }
        if !tab.empty { Button(tab.hushed ? "音を戻す" : "音を消す", systemImage: tab.hushed ? "speaker.wave.2" : "speaker.slash") { tab.hush(!tab.hushed) } }
        if !tab.pinned {
            let shelf = browser.shelf, home = shelf.place[tab.id]
            Menu("フォルダに入れる", systemImage: "folder") {
                if shelf.depth(home) < Shelf.deepest { Button("新しいフォルダ", systemImage: "folder.badge.plus") { withAnimation(.spring(duration: 0.35)) { browser.wrap(tab) } } }
                ForEach(shelf.folders.filter { $0.secret == tab.secret && $0.id != home }) { f in
                    Button(shelf.way(f.id).map(\.name).joined(separator: " / "), systemImage: "folder") { withAnimation(.spring(duration: 0.35)) { browser.put(tab, in: f.id) } }
                }
            }
            if home != nil { Button("フォルダから出す", systemImage: "folder.badge.minus") { withAnimation(.spring(duration: 0.35)) { browser.put(tab, in: shelf.folder(home)?.parent) } } }
        }
        Button("閉じる", systemImage: "xmark", role: .destructive, action: close)
    }
}

/// The tabs in a column on the left. Shut, only the sites' pictures are left of it.
struct Rail: View {
    @Environment(Browser.self) private var browser
    @Binding var falling: BrowserView.Falling?
    var side: Side
    @AppStorage(Wish.sideOpen) private var open = true
    @AppStorage(Wish.side) private var on = false
    @State private var frames: [UUID: CGRect] = [:]

    var body: some View {
        let _ = browser.beat
        let wide = side.width > Side.slim, pins = browser.shown.filter(\.pinned)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(wide ? "タブの列を閉じる" : "タブの列を開く", systemImage: "sidebar.left") { withAnimation(.spring(duration: 0.38, bounce: 0.12)) { open.toggle() } }
                    .contextMenu { Button("タブを上に並べる", systemImage: "rectangle.topthird.inset.filled") { withAnimation(.spring(duration: 0.38)) { on = false } } }
                    .accessibilityIdentifier("railtoggle")
                if wide {
                    Spacer(minLength: 0)
                    Button("新しいフォルダ", systemImage: "folder.badge.plus") { withAnimation(.spring(duration: 0.35)) { browser.folder() } }.accessibilityIdentifier("newfolder")
                    Button("新しいタブ", systemImage: "plus") { browser.open(nil) }
                }
            }
            .padding(.horizontal, wide ? 8 : 0).padding(.vertical, 4)
            ScrollViewReader { way in
                ScrollView {
                    VStack(spacing: 6) {
                        let fronts = browser.fronts
                        if !pins.isEmpty || !fronts.isEmpty {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: wide ? 4 : 1), spacing: 6) { ForEach(pins) { small($0) } }
                            if wide { TabLines(nodes: fronts, pick: pick, shut: shut, frame: { frames[$0.id] = $1 }) } else { slim(fronts) }
                            Rectangle().fill(Theme.edge.opacity(0.5)).frame(height: 1).padding(.vertical, 3)
                        }
                        if wide { TabLines(nodes: browser.nodes, pick: pick, shut: shut, frame: { frames[$0.id] = $1 }) } else {
                            slim(browser.nodes)
                        }
                        if !wide {
                            Button("新しいタブ", systemImage: "plus") { browser.open(nil) }.contextMenu { NewMenu() }
                        }
                    }
                    .padding(.horizontal, 8).padding(.bottom, 20)
                    .animation(.spring(duration: 0.35, bounce: 0.2), value: browser.shown.map(\.id))
                }
                .scrollIndicators(.hidden)
                .modifier(Outside())
                .onChange(of: browser.current, initial: true) { withAnimation(.spring(duration: 0.3)) { way.scrollTo(browser.current) } }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(Key())
        .frame(width: side.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { browser.rail = $0 }
        .onDisappear { browser.rail = .zero }
        .modifier(Bed(over: side.over, secret: browser.secret))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rail")
    }

    private func name(_ t: Tab) -> String { t.title.isEmpty ? (t.empty ? "新しいタブ" : t.host) : t.title }

    private func small(_ t: Tab) -> some View {
        let lit = t.id == browser.current
        return Button { pick(t) } label: { SiteIcon(tab: t).frame(maxWidth: .infinity, minHeight: 44) }
            .buttonStyle(.plain)
            .modifier(Chip(on: lit))
            .modifier(held(t))
            .accessibilityLabel(name(t) + (t.pinned ? "、固定" : ""))
            .accessibilityAddTraits(lit ? .isSelected : [])
    }

    private func slim(_ nodes: [Shelf.Node]) -> some View {
        ForEach(nodes) { n in
            if case .folder(let f, _) = n { FolderKey(folder: f, node: n, flat: false, words: false, shut: { browser.close($0) }) } else {
                let r = browser.those(n.tabs)
                VStack(spacing: 2) { ForEach(r) { small($0) } }
                    .overlay(alignment: .leading) { if r.count > 1 { Capsule().fill(Theme.goldFill).frame(width: 2.5).padding(.vertical, 8).offset(x: -5.5).allowsHitTesting(false) } }
            }
        }
    }

    private func pick(_ t: Tab) {
        browser.show(t)
        // Lying over the page it has done its work.
        if side.over { withAnimation(.spring(duration: 0.38, bounce: 0.12)) { open = false } }
    }

    private func shut(_ t: Tab) {
        if let f = frames[t.id] { falling = .init(image: nil, frame: f) }
        browser.close(t)
    }

    private func held(_ t: Tab) -> Handle { Handle(tab: t, close: { shut(t) }, frame: { frames[t.id] = $0 }) }

    private struct Bed: ViewModifier {
        var over: Bool
        var secret: Bool
        @Environment(\.crowned) private var crowned
        func body(content: Content) -> some View {
            if Theme.skin == .liquid {
                if over, !crowned { content.environment(\.glazed, true).glassEffect(.regular, in: .rect(cornerRadius: 22)) } else { content }
            } else if crowned { content.shadow(color: .black.opacity(over ? 0.3 : 0), radius: 20) } else {
                content
                    .background { (secret ? Theme.skin == .lumen ? Color(hex: 0xE9E2F7) : Color(hex: 0x120D1A) : Theme.strip).ignoresSafeArea(edges: [.bottom, .leading]) }
                    .overlay(alignment: .trailing) { Rectangle().fill(Theme.edge.opacity(0.4)).frame(width: 1).ignoresSafeArea(edges: .bottom) }
                    .shadow(color: .black.opacity(over ? 0.45 : 0), radius: 24)
            }
        }
    }
}
