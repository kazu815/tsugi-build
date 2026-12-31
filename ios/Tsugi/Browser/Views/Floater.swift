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
    var close: (() -> Void)?
    @ViewBuilder var content: (Form) -> C

    @State private var seat: Seat?
    @State private var measured: [Form: CGSize] = [:]
    @State private var moved = CGSize.zero
    @State private var drawn: CGSize?
    @State private var from = CGSize.zero

    var body: some View {
        let s = seat ?? Seat.load(name, flat, among: Array(forms.keys)) ?? Seat(form: flat ? .wide : .stack)
        let size = measured[s.form] ?? forms[s.form] ?? CGSize(width: 360, height: 400)
        // A window that has become smaller takes the panel along.
        let k = max(0.5, min(s.scale, room.width / size.width))
        let whole = CGSize(width: size.width * k, height: min(room.height, size.height * k))
        let at = spot(s, whole)
        // What is seen, what is measured and what takes the touches is one and the same frame.
        Snug(width: s.form == .dial ? nil : min(forms[s.form]?.width ?? 360, room.width / k), high: room.height / k) { content(s.form) }
            .onGeometryChange(for: CGSize.self, of: \.size) { if $0.width > 1, $0.height > 1 { measured[s.form] = $0 } }
            .overlay(alignment: .top) { handle(s, whole, at) }
            .overlay(alignment: .topTrailing) { if let close { shut(close).padding(s.form == .dial ? 0 : 6) } }
            .overlay(alignment: .bottomTrailing) { corner(s, whole, at) }
            .scaleEffect(k)
            .position(at)
            .environment(\.carry, Carry(move: { move($0, whole, s) }, done: { settle($0, whole, s) }))
            .overlay {
                if let d = drawn {
                    Cut(corner: 20).stroke(Theme.gold.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
                        .frame(width: d.width, height: d.height)
                        .position(x: at.x - whole.width / 2 + d.width / 2, y: at.y - whole.height / 2 + d.height / 2)
                        .allowsHitTesting(false)
                }
            }
            .animation(.spring(duration: 0.32, bounce: 0.16), value: s.form)
            .onChange(of: flat) { seat = nil; measured = [:] }
    }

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
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { seat = Seat(form: flat ? .wide : .stack) }
            })
            .hoverEffect(.highlight)
            .accessibilityLabel("ウィンドウを動かす")
            .accessibilityIdentifier("carry")
    }

    private func shut(_ f: @escaping () -> Void) -> some View {
        Button("閉じる", systemImage: "xmark", action: f).labelStyle(.iconOnly).font(.system(size: 11, weight: .black)).foregroundStyle(Theme.quiet)
            .frame(width: 34, height: 34).contentShape(.rect).buttonStyle(.plain).accessibilityIdentifier("shut")
    }

    private func corner(_ s: Seat, _ whole: CGSize, _ at: CGPoint) -> some View {
        Corner().stroke(Theme.gold.opacity(0.8), style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).frame(width: 13, height: 13)
            .padding(9).frame(width: 40, height: 40, alignment: .bottomTrailing).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { g in
                if drawn == nil { from = whole; pin(s, whole, at) }
                let want = CGSize(width: max(110, from.width + g.translation.width), height: max(110, from.height + g.translation.height))
                drawn = want
                let all = forms.merging(measured) { $1 }, new = Seat.nearest(want, all, in: room.size), old = seat ?? s
                guard new.form != old.form || abs(new.scale - old.scale) > 0.004 else { return }
                if new.form != old.form { Buzz.tick() }
                // The upper left corner stays where it is.
                let size = all[new.form] ?? whole, w = size.width * new.scale, h = min(room.height, size.height * new.scale)
                let corner = CGPoint(x: anchor.x, y: anchor.y), c = Seat.fit(CGPoint(x: corner.x + w / 2, y: corner.y + h / 2), CGSize(width: w, height: h), in: room)
                seat = Seat(form: new.form, scale: new.scale, x: (c.x - room.minX) / max(1, room.width), y: (c.y - room.minY) / max(1, room.height))
            }.onEnded { _ in
                withAnimation(.easeOut(duration: 0.15)) { drawn = nil }
                seat?.save(name, flat)
            })
            .hoverEffect(.highlight)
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

private struct Corner: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        return p
    }
}

/// For parts of a panel that move it when they're pulled, like the middle of the speed ring.
struct Carry { var move: (CGSize) -> Void = { _ in }; var done: (CGSize) -> Void = { _ in } }
extension EnvironmentValues { @Entry var carry = Carry() }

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
