import Photos
import SwiftUI

/// The memo as a window over the page.
struct MemoView: View {
    var room: CGRect
    var flat: Bool
    var lid: Double
    private var memo: Memo { .shared }
    @FocusState private var writing: UUID?
    @State private var wiping = false
    @State private var large: Memo.Piece?

    var body: some View {
        let w = min(room.width - (Phone.on ? 40 : 0), 340), h = min(room.height * (Phone.on ? 0.55 : 0.62), 460)
        Pad(name: "memo", room: room, flat: flat, least: CGSize(width: 220, height: 200), first: CGRect(x: room.maxX - w, y: room.maxY - h, width: w, height: h), lid: writing == nil ? 0 : lid) { now, _ in
            VStack(spacing: 0) {
                head(now.width)
                ScrollViewReader { way in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(memo.pieces) { p in if p.picture { picture(p) } else { words(p) } }
                            // All of the empty room below is the last line, too.
                            Color.clear.frame(height: 90).contentShape(.rect).onTapGesture { writing = memo.pieces.last { !$0.picture }?.id }.id("end")
                        }
                        .padding(.horizontal, 16).padding(.top, 6)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: memo.pieces.count) { old, new in if new > old { withAnimation(.spring(duration: 0.35)) { way.scrollTo("end", anchor: .bottom) } } }
                }
            }
            .clipShape(Cut(corner: 22))
            .panel()
        }
        .onChange(of: writing) { if let writing { memo.last = writing } }
        .confirmationDialog("メモを全部消します。", isPresented: $wiping, titleVisibility: .visible) { Button("全部消す", role: .destructive) { memo.wipe() } }
        .sheet(item: $large) { p in if let i = memo.image(p) { Look_(image: i) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("memo")
    }

    private func head(_ wide: Double) -> some View {
        HStack(spacing: 0) {
            Text("メモ").font(.subheadline.weight(.bold)).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16).frame(maxHeight: .infinity).modifier(Bearer())
            Button("いまの画面を貼る", systemImage: "camera.viewfinder") { writing = nil; Task { await memo.shoot() } }.accessibilityIdentifier("memoshot")
            Menu {
                if !memo.text.isEmpty { Button("文をコピー", systemImage: "doc.on.doc") { UIPasteboard.general.string = memo.text } }
                if !memo.text.isEmpty { ShareLink(item: memo.text) { Label("文を共有", systemImage: "square.and.arrow.up") } }
                Button("全部消す", systemImage: "trash", role: .destructive) { wiping = true }
            } label: { Image(systemName: "ellipsis.circle").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 42, height: 42).contentShape(.rect) }
                .disabled(memo.empty).opacity(memo.empty ? 0.3 : 1).accessibilityLabel("メモの操作").accessibilityIdentifier("memomore")
            Button("しまう", systemImage: "chevron.right") { memo.show(false) }.accessibilityIdentifier("memoaway")
        }
        .labelStyle(.iconOnly).buttonStyle(Key()).padding(.trailing, 6).padding(.top, 6).frame(height: 52)
    }

    private func words(_ p: Memo.Piece) -> some View {
        TextField(memo.pieces.count == 1 ? "ここに書く" : "", text: Binding { memo.pieces.first { $0.id == p.id }?.words ?? "" } set: { new in
            if let i = memo.pieces.firstIndex(where: { $0.id == p.id }) { memo.pieces[i].words = new }
        }, axis: .vertical)
            .focused($writing, equals: p.id)
            .font(.body).foregroundStyle(Theme.text).tint(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("memowords")
    }

    @ViewBuilder private func picture(_ p: Memo.Piece) -> some View {
        if let i = memo.image(p) {
            Image(uiImage: i).resizable().scaledToFit().clipShape(.rect(cornerRadius: 10, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.edge.opacity(0.5), lineWidth: 1) }
                .overlay(alignment: .topTrailing) {
                    Button { memo.remove(p) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .black)).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.55), in: .circle).frame(width: 42, height: 42).contentShape(.rect) }
                        .buttonStyle(.plain).accessibilityLabel("この画像を消す").accessibilityIdentifier("memodrop")
                }
                .onTapGesture { large = p }
                .contextMenu {
                    Button("写真に保存", systemImage: "square.and.arrow.down") { save(i) }
                    Button("コピー", systemImage: "doc.on.doc") { UIPasteboard.general.image = i }
                    ShareLink(item: Image(uiImage: i), preview: SharePreview("メモの画像", image: Image(uiImage: i))) { Label("共有", systemImage: "square.and.arrow.up") }
                    Button("消す", systemImage: "trash", role: .destructive) { memo.remove(p) }
                }
                .accessibilityElement(children: .contain).accessibilityLabel("貼った画像").accessibilityIdentifier("memopicture")
        }
    }

    private func save(_ i: UIImage) {
        Task {
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return Browser.shared.say(Notice(kind: .word, words: "設定アプリで、写真への追加を許してください")) }
            do {
                try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: i) }
                Browser.shared.say(Notice(kind: .word, words: "写真に保存しました"))
            } catch { Browser.shared.say(Notice(kind: .word, words: "写真に保存できませんでした")) }
        }
    }

    private struct Look_: View {
        var image: UIImage
        @Environment(\.dismiss) private var dismiss
        var body: some View {
            Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).background(.black).ignoresSafeArea()
                .onTapGesture { dismiss() }.accessibilityLabel("閉じる").accessibilityAddTraits(.isButton).presentationSizing(.page)
        }
    }
}
