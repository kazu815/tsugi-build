import SwiftUI

struct HomeView: View {
    @Environment(Model.self) private var model
    @State private var settings = false
    @State private var signIn = false
    @State private var folder = false
    @State private var wheel = Wheel()
    /// There while the browser is behind this screen.
    @Environment(\.closeSigner) private var close

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                let wide = space.size.width > 960
                ScrollView {
                    let layout = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: 40)) : AnyLayout(VStackLayout(spacing: 28))
                    layout {
                        Hero(wheel: wheel)
                            .frame(maxWidth: wide ? 460 : 480)
                        VStack(alignment: .leading, spacing: 18) {
                            if let me = model.status.me { Misplaced(me: me) }
                            if !model.status.ready {
                                SetupList(signIn: $signIn, folder: $folder)
                            }
                            AppList(folder: $folder)
                        }
                        .frame(maxWidth: 620)
                    }
                    .padding(.horizontal, wide ? 48 : 20)
                    .padding(.vertical, wide ? 24 : 8)
                    .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: wide ? .center : .top)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background { Backdrop(wheel: wheel, light: model.status.soonest.map { Mood.of($0.days).light } ?? 0.3).ignoresSafeArea() }
            .navigationTitle("Tsugi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let close {
                    ToolbarItem(placement: .topBarLeading) { Button("ブラウザ", systemImage: "globe", action: close).accessibilityIdentifier("tobrowser") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("設定", systemImage: "gearshape") { settings = true }
                }
            }
        }
        .foregroundStyle(Theme.text)
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $signIn) { SignInView() }
        .modifier(Questions(active: !settings && !folder))
        #if targetEnvironment(simulator)
        .task {
            settings = Demo.name == "settings"
            signIn = Demo.name == "signin"
            folder = Demo.name == "folder"
            if Demo.name == "picker" { FilePicker.open() }
        }
        #endif
        .sheet(isPresented: $folder) { FolderView() }
        .onDrop(of: [.item], isTargeted: nil) { Files.drop($0) }
    }
}

/// The ring with the days left. Spun fast enough, it starts the renewal.
private struct Hero: View {
    @Environment(Model.self) private var model
    let wheel: Wheel
    @AppStorage("spun") private var spun = false

    private var days: Int { model.status.soonest?.days ?? 0 }
    private var renewing: Bool { model.job?.turns == true }
    private var burning: Double { renewing ? (model.job?.fraction ?? 0) * 7 : Double(days) }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Ring(wheel: wheel, mood: renewing ? .calm : .of(days))
                GeometryReader { space in
                    center(space.size.width * Ring.part)
                        .position(x: space.size.width / 2, y: space.size.height / 2)
                }
                .allowsHitTesting(false)
                Turning(wheel: wheel)
            }
            .aspectRatio(1, contentMode: .fit)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { wheel.place = $0 }
            .accessibilityElement()
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("ring")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if model.status.ready { model.renew() } }
            #if targetEnvironment(simulator)
            .accessibilityValue("\(Demo.runs)")
            #endif

            if model.job != nil || model.status.ready || model.status.last_run != nil { words }
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            wheel.fire = {
                spun = true
                model.renew()
            }
            arm()
            wheel.burn(burning)
            if renewing { wheel.run() }
        }
        .onChange(of: burning) { wheel.burn(burning) }
        .onChange(of: model.status.ready) { arm() }
        .onChange(of: model.job != nil) { arm() }
        .onChange(of: renewing) {
            if renewing { wheel.run() } else { wheel.finish(ok: model.worked) }
        }
        .task(id: model.status.ready) {
            // Until it has been spun once, the ring shows that it can be.
            while model.status.ready, !spun {
                try? await Task.sleep(for: .seconds(4))
                if Task.isCancelled { return }
                if !UIAccessibility.isReduceMotionEnabled { wheel.nudge() }
            }
        }
    }

    /// What it's doing or did last, and the button for those who don't spin.
    private var words: some View {
        VStack(spacing: 14) {
            if let job = model.job {
                VStack(spacing: 6) {
                    Text(job.detail.isEmpty ? job.title : job.detail)
                        .font(.headline)
                    if model.replacing {
                        Text("Tsugi自身を入れ替えます。アプリが閉じたら、もう一度開いてください。")
                            .font(.subheadline).foregroundStyle(Theme.light)
                    }
                }
                Button("中止") { model.cancel() }.buttonStyle(StoneButton())
            } else {
                line
                if model.status.ready {
                    if !spun {
                        Label("リングを勢いよくグルッと回すと、更新が始まります", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.light)
                    }
                    Button("いま更新する") { model.renew() }.buttonStyle(StoneButton())
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(minHeight: 104, alignment: .top)
        .padding(.horizontal, 44)
        // Cracks run behind the words.
        .background {
            if Theme.skin == .obsidian || Theme.skin == .comb { Ellipse().fill(EllipticalGradient(stops: [.init(color: .black.opacity(0.72), location: 0), .init(color: .black.opacity(0.6), location: 0.5), .init(color: .clear, location: 1)]))
                .padding(-26) }
        }
    }

    private func arm() { wheel.armed = model.status.ready && model.job == nil }

    private var spoken: String {
        if let job = model.job { return "\(job.title)、\(Int(job.fraction * 100))パーセント" }
        guard let app = model.status.soonest else { return "準備中" }
        return app.left <= 0 ? "期限切れ" : "残り\(app.days)日。ダブルタップで更新します"
    }

    /// `r` is the ring's radius; the free space in the middle is about 0.68 of it each way.
    @ViewBuilder private func center(_ r: Double) -> some View {
        let mood = renewing ? Mood.calm : .of(days)
        if renewing {
            number("\(Int((model.job?.fraction ?? 0) * 100))%", "RENEWING", r, mood, small: true)
        } else if let app = model.status.soonest {
            if app.left <= 0 {
                number("0", "EXPIRED", r, mood)
            } else if app.left < 86400 {
                let hours = max(1, Int(app.left / 3600))
                number("\(hours)", hours == 1 ? "HOUR LEFT" : "HOURS LEFT", r, mood)
            } else {
                number("\(app.days)", app.days == 1 ? "DAY LEFT" : "DAYS LEFT", r, mood)
            }
        } else {
            caption("SET UP", r * 1.7)
        }
    }

    private func number(_ text: String, _ unit: String, _ r: Double, _ mood: Mood, small: Bool = false) -> some View {
        VStack(spacing: r * 0.10) {
            Numeral(text: text, height: r * (small ? 0.40 : 0.66), tint: mood.numeral)
                .shadow(color: mood.glow.opacity(0.55 * (Theme.skin == .comb ? 1 : Theme.shine)), radius: r * 0.10)
            caption(unit, r)
        }
    }

    private func caption(_ text: String, _ r: Double) -> some View {
        Text(text)
            .font(Theme.legend(r * 0.085))
            .kerning(r * 0.025)
            .foregroundStyle(Theme.light)
            .lineLimit(1).fixedSize()
    }

    /// What the last renewal came to. The time below it is that of the date shown, so the two always
    /// belong together: a look that found nothing to do has none.
    @ViewBuilder private var line: some View {
        let run = model.status.last_run, app = model.status.soonest
        if let run, !run.ok {
            told(run.message, "exclamationmark.triangle.fill", Theme.warning, "最後に試したのは：\(ago(run.at))")
        } else if let app, app.left > 0 {
            told(run?.message ?? (model.status.stale ? "期限を延ばせます" : "期限はまだ十分あります"), "checkmark", Theme.text, "最後に延ばしたのは：\(ago(app.renewed))")
        } else if model.status.ready {
            Text(app == nil ? "最初の更新を始められます" : "期限が切れました。いま更新してください").font(.headline)
        }
    }

    private func told(_ words: String, _ icon: String, _ tint: Color, _ when: String) -> some View {
        VStack(spacing: 4) {
            Label(words, systemImage: icon).font(.headline).foregroundStyle(tint)
            Text(when).font(.subheadline).foregroundStyle(Theme.quiet)
        }
    }

    private func ago(_ t: Double) -> String { Date(timeIntervalSince1970: t).formatted(.relative(presentation: .named).locale(Locale(identifier: "ja_JP"))) }
}

/// What's left to do before the first renewal, shown until it's done.
private struct SetupList: View {
    @Environment(Model.self) private var model
    @Binding var signIn: Bool
    @Binding var folder: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("はじめに").font(.title3.bold())
            step(1, "接続用ファイルを読み込む", "PCのiLoaderで書き出したファイルを選びます。", done: model.status.paired) { FilePicker.open() }
            step(2, "Apple IDでサインイン", "PCで入れたときと同じApple IDを使います。", done: model.status.account != nil) { signIn = true }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate(lit: true)
    }

    private func step(_ n: Int, _ title: String, _ text: String, done: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Group {
                if done { Image(systemName: "checkmark").foregroundStyle(Theme.gold) } else { Text("\(n)").foregroundStyle(Theme.light) }
            }
            .font(.headline).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.quiet)
            }
            .opacity(done ? 0.55 : 1)
            Spacer(minLength: 8)
            if !done {
                Button(n == 1 ? "読み込む" : "サインイン", action: action).buttonStyle(StoneButton()).disabled(model.job != nil)
            }
        }
    }
}

private struct AppList: View {
    @Environment(Model.self) private var model
    @Binding var folder: Bool
    @State private var leaving: Status.App?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(model.status.apps) { row($0) }
            ForEach(Array(model.status.games.count..<max(model.status.slots, model.status.games.count)), id: \.self) { _ in
                Button { FilePicker.open() } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "plus").font(.title2.weight(.semibold)).frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ゲームを追加").font(.headline)
                            Text("IPAファイルを読み込むと、署名して入れます").font(.subheadline).foregroundStyle(Theme.quiet)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .contentShape(.rect)
                    .background { Cut().fill(Theme.skin == .liquid ? Color.primary.opacity(0.06) : Theme.skin == .lumen ? .white.opacity(0.6) : .black.opacity(0.5)) }
                    .overlay { Cut().stroke(Theme.edge.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [7, 6])) }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.light)
                .disabled(!model.status.ready || model.job != nil)
                .opacity(model.status.ready ? 1 : 0.6)
            }
        }
        .confirmationDialog("「\(leaving?.name ?? "")」の登録をやめますか？", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving) { app in
            Button("登録をやめる", role: .destructive) { model.forget(app) }
        } message: { _ in
            Text("アプリは\(Phone.word)に残りますが、期限が来ると開けなくなります。")
        }
    }

    private func row(_ app: Status.App) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                AppIcon(app: app).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(app.name).font(.headline).lineLimit(1)
                        Text(app.version).font(.footnote).foregroundStyle(Theme.quiet)
                    }
                    let until = Text(Date(timeIntervalSince1970: app.expires).formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier: "ja_JP"))) + "まで")
                        .font(.footnote.monospacedDigit()).foregroundStyle(Theme.quiet).lineLimit(1)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { DayBar(days: app.installed ? app.days : 0); until }
                        VStack(alignment: .leading, spacing: 6) { DayBar(days: app.installed ? app.days : 0); until }
                    }
                }
                Spacer(minLength: 4)
                if !app.isTsugi {
                    Menu {
                        Button("新しいIPAに差し替える", systemImage: "arrow.triangle.2.circlepath") { FilePicker.open() }
                        Button("登録をやめる", systemImage: "minus.circle", role: .destructive) { leaving = app }
                    } label: {
                        Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .accessibilityLabel("\(app.name)の操作")
                    .disabled(model.job != nil)
                }
            }
            if let problem = app.problem {
                Label(problem.message, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline).foregroundStyle(Theme.warning)
            }
        }
        .padding(16)
        .plate()
    }
}

struct AppIcon: View {
    var app: Status.App
    var body: some View {
        Group {
            if app.isTsugi, Theme.skin != .obsidian {
                Image("face-\(Theme.skin.rawValue)").resizable()
            } else if app.isTsugi {
                // The icon's own crack, drawn small.
                ZStack {
                    LinearGradient(colors: [Theme.stone, Theme.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Crack().stroke(Theme.ember.opacity(0.7), lineWidth: 6).blur(radius: 5)
                    Crack().stroke(Theme.goldFill, style: StrokeStyle(lineWidth: 3.2, lineJoin: .miter))
                }
            } else if let path = app.icon, let image = UIImage(contentsOfFile: path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.stone
                    Image(systemName: "gamecontroller.fill").font(.title2).foregroundStyle(Theme.gold)
                }
            }
        }
        .clipShape(.rect(cornerRadius: 13, style: .continuous))
        .accessibilityHidden(true)
    }

    struct Crack: Shape {
        func path(in r: CGRect) -> Path {
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
            var p = Path()
            p.addLines([at(0.72, -0.02), at(0.59, 0.25), at(0.66, 0.33), at(0.42, 0.55), at(0.51, 0.64), at(0.33, 1.02)])
            p.move(to: at(0.59, 0.25)); p.addLines([at(0.59, 0.25), at(0.32, 0.19), at(0.21, -0.02)])
            p.move(to: at(0.66, 0.33)); p.addLines([at(0.66, 0.33), at(0.86, 0.27), at(1.02, 0.31)])
            p.move(to: at(0.42, 0.55)); p.addLines([at(0.42, 0.55), at(0.19, 0.47), at(-0.02, 0.53)])
            p.move(to: at(0.51, 0.64)); p.addLines([at(0.51, 0.64), at(0.75, 0.73), at(1.02, 0.7)])
            return p
        }
    }
}

/// The look's own sign, for an empty place.
struct Emblem: View {
    var size: Double
    var body: some View {
        Group {
            switch Theme.skin {
            case .obsidian: AppIcon.Crack().stroke(Theme.goldFill, style: StrokeStyle(lineWidth: size / 30, lineJoin: .miter)).shadow(color: Theme.ember, radius: size / 8)
            case .comb: Hexagon().stroke(Theme.gold.opacity(0.7), lineWidth: 1.5)
            case .lumen: Circle().inset(by: size * 0.06).stroke(Theme.gold, lineWidth: size * 0.11)
            case .liquid: Color.clear.glassEffect(.regular, in: .circle)
            case .plain: Circle().inset(by: size * 0.06).stroke(Theme.stone, lineWidth: size * 0.08)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
