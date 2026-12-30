import ImageIO
import SwiftUI
import UIKit

/// The sites' own small pictures. They come from the sites themselves, over https and without
/// cookies; nobody else is asked, because that would tell them where one has been.
@MainActor @Observable
final class Icons {
    static let shared = Icons()
    private var known: [String: UIImage] = [:]
    @ObservationIgnored private var asked: [String: Date] = [:]
    @ObservationIgnored private let folder = Memory.folder.appending(path: "Icons", directoryHint: .isDirectory)

    private init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func file(_ host: String) -> URL {
        // A host holds only letters, digits, dots and hyphens; anything else has no file.
        folder.appending(path: host.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" } + ".png")
    }

    func known(_ host: String) -> UIImage? {
        if host.isEmpty { return nil }
        if let i = known[host] { return i }
        guard let i = UIImage(contentsOfFile: file(host).path(percentEncoded: false)) else { return nil }
        known[host] = i
        return i
    }

    /// Looks through what a page offers. Kept for later, unless the tab is a private one.
    func find(_ host: String, _ offers: [String], keep: Bool) async -> UIImage? {
        if keep, let i = known(host) { return i }
        if keep {
            guard asked[host].map({ $0 < .now - 3600 }) ?? true else { return nil }
            asked[host] = .now
        }
        for o in offers.prefix(4) {
            guard let url = URL(string: o), Self.fine(url), let image = await Self.fetch(url) else { continue }
            if keep {
                known[host] = image
                try? image.pngData()?.write(to: file(host), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            return image
        }
        return nil
    }

    /// Forgets the icons of sites that are in nobody's list any more: they'd give away a history
    /// that was deleted.
    func prune(_ keep: Set<String>) {
        known = known.filter { keep.contains($0.key) }
        asked = [:]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let names = Set(keep.map { file($0).lastPathComponent })
        for f in files where !names.contains(f.lastPathComponent) { try? FileManager.default.removeItem(at: f) }
    }

    /// Only the open web: a page mustn't make Tsugi knock on doors in the person's own network.
    nonisolated static func fine(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user() == nil, let host = url.host()?.lowercased(), host.contains("."), !host.contains(":") else { return false }
        let last = host.split(separator: ".").last.map(String.init) ?? ""
        return last.contains(where: \.isLetter) && !["local", "localhost", "internal", "lan", "home", "arpa"].contains(last)
    }

    private final class Guide: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            request.url.map(Icons.fine) == true ? request : nil
        }
    }

    private nonisolated static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieAcceptPolicy = .never
        c.httpShouldSetCookies = false
        c.urlCache = nil
        c.timeoutIntervalForResource = 10
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.2 Safari/605.1.15"]
        return URLSession(configuration: c, delegate: Guide(), delegateQueue: nil)
    }()

    private nonisolated static func fetch(_ url: URL) async -> UIImage? {
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        // An .ico holds several sizes.
        var best = 0, most = 0
        for i in 0..<min(12, CGImageSourceGetCount(source)) {
            let w = ((CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any])?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            if w > most { (best, most) = (i, w) }
        }
        guard most >= 16 else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 96] as [CFString: Any]
        return CGImageSourceCreateThumbnailAtIndex(source, best, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
