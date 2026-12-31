import Foundation
import UIKit
import os

/// What went wrong, as the engine puts it.
struct EngineError: LocalizedError, Equatable {
    var code: String
    var message: String
    var detail: String
    // The engine speaks of the iPad, wherever it runs.
    var errorDescription: String? { message.replacing("iPad", with: Phone.word) }
    var cancelled: Bool { code == "cancelled" }
}

/// A question the engine waits on.
struct Prompt: Identifiable {
    let id: UInt64
    let kind: String
    let body: [String: Any]
}

/// The Rust engine: JSON in, JSON out, events in between.
final class Engine: @unchecked Sendable {
    static let shared = Engine()

    private struct State {
        var next: UInt64 = 1
        var waiting: [UInt64: CheckedContinuation<Data, Error>] = [:]
        var listeners: [UUID: @Sendable ([String: Any]) -> Void] = [:]
    }
    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    static let folder: URL = {
        var url = URL.applicationSupportDirectory.appending(path: "Tsugi", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // Keys and tokens for this iPad only: they stay out of backups.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }()

    private init() {
        let options: [String: Any] = [
            "folder": Self.folder.path(percentEncoded: false),
            "bundle": Bundle.main.bundlePath,
            "device_name": UIDevice.current.name,
        ]
        let json = String(decoding: try! JSONSerialization.data(withJSONObject: options), as: UTF8.self)
        // The engine may already speak while it starts, so it gets `self`: asking for `shared`
        // before this returns would end the app.
        _ = tsugi_start(json, { context, text in
            guard let context, let text else { return }
            Unmanaged<Engine>.fromOpaque(context).takeUnretainedValue().receive(Data(String(cString: text).utf8))
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    /// Listens to log lines, progress, pairing and prompts until `stop` is called with the token.
    func listen(_ action: @escaping @Sendable ([String: Any]) -> Void) -> UUID {
        let id = UUID()
        state.withLockUnchecked { $0.listeners[id] = action }
        return id
    }

    func stop(_ id: UUID) {
        state.withLockUnchecked { _ = $0.listeners.removeValue(forKey: id) }
    }

    private func receive(_ data: Data) {
        guard let event = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        if event["type"] as? String == "result" {
            let id = (event["call"] as? NSNumber)?.uint64Value ?? 0
            let waiting = state.withLockUnchecked { $0.waiting.removeValue(forKey: id) }
            if let e = event["error"] as? [String: Any] {
                waiting?.resume(throwing: EngineError(
                    code: e["code"] as? String ?? "other",
                    message: e["message"] as? String ?? "うまくいきませんでした。",
                    detail: e["detail"] as? String ?? ""))
            } else {
                let ok = event["ok"] as? [String: Any] ?? [:]
                waiting?.resume(returning: (try? JSONSerialization.data(withJSONObject: ok)) ?? Data("{}".utf8))
            }
            return
        }
        for listener in state.withLockUnchecked({ Array($0.listeners.values) }) { listener(event) }
    }

    /// Runs one request to its end. Cancelling the task stops the engine's work too.
    @discardableResult
    func call(_ name: String, _ arguments: [String: Any] = [:]) async throws -> Data {
        var request = arguments
        request["do"] = name
        let json = String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
        let id = state.withLockUnchecked { s in
            defer { s.next += 1 }
            return s.next
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                state.withLockUnchecked { $0.waiting[id] = continuation }
                tsugi_call(id, json)
            }
        } onCancel: {
            tsugi_cancel(id)
        }
    }

    func answer(_ prompt: UInt64, _ value: [String: Any]?) {
        let json = value.flatMap { try? JSONSerialization.data(withJSONObject: $0) }.map { String(decoding: $0, as: UTF8.self) }
        tsugi_answer(prompt, json ?? "null")
    }
}

/// The engine's own account of how things stand.
struct Status: Decodable, Equatable {
    struct Account: Decodable, Equatable { var email: String; var team: String }
    struct Pairing: Decodable, Equatable { var direct = false; var loopback = false }
    struct Problem: Decodable, Equatable { var at: Double; var message: String; var detail: String }
    struct Run: Decodable, Equatable { var at: Double; var ok: Bool; var message: String; var route: String? }
    struct App: Decodable, Equatable, Identifiable {
        var id: String
        var name: String
        var version: String
        var `self`: Bool
        var expires: Double
        var renewed: Double
        var installed: Bool
        var icon: String?
        var problem: Problem?

        var isTsugi: Bool { self.`self` }
        var left: TimeInterval { expires - Date.now.timeIntervalSince1970 }
        /// Whole days, rounded up: a fresh signature shows seven.
        var days: Int { max(0, min(7, Int((left / 86400).rounded(.up)))) }
    }
    /// How this copy of Tsugi is signed.
    struct Me: Decodable, Equatable { var bundle: String; var app_id: String; var team: String; var warning: String? }
    var me: Me?
    var account: Account?
    var pairing = Pairing()
    var slots = 2
    var apps: [App] = []
    var last_run: Run?
    var pending: Bool?

    var games: [App] { apps.filter { !$0.isTsugi } }
    var paired: Bool { pairing.direct || pairing.loopback }
    var ready: Bool { account != nil && paired }
    /// Whether a day of an app's week is almost gone, by the date it really stops at. The engine
    /// goes by the same (`due` in engine.rs).
    var stale: Bool { apps.contains { $0.installed && $0.left <= 7 * 86400 - 20 * 3600 } }
    /// The app that runs out first decides.
    var soonest: App? { apps.filter(\.installed).min { $0.expires < $1.expires } }
}

struct RenewResult: Decodable {
    var ok: Bool
    var message: String
    var soonest: Double?
}
