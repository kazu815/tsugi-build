import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// The pages on screen: one, or up to four beside and above each other.
struct PanesView: View {
    @Environment(Browser.self) private var browser
    /// Set while something stands beside the pages: the room they will have once it has moved.
    var room: Double?
    /// How far the bar reaches down, where the pages go on behind it.
    var roof = 0.0
    /// How much of the lower edge is covered.
    var foot = 0.0
    @Environment(\.sole) private var sole
    /// The bar has a ground of its own, and so has the head of each pane.
    var grounded = false
    var search: () -> Void
    /// While a line is being pulled only this changes; the pages get their new size at the end.
    @State private var pulled: Panes?
    @State private var line: Panes.Line?

    var body: some View {
        GeometryReader { space in
            let _ = browser.beat
            let _ = (Panes.foot = Theme.skin == .plain && Phone.on ? foot : 0)
            let size = space.size, aim = CGSize(width: room ?? size.width, height: size.height)
            if let kept = Phone.on ? browser.panes?.folded(size.width > size.height) : browser.panes {
                // In a window too small for all, the one in use has it to itself.
                let fits = !kept.split || kept.frames(in: aim).values.allSatisfy { $0.width >= 230 && $0.height >= 150 }
                let set = fits ? kept : browser.current.map { Panes($0) } ?? kept
                let still = set.frames(in: aim)
                let now = (pulled ?? shrunk(set)).frames(in: size)
                let shown = browser.tabs.filter { set.has($0.id) }
                ZStack(alignment: .topLeading) {
                    if roof > 0, set.split, Theme.skin != .plain { between(shown, now, size.width) }
                    ForEach(shown) { t in
                        let f = now[t.id] ?? still[t.id] ?? .zero, whole = still[t.id]?.size ?? f.size
                        let high = (still[t.id] ?? f).minY < 1
                        let next = high && roof > 0 ? shown.filter { $0.id != t.id && !$0.empty && (still[$0.id]?.minY ?? 9) < 1 } : []
                        Pane(tab: t, split: set.split, tight: room != nil || set.split && whole.width < aim.width - 2, size: whole, reach: reach(t.id, kept, size), pulled: line == .upright, roof: high ? roof : 0, crowned: !grounded,
                             left: next.first { (still[$0.id]?.minX ?? 0) < f.minX }?.roof?.color, right: next.first { (still[$0.id]?.minX ?? 0) > f.minX }?.roof?.color,
                             search: { browser.focus(t); search() })
                            .environment(\.foot, f.maxY >= size.height - 2 ? foot : 0)
                            .environment(\.sole, f.maxY >= size.height - 2 ? sole : 0)
                            .frame(width: f.width, height: f.height)
                            .offset(x: f.minX, y: f.minY)
                            .transition(.asymmetric(insertion: .scale(scale: 0.86).combined(with: .opacity), removal: .opacity))
                    }
                    if fits, browser.landing == nil, Theme.skin != .plain {
                        ForEach((pulled ?? kept).lines(in: size), id: \.line) { l in
                            Grip(line: l.line, frame: l.frame, held: line == l.line) { at, done in pull(l.line, at, done, size) } even: {
                                var p = kept; p.even(l.line)
                                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { browser.pull(p) }
                            }
                        }
                    }
                    Landing(l: browser.landing)
                    DropCatcher(browser: browser)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .coordinateSpace(.named("panes"))
                .animation(.spring(duration: 0.45, bounce: 0.18), value: set)
                .onChange(of: kept, initial: true) { if Phone.on { browser.fold(size.width > size.height) } }
            }
        }
        .background(Theme.skin == .plain ? Theme.stone : Theme.skin == .liquid ? Color.clear : Theme.skin == .lumen ? Theme.stone : .black)
        .ignoresSafeArea(edges: .bottom)
    }

    /// The narrow gap between two pages, above them: the colour in which they meet.
    private func between(_ shown: [Tab], _ now: [UUID: CGRect], _ width: Double) -> some View {
        let up = shown.filter { !$0.empty && (now[$0.id]?.minY ?? 9) < 1 }.sorted { (now[$0.id]?.minX ?? 0) < (now[$1.id]?.minX ?? 0) }
        return ZStack {
            if up.count == 2, let a = up[0].roof?.color, let b = up[1].roof?.color, let f = now[up[0].id], let g = now[up[1].id] {
                Color(a.mixed(b, 0.5)).frame(width: max(0, g.minX - f.maxX) + 2, height: roof + Pane.head).position(x: (f.maxX + g.minX) / 2, y: (Pane.head - roof) / 2)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Before the finger lets go the pages already make room.
    private func shrunk(_ p: Panes) -> Panes {
        guard let l = browser.landing, l.side != .middle else { return p }
        return l.after
    }

    /// How much taller than now a page can become while the line above or below it is pulled. So much more
    /// of it is there from the first moment on, and what the line uncovers isn't empty.
    private func reach(_ t: UUID, _ kept: Panes, _ size: CGSize) -> Double {
        guard case .level(let c)? = line, kept.columns.indices.contains(c), kept.columns[c].tabs.contains(t), let now = kept.frames(in: size)[t] else { return 0 }
        return [0, size.height].map { y in var p = kept; p.pull(.level(c), to: CGPoint(x: 0, y: y), in: size); return (p.frames(in: size)[t]?.height ?? 0) - now.height }.max().map { max(0, $0) } ?? 0
    }

    private func pull(_ l: Panes.Line, _ at: CGPoint, _ done: Bool, _ size: CGSize) {
        guard var p = pulled ?? browser.panes else { return }
        p.pull(l, to: at, in: size)
        if p != pulled, let old = pulled, p.part == 0.5 && old.part != 0.5 { Buzz.tick() }
        line = done ? nil : l
        if done { browser.pull(p); pulled = nil } else { pulled = p }
    }
}

/// Why one has to wait, in one small line. It takes no touch and goes when things go on.
private struct SlowLine: View {
    var slow: Tab.Slow
    var body: some View {
        VStack {
            HStack(spacing: 7) {
                Image(systemName: slow == .line ? "wifi.exclamationmark" : slow == .site ? "server.rack" : "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .bold))
                Text(slow.words).font(.caption.weight(.semibold))
            }
            .foregroundStyle(.white).padding(.horizontal, 13).padding(.vertical, 7)
            .background(.black.opacity(0.72), in: .capsule)
            .contentTransition(.opacity).animation(.easeOut(duration: 0.25), value: slow)
            .padding(.top, 10)
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("slow")
    }
}

private struct Pane: View {
    @Environment(Browser.self) private var browser
    var tab: Tab
    @Environment(\.foot) private var foot
    @Environment(\.sole) private var sole
    var split: Bool
    /// The column of tabs takes some of the width.
    var tight: Bool
    var size: CGSize
    var reach = 0.0
    var pulled = false
    var roof: Double
    /// The page's colour lies behind what stands above it.
    var crowned: Bool
    var left: UIColor?
    var right: UIColor?
    var search: () -> Void

    /// The plain look has nothing over the single pages.
    @MainActor static var head: Double { Theme.skin == .plain ? 0 : 34 }

    var body: some View {
        let on = browser.current == tab.id, lift = crowned ? roof + (split ? Self.head : 0) : 0
        VStack(spacing: 0) {
            if split, Theme.skin != .plain { head(on).zIndex(1) }
            ZStack {
                if tab.empty, Theme.skin == .plain { PlainStart(tab: tab) } else if tab.empty { StartPage(calm: split, search: search) } else {
                    PageHost(tab: tab, size: CGSize(width: size.width, height: max(0, size.height - (split ? Self.head : 0)) + lift), lift: lift, foot: foot, sole: sole, reach: reach, pulled: pulled, narrow: tight)
                        .padding(.top, -lift)
                    if lift > 0 {
                        VStack(spacing: 0) { Crown(roof: tab.roof, left: left, right: right, width: size.width, secret: tab.secret).frame(height: lift); Spacer(minLength: 0) }
                            .padding(.top, -lift).allowsHitTesting(false)
                    }
                    if let since = tab.waiting, tab.trouble == nil { Waiting(tab: tab, since: since).transition(.opacity) }
                    if let t = tab.trouble { Trouble(text: t) { tab.reload() } }
                }
                if tab.rapid != nil { RapidField(tab: tab, size: CGSize(width: size.width, height: max(0, size.height - foot - sole - (split ? Self.head : 0)))).ignoresSafeArea(edges: .bottom) }
                VStack {
                    Spacer()
                    if tab.wall { WallBanner(tab: tab) }
                    if tab.picking { PickBar(tab: tab) }
                    if Theme.skin != .plain { CodeKey(tab: tab) }
                }
                .padding(.bottom, foot + sole)
                if !tab.empty { HasteMark(tab: tab).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.bottom, foot + sole) }
                TurnLayer(tab: tab)
                if let slow = tab.slow, tab.trouble == nil { SlowLine(slow: slow).transition(.opacity) }
            }
            .environment(\.lift, lift)
            .clipShape(Raised(corner: 0, up: lift))
            .animation(.spring(duration: 0.38, bounce: 0.18), value: tab.empty)
            .animation(.easeOut(duration: 0.2), value: tab.waiting == nil)
        }
        .clipShape(Raised(corner: split && Theme.skin != .plain ? 14 : 0, up: roof))
        .overlay { if split, roof == 0, Theme.skin != .plain { Cut(corner: 14).stroke(Theme.edge.opacity(0.5), lineWidth: 1).allowsHitTesting(false) } }
        .simultaneousGesture(TapGesture().onEnded { browser.focus(tab) }, isEnabled: tab.empty)
        .onChange(of: split, initial: true) { tab.paned = split }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pane")
    }

    /// Names the page and is the handle to carry it by.
    private func head(_ on: Bool) -> some View {
        HStack(spacing: 0) {
            Button("戻る", systemImage: "chevron.left") { browser.focus(tab); tab.back() }.disabled(!tab.mayBack).buttonStyle(Step()).accessibilityIdentifier("paneback")
            Button("進む", systemImage: "chevron.right") { browser.focus(tab); tab.forward() }.disabled(!tab.mayForward).buttonStyle(Step()).accessibilityIdentifier("paneforward")
            HStack(spacing: 8) {
                if size.width > 460 { CrackLine(seed: 5).stroke(on ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.edge), lineWidth: 2).frame(width: 22, height: 7) }
                Text(tab.title.isEmpty ? (tab.empty ? "新しいタブ" : tab.host) : tab.title).font(.caption.weight(on ? .bold : .medium)).foregroundStyle(on ? Theme.text : Theme.quiet).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 6).frame(maxHeight: .infinity).contentShape(.rect)
            .onTapGesture { browser.focus(tab) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { browser.heads[tab.id] = $0 }
            .onDisappear { browser.heads[tab.id] = nil }
            .accessibilityIdentifier("panehead")
            Speaker(tab: tab)
            if size.width > 330 { Button("入れ替える", systemImage: "arrow.left.arrow.right") { browser.swap(tab) } }
            Button("大きくする", systemImage: "arrow.up.left.and.arrow.down.right") { browser.alone(tab) }
            Button("分割から外す", systemImage: "xmark") { browser.leave(tab) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(Small())
        .frame(height: Self.head)
        .background { if crowned, !tab.empty { Color.clear } else { Head(on: on) } }
        .environment(\.colorScheme, crowned && !tab.empty ? tab.roof?.bright == true ? .light : tab.roof == nil ? Look.shared.scheme : .dark : Look.shared.scheme)
    }

    /// A tap silences the page; held, it brings out a slider, and the finger may go on along it.
    private struct Speaker: View {
        var tab: Tab
        @State private var from: Double?
        @State private var leaving: Task<Void, Never>?
        var body: some View {
            Image(systemName: tab.hushed ? "speaker.slash.fill" : tab.loud < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(tab.tuning ? Theme.gold : Theme.light)
                .frame(width: 36).frame(maxHeight: .infinity).contentShape(.rect)
                .opacity(tab.hushed || tab.noisy ? 1 : 0.35)
                .onTapGesture { if tab.hushed, tab.loud == 0 { Task { await tab.level(1) } } else { tab.hush(!tab.hushed) } }
                .gesture(LongPressGesture(minimumDuration: 0.35).sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global)).onChanged { g in
                    guard case .second(true, let d) = g else { return }
                    if from == nil { from = tab.loud; open() }
                    if let d, let from, tab.tuning, abs(d.translation.width) > 6 { tune(from + d.translation.width / 180) }
                }.onEnded { _ in from = nil; later() })
                .popover(isPresented: Binding { tab.tuning } set: { tab.tuning = $0 }, arrowEdge: .top) {
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.fill").foregroundStyle(Theme.quiet)
                        Slider(value: Binding { tab.loud } set: { tune($0) }, in: 0...1) { on in if on { leaving?.cancel() } else { later() } }.tint(Theme.gold).frame(width: 200)
                        Text("\(Int((tab.loud * 100).rounded()))").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Theme.text).frame(width: 36, alignment: .trailing)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .presentationCompactAdaptation(.popover)
                    .accessibilityIdentifier("loud")
                }
                .accessibilityElement()
                .accessibilityLabel(tab.hushed ? "音を戻す" : "音を消す")
                .accessibilityHint("長押しで音量を変えられます")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { tab.hush(!tab.hushed) }
                .accessibilityIdentifier("speaker")
        }
        private func open() {
            Buzz.hit(.medium)
            Task {
                if await tab.levels() { withAnimation(.spring(duration: 0.3)) { tab.tuning = true } } else {
                    Browser.shared.say(Notice(kind: .word, words: tab.playing == nil && !tab.sounds ? "動画や音が出ている時に使えます" : "このサイトの音量は変えられません。軽く押すと音を消せます"))
                }
            }
        }
        private func tune(_ x: Double) { Task { await tab.level(x) } }
        private func later() {
            leaving?.cancel()
            leaving = Task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { tab.tuning = false } }
        }
    }

    private struct Head: View {
        var on: Bool
        var body: some View {
            switch Theme.skin {
            case .obsidian: LinearGradient(colors: [Color(hex: on ? 0x262B37 : 0x171B24), Color(hex: 0x0F1218)], startPoint: .top, endPoint: .bottom)
            case .liquid: Rectangle().fill(.ultraThinMaterial)
            default: on ? Theme.stone : Theme.strip
            }
        }
    }

    /// Back and forward. The row is low; what takes the finger goes on below it.
    private struct Step: ButtonStyle {
        @Environment(\.isEnabled) private var able
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(size: 14, weight: .bold)).foregroundStyle(configuration.isPressed ? Theme.gold : Theme.light)
                .opacity(able ? 1 : 0.28)
                .frame(width: 44).frame(maxHeight: .infinity).contentShape(Rectangle().inset(by: -5)).scaleEffect(configuration.isPressed ? 0.85 : 1)
        }
    }

    private struct Small: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(size: 12, weight: .bold)).foregroundStyle(configuration.isPressed ? Theme.gold : Theme.light)
                .frame(width: 36).frame(maxHeight: .infinity).contentShape(.rect).scaleEffect(configuration.isPressed ? 0.85 : 1)
        }
    }
}

/// The line between two pages. Pulled it glows; two taps put it back in the middle.
private struct Grip: View {
    var line: Panes.Line
    var frame: CGRect
    var held: Bool
    var move: (CGPoint, Bool) -> Void
    var even: () -> Void

    var body: some View {
        let up = line == .upright, long = up ? frame.height : frame.width
        ZStack {
            Color.clear
            CrackLine(seed: up ? 21 : 9).stroke(Theme.goldFill, style: StrokeStyle(lineWidth: held ? 3 : 2, lineJoin: .miter))
                .frame(width: held ? long : min(long * 0.3, 110), height: 9)
                .rotationEffect(.degrees(up ? 90 : 0))
                .shadow(color: Theme.aura(held ? 1 : 0.5), radius: held ? 12 : 5)
                .animation(.spring(duration: 0.35, bounce: 0.3), value: held)
        }
        // Wider for the finger than for the eye.
        .frame(width: up ? 30 : frame.width, height: up ? frame.height : 30)
        .contentShape(.rect)
        .position(x: frame.midX, y: frame.midY)
        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("panes")).onChanged { move($0.location, false) }.onEnded { move($0.location, true) })
        .simultaneousGesture(TapGesture(count: 2).onEnded(even))
        .hoverEffect(.highlight)
        .accessibilityLabel("画面の割合")
        .accessibilityIdentifier("grip")
    }
}

/// Shows where the page would stand. It is always there and only seen while something is carried:
/// SwiftUI kept a mark that was taken away for good on the screen now and then, over the new page.
private struct Landing: View {
    var l: Panes.Landing?
    var body: some View {
        let f = l?.frame ?? .zero
        #if targetEnvironment(simulator)
        let _ = (Bench.mark = l != nil)
        #endif
        ZStack {
            if let l, Theme.skin == .plain { even(l.side).transition(.identity) } else if let l { TimelineView(.animation) { time in glow(l.side, 0.5 + 0.5 * sin(time.date.timeIntervalSinceReferenceDate * 4.5)) }.transition(.identity) }
        }
        .frame(width: max(0, f.width - 8), height: max(0, f.height - 8))
        .position(x: f.midX, y: f.midY)
        .opacity(l == nil ? 0 : 1)
        .allowsHitTesting(false)
        // Gone at once, without a way of going that could be left half done.
        .transaction { if l == nil { $0.animation = nil; $0.disablesAnimations = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(l == nil)
        .accessibilityIdentifier(l == nil ? "" : "landing")
    }
    private func even(_ side: Panes.Side) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.text.opacity(0.2))
            RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.text, lineWidth: 3)
            Text(side == .middle ? "入れ替える" : "ここに並べる").font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, 20).padding(.vertical, 10).background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel) }
        }
    }
    private func glow(_ side: Panes.Side, _ warm: Double) -> some View {
        ZStack {
            Cut(corner: 16).fill(Theme.gold.opacity(0.14 + 0.12 * warm))
            Cut(corner: 16).stroke(Theme.goldFill, lineWidth: 2)
            VStack(spacing: 10) {
                Image(systemName: icon(side)).font(.system(size: 38, weight: .semibold))
                Text(side == .middle ? "入れ替える" : "ここに並べる").font(.headline)
            }
            .foregroundStyle(Theme.goldFill)
        }
        .shadow(color: Theme.aura(0.8), radius: 12 + 14 * warm)
    }
    private func icon(_ side: Panes.Side) -> String {
        switch side { case .left: "rectangle.lefthalf.filled"; case .right: "rectangle.righthalf.filled"; case .top: "rectangle.tophalf.filled"; case .bottom: "rectangle.bottomhalf.filled"; case .middle: "arrow.triangle.swap" }
    }
}

/// Lies over the pages and lets every touch through. Only while iOS carries a link
/// does it catch the drop, because a page would take it for itself.
private struct DropCatcher: UIViewRepresentable {
    var browser: Browser

    final class Net: UIView, UIDropInteractionDelegate {
        weak var browser: Browser?
        override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { Grab.shared.net = self } }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard browser?.carrying == true else { return false }
            switch event?.type {
            case .touches, .motion, .remoteControl, .presses, .scroll, .hover, .transform: return false
            default: return bounds.contains(point)
            }
        }
        func dropInteraction(_ i: UIDropInteraction, canHandle session: UIDropSession) -> Bool { browser?.carrying == true && session.localDragSession != nil }
        func dropInteraction(_ i: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
            browser?.hover(session.location(in: self), in: bounds.size)
            return UIDropProposal(operation: browser?.landing == nil ? .cancel : .move)
        }
        func dropInteraction(_ i: UIDropInteraction, sessionDidExit session: UIDropSession) { withAnimation(.spring(duration: 0.3)) { browser?.landing = nil } }
        func dropInteraction(_ i: UIDropInteraction, performDrop session: UIDropSession) { browser?.land() }
        func dropInteraction(_ i: UIDropInteraction, sessionDidEnd session: UIDropSession) { browser?.letGo() }
    }

    func makeUIView(context: Context) -> Net {
        let v = Net()
        v.browser = browser
        v.addInteraction(UIDropInteraction(delegate: v))
        return v
    }
    func updateUIView(_ v: Net, context: Context) {}
}

/// Holds the tab's own web view. The page has the size it will have in the end, so that a site is
/// told only once; while the pane around it moves, the picture of it is scaled along.
struct PageHost: UIViewRepresentable {
    @Environment(Browser.self) private var browser
    var tab: Tab
    var size: CGSize
    var lift = 0.0
    var foot = 0.0
    var sole = 0.0
    /// So much more of the page is kept ready below.
    var reach = 0.0
    /// The line beside it is being pulled: the page never becomes smaller than it was, it is covered.
    var pulled = false
    var narrow: Bool

    final class Stand: UIView {
        weak var web: WKWebView?
        weak var tab: Tab?
        var lift = 0.0, foot = 0.0, sole = 0.0, pulled = false
        override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); setNeedsLayout() }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let web, web.superview === self, web.bounds.width > 0 else { return }
            var s = bounds.width / web.bounds.width
            if pulled, let tab, tab.room.width > 0 { s = max(s, tab.room.width / web.bounds.width) }
            web.transform = abs(s - 1) < 0.002 ? .identity : CGAffineTransform(scaleX: s, y: s)
            web.center = CGPoint(x: web.frame.width / 2, y: web.frame.height / 2)
            // The page counts in the points of its own sheet.
            let k = tab?.grain ?? 1
            (web as? PageView)?.lie(under: lift * k, foot: ((Phone.on ? foot : lift > 0 ? safeAreaInsets.bottom : 0) + (tab?.reach ?? 0)) * k, sole: sole * k)
        }
    }

    /// Sees each finger come down and never takes it. Where it goes is of interest only while it taps.
    final class Spy: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var seen: ((CGPoint) -> Void)?
        var tapping: (() -> Bool)?
        /// Where it is now; nil once it is up or off the page.
        var at: ((CGPoint?) -> Void)?
        private var one: UITouch?

        private func tell() { if let one, let view { let p = one.location(in: view); at?(view.bounds.contains(p) ? p : nil) } }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if one != nil { return }
            if let t = touches.first, let view { seen?(t.location(in: view)) }
            if tapping?() == true { one = touches.first; tell() } else { state = .failed }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { tell() } }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { if let one, touches.contains(one) { state = .failed } }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { touchesEnded(touches, with: event) }
        override func reset() {
            super.reset()
            if one != nil { one = nil; at?(nil) }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeUIView(context: Context) -> Stand {
        let v = Stand()
        v.backgroundColor = UIColor(Theme.bottom)
        v.clipsToBounds = true
        let spy = Spy()
        spy.cancelsTouchesInView = false
        spy.delegate = spy
        spy.tapping = { [weak tab] in tab?.rapid?.hold == true }
        spy.at = { [weak tab] p in
            guard let tab, tab.rapid?.hold == true else { return }
            tab.rapid?.spot = p.flatMap { $0.y < tab.lift ? nil : CGPoint(x: $0.x, y: $0.y - tab.lift) }
        }
        spy.delaysTouchesBegan = false
        v.addGestureRecognizer(spy)
        tab.turner.pan(on: v)
        #if targetEnvironment(simulator)
        if !Probe.without("rest") { v.addGestureRecognizer(Rest(tab)) }
        if !Probe.without("twice") { v.addGestureRecognizer(Twice(tab)) }
        #else
        v.addGestureRecognizer(Rest(tab))
        v.addGestureRecognizer(Twice(tab))
        #endif
        v.tab = tab
        tab.stand = v
        return v
    }

    func updateUIView(_ v: Stand, context: Context) {
        // Read, so that a new view is taken up at once.
        _ = tab.made
        // An older place, still fading away while a newer one is on screen already.
        if let new = tab.stand, new !== v, new.window != nil { return }
        let web = tab.web ?? tab.wake()
        (v.gestureRecognizers?.first as? Spy)?.seen = { [weak tab, browser] p in
            guard let tab else { return }
            tab.touch = CGPoint(x: p.x, y: p.y - tab.lift)
            tab.landed(p)
            // A finger on the page: whatever was carried has long been let go.
            if browser.landing != nil { browser.letGo() }
            browser.focus(tab)
        }
        if web.superview !== v {
            v.subviews.forEach { $0.removeFromSuperview() }
            web.transform = .identity
            web.autoresizingMask = []
            // Seen for the first time in this place: no old picture to keep.
            if tab.url != nil, web.url == nil, size.width > 0 { tab.place(size, narrow: narrow) }
            v.web = web
            v.addSubview(web)
        }
        (v.lift, v.foot, v.sole, v.pulled) = (lift, foot, sole, pulled)
        tab.lift = lift
        let size = size, narrow = narrow, reach = reach
        Task {
            await tab.resize(size, narrow: narrow, reach: reach)
            v.setNeedsLayout()
        }
        v.setNeedsLayout()
    }
}
