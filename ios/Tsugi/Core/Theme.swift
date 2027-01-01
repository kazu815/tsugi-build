import CoreText
import SwiftUI

/// The colours of the look that is on. The names come from the first one, obsidian and gold.
@MainActor
enum Theme {
    static var skin: Skin { Look.shared.skin }
    private static var paint: Paint { Look.shared.paint }
    static var top: Color { paint.top }
    static var bottom: Color { paint.bottom }
    static var stone: Color { paint.stone }
    static var edge: Color { paint.edge }
    static var gold: Color { paint.gold }
    static var light: Color { paint.light }
    static var ember: Color { paint.ember }
    static var text: Color { paint.text }
    static var quiet: Color { paint.quiet }
    static var warning: Color { paint.warning }
    static var ink: Color { paint.ink }
    static var well: Color { paint.well }
    static var bar: [Color] { paint.bar }
    static var strip: Color { paint.strip }
    static var panel: Color { paint.panel }
    static var shine: Double { paint.shine }
    /// A tab that is open.
    static var chip: Color { skin == .lumen ? paint.top : paint.stone }

    static var goldFill: LinearGradient {
        let c = paint
        return LinearGradient(colors: skin == .liquid ? [c.text, c.text] : [skin == .lumen ? c.gold : c.light, c.gold], startPoint: .top, endPoint: .bottom)
    }
    /// The light around something, as strong as the look allows.
    static func aura(_ strength: Double) -> Color { ember.opacity(strength * shine) }

    /// Large numbers and the letters on favourites.
    static func digits(_ size: Double, _ weight: Font.Weight = .semibold) -> Font {
        switch skin {
        case .obsidian: .system(size: size, weight: .black).width(.expanded)
        case .lumen: .system(size: size, weight: .bold)
        case .comb: .custom("Tomorrow-Medium", fixedSize: size)
        case .liquid: .system(size: size, weight: weight, design: .rounded)
        case .plain: .system(size: size, weight: .bold)
        }
    }

    /// The small line under a large number.
    static func legend(_ size: Double) -> Font {
        switch skin {
        case .obsidian: .system(size: size, weight: .semibold).width(.expanded)
        case .comb: .custom("Tomorrow-Medium", fixedSize: size)
        default: .system(size: size, weight: .semibold)
        }
    }

    /// Before the first screen.
    static func prepare() {
        if let font = Bundle.main.url(forResource: "Tomorrow-Medium", withExtension: "ttf") { CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil) }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// The outline of everything flat. Stone has one corner taken off; the other looks round theirs or,
/// in the honeycomb, take off two.
struct Cut: Shape {
    var corner: CGFloat = 18
    var skin: Skin
    @MainActor init(corner: CGFloat = 18) { (self.corner, skin) = (corner, Theme.skin) }

    func path(in r: CGRect) -> Path {
        if corner <= 0 { return Path(r) }
        if skin == .lumen || skin == .liquid || skin == .plain {
            return Path(roundedRect: r, cornerRadius: min(corner * (skin == .liquid ? 1.35 : 1), r.width / 2, r.height / 2), style: .continuous)
        }
        let c = min(corner, r.width / 3, r.height / 3), s: CGFloat = skin == .comb ? 0 : 6
        var p = Path()
        p.move(to: CGPoint(x: r.minX + s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + s))
        p.closeSubpath()
        return p
    }
}

/// A cell of the honeycomb, standing on its point.
struct Hexagon: Shape {
    func path(in r: CGRect) -> Path {
        let far: Double = min(r.height, r.width * 1.1547005) / 2, x: Double = r.midX, y: Double = r.midY
        var p = Path()
        for i in 0..<6 {
            let a = Double(i) * Double.pi / 3 - Double.pi / 2
            let q = CGPoint(x: x + cos(a) * far, y: y + sin(a) * far)
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath()
        return p
    }
}

extension EnvironmentValues {
    /// Lies on a page's own colour, which goes on behind it: nothing here paints a ground of its own.
    @Entry var crowned = false
    /// Already on a plate of glass: glass on glass turns milky, so what lies here is only tinted.
    @Entry var glazed = false
}

/// What something lies on. In the glass look it's the system's own Liquid Glass and nothing is
/// painted on it: light, edge and the way it gives under a finger are the system's.
struct Ground<S: Shape>: ViewModifier {
    enum Kind { case plate, panel, key, slab, main }
    var kind: Kind
    var shape: S
    var lit = false
    var pressed = false
    @Environment(\.glazed) private var glazed

    func body(content: Content) -> some View {
        if Theme.skin == .liquid { liquid(content) } else { solid(content) }
    }

    @ViewBuilder private func liquid(_ content: Content) -> some View {
        switch kind {
        case .plate, .panel:
            content.environment(\.glazed, true).glassEffect(.regular, in: shape)
        case .main:
            if glazed { content.background { shape.fill(Theme.gold.opacity(pressed ? 0.7 : 0.9)) } } else { content.glassEffect(.regular.tint(Theme.gold.opacity(0.75)).interactive(), in: shape) }
        case .key, .slab:
            if glazed { content.background { shape.fill(Color.primary.opacity(pressed ? 0.24 : lit ? 0.18 : kind == .slab ? 0.08 : 0)) } } else {
                content.glassEffect(lit ? .regular.tint(Theme.gold.opacity(0.35)).interactive() : .regular.interactive(), in: shape)
            }
        }
    }

    /// From the upper left to the lower right.
    private var face: LinearGradient {
        let colors: [Color]
        switch (Theme.skin, kind) {
        case (.plain, _): colors = [Theme.well, Theme.well]
        case (.obsidian, .plate): colors = [Color(hex: 0x272C38).opacity(0.96), Color(hex: 0x14171F).opacity(0.9)]
        case (.obsidian, _): colors = [Color(hex: 0x272C38), Color(hex: 0x12151C)]
        case (.comb, .plate): colors = [Color(hex: 0x0C121C).opacity(0.94), Color(hex: 0x070B12).opacity(0.94)]
        case (.comb, _): colors = [Color(hex: 0x0E1521), Color(hex: 0x080C14)]
        default: colors = lit && kind == .slab ? [Color(hex: 0xE9EDFF), Color(hex: 0xE9EDFF)] : [.white, .white]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var line: AnyShapeStyle {
        let stone = Theme.skin == .obsidian
        switch kind {
        case .plate:
            if lit { return stone ? AnyShapeStyle(Theme.goldFill) : AnyShapeStyle(Theme.gold.opacity(0.6)) }
            return AnyShapeStyle(Theme.edge.opacity(0.55))
        case .panel:
            if stone { return AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.9), Theme.edge.opacity(0.5), Theme.gold.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)) }
            return AnyShapeStyle(Theme.edge.opacity(Theme.skin == .comb ? 0.9 : 0.5))
        default:
            guard lit || pressed else { return AnyShapeStyle(Theme.edge.opacity(0.5)) }
            return Theme.skin == .comb ? AnyShapeStyle(Theme.gold.opacity(pressed ? 1 : 0.65)) : AnyShapeStyle(Theme.goldFill)
        }
    }

    @ViewBuilder private func solid(_ content: Content) -> some View {
        let paper = Theme.skin == .lumen
        if Theme.skin == .plain { plain(content) } else {
        switch kind {
        case .plate:
            content
                .background { shape.fill(face).shadow(color: .black.opacity(paper ? 0.07 : 0), radius: 14, y: 5) }
                .overlay { shape.stroke(line, lineWidth: lit && Theme.skin == .obsidian ? 1.5 : 1) }
        case .panel:
            content
                .background { shape.fill(Theme.panel).shadow(color: .black.opacity(paper ? 0.18 : 0.7), radius: 30, y: 14) }
                .overlay { shape.stroke(line, lineWidth: 1) }
        case .key:
            content
                .background {
                    shape.fill(Theme.stone.opacity(pressed ? 1 : lit ? 0.7 : 0))
                    shape.stroke(Theme.goldFill, lineWidth: 1).opacity(pressed ? 1 : lit ? 0.6 : 0)
                }
                .shadow(color: Theme.aura(pressed ? 0.6 : 0), radius: 10)
        case .slab:
            content
                .background { shape.fill(face).shadow(color: .black.opacity(paper ? 0.06 : 0), radius: 8, y: 3) }
                .overlay { shape.stroke(line, lineWidth: 1) }
                .shadow(color: Theme.aura(pressed ? 0.5 : 0), radius: 14)
        case .main:
            content
                .background { shape.fill(Theme.goldFill) }
                .shadow(color: Theme.aura(0.45), radius: pressed ? 4 : 14)
        }
        }
    }

    /// One even tone, and only what floats has an edge and a shadow.
    @ViewBuilder private func plain(_ content: Content) -> some View {
        switch kind {
        case .panel:
            content.background { shape.fill(Theme.panel).shadow(color: .black.opacity(0.22), radius: 22, y: 10) }.overlay { shape.stroke(Theme.edge, lineWidth: 1).allowsHitTesting(false) }
        case .plate: content.background { shape.fill(Theme.well) }
        case .key: content.background { shape.fill(Theme.stone.opacity(pressed ? 1 : lit ? 0.7 : 0)) }
        case .slab: content.background { shape.fill(pressed ? Theme.stone : Theme.well) }.overlay { shape.stroke(Theme.text, lineWidth: lit ? 1.5 : 0) }
        case .main: content.background { shape.fill(Theme.text.opacity(pressed ? 0.8 : 1)) }
        }
    }
}

extension View {
    func plate(lit: Bool = false) -> some View { modifier(Ground(kind: .plate, shape: Cut(), lit: lit)) }
}

struct GoldButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 26)
            .frame(minHeight: 50)
            .modifier(Ground(kind: .main, shape: Cut(corner: Theme.skin == .liquid ? 25 : 14), pressed: configuration.isPressed))
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .contentShape(.rect)
    }
}

struct StoneButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.light)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .modifier(Quiet(pressed: configuration.isPressed))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(.rect)
    }
}

private struct Quiet: ViewModifier {
    var pressed: Bool
    func body(content: Content) -> some View {
        if Theme.skin == .liquid { content.modifier(Ground(kind: .slab, shape: Capsule(), pressed: pressed)) } else {
            content
                .background { Cut(corner: 12).fill(Theme.stone.opacity(pressed ? 1 : 0.75)) }
                .overlay { Cut(corner: 12).stroke(Theme.gold.opacity(Theme.skin == .lumen || Theme.skin == .plain ? 0 : 0.45), lineWidth: 1) }
        }
    }
}
