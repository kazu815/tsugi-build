import PhotosUI
import SwiftUI

/// Files for a page: photos, the camera, the Files app, or what was downloaded. WebKit's own way
/// opens files where they are, which ends an app that came from a PC; this one asks for copies.
struct HandOver: View {
    var wanted: Wanted
    var flat: Bool
    @State private var photos: [PhotosPickerItem] = []
    @State private var choosing = false
    @State private var camera = false
    @State private var busy = false
    @State private var near: [Files.Item] = []

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(wanted.host).font(.footnote.weight(.semibold)).foregroundStyle(Theme.gold)
                    Text("このサイトに渡すファイルを選ぶ").font(.title3.bold())
                }
                if flat {
                    HStack(alignment: .top, spacing: 26) {
                        ways.frame(width: 330)
                        ScrollView { list }.frame(maxWidth: .infinity, maxHeight: 330)
                    }
                } else {
                    ViewThatFits(in: .vertical) {
                        VStack(alignment: .leading, spacing: 18) { ways; list }
                        ScrollView { VStack(alignment: .leading, spacing: 18) { ways; list } }
                    }
                }
                HStack {
                    if busy { ProgressView(); Text("読み込んでいます").font(.footnote).foregroundStyle(Theme.quiet) }
                    Spacer()
                    Button("やめる") { Hand.shared.give(nil) }.buttonStyle(StoneButton())
                }
            }
            .padding(24)
            .frame(maxWidth: flat ? 780 : 460)
            .panel()
            .padding(20)
        }
        .transition(.scale(scale: 0.92).combined(with: .opacity))
        .onAppear { near = Array(Hand.near().prefix(30)) }
        .photosPicker(isPresented: $choosing, selection: $photos, maxSelectionCount: wanted.many ? nil : 1)
        .onChange(of: photos) {
            guard !photos.isEmpty else { return }
            busy = true
            Task {
                var out: [URL] = []
                for p in photos { if let f = try? await p.loadTransferable(type: Picked.self) { out.append(f.url) } }
                busy = false
                photos = []
                if out.isEmpty { Browser.shared.say(Notice(kind: .word, words: "読み込めませんでした")) } else { Hand.shared.give(out) }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            Shutter { file in
                camera = false
                if let file { Hand.shared.give([file]) }
            }
            .ignoresSafeArea()
        }
        .accessibilityIdentifier("handover")
    }

    private var ways: some View {
        VStack(alignment: .leading, spacing: 10) {
            way("写真・動画から", "photo.on.rectangle") { choosing = true }
            if UIImagePickerController.isSourceTypeAvailable(.camera) { way("カメラで撮る", "camera") { camera = true } }
            way("「ファイル」から選ぶ", "folder") { FilePicker.open { url in Hand.shared.give([url]) } }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ダウンロードとTsugiのフォルダ").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.light)
            if near.isEmpty { Text("まだ何もありません。").font(.subheadline).foregroundStyle(Theme.quiet).frame(minHeight: 44) }
            ForEach(near) { f in
                Button { Hand.shared.give(Hand.place(f.url, named: f.name).map { [$0] }) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.fill").foregroundStyle(Theme.gold)
                        Text(f.name).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(Int64(f.size), format: .byteCount(style: .file)).font(.caption).foregroundStyle(Theme.quiet)
                    }
                    .padding(.horizontal, 12).frame(minHeight: 46)
                }
                .buttonStyle(Slab(corner: 10))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func way(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) { Image(systemName: icon).foregroundStyle(Theme.gold).frame(width: 26); Text(title).font(.headline); Spacer() }
                .padding(.horizontal, 16).frame(minHeight: 54)
        }
        .buttonStyle(Slab(corner: 13))
    }
}

private struct Shutter: UIViewControllerRepresentable {
    var done: (URL?) -> Void

    final class Eyes: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var done: (URL?) -> Void
        init(_ done: @escaping (URL?) -> Void) { self.done = done }
        func imagePickerController(_ c: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
            guard let d = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9), (try? d.write(to: file)) != nil else { return done(nil) }
            done(Hand.place(file, named: "写真.jpg", move: true))
        }
        func imagePickerControllerDidCancel(_ c: UIImagePickerController) { done(nil) }
    }

    func makeCoordinator() -> Eyes { Eyes(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
}
