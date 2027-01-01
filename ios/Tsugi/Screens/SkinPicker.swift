import SwiftUI

/// The five looks to choose from, in both settings. Signing, browser and icon change together.
struct SkinPicker: View {
    @State private var wall = false

    var body: some View {
        let look = Look.shared
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ForEach(Skin.allCases) { s in
                    Button { look.wear(s) } label: {
                        VStack(spacing: 9) {
                            face(s).clipShape(.rect(cornerRadius: 15, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(look.skin == s ? Theme.gold : Theme.edge.opacity(0.5), lineWidth: look.skin == s ? 2.5 : 1) }
                                .frame(maxWidth: 72)
                            Text(s.name).font(.caption.weight(look.skin == s ? .bold : .medium)).foregroundStyle(look.skin == s ? Theme.gold : Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(s.name)
                    .accessibilityAddTraits(look.skin == s ? .isSelected : [])
                    .accessibilityIdentifier("skin-\(s.rawValue)")
                }
            }
            .frame(maxWidth: 420)
            Text("署名画面、ブラウザ、アイコンがまとめて変わります。").font(.footnote).foregroundStyle(Theme.quiet)
            if look.skin == .liquid {
                Button("背景を選ぶ") { wall = true }.buttonStyle(StoneButton()).accessibilityIdentifier("wall-choose")
                Text("選んだ写真はこの\(Phone.word)の中だけに置きます。").font(.footnote).foregroundStyle(Theme.quiet)
            }
        }
        .fullScreenCover(isPresented: $wall) { WallChooser() }
    }

    @ViewBuilder private func face(_ s: Skin) -> some View {
        if s == .plain {
            // As it is: a row of tabs, a line, and room for the page.
            Color(uiColor: .systemBackground).aspectRatio(1, contentMode: .fit).overlay {
                VStack(spacing: 7) {
                    HStack(spacing: 4) { ForEach(0..<3, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(i == 0 ? 0.3 : 0.1)).frame(height: 9) } }
                    Color.primary.opacity(0.18).frame(height: 1)
                    Spacer(minLength: 0)
                }
                .padding(9)
            }
        } else { Image("face-\(s.rawValue)").resizable().scaledToFit() }
    }
}
