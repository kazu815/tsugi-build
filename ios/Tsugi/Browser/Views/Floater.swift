import SwiftUI

/// Carries a panel: by its upper border or any empty place, pulled larger at the lower corner.
struct Floater<C: View>: View {
    var name: String
    /// Every shape there is, with the size to go by until it has been measured.
    var forms: [Form: CGSize]
    /// Where it may stand.
    var room: CGRect
    var flat: Bool
    /// Where it opens the first time.
    var home: UnitPoint
    /// The shape it has at first, where that isn't the one for how the iPad is held.
    var first: Form? = nil
    /// Where and as large as it opens, and nothing else.
    var fixed = false
    var close: (() -> Void)?
    @ViewBuilder var content: (Form) -> C

    @State private var seat: Seat?
    @State private var measured: [Form: CGSize] = [:]
    @State private var moved = CGSize.zero
    @State private var drawn: CGSize?
    @State private var from = CGSize.zero

    var body: some View {
        let s = fixed ? start : seat ?? Seat.load(name, flat, among: Array(forms.keys)) ?? start
        let size = measured[s.form] ?? forms[s.form] ?? CGSize(width: 360, height: 400)
        // A window that has become smaller takes the panel along.
        let k = max(0.5, min(s.scale, room.width / size.width))
        let whole = CGSize(width: size.width * k, height: min(room.height, size.height * k))
        // Under the finger the plate is as large as it is drawn. What is on it is stretched along and
        // melts while no shape fits, and is sharp again near one that does.
        let now = drawn ?? whole, off = drawn == nil ? 0 : Seat.off(now, whole), melt = min(1, max(0, off - 0.03) * 4)
        let at = drawn == nil ? spot(s, whole) : CGPoint(x: anchor.x + now.width / 2, y: anchor.y + now.height / 2)
        Snug(width: s.form == .dial ? nil : min(forms[s.form]?.width ?? 360, room.width / k), high: room.height / k) { content(s.form) }
            .onGeometryChange(for: CGSize.self, of: \.size) { if $0.width > 1, $0.height > 1 { measured[s.form] = $0 } }
            .scaleEffect(x: k * now.width / max(1, whole.width), y: k * now.height / max(1, whole.height))
            .blur(radius: 13 * melt)
            .frame(width: now.width, height: now.height)
            .mask { if melt > 0 { Cut(corner: 26).frame(width: now.width, height: now.height) } else { Rectangle().padding(-300) } }
            .background { if melt > 0 { Color.clear.frame(width: now.width, height: now.height).panel().opacity(min(1, melt * 3)) } }
            .overlay(alignment: .top) { if !fixed { handle(s, whole, at) } }
            .overlay(alignment: .topTrailing) { if let close { shut(close).padding(s.form == .dial ? 0 : 6) } }
            .overlay(alignment: .bottomTrailing) { if !fixed { corner(s, whole, at) } }
            .position(at)
            .environment(\.carry, fixed ? Carry() : Carry(move: { move($0, whole, s) }, done: { settle($0, whole, s) }))
            .environment(\.reshape, Reshape { form in
                var new = s
                (new.form, new.scale) = (form, 1)
                withAnimation(.spring(duration: 0.38, bounce: 0.2)) { seat = new }
                new.save(name, flat)
                Buzz.hit(.light)
            })
            .animation(.spring(duration: 0.32, bounce: 0.16), value: drawn == nil ? s.form : nil)
            .onChange(of: flat) { seat = nil; measured = [:]; drawn = nil }
    }
    private var start: Seat { Seat(form: first ?? (flat ? .wide : .stack)) }

    private func spot(_ s: Seat, _ whole: CGSize) -> CGPoint {
        let c = CGPoint(x: room.minX + room.width * (s.x ?? home.x), y: room.minY + room.height * (s.y ?? home.y))
        let still = Seat.fit(c, whole, in: room)
        return moved == .zero ? still : Seat.fit(CGPoint(x: still.x + moved.width, y: still.y + moved.height), whole, in: room)
    }

    private func move(_ d: CGSize, _ whole: CGSize, _ s: Seat) { moved = d }

    private func settle(_ d: CGSize, _ whole: CGSize, _ s: Seat) {
        moved = d
        let c = Seat.fit(spot(s, whole), whole, in: room, near: 22)
        var new = s
        new.x = (c.x - room.minX) / max(1, room.width)
        new.y = (c.y - room.minY) / max(1, room.height)
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) { seat = new; moved = .zero }
        new.save(name, flat)
    }

    /// The upper border. Two taps put the panel back where it was at first.
    private func handle(_ s: Seat, _ whole: CGSize, _ at: CGPoint) -> some View {
        Capsule().fill(Theme.quiet.opacity(0.55)).frame(width: s.form == .dial ? 30 : 44, height: 4.5).padding(.top, s.form == .dial ? 0 : 7)
            .frame(width: s.form == .dial ? 90 : s.form == .small ? 130 : 180, height: s.form == .dial ? 20 : 26, alignment: .top)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { move($0.translation, whole, s) }.onEnded { settle($0.translation, whole, s) })
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                UserDefaults.standard.removeObject(forKey: Seat.key(name, flat))
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { seat = start }
            })
            .hoverEffect(.highlight)
            .accessibilityLabel("ウィンドウを動かす")
            .accessibilityIdentifier("carry")
    }

    private func shut(_ f: @escaping () -> Void) -> some View {
        Button("閉じる", systemImage: "xmark", action: f).labelStyle(.iconOnly).font(.system(size: 11, weight: .black)).foregroundStyle(Theme.quiet)
            .frame(width: 34, height: 34).contentShape(.rect).buttonStyle(.plain).accessibilityIdentifier("shut")
    }

    /// A thick round line along the corner, as on the widgets of the home screen.
    private func corner(_ s: Seat, _ whole: CGSize, _ at: CGPoint) -> some View {
        let held = drawn != nil
        return Corner().stroke(Theme.light.opacity(held ? 0.95 : 0.6), style: StrokeStyle(lineWidth: held ? 6 : 5, lineCap: .round)).frame(width: 22, height: 22)
            .shadow(color: .black.opacity(0.35), radius: 3)
            .padding(4).frame(width: 46, height: 46, alignment: .bottomTrailing).contentShape(.rect)
            .animation(.spring(duration: 0.25), value: held)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { g in
                if drawn == nil { from = whole; pin(s, whole, at) }
                let all = forms.merging(measured) { $1 }, ring = forms[.dial] != nil
                // The smallest and the largest that any shape can have; past that it gives a little.
                let ends = all.map { f, z in (z.width * Seat.range(f, ring).lowerBound, z.height * Seat.range(f, ring).lowerBound, z.width * Seat.range(f, ring).upperBound, z.height * Seat.range(f, ring).upperBound) }
                let low = (ends.map(\.0).min() ?? 110, ends.map(\.1).min() ?? 110), high = (min(room.maxX - anchor.x, ends.map(\.2).max() ?? 800), min(room.maxY - anchor.y, ends.map(\.3).max() ?? 800))
                let want = CGSize(width: Seat.soft(from.width + g.translation.width, low.0, max(low.0, high.0)), height: Seat.soft(from.height + g.translation.height, low.1, max(low.1, high.1)))
                let old = seat ?? s, new = Seat.nearest(want, all, in: room.size)
                drawn = want
                guard new.form != old.form || abs(new.scale - old.scale) > 0.004 else { return }
                if new.form != old.form { Buzz.hit(.light) }
                // The upper left corner stays where it is.
                let size = all[new.form] ?? whole, w = size.width * new.scale, h = min(room.height, size.height * new.scale)
                let c = Seat.fit(CGPoint(x: anchor.x + w / 2, y: anchor.y + h / 2), CGSize(width: w, height: h), in: room)
                seat = Seat(form: new.form, scale: new.scale, x: (c.x - room.minX) / max(1, room.width), y: (c.y - room.minY) / max(1, room.height))
            }.onEnded { _ in
                withAnimation(.spring(duration: 0.36, bounce: 0.24)) { drawn = nil }
                seat?.save(name, flat)
            })
            .hoverEffect(.highlight)
            .offset(x: s.form == .small || s.form == .dial ? 8 : 3, y: s.form == .small || s.form == .dial ? 8 : 3)
            .accessibilityLabel("ウィンドウの大きさ")
            .accessibilityIdentifier("resize")
    }
    @State private var anchor = CGPoint.zero
    private func pin(_ s: Seat, _ whole: CGSize, _ at: CGPoint) { anchor = CGPoint(x: at.x - whole.width / 2, y: at.y - whole.height / 2) }
}

/// As large as its content is, and no larger than there is room for.
private struct Snug: Layout {
    var width: Double?
    var high: Double
    private var offer: ProposedViewSize { ProposedViewSize(width: width.map { CGFloat($0) }, height: high) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews.first?.sizeThatFits(offer) ?? .zero
        return CGSize(width: width.map { CGFloat($0) } ?? s.width, height: min(s.height, CGFloat(high)))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: b.midX, y: b.midY), anchor: .center, proposal: ProposedViewSize(b.size))
    }
}

struct Corner: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        return p
    }
}

/// For parts of a panel that move it when they're pulled, like the middle of the speed ring.
struct Carry { var move: (CGSize) -> Void = { _ in }; var done: (CGSize) -> Void = { _ in } }
/// For a key in a panel that gives it another shape.
struct Reshape { var to: (Form) -> Void = { _ in }; init(_ f: @escaping (Form) -> Void = { _ in }) { to = f } }
extension EnvironmentValues { @Entry var carry = Carry(); @Entry var reshape = Reshape() }

/// Behind what is in a panel: every empty place is there to carry it by.
struct Bearer: ViewModifier {
    @Environment(\.carry) private var carry
    func body(content: Content) -> some View {
        content.background {
            Color.clear.contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { carry.move($0.translation) }.onEnded { carry.done($0.translation) })
        }
    }
}
