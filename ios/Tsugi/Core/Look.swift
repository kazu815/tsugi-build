import ImageIO
import SwiftUI

/// The five looks. Signing, browser and icon change together.
enum Skin: String, CaseIterable, Identifiable {
    case obsidian, lumen, comb, liquid, plain
    var id: String { rawValue }
    var name: String {
        switch self { case .obsidian: "黒曜石"; case .lumen: "LUMEN"; case .comb: "ハニカム"; case .liquid: "液体"; case .plain: "シンプル" }
    }
    /// The icon's name among the app's pictures; none for the one it was made with.
    var icon: String? {
        switch self { case .obsidian: nil; case .lumen: "IconLumen"; case .comb: "IconComb"; case .liquid: "IconLiquid"; case .plain: nil }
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

    /// The bar lies on the page's colour. On one that is bright where the look is dark, or the other
    /// way round, its words and keys take these instead.
    static let obsidianDay = Paint(
        top: .white, bottom: Color(hex: 0xF2F1ED), stone: Color(hex: 0xDEDCD4), edge: Color(hex: 0xA9A494),
        gold: Color(hex: 0x8A5A00), light: Color(hex: 0x6B4700), ember: Color(hex: 0xFF9A3D),
        text: Color(hex: 0x16140F), quiet: Color(hex: 0x57534A), warning: Color(hex: 0xB3340B), ink: .white,
        well: .black.opacity(0.07), bar: [.white, Color(hex: 0xF2F1ED)], strip: Color(hex: 0xF2F1ED), panel: .white, shine: 0)
    static let combDay = Paint(
        top: .white, bottom: Color(hex: 0xEFF3F9), stone: Color(hex: 0xD8E1EE), edge: Color(hex: 0x9FB0C8),
        gold: Color(hex: 0x0A5FCC), light: Color(hex: 0x084A9E), ember: Color(hex: 0x4DA3FF),
        text: Color(hex: 0x0C131E), quiet: Color(hex: 0x4C5A70), warning: Color(hex: 0xB3340B), ink: .white,
        well: .black.opacity(0.07), bar: [.white, Color(hex: 0xEFF3F9)], strip: Color(hex: 0xEFF3F9), panel: .white, shine: 0)
    static let lumenNight = Paint(
        top: Color(hex: 0x2A2F3B), bottom: Color(hex: 0x12151C), stone: Color(hex: 0x2A2F3B), edge: Color(hex: 0x545C6E),
        gold: Color(hex: 0x9AA8FF), light: Color(hex: 0xB9C3FF), ember: Color(hex: 0x9AA8FF),
        text: Color(hex: 0xF3F5FA), quiet: Color(hex: 0xAEB5C5), warning: Color(hex: 0xFF9C78), ink: Color(hex: 0x0B1020),
        well: .white.opacity(0.10), bar: [Color(hex: 0x1A1E27), Color(hex: 0x12151C)], strip: Color(hex: 0x12151C), panel: Color(hex: 0x1A1E27), shine: 0)

    /// One that follows what it lies on.
    static func either(_ day: Paint, _ night: Paint) -> Paint {
        func c(_ k: KeyPath<Paint, Color>) -> Color {
            let a = UIColor(day[keyPath: k]), b = UIColor(night[keyPath: k])
            return Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? a : b })
        }
        let night2 = night.bar, day2 = day.bar
        return Paint(
            top: c(\.top), bottom: c(\.bottom), stone: c(\.stone), edge: c(\.edge), gold: c(\.gold), light: c(\.light), ember: c(\.ember),
            text: c(\.text), quiet: c(\.quiet), warning: c(\.warning), ink: c(\.ink), well: c(\.well),
            bar: zip(day2, night2).map { x, y in let (a, b) = (UIColor(x), UIColor(y)); return Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? a : b }) },
            strip: c(\.strip), panel: c(\.panel), shine: 0)
    }
    /// The look's own strength of light stays.
    private func shining(_ s: Double) -> Paint { var p = self; p.shine = s; return p }
    /// The plain look has no colour: paper by day, slate by night, as the device is set.
    private static let day = Paint(
        top: .white, bottom: .white, stone: Color(hex: 0xE6E6EA), edge: Color(hex: 0xC4C4CB),
        gold: Color(hex: 0x1B1B1E), light: Color(hex: 0x1B1B1E), ember: Color(hex: 0x1B1B1E),
        text: Color(hex: 0x1B1B1E), quiet: Color(hex: 0x6B6B72), warning: Color(hex: 0xC0272D), ink: .white,
        well: Color(hex: 0xF2F2F4), bar: [.white, .white], strip: .white, panel: .white, shine: 0)
    private static let night = Paint(
        top: Color(hex: 0x111113), bottom: Color(hex: 0x111113), stone: Color(hex: 0x3A3A42), edge: Color(hex: 0x55555F),
        gold: Color(hex: 0xF1F1F3), light: Color(hex: 0xF1F1F3), ember: Color(hex: 0xF1F1F3),
        text: Color(hex: 0xF1F1F3), quiet: Color(hex: 0x9B9BA3), warning: Color(hex: 0xFF8A86), ink: Color(hex: 0x111113),
        well: Color(hex: 0x1F1F23), bar: [Color(hex: 0x111113), Color(hex: 0x111113)], strip: Color(hex: 0x111113), panel: Color(hex: 0x2C2C32), shine: 0)
    static let plain = either(day, night)
    static let stone = either(obsidianDay, obsidian).shining(1)
    static let paper = either(lumen, lumenNight)
    static let cells = either(combDay, comb).shining(0.45)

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
        Panes.plain = skin == .plain
        if let image = UIImage(contentsOfFile: Self.file.path) {
            photo = image
            day = kept.bool(forKey: Self.tone)
            place = kept.data(forKey: Self.spot).flatMap { try? JSONDecoder().decode(Placement.self, from: $0) } ?? Placement()
        }
    }

    var paint: Paint {
        switch skin { case .obsidian: .stone; case .lumen: .paper; case .comb: .cells; case .liquid: Self.glass[day ? 1 : 0]; case .plain: .plain }
    }
    /// Dark glass and bright glass. What stands out on them goes by what they lie on.
    private static let glass: [Paint] = {
        func pair(_ k: KeyPath<Paint, Color>) -> Color {
            let a = UIColor(Paint.liquid(true)[keyPath: k]), b = UIColor(Paint.liquid(false)[keyPath: k])
            return Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? a : b })
        }
        return [false, true].map { day in
            var p = Paint.liquid(day)
            (p.gold, p.warning) = (pair(\.gold), pair(\.warning))
            return p
        }
    }()
    var scheme: ColorScheme { skin == .plain ? system : skin == .lumen || (skin == .liquid && day) ? .light : .dark }
    /// What the looks ask for; the plain one leaves it to the device.
    var wanted: ColorScheme? { skin == .plain ? nil : scheme }
    /// How the device is set. Followed while the plain look is on (TsugiApp.swift).
    private(set) var system: ColorScheme = UIScreen.main.traitCollection.userInterfaceStyle == .light ? .light : .dark
    func device(_ now: ColorScheme) {
        guard skin == .plain, now != system else { return }
        system = now
        for t in Browser.shared.tabs { t.dress() }
    }

    func wear(_ new: Skin) {
        guard new != skin else { return }
        // Halves only in the plain look; how the pages shared the screen before is kept and comes back with it.
        Panes.plain = new == .plain
        if new == .plain { system = UIScreen.main.traitCollection.userInterfaceStyle == .light ? .light : .dark }
        let feet = (skin == .plain) != (new == .plain)
        withAnimation(.easeInOut(duration: 0.35)) { skin = new }
        if feet { Browser.shared.reshape() }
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
