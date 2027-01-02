import SwiftUI

/// Something carried over a tab or a folder. Going on past the middle it takes that place; held
/// still on a tab the two make a folder, and on a folder it goes in.
struct Shuffle: DropDelegate {
    let browser: Browser
    let node: Shelf.Node
    /// The row on top runs sideways, the lists go down.
    var flat: Bool
    var size: CGSize

    func validateDrop(info: DropInfo) -> Bool { browser.loaded != nil }
    func dropEntered(info: DropInfo) { browser.nesting(over: node, along(info)) }
    func dropUpdated(info: DropInfo) -> DropProposal? { browser.nesting(over: node, along(info)); return DropProposal(operation: .move) }
    func dropExited(info: DropInfo) { browser.nesting(off: node) }
    func performDrop(info: DropInfo) -> Bool { browser.nested(node); return true }
    private func along(_ i: DropInfo) -> Double { min(1, max(0, flat ? i.location.x / max(1, size.width) : i.location.y / max(1, size.height))) }
}

/// The empty places around the tabs: what comes from a folder is outside of it there.
struct Outside: ViewModifier {
    @Environment(Browser.self) private var browser
    var flat = false
    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .overlay(alignment: flat ? .trailing : .bottom) {
                if browser.outing {
                    Capsule().fill(Theme.goldFill).frame(width: flat ? 3 : nil, height: flat ? nil : 3).padding(flat ? .vertical : .horizontal, 8)
                        .shadow(color: Theme.aura(0.8), radius: 6).allowsHitTesting(false).transition(.opacity)
                }
            }
            .onDrop(of: [.text], delegate: Net(browser: browser))
    }
    private struct Net: DropDelegate {
        let browser: Browser
        func validateDrop(info: DropInfo) -> Bool { browser.mayOut }
        func dropEntered(info: DropInfo) { Buzz.tick(); withAnimation(.easeOut(duration: 0.15)) { browser.outing = true } }
        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
        func dropExited(info: DropInfo) { withAnimation(.easeOut(duration: 0.15)) { browser.outing = false } }
        func performDrop(info: DropInfo) -> Bool { browser.out(); return true }
    }
}

/// Lifted with a long press a tab can be dropped beside the page or among the others; held still
/// it shows its menu.
struct Handle: ViewModifier {
    @Environment(Browser.self) private var browser
    var tab: Tab
    var flat = false
    var close: () -> Void
    var frame: (CGRect) -> Void
    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .contextMenu { TabMenu(tab: tab, close: close) }
            .onDrag { browser.carry(.tab(tab.id)); return NSItemProvider(object: tab.id.uuidString as NSString) }
            .modifier(Nest(node: .tabs(tab.pinned ? [tab.id] : browser.together(tab.id)), flat: flat))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame($0); browser.spots[tab.id] = $0 }
            .id(tab.id)
    }
}

/// Takes what is dropped, and shows beforehand that it would go in.
private struct Nest: ViewModifier {
    @Environment(Browser.self) private var browser
    var node: Shelf.Node
    var flat: Bool
    @State private var size = CGSize.zero
    func body(content: Content) -> some View {
        let here = browser.nest == node.id
        content
            .overlay {
                if here {
                    ZStack(alignment: .trailing) {
                        Cut(corner: 9).fill(Theme.gold.opacity(0.18))
                        Cut(corner: 9).stroke(Theme.goldFill, lineWidth: 2)
                        Image(systemName: "folder.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.goldFill).padding(.trailing, 9)
                    }
                    .allowsHitTesting(false).transition(.opacity)
                }
            }
            .scaleEffect(here ? 1.04 : 1)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onDrop(of: [.text], delegate: Shuffle(browser: browser, node: node, flat: flat, size: size))
    }
}

/// What a long press on a folder offers.
struct FolderMenu: View {
    @Environment(Browser.self) private var browser
    var folder: Folder
    var body: some View {
        Button("名前、アイコン、色を変える", systemImage: "pencil") { browser.naming = folder.id }
        Button(folder.pinned ? "固定を外す" : "上に固定", systemImage: folder.pinned ? "pin.slash" : "pin") { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { browser.pin(folder: folder.id, !folder.pinned) } }
        if folder.parent != nil { Button("外のフォルダへ出す", systemImage: "folder.badge.minus") { withAnimation(.spring(duration: 0.35)) { browser.lift(folder.id) } } }
        Button("フォルダだけ消す（タブは残す）", systemImage: "folder") { withAnimation(.spring(duration: 0.35)) { browser.undo(folder.id) } }
        Button("中のタブも閉じる", systemImage: "xmark", role: .destructive) { withAnimation(.spring(duration: 0.35)) { browser.clear(folder.id) } }
    }
}

private struct Haul: ViewModifier {
    @Environment(Browser.self) private var browser
    var folder: Folder
    var node: Shelf.Node
    var flat: Bool
    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .contextMenu { FolderMenu(folder: folder) }
            .onDrag { browser.carry(.folder(folder.id)); return NSItemProvider(object: folder.id.uuidString as NSString) }
            .modifier(Nest(node: node, flat: flat))
            .accessibilityIdentifier("folder")
    }
}

/// The picture of a folder: with the page in use in it, that site's picture stands on it.
struct FolderIcon: View {
    @Environment(Browser.self) private var browser
    var folder: Folder
    var tabs: [UUID] = []
    var open = false
    var size = 17.0

    static let tints: [Color] = [0xE8685C, 0xE9964A, 0x55B585, 0x4FA3E3, 0x9C82E6, 0xE27DB0].map { Color(hex: $0) }

    var body: some View {
        let mine = open ? nil : browser.tab.flatMap { tabs.contains($0.id) ? $0 : nil }
        let paint = folder.tint.flatMap { Self.tints.indices.contains($0) ? AnyShapeStyle(Self.tints[$0]) : nil } ?? AnyShapeStyle(Theme.goldFill)
        Group {
            switch (folder.icon?.prefix(2), folder.icon?.dropFirst(2)) {
            case ("e:", let e?): Text(String(e)).font(.system(size: size))
            case ("s:", let n?): Image(systemName: String(n)).font(.system(size: size, weight: .semibold)).foregroundStyle(paint)
            case ("t:", let id?):
                if let t = UUID(uuidString: String(id)).flatMap({ id in browser.tabs.first { $0.id == id } }) { SiteIcon(tab: t, size: size * 1.1) } else { plain(paint) }
            default: plain(paint)
            }
        }
        .overlay(alignment: .bottomTrailing) { if let mine, folder.icon?.hasPrefix("t:") != true { SiteIcon(tab: mine, size: size * 0.72).offset(x: size * 0.3, y: size * 0.24) } }
        .frame(width: size * 1.4)
        .accessibilityHidden(true)
    }
    private func plain(_ p: AnyShapeStyle) -> some View { Image(systemName: open ? "folder" : "folder.fill").font(.system(size: size, weight: .semibold)).foregroundStyle(p) }
}

/// A folder where there is no room for what is in it: pressed, it shows that beside it.
struct FolderKey: View {
    @Environment(Browser.self) private var browser
    var folder: Folder
    var node: Shelf.Node
    /// In the row on top. In the narrow column only the picture is left.
    var flat: Bool
    var words = true
    var shut: (Tab) -> Void
    @State private var out = false

    var body: some View {
        let on = browser.current.map(node.tabs.contains) == true
        Button { out = true } label: {
            HStack(spacing: 6) {
                FolderIcon(folder: folder, tabs: node.tabs, size: flat ? 15 : 19)
                if words {
                    Text(folder.name).font(.footnote.weight(on ? .bold : .medium)).foregroundStyle(on ? Theme.text : Theme.quiet).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(node.tabs.count)").font(.caption2.weight(.heavy).monospacedDigit()).foregroundStyle(Theme.quiet)
                }
            }
            .padding(.horizontal, words ? 9 : 0)
            .frame(maxWidth: .infinity, minHeight: flat ? 34 : 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(height: flat ? 34 : nil)
        .modifier(Chip(on: on))
        .modifier(Haul(folder: folder, node: node, flat: flat))
        .accessibilityLabel("フォルダ、\(folder.name)、\(node.tabs.count)個")
        .accessibilityAddTraits(on ? .isSelected : [])
        .popover(isPresented: $out, attachmentAnchor: .rect(.bounds), arrowEdge: flat ? .top : .leading) {
            Inside(folder: folder.id, done: { out = false }, shut: shut).environment(browser)
        }
    }

    private struct Inside: View {
        @Environment(Browser.self) private var browser
        var folder: UUID
        var done: () -> Void
        var shut: (Tab) -> Void
        var body: some View {
            let nodes = browser.nodes(in: folder)
            VStack(spacing: 8) {
                HStack {
                    Text(browser.shelf.folder(folder)?.name ?? "").font(.headline).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer()
                    if let f = browser.shelf.folder(folder) { Menu("フォルダの操作", systemImage: "ellipsis.circle") { FolderMenu(folder: f) }.labelStyle(.iconOnly).foregroundStyle(Theme.gold).frame(width: 40, height: 36) }
                }
                .padding(.leading, 6)
                if nodes.isEmpty { Text("まだ何も入っていません。タブを引っぱって、ここに重ねてください。").font(.footnote).foregroundStyle(Theme.quiet).padding(.vertical, 10) }
                ScrollView { TabLines(nodes: nodes, pick: { browser.show($0); done() }, shut: { browser.close($0) }) }
                    .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            }
            .padding(12)
            .frame(width: 300)
            .frame(maxHeight: min(560, 120 + Double(Shelf.lines(nodes).reduce(0) { $0 + (($1.node.tabs.count > 1 && !$1.folded) ? $1.node.tabs.count : 1) }) * 48))
            .presentationBackground(Theme.skin == .liquid ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Theme.panel))
            .presentationCompactAdaptation(.popover)
            .onChange(of: browser.shelf.folder(folder) == nil) { done() }
            .onChange(of: browser.naming) { if browser.naming != nil { done() } }
        }
    }
}

/// Tabs and folders one below the other, each folder's own a step to the right.
struct TabLines: View {
    @Environment(Browser.self) private var browser
    var nodes: [Shelf.Node]
    var pick: (Tab) -> Void
    var shut: (Tab) -> Void
    var frame: (Tab, CGRect) -> Void = { _, _ in }

    var body: some View {
        let lines = Shelf.lines(nodes)
        VStack(spacing: 6) {
            ForEach(lines) { l in
                Group {
                    if case .folder(let f, _) = l.node { folder(f, l.node) } else {
                        // Those that share a screen stand closer, on one line of gold.
                        let r = browser.those(l.node.tabs)
                        VStack(spacing: 2) { ForEach(r) { row($0) } }
                            .overlay(alignment: .leading) { if r.count > 1 { Capsule().fill(Theme.goldFill).frame(width: 2.5).padding(.vertical, 8).offset(x: -5.5).allowsHitTesting(false) } }
                    }
                }
                .padding(.leading, Double(l.depth) * 14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(duration: 0.32, bounce: 0.15), value: lines.map(\.id))
    }

    private func folder(_ f: Folder, _ n: Shelf.Node) -> some View {
        let here = !f.open && browser.current.map(n.tabs.contains) == true
        return Button { withAnimation(.spring(duration: 0.32, bounce: 0.15)) { browser.turn(f.id) } } label: {
            HStack(spacing: 9) {
                FolderIcon(folder: f, tabs: n.tabs, open: f.open)
                Text(f.name).font(.footnote.weight(.bold)).foregroundStyle(Theme.text).lineLimit(1)
                Spacer(minLength: 0)
                if !f.open { Text("\(n.tabs.count)").font(.caption2.weight(.heavy).monospacedDigit()).foregroundStyle(Theme.quiet) }
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .black)).foregroundStyle(Theme.quiet).rotationEffect(.degrees(f.open ? 90 : 0))
            }
            .padding(.leading, 9).padding(.trailing, 13).frame(height: 40).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background { if here { Color.clear.modifier(Chip(on: true)) } }
        .modifier(Haul(folder: f, node: n, flat: false))
        .accessibilityLabel("フォルダ、\(f.name)、\(n.tabs.count)個")
        .accessibilityValue(f.open ? "開いています" : "閉じています")
    }

    private func row(_ t: Tab) -> some View {
        let lit = t.id == browser.current
        return HStack(spacing: 0) {
            Button { pick(t) } label: {
                HStack(spacing: 10) {
                    SiteIcon(tab: t, size: 20)
                    Text(t.title.isEmpty ? (t.empty ? "新しいタブ" : t.host) : t.title).font(.footnote.weight(lit ? .bold : .medium)).foregroundStyle(lit ? Theme.text : Theme.quiet).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(lit ? .isSelected : [])
            Button("閉じる", systemImage: "xmark") { shut(t) }
                .labelStyle(.iconOnly).font(.system(size: 11, weight: .black)).foregroundStyle(lit ? Theme.light : Theme.quiet)
                .frame(width: 36).frame(maxHeight: .infinity).contentShape(.rect).buttonStyle(.plain)
        }
        .frame(height: 42)
        .modifier(Chip(on: lit))
        .modifier(Handle(tab: t, close: { shut(t) }, frame: { frame(t, $0) }))
    }
}

/// A folder's card: its name, its picture, its colour.
struct FolderCard: View {
    @Environment(Browser.self) private var browser
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    @State private var name = ""
    @State private var emoji = ""
    private static let signs = ["folder.fill", "star.fill", "heart.fill", "bookmark.fill", "gamecontroller.fill", "play.rectangle.fill", "music.note", "book.fill", "graduationcap.fill", "cart.fill",
                                "photo.fill", "paintbrush.fill", "hammer.fill", "newspaper.fill", "airplane", "house.fill", "briefcase.fill", "message.fill", "bolt.fill", "flame.fill"]

    var body: some View {
        if let f = browser.shelf.folder(id) {
            let tabs = browser.tabs.filter { browser.shelf.holds(id, browser.shelf.place[$0.id]) }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        FolderIcon(folder: f, size: 34).frame(width: 60, height: 60)
                        TextField("名前", text: $name).font(.title3.weight(.semibold)).foregroundStyle(Theme.text).submitLabel(.done)
                            .onSubmit { browser.name(id, name) }.padding(.horizontal, 14).frame(height: 50).background { Cut(corner: 12).fill(Theme.well) }
                            .accessibilityIdentifier("foldername")
                        Button("完了") { browser.name(id, name); dismiss() }.buttonStyle(GoldButton())
                    }
                    title("アイコン")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 10)], spacing: 10) {
                        ForEach(Self.signs, id: \.self) { n in
                            let v = n == "folder.fill" ? nil : "s:" + n
                            key(f.icon == v, n) { browser.dress(id, icon: v, tint: f.tint) } face: { FolderIcon(folder: Folder(name: "", icon: v, tint: f.tint), size: 20) }
                        }
                    }
                    if !tabs.isEmpty {
                        title("中のサイトのアイコン")
                        HStack(spacing: 10) { ForEach(tabs.prefix(8)) { t in key(f.icon == "t:" + t.id.uuidString, t.host) { browser.dress(id, icon: "t:" + t.id.uuidString, tint: f.tint) } face: { SiteIcon(tab: t, size: 24) } } }
                    }
                    HStack(spacing: 14) {
                        title("絵文字")
                        TextField("🎮", text: $emoji).font(.title2).multilineTextAlignment(.center).frame(width: 64, height: 46).background { Cut(corner: 12).fill(Theme.well) }
                            .onChange(of: emoji) {
                                guard let c = emoji.last else { return }
                                if emoji.count > 1 { emoji = String(c) }
                                if c.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }) { browser.dress(id, icon: "e:" + String(c), tint: f.tint) }
                            }
                    }
                    title("色")
                    HStack(spacing: 12) {
                        dot(f.tint == nil, AnyShapeStyle(Theme.goldFill), "テーマの色") { browser.dress(id, icon: f.icon, tint: nil) }
                        ForEach(Array(FolderIcon.tints.enumerated()), id: \.offset) { i, c in dot(f.tint == i, AnyShapeStyle(c), "色\(i + 1)") { browser.dress(id, icon: f.icon, tint: i) } }
                    }
                    Toggle("上に固定", isOn: Binding { f.pinned } set: { browser.pin(folder: id, $0) }).foregroundStyle(Theme.text).tint(Theme.gold)
                }
                .hushed()
                .padding(24)
            }
            .onAppear { name = f.name; if f.icon?.hasPrefix("e:") == true { emoji = String(f.icon!.dropFirst(2)) } }
            .onDisappear { browser.name(id, name) }
            .presentationBackground(Theme.skin == .liquid ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Theme.panel))
            .presentationDetents([.medium, .large])
        }
    }

    private func title(_ s: String) -> some View { Text(s).font(.subheadline.bold()).foregroundStyle(Theme.light) }
    private func key<V: View>(_ on: Bool, _ name: String, _ act: @escaping () -> Void, @ViewBuilder face: () -> V) -> some View {
        Button(action: act) { face().frame(width: 48, height: 44).contentShape(.rect) }.buttonStyle(.plain).modifier(Chip(on: on)).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func dot(_ on: Bool, _ c: AnyShapeStyle, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Circle().fill(c).frame(width: 30, height: 30).overlay { if on { Circle().stroke(Theme.text, lineWidth: 2).padding(-4) } }.frame(width: 44, height: 44) }
            .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Naming: ViewModifier {
    @Bindable var browser: Browser
    private struct One: Identifiable { var id: UUID }
    func body(content: Content) -> some View {
        content.sheet(item: Binding { browser.naming.map(One.init) } set: { browser.naming = $0?.id }) { FolderCard(id: $0.id).environment(browser) }
    }
}
