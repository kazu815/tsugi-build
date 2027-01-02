import SwiftUI

/// The engine's questions, notices and the pairing sheet, over whichever screen is on top.
struct Questions: ViewModifier {
    @Environment(Model.self) private var model
    /// Only the topmost screen presents.
    var active: Bool

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { active ? model.prompt : nil }, set: { if $0 == nil, active, model.prompt != nil { model.answer(nil) } })) { prompt in
                Group {
                    switch prompt.kind {
                    case "code": CodeView(prompt: prompt)
                    case "certificates": CertificatesView(prompt: prompt)
                    default: TeamView(prompt: prompt)
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: Binding(get: { active && model.pairing != nil }, set: { if !$0, active, model.pairing != nil { model.cancel() } })) {
                PairingView()
            }
            .alert(model.notice?.title ?? "", isPresented: Binding(get: { active && model.notice != nil }, set: { if !$0 { model.notice = nil } }), presenting: model.notice) { notice in
                if !notice.detail.isEmpty {
                    Button("詳細をコピー") { UIPasteboard.general.string = notice.detail }
                }
                Button("OK", role: .cancel) {}
            } message: { Text($0.message) }
    }
}

/// A sheet's frame: title, contents, the stone behind.
struct Sheet<Content: View>: View {
    var title: String
    var width = 560.0
    var close: (() -> Void)?
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) { content }
                    .padding(24)
                    .frame(maxWidth: width)
                    .frame(maxWidth: .infinity)
                    .hushed()
            }
            .scrollDismissesKeyboard(.immediately)
            .background { Backdrop().ignoresSafeArea() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // The sheet's own button style isn't for this one: iOS draws a frame around it.
                    Button("閉じる") { close?(); dismiss() }.buttonStyle(.automatic)
                }
            }
        }
        .foregroundStyle(Theme.text)
        .tint(Theme.gold)
    }
}

/// What's going on, on a sheet that covers the ring.
struct JobBar: ViewModifier {
    @Environment(Model.self) private var model
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let job = model.job, model.pairing == nil {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(job.detail.isEmpty ? job.title : job.detail).font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 20).frame(minHeight: 48)
                    .background { Cut(corner: 12).fill(Theme.stone) }
                    .padding(.bottom, 20)
                }
            }
    }
}

struct Field: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.body)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .plate()
    }
}

struct SignInView: View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""

    var body: some View {
        Sheet(title: "サインイン") {
            Text("PCでTsugiを入れたときと同じApple IDを使ってください。違うと、アプリが2つに分かれてしまいます。")
            TextField("Apple ID", text: $email, prompt: Text("Apple ID（メールアドレス）").foregroundStyle(Theme.quiet))
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .modifier(Field())
            SecureField("パスワード", text: $password, prompt: Text("パスワード").foregroundStyle(Theme.quiet))
                .textContentType(.password)
                .modifier(Field())
                .onSubmit(go)
            Button("サインイン", action: go)
                .buttonStyle(GoldButton())
                .disabled(email.isEmpty || password.isEmpty || model.job != nil)
            Text("パスワードはAppleとの確認にだけ使い、保存しません。サインインには端末を識別する外部サーバーも使いますが、Apple IDとパスワードは送りません。")
                .font(.footnote).foregroundStyle(Theme.quiet)
        }
    }

    private func go() {
        guard !email.isEmpty, !password.isEmpty else { return }
        model.signIn(email: email, password: password)
        password = ""
        dismiss()
    }
}

struct CodeView: View {
    @Environment(Model.self) private var model
    let prompt: Prompt
    @State private var code = ""

    private var numbers: [(id: Int, label: String)] {
        (prompt.body["numbers"] as? [[String: Any]] ?? []).compactMap { n in
            guard let id = n["id"] as? Int else { return nil }
            return (id, n["label"] as? String ?? "")
        }
    }

    var body: some View {
        let choose = prompt.body["choose"] as? Bool ?? false
        let sms = prompt.body["sms"] as? Bool ?? false
        Sheet(title: "確認コード") {
            if prompt.body["retry"] as? Bool == true {
                Text("コードが違うようです。もう一度入れてください。").foregroundStyle(Theme.warning)
            }
            if choose {
                Text("コードの受け取り方を選んでください。")
            } else {
                Text(sms ? "電話番号に届いた6桁のコードを入れてください。" : "お使いのAppleのデバイスに表示された6桁のコードを入れてください。")
                TextField("コード", text: $code, prompt: Text("000000").foregroundStyle(Theme.edge))
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .keyboardType(.numberPad).textContentType(.oneTimeCode)
                    .multilineTextAlignment(.center)
                    .padding(12).plate(lit: true)
                    .onChange(of: code) { code = String(code.filter(\.isNumber).prefix(6)) }
                Button("続ける") { model.answer(["do": "code", "code": code]) }
                    .buttonStyle(GoldButton()).disabled(code.count < 6)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(numbers, id: \.id) { n in
                    Button("\(n.label) にSMSで送る") { model.answer(["do": "sms", "number": n.id]) }
                }
                if sms || choose {
                    Button("Appleのデバイスに送る") { model.answer(["do": "devices"]) }
                }
                if !choose {
                    Button("コードを送り直す") { model.answer(["do": "resend"]) }
                }
            }
            .buttonStyle(StoneButton())
        }
    }
}

struct CertificatesView: View {
    @Environment(Model.self) private var model
    let prompt: Prompt
    @State private var chosen: Set<String> = []

    /// Tsugi's own, but nothing here is signed with it: the iPad's as seen from the iPhone, or the other
    /// way round. Taken back, Tsugi and its games would no longer open there.
    private static func elsewhere(_ c: [String: Any]) -> Bool { c["machine"] as? String == "Tsugi" && (c["apps"] as? [String] ?? []).isEmpty }
    /// The person says that there is no such device any more.
    @State private var alone = false

    /// Whether one of the chosen certificates is the one this app is signed with.
    private func used(_ name: String) -> Bool {
        (prompt.body["certificates"] as? [[String: Any]] ?? []).contains {
            chosen.contains($0["serial"] as? String ?? "") && ($0["apps"] as? [String] ?? []).contains(name)
        }
    }

    var body: some View {
        let certificates = prompt.body["certificates"] as? [[String: Any]] ?? []
        Sheet(title: "証明書の整理") {
            Text("アプリの数ではなく、署名に使う「証明書」の数が上限です。PCで入れたときの証明書を1つ取り消して、Tsugi用の証明書を作ります。")
            Text("ふつうは最初の1回だけです。PCからまた入れ直したときは、もう一度出ます。").foregroundStyle(Theme.quiet)
            Text("取り消した証明書で入れたアプリは開けなくなります。下に名前が出るアプリは、Tsugiがすぐに署名し直します。")
                .foregroundStyle(Theme.warning)
            ForEach(Array(certificates.enumerated()), id: \.offset) { _, c in
                let serial = c["serial"] as? String ?? ""
                let apps = c["apps"] as? [String] ?? [], away = Self.elsewhere(c), kept = away && !alone
                Button {
                    if chosen.remove(serial) == nil { chosen.insert(serial) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c["machine"] as? String ?? c["name"] as? String ?? "名前なし").font(.headline)
                            if let e = c["expires"] as? Double {
                                Text("\(Date(timeIntervalSince1970: e).formatted(date: .long, time: .omitted))まで有効").font(.footnote).foregroundStyle(Theme.quiet)
                            }
                            if !apps.isEmpty {
                                Text("使用中：\(apps.joined(separator: "、"))").font(.footnote).foregroundStyle(Theme.light)
                            }
                            if away {
                                Text("ほかのiPadやiPhoneのTsugiが使っている証明書のようです。取り消すと、そちらのTsugiとアプリが開けなくなります。").font(.footnote).foregroundStyle(Theme.warning)
                            }
                        }
                        Spacer()
                        Image(systemName: kept ? "lock.fill" : chosen.contains(serial) ? "checkmark.circle.fill" : "circle").foregroundStyle(kept ? Theme.quiet : Theme.gold)
                    }
                    .padding(16).contentShape(.rect).plate(lit: chosen.contains(serial))
                    .opacity(kept ? 0.6 : 1)
                }
                .buttonStyle(.plain)
                .disabled(kept)
            }
            // A device that was given away or set up anew leaves such a one behind.
            if certificates.contains(where: Self.elsewhere) {
                Toggle("ほかの端末のTsugiは、もう使っていない", isOn: $alone).font(.footnote).tint(Theme.gold)
                    .onChange(of: alone) { if !alone { chosen.subtract(certificates.filter(Self.elsewhere).compactMap { $0["serial"] as? String }) } }
            }
            if used("Tsugi") {
                Text("Tsugi自身を先に入れ直すので、途中でTsugiが1回閉じます。故障ではありません。もう一度開いてください。追加していたゲームは、続きから自動で入れます。")
            }
            Button("選んだ証明書を取り消す") { model.answer(["revoke": Array(chosen)]) }
                .buttonStyle(GoldButton()).disabled(chosen.isEmpty)
        }
    }
}

struct TeamView: View {
    @Environment(Model.self) private var model
    let prompt: Prompt
    var body: some View {
        let teams = prompt.body["teams"] as? [[String: Any]] ?? []
        Sheet(title: "チームを選ぶ") {
            Text("PCで入れたときと同じチームを選んでください。")
            ForEach(Array(teams.enumerated()), id: \.offset) { _, t in
                Button("\(t["name"] as? String ?? "")（\(t["kind"] as? String ?? "")）") { model.answer(["id": t["id"] as? String ?? ""]) }
                    .buttonStyle(StoneButton())
            }
        }
    }
}

struct PairingView: View {
    @Environment(Model.self) private var model
    var body: some View {
        Sheet(title: "\(Phone.word)だけでペアリング", close: { model.cancel() }) {
            switch model.pairing {
            case .code(let code):
                Text("設定アプリにこのコードを入れてください。").font(.headline)
                Text(code)
                    .font(.system(size: 64, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.goldFill)
                    .frame(maxWidth: .infinity).padding(.vertical, 18).plate(lit: true)
                    .textSelection(.enabled)
            case .connected:
                Label("\(Phone.word)とつながりました。コードを待っています。", systemImage: "wave.3.right").font(.headline)
            default:
                if model.pairing == .retry {
                    Text("うまくいきませんでした。もう一度「Tsugiとペアリング」を選んでください。").foregroundStyle(Theme.warning)
                }
                Numbered(steps: [
                    "このTsugiと「設定」を、画面に並べて開きます。",
                    "設定の「プライバシーとセキュリティ」から「デベロッパモード」を開きます。",
                    "いちばん下の「Tsugiとペアリング」を選びます。",
                    "ここと通知に出る6桁のコードを、設定に入れます。",
                ])
                Text("設定だけを開いたままにすると、途中で止まることがあります。").font(.footnote).foregroundStyle(Theme.quiet)
            }
        }
    }
}

struct Numbered: View {
    var steps: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(i + 1)").font(.headline.monospacedDigit()).foregroundStyle(Theme.gold)
                    Text(step).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate()
    }
}
