import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// A page asks for files. WebKit would open iOS's file picker, which stays empty or takes the whole
/// app down on an iPad where Tsugi came from a PC. So Tsugi asks itself, with ways that hold.
struct Wanted: Identifiable {
    let id = UUID()
    var host: String
    var many: Bool
}

@MainActor @Observable
final class Hand {
    static let shared = Hand()
    private(set) var wanted: Wanted?
    @ObservationIgnored private var answer: CheckedContinuation<[URL]?, Never>?

    func ask(_ w: Wanted) async -> [URL]? {
        guard wanted == nil else { return nil }
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { wanted = w }
        return await withCheckedContinuation { answer = $0 }
    }

    /// Nothing but what the person chose for this page goes to it, and never a key to this iPad.
    func give(_ files: [URL]?) {
        let fine = files?.filter { !Self.secret($0) }
        if let files, let fine, fine.count < files.count { Browser.shared.say(Notice(kind: .word, words: "接続用ファイルはサイトに渡せません")) }
        if fine?.isEmpty == true, files?.isEmpty == false { return }
        withAnimation(.easeOut(duration: 0.2)) { wanted = nil }
        answer?.resume(returning: fine?.isEmpty == false ? fine : nil)
        answer = nil
    }

    /// A file shared to Tsugi from the Files app while a page waits for one.
    func receive(_ url: URL) {
        Task {
            guard !Self.secret(url), let got = try? await Files.bring(url) else { return give([url]) }
            give([Self.place(got, named: url.lastPathComponent, move: true)].compactMap { $0 })
        }
    }

    /// The pairing file opens this iPad. Its name may have changed, so what is in it counts as well.
    nonisolated static func secret(_ url: URL) -> Bool {
        if url.pathExtension.lowercased() == "mobiledevicepairing" { return true }
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0, size < 1 << 20, let d = try? Data(contentsOf: url),
              let p = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] else { return false }
        return ["private_key", "HostPrivateKey", "RootPrivateKey", "EscrowBag"].contains { p[$0] != nil }
    }

    /// A folder of its own, so that the file keeps its name.
    nonisolated static func place(_ url: URL, named name: String, move: Bool = false) -> URL? {
        let folder = URL.temporaryDirectory.appending(path: "hand-\(UUID().uuidString)", directoryHint: .isDirectory)
        let to = folder.appending(path: Loads.plain(name))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if move { try FileManager.default.moveItem(at: url, to: to) } else { try FileManager.default.copyItem(at: url, to: to) }
            return to
        } catch { return nil }
    }

    /// Files at hand: what was downloaded, and what lies in Tsugi's folder.
    static func near() -> [Files.Item] {
        let loads = Browser.shared.loads.all.filter { $0.state == .done }.compactMap(\.file).map {
            let v = try? $0.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return Files.Item(url: $0, size: v?.fileSize ?? 0, changed: v?.contentModificationDate ?? .distantPast)
        }
        return (loads + Files.found()).filter { !secret($0.url) }.sorted { $0.changed > $1.changed }
    }
}

/// A photo or film as a file.
struct Picked: Transferable {
    var url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try Picked(from: $0.file) }
        FileRepresentation(importedContentType: .image) { try Picked(from: $0.file) }
    }
    private init(from file: URL) throws {
        guard let url = Hand.place(file, named: file.lastPathComponent) else { throw CocoaError(.fileReadUnknown) }
        self.url = url
    }
}
