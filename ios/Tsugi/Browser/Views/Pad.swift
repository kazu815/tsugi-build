import SwiftUI

/// A window over the page whose inside really becomes larger when it is pulled, unlike the panels,
/// which are drawn larger. Carried by its head; where it stood last is where it comes back.
struct Pad<C: View>: View {
    var name: String
    /// Where it may stand, and how the iPad is held.
    var room: CGRect
    var flat: Bool
    var least: CGSize
    /// Where it opens the first time.
    var first: CGRect
    /// How much of the room the keyboard covers.
    var lid = 0.0
    /// As large as it is drawn now, and as large as it is when no finger is on it.
    @ViewBuilder var content: (CGSize, CGSize) -> C

    @State private var at: CGRect?
    @State private var live: CGRect?
    private var key: String { "browser.pad.\(name).\(flat ? "flat" : "upright")" }

    var body: some View {
        let still = above(fit(at ?? kept ?? first)), now = live ?? still
        content(now.size, still.size)
            .frame(width: now.width, height: now.height)
            .overlay(alignment: .bottomTrailing) { corner(still) }
            .overlay(alignment: .top) {
                Capsule().fill(Theme.quiet.opacity(0.55)).frame(width: 40, height: 4.5).padding(.top, 5).frame(width: 130, height: 16, alignment: .top).contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { move(still, $0.translation) }.onEnded { move(still, $0.translation); settle() })
                    .accessibilityLabel("ウィンドウを動かす").accessibilityIdentifier(name + "carry")
            }
            .environment(\.carry, Carry(move: { move(still, $0) }, done: { move(still, $0); settle() }))
            .position(x: now.midX, y: now.midY)
            .onChange(of: flat) { (at, live) = (nil, nil) }
    }

    private func corner(_ still: CGRect) -> some View {
        Corner().stroke(Theme.light.opacity(live == nil ? 0.6 : 0.95), style: StrokeStyle(lineWidth: 5, lineCap: .round)).frame(width: 20, height: 20)
            .shadow(color: .black.opacity(0.35), radius: 3).padding(5).frame(width: 44, height: 44, alignment: .bottomTrailing).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { g in
                live = CGRect(x: still.minX, y: still.minY, width: min(room.maxX - still.minX, max(least.width, still.width + g.translation.width)), height: min(room.maxY - still.minY, max(least.height, still.height + g.translation.height)))
            }.onEnded { _ in settle() })
            .accessibilityLabel("ウィンドウの大きさ").accessibilityIdentifier(name + "resize")
    }

    private func move(_ still: CGRect, _ d: CGSize) { live = inside(still.offsetBy(dx: d.width, dy: d.height)) }
    private func settle() {
        guard let l = live else { return }
        (at, live) = (l, nil)
        let w = max(1, room.width), h = max(1, room.height)
        UserDefaults.standard.set([(l.minX - room.minX) / w, (l.minY - room.minY) / h, l.width / w, l.height / h].map { Double($0) }, forKey: key)
    }
    private var kept: CGRect? {
        guard let n = UserDefaults.standard.array(forKey: key) as? [Double], n.count == 4, n.allSatisfy({ $0.isFinite && (-0.1...1.1).contains($0) }) else { return nil }
        return CGRect(x: room.minX + n[0] * room.width, y: room.minY + n[1] * room.height, width: n[2] * room.width, height: n[3] * room.height)
    }
    /// The room may be another one than last time: an iPad's window can be made smaller.
    private func fit(_ r: CGRect) -> CGRect {
        inside(CGRect(x: r.minX, y: r.minY, width: min(room.width, max(min(least.width, room.width), r.width)), height: min(room.height, max(min(least.height, room.height), r.height))))
    }
    private func above(_ r: CGRect) -> CGRect {
        guard lid > 0, r.maxY > room.maxY - lid else { return r }
        let high = max(140, min(r.height, room.height - lid))
        return CGRect(x: r.minX, y: max(room.minY, room.maxY - lid - high), width: r.width, height: high)
    }
    private func inside(_ r: CGRect) -> CGRect { CGRect(x: max(room.minX, min(room.maxX - r.width, r.minX)), y: max(room.minY, min(room.maxY - r.height, r.minY)), width: r.width, height: r.height) }
}

/// The page of a link, looked at without leaving the one below.
struct HoverView: View {
    @Environment(Browser.self) private var browser
    var tab: Tab
    var room: CGRect
    var flat: Bool
    private static let head = 52.0

    var body: some View {
        let w = Phone.on ? room.width - 12 : min(room.width * 0.7, 820), h = room.height * (Phone.on ? 0.74 : 0.8)
        ZStack {
            Color.black.opacity(Theme.skin == .lumen ? 0.16 : 0.3).ignoresSafeArea().onTapGesture { browser.unfloat() }
                .accessibilityLabel("閉じる").accessibilityAddTraits(.isButton).accessibilityIdentifier("hoverout")
            Pad(name: "hover", room: room, flat: flat, least: CGSize(width: 280, height: 260), first: CGRect(x: room.midX - w / 2, y: room.midY - h / 2, width: w, height: h)) { now, end in
                VStack(spacing: 0) {
                    header(now.width).frame(height: Self.head)
                    ZStack {
                        PageHost(tab: tab, size: CGSize(width: end.width, height: max(0, end.height - Self.head)), narrow: end.width < 700)
                        if let since = tab.waiting, tab.trouble == nil { Waiting(tab: tab, since: since) }
                        if let t = tab.trouble { Trouble(text: t) { tab.reload() } }
                        TurnLayer(tab: tab)
                    }
                    .clipped()
                }
                .clipShape(Cut(corner: 22))
                .panel()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hover")
    }

    private func header(_ wide: Double) -> some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    if tab.vpn { VpnMark(size: 11) }
                    Text(tab.title.isEmpty ? tab.host : tab.title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                }
                Text(tab.host).font(.caption2).foregroundStyle(Theme.quiet).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16).frame(maxHeight: .infinity)
            .modifier(Bearer())
            if wide > 520 {
                Button("別タブで開く") { browser.settleHover() }.buttonStyle(StoneButton()).accessibilityIdentifier("hovertab")
                Button("ここで開く") { browser.here() }.buttonStyle(StoneButton()).accessibilityIdentifier("hoverhere")
            } else {
                Button("別タブで開く", systemImage: "plus.square.on.square") { browser.settleHover() }.accessibilityIdentifier("hovertab")
                Button("ここで開く", systemImage: "arrow.down.forward.square") { browser.here() }.accessibilityIdentifier("hoverhere")
            }
            Menu {
                if let to = tab.url {
                    Button("並べて開く", systemImage: "rectangle.split.2x1") { browser.unfloat(); browser.beside(to, secret: tab.secret, vpn: tab.vpn) }
                    Button("裏で開く", systemImage: "square.stack.3d.down.right") { browser.unfloat(); browser.open(to, secret: tab.secret, vpn: tab.vpn, behind: true) }
                    Button("プライベートタブで開く", systemImage: "eyeglasses") { browser.unfloat(); browser.open(to, secret: true) }
                    Button("リンクをコピー", systemImage: "doc.on.doc") { UIPasteboard.general.url = to }
                    ShareLink(item: to) { Label("共有", systemImage: "square.and.arrow.up") }
                    Button("ブックマークに追加", systemImage: "star") { if !Memory.shared.marked(to) { Memory.shared.mark(to, tab.title) } }
                }
            } label: { Image(systemName: "ellipsis.circle").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 42, height: 42).contentShape(.rect) }
                .accessibilityLabel("ほかの開き方").accessibilityIdentifier("hovermore")
            Button("閉じる", systemImage: "xmark") { browser.unfloat() }.accessibilityIdentifier("hovershut")
        }
        .labelStyle(.iconOnly).buttonStyle(Key()).padding(.trailing, 6).padding(.top, 4)
    }
}

/// What stands beside everything that comes through the VPN.
struct VpnMark: View {
    var size = 12.0
    var body: some View { Image(systemName: "lock.shield.fill").font(.system(size: size, weight: .bold)).foregroundStyle(Theme.goldFill).accessibilityLabel("VPN") }
}
