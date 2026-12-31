import SwiftUI

/// Tapping again and again: the mark on the spot and the pad that starts, stops and paces it.
struct RapidField: View {
    var tab: Tab
    /// The pane it is in.
    var size: CGSize
    static let paces = [1, 3, 5, 10, 15, 20, 30, 40, 50]

    var body: some View {
        if let r = tab.rapid {
            ZStack(alignment: .topLeading) {
                Color.clear
                if let p = r.spot { Mark(r: r).position(p).allowsHitTesting(false).transition(.scale(scale: 2.2).combined(with: .opacity)) }
            }
            // Under a finger the mark is where the finger is, at once.
            .animation(.spring(duration: 0.35, bounce: 0.4), value: r.hold ? nil : r.spot)
            .animation(.spring(duration: 0.25), value: r.spot == nil)
            .allowsHitTesting(false)
            // Carried and shaped like every other panel, so that it never lies over what is to be tapped.
            Floater(name: "rapid", forms: [.wide: CGSize(width: 500, height: 138), .stack: CGSize(width: 268, height: 200), .small: CGSize(width: 172, height: 58)],
                    room: CGRect(x: 8, y: 8, width: max(80, size.width - 16), height: max(60, size.height - 24)), flat: size.flat, home: Phone.on ? .bottomTrailing : .bottom, first: Phone.on ? .small : size.width < 420 ? .stack : .wide) { Pad(tab: tab, r: r, form: $0) }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Two broken rings that turn as fast as the taps come, and sparks for each of them.
    private struct Mark: View {
        var r: Rapid
        private static let rings: [(Double, Double, [CGFloat])] = [(24, 1, [22, 15.7]), (31, -0.6, [9, 7.2])]
        @State private var struck: [(at: Date, seed: UInt64)] = []
        @Environment(\.accessibilityReduceMotion) private var still

        var body: some View {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !r.on && struck.isEmpty || still)) { time in
                Canvas { c, size in
                    let now = time.date, mid = CGPoint(x: size.width / 2, y: size.height / 2)
                    let turn = r.on || r.hold ? now.timeIntervalSinceReferenceDate * (0.6 + Double(r.rate) * 0.16) : 0
                    let last = struck.last.map { now.timeIntervalSince($0.at) } ?? 1, push = max(0, 1 - last / 0.12)
                    for (radius, way, dash) in Self.rings {
                        var g = c
                        g.translateBy(x: mid.x, y: mid.y)
                        g.rotate(by: .radians(turn * way))
                        g.addFilter(.shadow(color: Theme.aura(1), radius: 5 + 6 * push))
                        let rr = radius - 5 * push
                        g.stroke(Path(ellipseIn: CGRect(x: -rr, y: -rr, width: 2 * rr, height: 2 * rr)), with: .color(Theme.gold), style: StrokeStyle(lineWidth: 2.5, dash: dash))
                    }
                    let dot = 3 + 3 * push
                    c.fill(Path(ellipseIn: CGRect(x: mid.x - dot, y: mid.y - dot, width: dot * 2, height: dot * 2)), with: .color(Theme.light))
                    for s in struck {
                        let u = now.timeIntervalSince(s.at) / 0.45
                        guard (0..<1).contains(u) else { continue }
                        var dice = Dice(s.seed)
                        for _ in 0..<5 {
                            let a = dice.next() * 2 * .pi, far = 18 + (26 + dice.next() * 34) * (1 - (1 - u) * (1 - u)), long = 9 * (1 - u)
                            var p = Path()
                            p.move(to: CGPoint(x: mid.x + cos(a) * far, y: mid.y + sin(a) * far + 26 * u * u))
                            p.addLine(to: CGPoint(x: mid.x + cos(a) * (far + long), y: mid.y + sin(a) * (far + long) + 26 * u * u))
                            c.stroke(p, with: .color(Theme.light.opacity(1 - u)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        }
                    }
                }
            }
            .frame(width: 180, height: 180)
            .onChange(of: r.hits) {
                // A few at a time are enough for the eye.
                let now = Date.now
                struck.removeAll { now.timeIntervalSince($0.at) > 0.45 }
                if struck.count < 5 { struck.append((now, UInt64(r.hits))) }
            }
            .task(id: r.on) { if !r.on { try? await Task.sleep(for: .seconds(0.5)); struck = [] } }
        }
    }

    private struct Pad: View {
        var tab: Tab
        var r: Rapid
        var form: Form
        @Environment(\.reshape) private var reshape

        var body: some View {
            Group {
                switch form {
                case .small:
                    HStack(spacing: 2) {
                        // The number is the key that starts and stops as well.
                        Button { if r.at != nil, !r.hold, !r.aiming { tab.press(!r.on) } else { reshape.to(.wide) } } label: {
                            HStack(spacing: 7) { Image(systemName: r.on ? "stop.fill" : "bolt.fill").foregroundStyle(Theme.gold); count(17) }
                                .padding(.leading, 14).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel(r.on ? "連打を止める、\(r.hits)回" : "連打を始める、\(r.hits)回").accessibilityIdentifier("rapidgo")
                        leave
                    }
                    .padding(4)
                case .stack:
                    VStack(alignment: .leading, spacing: 10) {
                        HStack { VStack(alignment: .leading, spacing: 1) { words; count(20) }; Spacer(minLength: 2); less; leave }
                        HStack { go; Spacer(minLength: 2); while_ }
                        pace
                    }
                    .padding(14)
                default:
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) { words; count(20) }
                            Spacer(minLength: 4)
                            go
                            less
                            leave
                        }
                        HStack(spacing: 14) { pace; while_ }
                    }
                    .padding(14)
                }
            }
            .modifier(Bearer())
            .panel()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("rapid")
        }

        private var words: some View { Text(r.aiming ? "連打したい場所をタップ" : r.hold ? "画面を押している間だけ連打" : r.on ? "連打中" : "準備ができました").font(.subheadline.weight(.bold)).lineLimit(2).minimumScaleFactor(0.8) }
        private func count(_ s: CGFloat) -> some View {
            Text("\(r.hits)回").font(Theme.digits(s).monospacedDigit()).foregroundStyle(Theme.goldFill).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: Double(r.hits))).animation(.snappy(duration: 0.15), value: r.hits)
        }
        @ViewBuilder private var go: some View {
            if r.at != nil, !r.hold, !r.aiming {
                Button("場所を変える", systemImage: "scope") { tab.aim() }.labelStyle(.iconOnly).buttonStyle(Key())
                Button { tab.press(!r.on) } label: { Label(r.on ? "止める" : "始める", systemImage: r.on ? "stop.fill" : "bolt.fill") }
                    .buttonStyle(GoldButton()).accessibilityIdentifier("rapidgo")
            }
        }
        private var less: some View { Button("小さくする", systemImage: "arrow.down.right.and.arrow.up.left") { reshape.to(.small) }.labelStyle(.iconOnly).buttonStyle(Key()).accessibilityIdentifier("rapidless") }
        private var leave: some View { Button("連打をやめる", systemImage: "xmark") { withAnimation(.spring(duration: 0.3)) { tab.tapping(false) } }.labelStyle(.iconOnly).buttonStyle(Key()) }
        private var pace: some View {
            HStack(spacing: 10) {
                Text("毎秒\(r.rate)回").font(.footnote.weight(.heavy).monospacedDigit()).foregroundStyle(Theme.gold).frame(width: 70, alignment: .leading)
                Slider(value: Binding(get: { Double(RapidField.paces.firstIndex(of: r.rate) ?? 3) }, set: { tab.pace(RapidField.paces[Int($0.rounded())]) }), in: 0...Double(RapidField.paces.count - 1), step: 1)
                    .tint(Theme.gold).accessibilityLabel("連打の速さ").accessibilityValue("毎秒\(r.rate)回")
            }
        }
        private var while_: some View {
            Button { tab.hold(!r.hold) } label: {
                Text("押す間だけ").font(.footnote.weight(.bold)).foregroundStyle(r.hold ? Theme.gold : Theme.text).padding(.horizontal, 12).frame(height: 44)
            }
            .buttonStyle(Slab(lit: r.hold, corner: 10)).accessibilityAddTraits(r.hold ? .isSelected : [])
        }
    }
}
