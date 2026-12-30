import PhotosUI
import SwiftUI

/// What lies behind the glass: the person's photo or Tsugi's dark folds.
struct Wall: View {
    /// While it is being moved into place.
    var trying: Placement?
    var body: some View {
        let look = Look.shared
        GeometryReader { room in
            if let photo = look.photo {
                let f = (trying ?? look.place).frame(of: photo.size, in: room.size)
                Image(uiImage: photo).resizable().interpolation(.high).frame(width: f.width, height: f.height).offset(x: f.minX, y: f.minY)
                    .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
            } else {
                Image("wall").resizable().scaledToFill().frame(width: room.size.width, height: room.size.height)
            }
        }
        .clipped()
        .background(.black)
        .accessibilityHidden(true)
    }
}

/// Choosing the picture and moving it into place, the way the Home Screen's is.
struct WallChooser: View {
    @Environment(\.dismiss) private var dismiss
    @State private var picked: PhotosPickerItem?
    @State private var trying: Placement?
    @State private var began: Placement?
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        let look = Look.shared
        GeometryReader { room in
            ZStack {
                Wall(trying: trying)
                VStack(spacing: 14) {
                    Text(Date.now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "ja_JP")))).font(Theme.digits(min(110, room.size.width * 0.16)))
                    if look.photo != nil { Text("指で動かし、2本の指で大きさを変えられます").font(.subheadline.weight(.medium)) }
                    Spacer()
                }
                .foregroundStyle(Theme.text)
                .padding(.top, room.size.height * 0.16)
                .allowsHitTesting(false)
            }
            .contentShape(.rect)
            .gesture(moving(room.size), isEnabled: look.photo != nil)
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) { keys }
        .overlay { if busy { ProgressView().controlSize(.large).padding(30).glassEffect(.regular, in: .rect(cornerRadius: 24)) } }
        .preferredColorScheme(look.scheme)
        .onChange(of: picked) {
            guard let picked else { return }
            Task {
                busy = true
                let data = try? await picked.loadTransferable(type: Data.self)
                var ok = false
                if let data { ok = await look.take(data) }
                (failed, trying, busy, self.picked) = (!ok, nil, false, nil)
            }
        }
        .alert("この写真は使えませんでした", isPresented: $failed) { Button("OK") {} }
    }

    private var keys: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                PhotosPicker(selection: $picked, matching: .images) { Label("写真を選ぶ", systemImage: "photo").padding(.horizontal, 18).frame(minHeight: 50) }
                    .glassEffect(.regular.interactive(), in: .capsule)
                if Look.shared.photo != nil {
                    Button { withAnimation { trying = nil; Look.shared.clear() } } label: { Label("元に戻す", systemImage: "arrow.uturn.backward").padding(.horizontal, 18).frame(minHeight: 50) }
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                Button { if let trying { Look.shared.put(trying) }; dismiss() } label: { Text("完了").foregroundStyle(.white).padding(.horizontal, 26).frame(minHeight: 50) }
                    .glassEffect(.regular.tint(Theme.gold.opacity(0.75)).interactive(), in: .capsule)
            }
        }
        .font(.headline)
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.bottom, 24)
    }

    private func moving(_ room: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0).simultaneously(with: MagnifyGesture(minimumScaleDelta: 0))
            .onChanged { g in
                guard let photo = Look.shared.photo else { return }
                let start = began ?? trying ?? Look.shared.place
                began = start
                trying = start.moved(by: g.first?.translation ?? .zero, spread: g.second.map { Double($0.magnification) } ?? 1, at: g.second?.startLocation ?? g.first?.startLocation ?? .zero, photo: photo.size, in: room)
            }
            .onEnded { _ in began = nil }
    }
}
