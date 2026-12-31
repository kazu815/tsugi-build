import AppIntents
import SwiftUI

struct SettingsView: View {
    @Environment(Model.self) private var model
    @State private var signIn = false
    @State private var folder = false
    @State private var tunnel: URL?

    var body: some View {
        Sheet(title: "設定") {
            section("Apple ID") {
                if let account = model.status.account {
                    Text(account.email).font(.headline)
                    Button("サインアウト") { model.signOut() }
                } else {
                    Text("サインインしていません").foregroundStyle(Theme.quiet)
                    Button("サインイン") { signIn = true }
                }
            }
            section("毎日の自動更新") {
                Text("設定はいりません。Tsugiを開いたとき、前の更新から1日ほどたっていれば、使っている裏で更新します。\(Phone.word)に余裕があるときは、開かなくても更新することがあります。")
                Text("期限が残り2日になったときだけ、1通お知らせします。").foregroundStyle(Theme.quiet)
                DisclosureGroup("1週間以上開かないことがあるなら") {
                    VStack(alignment: .leading, spacing: 14) {
                        Numbered(steps: [
                            "ショートカットの「オートメーション」で「＋」を押し、「時刻」を選びます。",
                            "Wi-Fiにつながっている時刻を選び、「毎日」と「すぐに実行」にします。",
                            "アクションに、Tsugiの「アプリの期限を延ばす」を追加します。",
                        ])
                        ShortcutsLink().shortcutsLinkStyle(.automatic)
                    }
                    .padding(.top, 10)
                }
            }
            section("接続") {
                Text(connection).foregroundStyle(model.status.paired ? Theme.text : Theme.quiet)
                HStack {
                    Button("ファイルを読み込む") { FilePicker.open() }
                    Button("接続を確かめる") { model.checkLink() }.disabled(!model.status.paired)
                }
            }
            section("PCのファイルが使えなくなったとき") {
                Text("iPadOSの更新などで接続できなくなったら、PCなしで作り直せます。この方法では、App StoreのWireGuardも使います。")
                HStack {
                    Button("\(Phone.word)だけで作り直す") { model.pair() }
                    if let tunnel {
                        ShareLink("WireGuardの設定を書き出す", item: tunnel)
                    }
                }
                Text("書き出したファイルをWireGuardに読み込み、更新の前にトンネルをオンにします。オートメーションでは「VPNを設定」を先に入れてください。")
                    .font(.footnote).foregroundStyle(Theme.quiet)
            }
            section("テーマ") { SkinPicker() }
            section("Tsugiの新しい版") {
                Text("新しいTsugi.ipaを選ぶと、この\(Phone.word)だけで入れ替えます。設定や登録したゲームは残ります。")
                Button("新しい版を選ぶ") { FilePicker.open() }.disabled(!model.status.ready)
                Button("ほかの渡し方を見る") { folder = true }.disabled(!model.status.ready)
            }
            if let me = model.status.me, !me.bundle.isEmpty {
                section("この入れ方") {
                    Misplaced(me: me)
                    Text("アプリのID：\(me.bundle)\n署名の中のID：\(me.app_id)")
                        .font(.footnote.monospaced()).foregroundStyle(Theme.quiet).textSelection(.enabled)
                    if me.app_id != "\(me.team).\(me.bundle)" {
                        Text("2つのIDがそろっていません。ファイルを選ぶ画面が空になることがあります。").font(.footnote).foregroundStyle(Theme.warning)
                    }
                }
            }
            section("記録") {
                NavigationLink("動作の記録を見る") { LogView() }
                Text("バージョン \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")（\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")）")
                    .font(.footnote).foregroundStyle(Theme.quiet)
            }
        }
        .buttonStyle(StoneButton())
        .disabled(model.job != nil && model.prompt == nil && model.pairing == nil)
        .modifier(JobBar())
        .task { tunnel = await model.wireGuardFile() }
        .sheet(isPresented: $signIn) { SignInView() }
        .modifier(Questions(active: !signIn && !folder))
        .sheet(isPresented: $folder) { FolderView() }
    }

    private var connection: String {
        let p = model.status.pairing
        return p.direct ? "PCの接続用ファイルがあります。Wi-FiだけでつながりVPNは要りません。" : p.loopback ? "\(Phone.word)だけで作った接続を使っています。WireGuardが必要です。" : "接続用ファイルがまだありません。"
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.bold()).foregroundStyle(Theme.light)
            content()
        }
        .padding(.bottom, 10)
    }
}

struct LogView: View {
    @Environment(Model.self) private var model
    var body: some View {
        ScrollView {
            Text(model.log.isEmpty ? "まだ記録はありません。" : model.log.joined(separator: "\n"))
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
        .defaultScrollAnchor(.bottom)
        .background { Backdrop().ignoresSafeArea() }
        .navigationTitle("動作の記録")
        .toolbar { ShareLink(item: model.log.joined(separator: "\n")) }
    }
}
