import ImageIO
import SwiftUI

/// The four looks. Signing, browser and icon change together.
enum Skin: String, CaseIterable, Identifiable {
    case obsidian, lumen, comb, liquid
    var id: String { rawValue }
    var name: String {
        switch self { case .obsidian: "黒曜石"; case .lumen: "LUMEN"; case .comb: "ハニカム"; case .liquid: "液体" }
    }
    /// The icon's name among the app's pictures; none for the one it was made with.
    var icon: String? {
        switch self { case .obsidian: nil; case .lumen: "IconLumen"; case .comb: "IconComb"; case .liquid: "IconLiquid" }
    }
    /// Whether pages change with Tsugi's own drawing instead of the system's slide.
    var turns: Bool { self == .comb || self == .liquid }
}

/// The colours of one look. The names are the first look's: `gold` is what stands out.
struct Paint {
    var top: Color, bottom: Color, stone: Color, edge: Color
    var gold: Color, light: Color, ember: Color
    var text: Color, quiet: Color, warning: Color
    /// On something filled with `gold`.
    var ink: Color
    /// A field to write in, and the bars behind it.
    var well: Color, bar: [Color], strip: Color, panel: Color
    /// How strongly `ember` shines around things. Bright looks have shadows instead.
    var shine: Double

    static let obsidian = Paint(
        top: Color(hex: 0x12151C), bottom: Color(hex: 0x07080B), stone: Color(hex: 0x2B303C), edge: Color(hex: 0x4A5163),
        gold: Color(hex: 0xF0B849), light: Color(hex: 0xFFE7A3), ember: Color(hex: 0xFF6A12),
        text: Color(hex: 0xF4F1EA), quiet: Color(hex: 0xA3A9B8), warning: Color(hex: 0xFF8A5C), ink: Color(hex: 0x1A1206),
        well: .black.opacity(0.45), bar: [Color(hex: 0x171B24), Color(hex: 0x0B0D12)], strip: Color(hex: 0x0B0D12), panel: Color(hex: 0x0E1117), shine: 1)

    static let lumen = Paint(
        top: Color(hex: 0xFFFFFF), bottom: Color(hex: 0xF3F5F9), stone: Color(hex: 0xE6E9F1), edge: Color(hex: 0xC3C9D6),
        gold: Color(hex: 0x1F3BFF), light: Color(hex: 0x1F3BFF), ember: Color(hex: 0x1F3BFF),
        text: Color(hex: 0x11141B), quiet: Color(hex: 0x5D6473), warning: Color(hex: 0xC4320A), ink: .white,
        well: Color(hex: 0xEDF0F6), bar: [.white, .white], strip: Color(hex: 0xF3F5F9), panel: .white, shine: 0)

    static let comb = Paint(
        top: Color(hex: 0x0A0E16), bottom: Color(hex: 0x04060A), stone: Color(hex: 0x141B28), edge: Color(hex: 0x2C3A52),
        gold: Color(hex: 0x4DA3FF), light: Color(hex: 0xBFE0FF), ember: Color(hex: 0x1C5CFF),
        text: Color(hex: 0xE9F1FB), quiet: Color(hex: 0x8C9BB2), warning: Color(hex: 0xFF8A6B), ink: Color(hex: 0x02060F),
        well: .black.opacity(0.5), bar: [Color(hex: 0x0A0E16), Color(hex: 0x070A10)], strip: Color(hex: 0x070A10), panel: Color(hex: 0x080C13), shine: 0.45)

    /// Glass has no colour of its own; its words follow what is behind it.
    static func liquid(_ day: Bool) -> Paint {
        Paint(
            top: day ? Color(hex: 0xF4F6FA) : Color(hex: 0x10141D), bottom: day ? Color(hex: 0xE9ECF2) : Color(hex: 0x0A0C12), stone: Color.primary.opacity(0.12), edge: Color.primary.opacity(0.22),
            gold: day ? Color(hex: 0x0064E0) : Color(hex: 0x6FBCFF), light: .primary, ember: .black,
            text: .primary, quiet: .secondary, warning: day ? Color(hex: 0xB3340B) : Color(hex: 0xFF9C78), ink: .white,
            well: .clear, bar: [.clear, .clear], strip: .clear, panel: .clear, shine: 0)
    }
}

/// Which look is on, and what lies behind the glass.
@MainActor @Observable
final class Look {
    static let shared = Look()

    private(set) var skin: Skin
    /// The photo behind the glass is a bright one.
    private(set) var day = false
    /// Tsugi's own dark picture while this is nil.
    private(set) var photo: UIImage?
    private(set) var place = Placement()

    private static let key = "skin", spot = "wall.place", tone = "wall.day"
    private static let file = URL.applicationSupportDirectory.appending(path: "wall.jpg")

    private init() {
        let kept = UserDefaults.standard
        skin = kept.string(forKey: Self.key).flatMap(Skin.init) ?? .obsidian
        if let image = UIImage(contentsOfFile: Self.file.path) {
            photo = image
            day = kept.bool(forKey: Self.tone)
            place = kept.data(forKey: Self.spot).flatMap { try? JSONDecoder().decode(Placement.self, from: $0) } ?? Placement()
        }
    }

    var paint: Paint {
        switch skin { case .obsidian: .obsidian; case .lumen: .lumen; case .comb: .comb; case .liquid: .liquid(day) }
    }
    var scheme: ColorScheme { skin == .lumen || (skin == .liquid && day) ? .light : .dark }

    func wear(_ new: Skin) {
        guard new != skin else { return }
        withAnimation(.easeInOut(duration: 0.35)) { skin = new }
        UserDefaults.standard.set(new.rawValue, forKey: Self.key)
        for t in Browser.shared.tabs { t.dress() }
        icon()
    }

    /// The icon on the Home Screen follows; iPadOS tells the person itself that it has changed.
    /// iPadOS holds the whole app still when it is asked for the icon's name, or for another icon,
    /// before the last change is through. So Tsugi keeps the name itself and asks for one at a time.
    private func icon() {
        let want = skin.icon ?? "", app = UIApplication.shared, kept = UserDefaults.standard
        guard !changing, app.supportsAlternateIcons, kept.string(forKey: Self.worn) != want else { return }
        changing = true
        app.setAlternateIconName(want.isEmpty ? nil : want) { wrong in
            Task { @MainActor in
                self.changing = false
                guard wrong == nil else { return }
                kept.set(want, forKey: Self.worn)
                if (self.skin.icon ?? "") != want { self.icon() }
            }
        }
    }
    @ObservationIgnored private var changing = false
    private static let worn = "skin.icon"

    // MARK: What lies behind the glass

    /// Takes a photo. It is kept on this iPad only, not in a backup either, and no larger than needed.
    func take(_ data: Data) async -> Bool {
        let made = await Task.detached { () -> (Data, CGImage)? in
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 3200] as [CFString: Any]
            guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let small = UIImage(cgImage: image).jpegData(compressionQuality: 0.88) else { return nil }
            return (small, image)
        }.value
        guard let made else { return false }
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try made.0.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var file = Self.file, values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        } catch { return false }
        photo = UIImage(cgImage: made.1)
        put(Placement())
        return true
    }

    func put(_ new: Placement) {
        place = new
        guard let photo else { return }
        day = Self.bright(photo, new)
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: Self.spot)
        UserDefaults.standard.set(day, forKey: Self.tone)
    }

    func clear() {
        photo = nil
        place = Placement()
        day = false
        try? FileManager.default.removeItem(at: Self.file)
        for k in [Self.spot, Self.tone] { UserDefaults.standard.removeObject(forKey: k) }
    }

    /// Whether dark words read better on what shows of the photo.
    private static func bright(_ photo: UIImage, _ place: Placement) -> Bool {
        let n = 24, room = CGSize(width: n, height: n)
        var dots = [UInt8](repeating: 0, count: n * n)
        guard let image = photo.cgImage, let c = CGContext(data: &dots, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
        let f = place.frame(of: photo.size, in: room)
        c.interpolationQuality = .medium
        c.draw(image, in: CGRect(x: f.minX, y: room.height - f.maxY, width: f.width, height: f.height))
        // White holds up longer than black: only a photo that is bright nearly everywhere counts.
        let light = dots.map { Double($0) / 255 }.sorted()
        return light[light.count / 4] > 0.42 && light[light.count / 2] > 0.6
    }
}
