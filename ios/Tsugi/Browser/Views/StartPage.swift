import SwiftUI

/// A new tab: the time cut from gold, the search slab, the places one goes to.
struct StartPage: View {
    @Environment(Browser.self) private var browser
    @Environment(Model.self) private var model
    @Environment(\.lift) private var lift
    @Environment(\.foot) private var foot
    /// In a pane of its own the stone stands still.
    var calm = false
    var search: () -> Void
    @State private var wheel = Wheel()
    @State private var shown = false
    @State private var editing: Mark?
    /// Where the favourites are on the screen. Nothing is drawn anew when that changes.
    private final class Places { var all: [Mark.ID: CGRect] = [:] }
    @State private var places = Places()

    var body: some View {
        GeometryReader { space in
            let wide = space.size.width > 700, high = space.size.height
            ScrollView {
                if space.size.flat, space.size.width > 640 {
                    // The time on the left, where to go on the right. Neither side touches the line.
                    HStack(spacing: 30) {
                        VStack(spacing: high * 0.07) {
                            clock(min(118, space.size.width * 0.088, high * 0.2))
                            stats
                        }
                        .frame(maxWidth: .infinity)
                        CrackLine(seed: 11).stroke(Theme.skin == .obsidian ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.edge.opacity(0.7)), style: StrokeStyle(lineWidth: Theme.skin == .obsidian ? 2 : 1, lineJoin: .miter))
                            .shadow(color: Theme.skin == .obsidian ? Theme.ember : .clear, radius: 8)
                            .frame(width: high * 0.52, height: 12).rotationEffect(.degrees(90)).frame(width: 12, height: high * 0.52)
                            .opacity(shown ? 0.9 : 0).animation(.easeOut(duration: 0.7), value: shown)
                        VStack(spacing: 30) {
                            slab
                            marks(space.size.width * 0.5 - 102, true)
                            sets
                            preparing
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 24).padding(.vertical, 20)
                    .frame(minHeight: high)
                } else {
                    VStack(spacing: wide ? 34 : 26) {
                        clock(wide ? 96 : 62).padding(.top, wide ? max(30, high * 0.1) : 36)
                        slab
                        marks(space.size.width - 48, wide)
                        sets
                        stats
                        preparing
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40 + foot)
                    .frame(maxWidth: .infinity)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { Backdrop(wheel: calm ? nil : wheel, light: browser.secret ? 0.12 : 0.4, walled: true).padding(.top, -lift).ignoresSafeArea() }
        .overlay { if browser.secret { Color(hex: 0x3A1E66).opacity(0.22).ignoresSafeArea().allowsHitTesting(false) } }
        .onAppear { shown = true }
        .alert("名前を変える", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("名前", text: Binding(get: { editing?.title ?? "" }, set: { editing?.title = $0 }))
            Button("やめる", role: .cancel) {}
            Button("変える") { rename() }
        }
    }

    private func clock(_ height: Double) -> some View {
        TimelineView(.everyMinute) { line in Clock(date: line.date, height: height) }
            .onGeometryChange(for: CGRect.self) { g in
                // The cracks in the stone start at the clock.
                let f = g.frame(in: .global)
                return CGRect(x: f.midX - 150, y: f.midY - 150, width: 300, height: 300)
            } action: { wheel.place = $0 }
            .arrive(0, shown)
    }

    private func rename() {
        guard let e = editing, !e.title.isEmpty, let i = Memory.shared.marks.firstIndex(where: { $0.id == e.id }) else { return }
        Memory.shared.marks[i].title = e.title
    }

    private var slab: some View {
        Button(action: search) {
            HStack(spacing: 14) {
                Image(systemName: browser.secret ? "eyeglasses" : "magnifyingglass").font(.title3.weight(.bold)).foregroundStyle(Theme.gold)
                Text(browser.secret ? "履歴を残さずに検索" : "検索またはアドレス").foregroundStyle(Theme.quiet)
                Spacer()
            }
            .font(.title3)
            .padding(.horizontal, 22)
            .frame(height: 62)
            .modifier(Sweep())
        }
        .buttonStyle(Slab(lit: true, corner: 18))
        .frame(maxWidth: 620)
        .arrive(1, shown)
        .accessibilityIdentifier("search")
    }

    private func marks(_ width: Double, _ wide: Bool) -> some View {
        let memory = Memory.shared
        // As many beside each other as fit, and always in the middle.
        let room = min(width, 720), each = wide ? 104.0 : 84
        let across = max(1, min(memory.marks.count, Int((room + 16) / (each + 16))))
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(each), spacing: 16), count: across), spacing: 18) {
            ForEach(Array(memory.marks.prefix(18).enumerated()), id: \.element.id) { i, m in
                Button { if let tab = browser.tab { if let f = places.all[m.id] { tab.open(m.url, from: f) } else { tab.load(m.url) } } } label: { Tile(title: m.title, url: m.url) }
                    .buttonStyle(TileStyle())
                    .onGeometryChange(for: CGRect.self) { g in
                        let f = g.frame(in: .global)
                        return CGRect(x: f.midX - 36, y: f.minY, width: 72, height: 72)
                    } action: { places.all[m.id] = $0 }
                    .contextMenu {
                        Button("新しいタブで開く", systemImage: "plus.square.on.square") { browser.open(m.url) }
                        Button("名前を変える", systemImage: "pencil") { editing = m }
                        Button("外す", systemImage: "trash", role: .destructive) { withAnimation { memory.marks.removeAll { $0.id == m.id } } }
                    }
                    .arrive(i + 2, shown)
            }
        }
    }

    @ViewBuilder private var sets: some View { if !Memory.shared.sets.isEmpty, !calm { SetRow().frame(maxWidth: 620).arrive(6, shown) } }

    private var stats: some View {
        let memory = Memory.shared
        return HStack(spacing: 18) {
            VStack(spacing: 3) {
                Text(memory.stopped.formatted()).font(Theme.skin == .obsidian ? .system(.title2, weight: .heavy).width(.expanded) : Theme.digits(24)).foregroundStyle(Theme.goldFill)
                    .contentTransition(.numericText(value: Double(memory.stopped)))
                Text("これまでに止めた広告など").font(.caption).foregroundStyle(Theme.quiet)
            }
            if let app = model.status.soonest, app.left > 0 {
                Rectangle().fill(Theme.edge.opacity(0.5)).frame(width: 1, height: 34)
                Button { browser.signer = true } label: {
                    VStack(spacing: 7) {
                        DayBar(days: app.days)
                        Text("アプリの期限：残り\(app.days)日").font(.caption).foregroundStyle(Theme.quiet)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Phone.on ? 12 : 26).padding(.vertical, 14)
        // In very large letters the two would stand on top of each other word by word.
        .dynamicTypeSize(...(Phone.on ? .xLarge : .accessibility5))
        .background { if Theme.skin == .obsidian || Theme.skin == .comb { Capsule().fill(.black.opacity(0.45)).blur(radius: 14) } }
        .arrive(12, shown)
    }

    @ViewBuilder private var preparing: some View {
        let shield = Shield.shared
        if !shield.ready, shield.problem == nil {
            VStack(spacing: 10) {
                Text("広告を止める準備をしています（初回と更新のあとだけ）").font(.subheadline).foregroundStyle(Theme.light)
                LoadingCrack(progress: max(0.06, shield.progress), active: true).frame(maxWidth: 320)
            }
            .transition(.opacity)
        } else if let problem = shield.problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.warning)
        }
    }
}

private struct Clock: View {
    var date: Date
    var height: Double
    var body: some View {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        VStack(spacing: height * 0.2) {
            HStack(spacing: height * 0.16) {
                Numeral(text: String(format: "%02d", c.hour ?? 0), height: height)
                VStack(spacing: height * 0.22) { ForEach(0..<2, id: \.self) { _ in Dot(size: height * 0.11) } }
                Numeral(text: String(format: "%02d", c.minute ?? 0), height: height)
            }
            .shadow(color: Theme.aura(Theme.skin == .comb ? 1 : 0.5), radius: height * 0.18)
            Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_US"))).uppercased())
                .font(Theme.legend(max(11, height * 0.13))).kerning(height * (Theme.skin == .liquid ? 0.02 : 0.04))
                .foregroundStyle(Theme.skin == .comb ? Theme.quiet : Theme.light)
        }
        .accessibilityElement()
        .accessibilityLabel(date.formatted(.dateTime.month().day().weekday().hour().minute().locale(Locale(identifier: "ja_JP"))))
    }
}

private struct Dot: View {
    var size: Double
    var body: some View {
        if Theme.skin == .obsidian { Cut(corner: 3).fill(Theme.goldFill).frame(width: size, height: size).rotationEffect(.degrees(45)) } else {
            Circle().fill(Theme.skin == .comb ? AnyShapeStyle(Theme.gold) : AnyShapeStyle(Theme.text)).frame(width: size, height: size)
        }
    }
}

/// A place, as a stone with its letter cut in.
struct Tile: View {
    var title: String
    var url: URL
    var size: Double = 72
    var body: some View {
        VStack(spacing: 9) {
            let name = (url.host() ?? title).replacing(#/^(www|m|ja|en)\./#, with: "")
            face(name, String(name.first ?? "?").uppercased()).frame(width: size, height: size)
            Text(title).font(.caption.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1).shadow(color: .black.opacity(Look.shared.scheme == .light ? 0 : 1), radius: 4)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    @ViewBuilder private func face(_ name: String, _ letter: String) -> some View {
        switch Theme.skin {
        case .obsidian:
            ZStack {
                Cut(corner: size * 0.25).fill(LinearGradient(colors: [tone(name).opacity(0.75), Color(hex: 0x10131A)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Cut(corner: size * 0.25).stroke(LinearGradient(colors: [Theme.light.opacity(0.7), Theme.edge.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                Text(letter).font(Theme.digits(size * 0.46)).foregroundStyle(Theme.goldFill).shadow(color: .black.opacity(0.6), radius: 1, y: 2)
            }
        case .lumen:
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(.white).shadow(color: .black.opacity(0.08), radius: 9, y: 4)
                Text(letter).font(Theme.digits(size * 0.42)).foregroundStyle(Theme.gold)
            }
        case .comb:
            // A dark cell, a thin edge, the letter. Nothing else.
            ZStack {
                Hexagon().fill(Color(hex: 0x090E16).opacity(0.92))
                Hexagon().stroke(Theme.gold.opacity(0.42), lineWidth: 1)
                Text(letter).font(Theme.digits(size * 0.36)).foregroundStyle(Theme.light)
            }
        case .plain:
            Text(letter).font(Theme.digits(size * 0.36)).foregroundStyle(Theme.text).frame(width: size, height: size).background { Circle().fill(Theme.well) }
        case .liquid:
            Text(letter).font(Theme.digits(size * 0.42)).foregroundStyle(Theme.text).frame(width: size, height: size).glassEffect(.regular.interactive(), in: .circle)
        }
    }

    private func tone(_ s: String) -> Color {
        var n: UInt64 = 5381
        for b in s.utf8 { n = n &* 33 &+ UInt64(b) }
        return Color(hue: Double(n % 360) / 360, saturation: 0.5, brightness: 0.5)
    }
}

private struct TileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .rotation3DEffect(.degrees(configuration.isPressed && Theme.skin == .obsidian ? 16 : 0), axis: (x: 1, y: -0.6, z: 0), perspective: 0.7)
            .scaleEffect(configuration.isPressed && Theme.skin != .liquid ? 0.93 : 1)
            .shadow(color: Theme.aura(configuration.isPressed ? 0.7 : 0), radius: 18)
            .animation(.spring(duration: 0.3, bounce: 0.5), value: configuration.isPressed)
    }
}
