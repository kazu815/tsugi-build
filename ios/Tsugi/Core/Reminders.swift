import UserNotifications

/// Warnings for the case the daily renewal has stopped working. They are set ahead for the day
/// the first signature runs out and moved back by every renewal, so they come even if Tsugi
/// never gets to run.
enum Reminders {
    static func ask() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// One word, two days before the first app runs out, for all of them together. Each renewal
    /// moves it on, so whoever uses Tsugi now and then never sees it.
    static func plan(for status: Status) async {
        let center = UNUserNotificationCenter.current(), id = "expiry"
        let old = ["expiry-3", "expiry-2", "expiry-1"]
        center.removePendingNotificationRequests(withIdentifiers: old + [id])
        center.removeDeliveredNotifications(withIdentifiers: old)
        guard let app = status.soonest else { return }
        let wait = app.left - 2 * 86400
        // Already within the two days: what was said stays until the dates are new.
        guard wait > 60 else { return }
        center.removeDeliveredNotifications(withIdentifiers: [id])
        guard status.ready else { return }
        let names = status.apps.filter { $0.installed && $0.expires < app.expires + 43200 }.map(\.name)
        let content = UNMutableNotificationContent()
        content.title = "アプリの期限が残り2日です"
        content.body = "\(names.joined(separator: "、"))が開けなくなる前に、Wi-FiにつないでTsugiを開いてください。"
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
    }

    static func show(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    static func clear(id: String) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Shows the pairing code as a banner over Tsugi too.
final class Banners: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Banners()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
