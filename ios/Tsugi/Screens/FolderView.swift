import SwiftUI

/// Other ways for files to get in than the picker.
struct FolderView: View {
    @Environment(Model.self) private var model
    @State private var files: [Files.Item] = []

    var body: some View {
        Sheet(title: "ファイルを読み込む") {
            Button("ファイルを選ぶ") { FilePicker.open() }.buttonStyle(GoldButton()).disabled(model.job != nil)
            VStack(alignment: .leading, spacing: 12) {
                Text("Tsugiのフォルダにあるファイル").font(.title3.bold()).foregroundStyle(Theme.light)
                Text(files.isEmpty ? "「この\(Phone.word)内」の「Tsugi」フォルダにファイルを入れてください。ここに出ます。" : "押すと読み込みます。")
                    .foregroundStyle(Theme.quiet)
                ForEach(files) { file in
                    HStack(spacing: 14) {
                        Image(systemName: file.small ? "link" : "gamecontroller.fill").foregroundStyle(Theme.gold).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.name).font(.headline).lineLimit(2)
                            Text(Int64(file.size), format: .byteCount(style: .file)).font(.footnote).foregroundStyle(Theme.quiet)
                        }
                        Spacer(minLength: 8)
                        Button("読み込む") { model.take(file.url, remove: true) }.buttonStyle(StoneButton()).disabled(model.job != nil)
                    }
                    .padding(16).plate()
                }
            }
            .padding(.top, 10)
            VStack(alignment: .leading, spacing: 12) {
                Text("ほかの方法").font(.title3.bold()).foregroundStyle(Theme.light)
                Text("「ファイル」アプリの共有から「Tsugi」を選んでも、横に並べて、Tsugiの画面へドラッグしても読み込めます。PCのiTunesかAppleデバイスの「ファイル共有」でも、Tsugiのフォルダに入れられます。")
                    .foregroundStyle(Theme.quiet)
            }
            .padding(.top, 10)
        }
        .modifier(JobBar())
        .modifier(Questions(active: true))
        .task {
            while !Task.isCancelled {
                files = Files.found()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

/// Said once at the top when Tsugi can't stay one app the way it was installed.
struct Misplaced: View {
    var me: Status.Me
    var body: some View {
        if let text {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.warning)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).plate()
        }
    }

    private var text: String? {
        switch me.warning {
        case "account": "サインイン中のApple IDが、Tsugiを入れたときと違います。このままだと2つに分かれるので、Tsugi自身の入れ直しは止めます。入れたときのApple IDでサインインし直してください。"
        case "id": "この入れ方だと、Tsugi自身を署名し直すときに2つに分かれます。そうなる前に止めますが、期限が切れるとPCが必要です。PCでIDを変えない標準の設定で入れ直してください。"
        default: nil
        }
    }
}
