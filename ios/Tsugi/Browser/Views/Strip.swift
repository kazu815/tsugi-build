import SwiftUI

extension CGSize {
    /// Lying on its side and wide enough for things to stand beside each other.
    var flat: Bool { width > height * 1.1 && width >= 860 }
}

/// Sheets wide enough for two columns on an iPad held sideways.
struct Broad: PresentationSizing {
    var flat: Bool
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        flat ? ProposedViewSize(width: 920, height: 680) : ProposedViewSize(width: 600, height: 720)
    }
}

/// The open tabs, on the left of the bar and never more than half of it. The key for a new one
/// stands right behind the last.
struct Strip: View {
    @Environment(Browser.self) private var browser
    @Binding var falling: BrowserView.Falling?
    var room: Double
    @State private var frames: [UUID: CGRect] = [:]
    @AppStorage(Wish.side) private var side = false

    var body: some View {
        let _ = browser.beat
        let held = browser.shown.filter(\.pinned), fronts = browser.fronts, nodes = browser.nodes, rows = nodes.compactMap { n -> [UUID]? in if case .tabs(let t) = n { t } else { nil } }
        let pins = Double(held.count + fronts.count), fold = room > 420 ? 112.0 : 58, folds = Double(nodes.count - rows.count) * fold
        let twos = Double(rows.filter { $0.count == 2 }.count), more = room > 420, inside = room - (more ? 92 : 44), gaps = Double(max(0, held.count + fronts.count + nodes.count - 1)) * 6
        // Three or four that belong together show only the sites' pictures.
        let many = rows.filter { $0.count > 2 }.reduce(0.0) { $0 + Joint.width($1.count, 0) }, rest = Double(rows.count(where: { $0.count == 1 })) + twos * 1.3
        let each = min(210, max(room > 300 ? 112 : 84, (inside - pins * 44 - many - folds - gaps) / max(1, rest)))
        HStack(spacing: 4) {
            if more {
                Button("タブを左に並べる", systemImage: "sidebar.left") { withAnimation(.spring(duration: 0.38, bounce: 0.12)) { side = true } }
                    .accessibilityIdentifier("toside")
            }
            ScrollViewReader { way in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(held) { pin($0).frame(width: 44) }
                        ForEach(fronts) { n in if case .folder(let f, _) = n { FolderKey(folder: f, node: n, flat: true, words: false, shut: { browser.close($0) }).frame(width: 44) } }
                        ForEach(nodes) { n in
                            if case .folder(let f, _) = n { FolderKey(folder: f, node: n, flat: true, words: fold > 60, shut: { browser.close($0) }).frame(width: fold) } else {
                                let r = browser.those(n.tabs)
                                if r.count > 1 {
                                    Joint(tabs: r, width: Joint.width(r.count, each * 1.3), shut: shut) { frames[$0.id] = $1 }
                                } else if let t = r.first { chip(t, slim: each < 104).frame(width: each) }
                            }
                        }
                    }
                        .animation(.spring(duration: 0.35, bounce: 0.2), value: held.map(\.id) + (fronts + nodes).flatMap { [$0.id] + $0.tabs })
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onChange(of: browser.current, initial: true) { withAnimation(.spring(duration: 0.3)) { way.scrollTo(browser.current.flatMap { browser.shelf.way(browser.shelf.place[$0]).first?.id } ?? browser.current, anchor: .center) } }
                .accessibilityIdentifier("strip")
            }
            .frame(width: min(inside, pins * 44 + many + folds + rest * each + gaps))
            Button("新しいタブ", systemImage: "plus") { browser.open(nil) }.contextMenu { NewMenu() }.accessibilityIdentifier("plus")
        }
        .labelStyle(.iconOnly).buttonStyle(Key())
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: 42)
        .modifier(Outside(flat: true))
    }

    private func chip(_ t: Tab, slim: Bool) -> some View {
        let on = t.id == browser.current
        return HStack(spacing: 0) {
            Button { browser.show(t) } label: {
                HStack(spacing: 7) {
                    if t.vpn { VpnMark(size: 11) }
                    if t.noisy { Image(systemName: "speaker.wave.2.fill").font(.caption2).foregroundStyle(Theme.gold) }
                    Text(t.title.isEmpty ? (t.empty ? "新しいタブ" : t.host) : t.title).font(.footnote.weight(on ? .bold : .medium)).foregroundStyle(on ? Theme.text : Theme.quiet).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, slim ? 9 : 12).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            if !slim || on { Button("閉じる", systemImage: "xmark") {
                shut(t)
            }
            .labelStyle(.iconOnly).font(.system(size: 11, weight: .black)).foregroundStyle(on ? Theme.light : Theme.quiet)
            .frame(width: slim ? 28 : 34).frame(maxHeight: .infinity).contentShape(.rect).buttonStyle(.plain) }
        }
        .frame(height: 34)
        .modifier(Chip(on: on))
        .modifier(Handle(tab: t, flat: true, close: { shut(t) }, frame: { frames[t.id] = $0 }))
    }

    /// A pinned tab: the site's picture and nothing else.
    private func pin(_ t: Tab) -> some View {
        let on = t.id == browser.current
        return Button { browser.show(t) } label: { SiteIcon(tab: t, size: 20).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect) }
            .buttonStyle(.plain)
            .frame(height: 34)
            .modifier(Chip(on: on))
            .modifier(Handle(tab: t, flat: true, close: { shut(t) }, frame: { frames[t.id] = $0 }))
            .accessibilityLabel((t.title.isEmpty ? t.host : t.title) + "、固定")
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func shut(_ t: Tab) {
        if let f = frames[t.id] { falling = .init(image: nil, frame: f) }
        browser.close(t)
    }
}

/// Tabs that share a screen: one plate, cut across between them.
struct Joint: View {
    @Environment(\.crowned) private var crowned
    @Environment(Browser.self) private var browser
    var tabs: [Tab]
    var width: Double
    var shut: (Tab) -> Void
    var frame: (Tab, CGRect) -> Void

    private static var lean: Double { Theme.skin == .comb ? 34 * tan(.pi / 6) : 12 }
    private static var slit: Double { Theme.skin == .liquid ? 2 : Theme.skin == .lumen ? 2 : 1.6 }
    /// Each at least as wide as a finger needs.
    static func width(_ n: Int, _ wish: Double) -> Double { max(Double(n) * (46 + lean) - Double(n - 1) * lean, n == 2 ? wish : 0) }

    var body: some View {
        let n = Double(tabs.count), each = (width + (n - 1) * (Self.lean - Self.slit)) / n, on = tabs.contains { $0.id == browser.current }
        let row = HStack(spacing: Self.slit - Self.lean) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { i, t in part(t, i, each, on).frame(width: each) }
        }
        Group {
            if Theme.skin == .liquid { row } else {
                // What shows through the cut is the plate below. On a page's colour the parts are clear,
                // and it is that colour that shows: the words would drown in the plate.
                row.background { Cut(corner: 9).fill(Theme.goldFill).opacity(crowned ? 0 : on ? 0.95 : 0.45) }
                    .clipShape(Cut(corner: 9))
                    .overlay { Cut(corner: 9).stroke(on ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.edge.opacity(0.4)), lineWidth: 1).allowsHitTesting(false) }
                    .shadow(color: Theme.aura(on ? 0.35 : 0), radius: 8)
            }
        }
        .frame(height: 34)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("joint")
    }

    private func part(_ t: Tab, _ i: Int, _ each: Double, _ on: Bool) -> some View {
        let mine = t.id == browser.current, first = i == 0, last = i == tabs.count - 1, words = tabs.count == 2 && each > 96
        let shape = Slant(first: first, last: last, lean: Self.lean, soft: Theme.skin == .liquid)
        return HStack(spacing: 0) {
            Button { browser.show(t) } label: {
                HStack(spacing: 6) {
                    ZStack(alignment: .bottomTrailing) {
                        SiteIcon(tab: t, size: 18)
                        if t.noisy { Image(systemName: "speaker.wave.2.fill").font(.system(size: 8, weight: .black)).foregroundStyle(Theme.gold).offset(x: 6, y: 3) }
                    }
                    if words {
                        Text(t.title.isEmpty ? (t.empty ? "新しいタブ" : t.host) : t.title).font(.footnote.weight(mine ? .bold : .medium)).foregroundStyle(mine ? Theme.text : Theme.quiet).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.leading, words ? (first ? 10 : Self.lean + 4) : 0).padding(.trailing, words && !(mine && last) ? Self.lean : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel((t.title.isEmpty ? t.empty ? "新しいタブ" : t.host : t.title) + "、分割")
            .accessibilityAddTraits(mine ? .isSelected : [])
            if mine, words {
                Button("閉じる", systemImage: "xmark") { shut(t) }
                    .labelStyle(.iconOnly).font(.system(size: 11, weight: .black)).foregroundStyle(Theme.light)
                    .frame(width: 26).frame(maxHeight: .infinity).contentShape(.rect).buttonStyle(.plain).padding(.trailing, last ? 2 : Self.lean - 2)
            }
        }
        .frame(height: 34)
        .modifier(Side(on: on, mine: mine, shape: shape))
        .modifier(Handle(tab: t, flat: true, close: { shut(t) }, frame: { frame(t, $0) }))
    }

    private struct Side: ViewModifier {
        var on: Bool, mine: Bool
        @Environment(\.crowned) private var crowned
        var shape: Slant
        func body(content: Content) -> some View {
            if Theme.skin == .liquid {
                // So near to each other, glass draws together like drops about to meet.
                if on { content.glassEffect(mine ? .regular.interactive().tint(Color.primary.opacity(0.10)) : .regular.interactive(), in: shape) } else { content.background { shape.fill(Color.primary.opacity(0.10)) } }
            } else {
                content.background { ZStack { if crowned { shape.fill(Color.primary.opacity(mine ? 0.18 : 0.08)) } else { shape.fill(Theme.strip); shape.fill(Theme.chip).opacity(mine ? 1 : 0.45) } } }
            }
        }
    }
}

/// A piece of such a plate: cut like "/" where another one follows.
struct Slant: Shape {
    var first: Bool, last: Bool
    var lean: Double
    var soft: Bool
    func path(in r: CGRect) -> Path {
        let p = [CGPoint(x: r.minX + (first ? 0 : lean), y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX - (last ? 0 : lean), y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
        var path = Path()
        guard soft else { path.addLines(p); path.closeSubpath(); return path }
        // Round outside, only a little where they meet.
        let round = [first ? r.height / 2 - 0.5 : 7, last ? r.height / 2 - 0.5 : 7, last ? r.height / 2 - 0.5 : 7, first ? r.height / 2 - 0.5 : 7]
        path.move(to: CGPoint(x: (p[0].x + p[1].x) / 2, y: r.minY))
        for i in [1, 2, 3, 0] { path.addArc(tangent1End: p[i], tangent2End: p[(i + 1) % 4], radius: round[i]) }
        path.closeSubpath()
        return path
    }
}

struct Chip: ViewModifier {
    var on: Bool
    @Environment(\.crowned) private var crowned
    func body(content: Content) -> some View {
        if Theme.skin == .liquid {
            // Only the open one is glass; a row of it would be too much.
            if on { content.glassEffect(.regular.interactive(), in: .capsule) } else { content.background { Capsule().fill(Color.primary.opacity(0.10)) } }
        } else {
            content
                .background { Cut(corner: 9).fill(crowned ? Color.primary.opacity(on ? 0.16 : 0.06) : on ? Theme.chip : Theme.stone.opacity(Theme.skin == .lumen ? 0.7 : 0.35)) }
                .overlay { Cut(corner: 9).stroke(on ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.edge.opacity(0.4)), lineWidth: 1) }
                .shadow(color: Theme.aura(on ? 0.35 : 0), radius: 8)
        }
    }
}
