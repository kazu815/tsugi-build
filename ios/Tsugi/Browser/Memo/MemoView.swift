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
    /// The picture that was held, with its keys below.
    @State private var held: UUID?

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
                            Color.clear.frame(height: 90).contentShape(.rect).onTapGesture { if held != nil { return hold(nil) }; writing = memo.pieces.last { !$0.picture }?.id }.id("end")
                        }
                        .padding(.horizontal, 16).padding(.top, 6)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: memo.pieces.count) { old, new in if new > old { withAnimation(.spring(duration: 0.35)) { way.scrollTo("end", anchor: .bottom) } } }
                }
            }
            .overlay(alignment: .bottom) { keys }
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

    /// Behind a picture a line begins with a sign that can't be seen: only so does the keyboard tell
    /// that something before its first letter was to be wiped away, and that is the picture.
    private static let mark = "\u{200B}"
    private func words(_ p: Memo.Piece) -> some View {
        let at = memo.pieces.firstIndex { $0.id == p.id } ?? 0, above = at > 0 && memo.pieces[at - 1].picture ? memo.pieces[at - 1] : nil
        return TextField(memo.pieces.count == 1 ? "ここに書く" : "", text: Binding { (above == nil ? "" : Self.mark) + (memo.pieces.first { $0.id == p.id }?.words ?? "") } set: { new in
            guard let i = memo.pieces.firstIndex(where: { $0.id == p.id }) else { return }
            if let above, !new.contains(Self.mark), new == memo.pieces[i].words { memo.remove(above); return }
            let plain = new.replacingOccurrences(of: Self.mark, with: "")
            if plain != memo.pieces[i].words { memo.pieces[i].words = plain }
        }, axis: .vertical)
            .focused($writing, equals: p.id)
            .font(.body).foregroundStyle(Theme.text).tint(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("memowords")
    }

    /// Held, its keys come up, with "消す" as the largest.
    @ViewBuilder private func picture(_ p: Memo.Piece) -> some View {
        if let i = memo.image(p) {
            let on = held == p.id
            Image(uiImage: i).resizable().scaledToFit()
                .overlay { if on { Color.black.opacity(0.45) } }
                .clipShape(.rect(cornerRadius: 10, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.edge.opacity(0.5), lineWidth: 1) }
                .contentShape(.rect)
                .onTapGesture { if on { hold(nil) } else if held != nil { hold(nil) } else { large = p } }
                .onLongPressGesture(minimumDuration: 0.4) { Buzz.hit(.medium); hold(p.id) }
                .accessibilityElement().accessibilityLabel("貼った画像").accessibilityIdentifier("memopicture")
        }
    }
    /// What can be done with the picture that is held. They stand at the lower end of the window, because
    /// most of a tall picture may be out of sight.
    @ViewBuilder private var keys: some View {
        if let p = memo.pieces.first(where: { $0.id == held }), let i = memo.image(p) {
            HStack(spacing: 8) {
                Button { hold(nil); memo.remove(p) } label: {
                    Label("消す", systemImage: "trash").font(.body.weight(.bold)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 48).background(Color(red: 0.86, green: 0.2, blue: 0.2), in: .capsule).contentShape(.capsule)
                }
                .accessibilityIdentifier("memodrop")
                Button { hold(nil); save(i) } label: { small("square.and.arrow.down") }.accessibilityLabel("写真に保存")
                Button { hold(nil); UIPasteboard.general.image = i } label: { small("doc.on.doc") }.accessibilityLabel("コピー")
                ShareLink(item: Image(uiImage: i), preview: SharePreview("メモの画像", image: Image(uiImage: i))) { small("square.and.arrow.up") }.accessibilityLabel("共有")
            }
            .buttonStyle(.plain).padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 26)
            .background { LinearGradient(colors: [.black.opacity(0), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false) }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
    private func small(_ name: String) -> some View { Image(systemName: name).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.55), in: .circle).contentShape(.circle) }
    private func hold(_ id: UUID?) { withAnimation(.spring(duration: 0.28, bounce: 0.25)) { held = id } }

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
