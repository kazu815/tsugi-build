import AppIntents
import BackgroundTasks
import Foundation

/// The renewal nobody watches: from a Shortcuts automation, or when iOS gives Tsugi some time.
enum Daily {
    static let short = "tsugi.renew.short"
    static let long = "tsugi.renew.long"

    /// Does nothing when today's renewal is done already.
    static func renew() async throws -> RenewResult {
        let data = try await Engine.shared.call("renew", ["force": false, "ask": false])
        let result = try JSONDecoder().decode(RenewResult.self, from: data)
        await Model.shared.refresh()
        return result
    }

    static func register() {
        for id in [short, long] {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
                schedule()
                let work = Task {
                    let result = try? await renew()
                    task.setTaskCompleted(success: result?.ok == true)
                }
                task.expirationHandler = { work.cancel() }
            }
        }
    }

    /// iOS decides when, and may not at all: the automation is what makes it daily.
    static func schedule() {
        let quick = BGAppRefreshTaskRequest(identifier: short)
        quick.earliestBeginDate = .now + 6 * 3600
        try? BGTaskScheduler.shared.submit(quick)
        let slow = BGProcessingTaskRequest(identifier: long)
        slow.requiresNetworkConnectivity = true
        slow.earliestBeginDate = .now + 12 * 3600
        try? BGTaskScheduler.shared.submit(slow)
    }
}

struct RenewIntent: LongRunningIntent {
    static let title: LocalizedStringResource = "アプリの期限を延ばす"
    static let description = IntentDescription("Tsugiと、登録したアプリの署名を更新します。1日1回のオートメーションに入れて使います。")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = try await performBackgroundTask {
            progress.totalUnitCount = 100
            progress.localizedDescription = "アプリの期限を延ばしています"
            let progress = progress
            let listener = Engine.shared.listen { event in
                guard event["type"] as? String == "progress", let f = event["fraction"] as? Double else { return }
                progress.completedUnitCount = Int64(f * 100)
                if let app = event["app"] as? String { progress.localizedAdditionalDescription = app }
            }
            defer { Engine.shared.stop(listener) }
            // Asking Apple can take a while with nothing to report; iOS ends work that looks stuck.
            let pulse = Task {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(2))
                    if progress.completedUnitCount < 45 { progress.completedUnitCount += 1 }
                }
            }
            defer { pulse.cancel() }
            let result = try await Daily.renew()
            progress.completedUnitCount = 100
            // The date itself, so that nobody has to take "done" on trust.
            let until = result.soonest.map { "いちばん早い期限は" + Date(timeIntervalSince1970: $0).formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier: "ja_JP"))) + "です。" } ?? ""
            return result.message + until
        }
        return .result(value: message, dialog: "\(message)")
    }
}

struct TsugiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RenewIntent(), phrases: ["\(.applicationName)で期限を延ばす"], shortTitle: "期限を延ばす", systemImageName: "bolt.fill")
    }
}
