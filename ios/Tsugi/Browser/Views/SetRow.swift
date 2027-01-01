import SwiftUI

/// The sets that were kept, each drawn as it shares out the screen. One tap opens all of it.
struct SetRow: View {
    @Environment(Browser.self) private var browser
    var done: () -> Void = {}
    @State private var editing: Band?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Memory.shared.sets) { s in
                    Button { done(); browser.open(s) } label: {
                        HStack(spacing: 9) {
                            Plan(set: s).frame(width: 34, height: 24)
                            Text(s.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).frame(maxWidth: 170)
                        }
                        .padding(.horizontal, 14).frame(height: 44)
                    }
                    .buttonStyle(Slab(lit: false, corner: 13))
                    .contextMenu {
                        Button("名前を変える", systemImage: "pencil") { editing = s }
                        Button("消す", systemImage: "trash", role: .destructive) { withAnimation { Memory.shared.sets.removeAll { $0.id == s.id } } }
                    }
                    .accessibilityLabel("分割セット、\(s.name)").accessibilityIdentifier("set")
                }
            }
            .padding(.vertical, 3)
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .defaultScrollAnchor(.center, for: .alignment)
        .alert("セットの名前", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("名前", text: Binding(get: { editing?.name ?? "" }, set: { editing?.name = $0 }))
            Button("やめる", role: .cancel) {}
            Button("変える") { if let e = editing, !e.name.isEmpty, let i = Memory.shared.sets.firstIndex(where: { $0.id == e.id }) { Memory.shared.sets[i].name = e.name } }
        }
    }

    private struct Plan: View {
        var set: Band
        var body: some View {
            GeometryReader { g in
                let w = g.size.width, h = g.size.height, two = set.columns.count == 2, a = two ? (w - 2) * set.part : w
                HStack(spacing: 2) {
                    ForEach(Array(set.columns.enumerated()), id: \.offset) { i, c in
                        VStack(spacing: 2) {
                            ForEach(Array(c.pages.enumerated()), id: \.offset) { k, _ in
                                let high = c.pages.count == 2 ? (h - 2) * (k == 0 ? c.part : 1 - c.part) : h
                                RoundedRectangle(cornerRadius: 3).stroke(Theme.goldFill, lineWidth: 1.5).frame(height: max(3, high))
                            }
                        }
                        .frame(width: max(3, i == 0 ? a : w - 2 - a))
                    }
                }
            }
        }
    }
}
