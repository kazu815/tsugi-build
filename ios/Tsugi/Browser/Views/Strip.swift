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
        let tabs = browser.shown, pins = Double(tabs.filter(\.pinned).count), rest = Double(tabs.count) - pins
        let more = room > 420, inside = room - (more ? 92 : 44), gaps = Double(max(0, tabs.count - 1)) * 6
        let each = min(210, max(room > 300 ? 112 : 84, (inside - pins * 50 - gaps) / max(1, rest)))
        HStack(spacing: 4) {
            if more {
                Button("タブを左に並べる", systemImage: "sidebar.left") { withAnimation(.spring(duration: 0.38, bounce: 0.12)) { side = true } }
                    .accessibilityIdentifier("toside")
            }
            ScrollViewReader { way in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) { ForEach(tabs) { t in if t.pinned { pin(t).frame(width: 44) } else { chip(t, slim: each < 104).frame(width: each) } } }
                        .animation(.spring(duration: 0.35, bounce: 0.2), value: tabs.map(\.id))
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onChange(of: browser.current, initial: true) { withAnimation(.spring(duration: 0.3)) { way.scrollTo(browser.current, anchor: .center) } }
                .accessibilityIdentifier("strip")
            }
            .frame(width: min(inside, pins * 44 + rest * each + gaps))
            Button("新しいタブ", systemImage: "plus") { browser.open(nil) }.accessibilityIdentifier("plus")
        }
        .labelStyle(.iconOnly).buttonStyle(Key())
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: 42)
    }

    private func chip(_ t: Tab, slim: Bool) -> some View {
        let on = t.id == browser.current
        return HStack(spacing: 0) {
            Button { browser.show(t) } label: {
                HStack(spacing: 7) {
                    if t.playing?.playing == true { Image(systemName: "speaker.wave.2.fill").font(.caption2).foregroundStyle(Theme.gold) }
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
        .modifier(Handle(tab: t, close: { shut(t) }, frame: { frames[t.id] = $0 }))
    }

    /// A pinned tab: the site's picture and nothing else.
    private func pin(_ t: Tab) -> some View {
        let on = t.id == browser.current
        return Button { browser.show(t) } label: { SiteIcon(tab: t, size: 20).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect) }
            .buttonStyle(.plain)
            .frame(height: 34)
            .modifier(Chip(on: on))
            .modifier(Handle(tab: t, close: { shut(t) }, frame: { frames[t.id] = $0 }))
            .accessibilityLabel((t.title.isEmpty ? t.host : t.title) + "、固定")
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func shut(_ t: Tab) {
        if let f = frames[t.id] { falling = .init(image: nil, frame: f) }
        browser.close(t)
    }
}

struct Chip: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View {
        if Theme.skin == .liquid {
            // Only the open one is glass; a row of it would be too much.
            if on { content.glassEffect(.regular.interactive(), in: .capsule) } else { content.background { Capsule().fill(Color.primary.opacity(0.10)) } }
        } else {
            content
                .background { Cut(corner: 9).fill(on ? (Theme.skin == .lumen ? .white : Theme.stone) : Theme.stone.opacity(Theme.skin == .lumen ? 0.7 : 0.35)) }
                .overlay { Cut(corner: 9).stroke(on ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.edge.opacity(0.4)), lineWidth: 1) }
                .shadow(color: Theme.aura(on ? 0.35 : 0), radius: 8)
        }
    }
}
