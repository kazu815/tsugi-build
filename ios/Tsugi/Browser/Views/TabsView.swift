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
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Phone.on ? 158 : flat ? 250 : 220, maximum: 380), spacing: Phone.on ? 14 : 20)], spacing: Phone.on ? 16 : 24) {
                        ForEach(Array(browser.shown.enumerated()), id: \.element.id) { i, t in card(t, i, flat) }
                    }
                    .padding(Phone.on ? 14 : 22)
                    .animation(.spring(duration: 0.45, bounce: 0.22), value: browser.shown.map(\.id))
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ForEach([false, true], id: \.self) { s in
                Button { withAnimation(.spring(duration: 0.35)) { browser.secret = s } } label: {
                    Label(s ? "プライベート" : "タブ", systemImage: s ? "eyeglasses" : "square.on.square").labelStyle(HeadLabel()).font(.subheadline.weight(.semibold))
                        .foregroundStyle(browser.secret == s ? Theme.gold : Theme.quiet)
                        .padding(.horizontal, Phone.on ? 11 : 14).frame(height: 44)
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
        .padding(.horizontal, Phone.on ? 12 : 20).padding(.vertical, 10)
    }
    /// On an iPhone the words would leave no room for the keys.
    private struct HeadLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View { HStack(spacing: 6) { configuration.icon; if !Phone.on { configuration.title } } }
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
        .modifier(Fling(able: !t.pinned) { browser.close(t) })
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

/// Pushed off to one side a card is closed. It follows the finger, leans a little and fades; let go
/// too soon it comes back.
private struct Fling: ViewModifier {
    var able: Bool
    var gone: () -> Void
    @State private var x = 0.0
    @State private var wide = 260.0
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(x / wide * 7))
            .offset(x: x)
            .opacity(1 - min(0.75, abs(x) / wide * 0.75))
            .onGeometryChange(for: Double.self) { $0.size.width } action: { wide = max(60, $0) }
            .gesture(Sideways(able: able) { step in
                switch step {
                case .moved(let d): x = d
                case .ended(let d, let v):
                    if abs(d) > wide * 0.38 || abs(v) > 650 && v * d > 0 && abs(d) > 24 {
                        let way = d < 0 ? -1.0 : 1
                        Buzz.hit(.light)
                        withAnimation(.easeOut(duration: 0.18)) { x = way * wide * 1.5 } completion: { gone() }
                    } else { withAnimation(.spring(duration: 0.32, bounce: 0.28)) { x = 0 } }
                }
            })
    }
}

/// A pan that is only one when it sets off sideways: up and down the list moves.
private struct Sideways: UIGestureRecognizerRepresentable {
    enum Step { case moved(Double), ended(Double, Double) }
    var able: Bool
    var act: (Step) -> Void
    final class Judge: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            // A quick flick has no speed yet when it is asked about: then the way it went counts.
            var v = p.velocity(in: p.view)
            if abs(v.x) + abs(v.y) < 30 { v = p.translation(in: p.view) }
            return abs(v.x) > abs(v.y) * 1.3
        }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Judge { Judge() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        g.isEnabled = able
        return g
    }
    func updateUIGestureRecognizer(_ g: UIPanGestureRecognizer, context: Context) { g.isEnabled = able }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let d = Double(g.translation(in: g.view?.window).x)
        switch g.state {
        case .began, .changed: act(.moved(d))
        case .ended: act(.ended(d, Double(g.velocity(in: g.view?.window).x)))
        case .cancelled, .failed: act(.ended(0, 0))
        default: break
        }
    }
}

private struct Lit: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View { content.shadow(color: Theme.aura(on ? 0.55 : 0), radius: 16) }
}
