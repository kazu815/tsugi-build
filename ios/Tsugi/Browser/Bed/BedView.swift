import SwiftUI

/// The film alone, laid the way the person lies, and what else there is to see beside it.
struct BedView: View {
    var tab: Tab
    private var bed: Bed { .shared }

    var body: some View {
        GeometryReader { space in
            ZStack {
                Holder(tab: tab)
                ForEach(Array(zip(bed.near, bed.beside.middles)), id: \.0.id) { n, at in
                    Card(near: n, size: bed.beside.card, first: n.id == bed.near.first?.id)
                        .rotationEffect(.radians(bed.turn))
                        .position(x: space.size.width / 2 + at.x, y: space.size.height / 2 + at.y)
                        .transition(.opacity)
                }
            }
        }
        .background(.black)
        .ignoresSafeArea()
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bed")
    }

    private struct Holder: UIViewRepresentable {
        var tab: Tab
        func makeUIView(context: Context) -> Plate { let p = Plate(tab); Bed.shared.plate = p; return p }
        func updateUIView(_ v: Plate, context: Context) {}
    }

    private struct Card: View {
        var near: Bed.Near
        var size: CGSize
        var first: Bool
        var body: some View {
            Button { Bed.shared.play(near) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    AsyncImage(url: near.picture) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                        .frame(width: size.width, height: size.width * 9 / 16)
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay(alignment: .bottomTrailing) {
                            if !near.length.isEmpty { Text(near.length).font(.caption2.weight(.semibold).monospacedDigit()).padding(.horizontal, 5).padding(.vertical, 2).background(.black.opacity(0.75), in: .rect(cornerRadius: 4)).padding(5) }
                        }
                    Text(near.title).font(.caption.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(near.title)
            .accessibilityIdentifier("near")
        }
    }
}

/// On the film itself, so that it lies as the film does.
struct BedKeys: View {
    var tab: Tab
    @State private var pulled: Double?
    private var bed: Bed { .shared }

    var body: some View {
        let p = tab.playing ?? Playing()
        ZStack {
            Color.black.opacity(bed.keys ? 0.45 : 0.001).contentShape(.rect)
                .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { bed.keys.toggle() } }
                .accessibilityLabel("操作を出す").accessibilityAddTraits(.isButton).accessibilityIdentifier("bedfilm")
            if bed.keys { keys(p).transition(.opacity) }
            VStack { Spacer(); Gauge() }.padding(.bottom, 90)
            if bed.lost { Text("顔が見えません。カメラに顔が入ると、向きが合います").font(.headline).padding(16).background(.black.opacity(0.7), in: .rect(cornerRadius: 12)).allowsHitTesting(false) }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func keys(_ p: Playing) -> some View {
        VStack {
            HStack(spacing: 10) {
                Button { bed.stop() } label: { Label("終わる", systemImage: "xmark").font(.headline).padding(.horizontal, 18).frame(height: 50).background(.white.opacity(0.16), in: .capsule) }
                    .accessibilityIdentifier("bedend")
                Spacer()
                Text("傾き").font(.subheadline)
                key("弱く", "minus", 20) { bed.strength = max(0, bed.strength - 1) }
                Text("\(bed.strength)").font(.title3.weight(.bold).monospacedDigit()).frame(width: 30)
                key("強く", "plus", 20) { bed.strength = min(10, bed.strength + 1) }
            }
            Spacer()
            HStack(spacing: 70) {
                key("10秒戻る", "gobackward.10", 34) { run("skip(-10)") }
                key(p.playing ? "止める" : "再生", p.playing ? "pause.fill" : "play.fill", 52) { run("toggle()") }
                key("10秒進む", "goforward.10", 34) { run("skip(10)") }
            }
            Spacer()
            if p.length > 0 {
                HStack(spacing: 14) {
                    Text(clock(Int(pulled ?? Double(p.time))))
                    Slider(value: Binding { pulled ?? Double(p.time) } set: { pulled = $0; bed.keys = true }, in: 0...Double(p.length)) { held in
                        guard !held, let to = pulled else { return }
                        Task { await tab.video("seek(\(Int(to)))"); try? await Task.sleep(for: .milliseconds(700)); pulled = nil }
                    }
                    .tint(.red)
                    Text(clock(p.length))
                }
                .font(.subheadline.monospacedDigit())
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 26).padding(.vertical, 20)
    }

    private func key(_ label: String, _ icon: String, _ size: CGFloat, _ f: @escaping () -> Void) -> some View {
        Button { bed.keys = true; f() } label: { Image(systemName: icon).font(.system(size: size, weight: .semibold)).frame(width: max(50, size * 1.7), height: max(50, size * 1.7)).contentShape(.rect) }.accessibilityLabel(label)
    }
    private func run(_ call: String) { Task { await tab.video(call) } }
    private func clock(_ s: Int) -> String { s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
}

/// Fills for a second before what the tongue asks for is done. Tongue in, and it doesn't happen.
struct Gauge: View {
    private var bed: Bed { .shared }
    var body: some View {
        if let act = bed.holding.act {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 5)
                    Circle().trim(from: 0, to: bed.holding.part).stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .frame(width: 34, height: 34)
                Text(act == .back ? "10秒戻る" : "次に再生: \(bed.near.first?.title ?? "")").font(.headline).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(.black.opacity(0.75), in: .capsule)
            .frame(maxWidth: 560)
            .allowsHitTesting(false)
            .accessibilityIdentifier("gauge")
        }
    }
}
