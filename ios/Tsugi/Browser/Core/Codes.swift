import CoreImage
import Foundation
import Vision

/// Reads a QR code out of a picture, on the device.
enum Codes {
    private struct Hit { var said: String; var far: Double }

    /// What it says; of several the one nearest to `near`, in parts of the picture from its upper left.
    nonisolated static func read(_ image: CGImage, near: CGPoint = CGPoint(x: 0.5, y: 0.5)) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            let w = Double(image.width), h = Double(image.height)
            guard w > 20, h > 20 else { return nil }
            func far(_ b: CGRect) -> Double { hypot(b.midX - near.x, 1 - b.midY - near.y) }
            var hits: [Hit] = []
            let old = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
            for f in old?.features(in: CIImage(cgImage: image)) ?? [] {
                guard let q = f as? CIQRCodeFeature, let s = q.messageString, !s.isEmpty else { continue }
                hits.append(Hit(said: s, far: far(CGRect(x: q.bounds.minX / w, y: q.bounds.minY / h, width: q.bounds.width / w, height: q.bounds.height / h))))
            }
            if hits.isEmpty {
                // The newer one also reads those that are round, coloured or have a picture in the middle.
                let ask = VNDetectBarcodesRequest()
                ask.symbologies = [.qr, .microQR]
                try? VNImageRequestHandler(cgImage: image).perform([ask])
                for r in ask.results ?? [] { if let s = r.payloadStringValue, !s.isEmpty { hits.append(Hit(said: s, far: far(r.boundingBox))) } }
            }
            return hits.min { $0.far < $1.far }.map { String($0.said.prefix(4000)) }
        }.value
    }

    /// An address of the web. Everything else a code can hold is only shown, never done.
    nonisolated static func link(_ said: String) -> URL? {
        let s = said.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.contains(where: \.isNewline), let u = URL(string: s), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https", u.host()?.isEmpty == false else { return nil }
        return u
    }
}
