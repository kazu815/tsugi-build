import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ways for a file to get into Tsugi. iOS's file picker stays empty in some apps that were
/// installed from a PC when it's asked to open files where they are; asked for a copy, it works.
/// Tsugi's own folder and dropping a file on the screen don't need the picker at all.
enum Files {
    struct Item: Identifiable, Equatable {
        var url: URL
        var size: Int
        var changed: Date
        var id: String { "\(url.lastPathComponent) \(changed.timeIntervalSince1970)" }
        var name: String { url.lastPathComponent }
        /// Connection files are small, games aren't.
        var small: Bool { size < 1 << 20 }
    }

    private static let note = "ここにファイルを置いてください.txt"

    /// The Files app shows Tsugi's folder only once something is in it.
    static func prepare() {
        let url = URL.documentsDirectory.appending(path: note)
        guard !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try? Data("接続用ファイル（pairingFile.plist）や、ゲームのIPAをこのフォルダに置いて、Tsugiを開いてください。\n".utf8).write(to: url)
    }

    /// What has been put into the folder, newest first.
    static func found() -> [Item] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        // Files that were sent with "open in" land in Inbox.
        return [URL.documentsDirectory, .documentsDirectory.appending(path: "Inbox")].flatMap { folder in
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
        }.compactMap { url in
            guard url.lastPathComponent != note, let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true else { return nil }
            return Item(url: url, size: v.fileSize ?? 0, changed: v.contentModificationDate ?? .distantPast)
        }.sorted { $0.changed > $1.changed }
    }

    /// Brings a file to a place of its own that the engine can read.
    static func bring(_ url: URL) async throws -> URL {
        let copy = URL.temporaryDirectory.appending(path: UUID().uuidString)
        do {
            try await Task.detached {
                let open = url.startAccessingSecurityScopedResource()
                defer { if open { url.stopAccessingSecurityScopedResource() } }
                // Waits for files that are still in iCloud.
                var failed: NSError?, result: Error?
                NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &failed) { from in
                    do { try FileManager.default.copyItem(at: from, to: copy) } catch { result = error }
                }
                if let failed { throw failed }
                if let result { throw result }
            }.value
        } catch {
            throw EngineError(code: "no_file", message: "ファイルを開けませんでした。「ファイル」アプリで「この\(Phone.word)内」の「Tsugi」フォルダに入れてから、もう一度読み込んでください。", detail: "\(error)")
        }
        return copy
    }

    /// Takes whatever is dropped on the screen, for instance from the Files app beside it.
    @MainActor static func drop(_ providers: [NSItemProvider]) -> Bool {
        guard let p = providers.first, p.hasItemConformingToTypeIdentifier(UTType.item.identifier) else { return false }
        let name = p.suggestedName ?? "file"
        _ = p.loadFileRepresentation(for: .item) { url, _, _ in
            // The file is gone when this returns.
            guard let url else { return }
            let copy = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)-\(name)")
            guard (try? FileManager.default.copyItem(at: url, to: copy)) != nil else { return }
            Task { @MainActor in Model.shared.take(copy, remove: true) }
        }
        return true
    }
}

/// iOS's file picker, asked for a copy.
@MainActor
final class FilePicker: NSObject, UIDocumentPickerDelegate {
    private static var current: FilePicker?
    private let action: (URL) -> Void

    private init(_ action: @escaping (URL) -> Void) { self.action = action }

    /// Any file can be picked: what it is shows from its contents, not from its name.
    static func open() { open { Model.shared.take($0, remove: true) } }

    static func open(_ action: @escaping (URL) -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.shouldShowFileExtensions = true
        picker.allowsMultipleSelection = false
        let owner = FilePicker(action)
        picker.delegate = owner
        current = owner
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        Self.current = nil
        guard let url = urls.first else { return }
        // What comes of it may need a sheet, which can show only when the picker is gone.
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            action(url)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { Self.current = nil }
}
