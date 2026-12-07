import SwiftUI
import AppKit

/// The Organic design system's tokens, light and dark.
///
/// Values are copied from the design's `styles.css` and its
/// `[data-theme="dark"]` block. Every colour is dynamic, so a view never
/// branches on the colour scheme to pick one.
enum Tok {
    static let bg      = dyn(0xf5ead8, 0x1f1d1a)
    static let surface = dyn(0xebddc5, 0x2b2823)
    static let text    = dyn(0x201e1d, 0xf2e8d8)
    static let accent  = dyn(0xc67139, 0xd67f48)
    static let accent2 = dyn(0x7a8a5e, 0xaebf92)
    static let divider = dyn(0x201e1d, 0xf2e8d8, 0.16, 0.14)
    /// Secondary text: the design's `color-mix(text 62%)`.
    static let muted   = text.opacity(0.62)

    // 100…900 ramps. Dark mode inverts each ramp, as the design does.
    private static let neutralL: [UInt32] = [0xf9f4ed, 0xeee7db, 0xdcd3c4, 0xc0b6a5, 0xa19786, 0x82796a, 0x645c50, 0x474238, 0x2e2b25]
    private static let accentL:  [UInt32] = [0xfff2eb, 0xffe1d0, 0xffc6a5, 0xf6a06b, 0xd67f48, 0xb2622d, 0x8c491a, 0x643312, 0x402310]
    private static let accent2L: [UInt32] = [0xf0fae1, 0xe1eecc, 0xccdbb2, 0xaebf92, 0x8fa073, 0x728157, 0x56633f, 0x3d472b, 0x272e1b]

    static func neutral(_ step: Int) -> Color { ramp(neutralL, step) }
    static func accent(_ step: Int) -> Color { ramp(accentL, step) }
    static func accent2(_ step: Int) -> Color { ramp(accent2L, step) }

    private static func ramp(_ light: [UInt32], _ step: Int) -> Color {
        let i = step / 100 - 1
        return dyn(light[i], light[8 - i])
    }

    /// Ink shadow on a light ground; deeper and darker on a dark one.
    static let shadow = dyn(0x2e2b25, 0x000000, 0.16, 0.45)
    /// Dims the window behind a dialog. Not `neutral(900)`: that ramp inverts
    /// in dark mode, so it would wash the window out instead of dimming it.
    static let scrim  = dyn(0x2e2b25, 0x000000, 0.5, 0.6)
    /// The hairline edge that stands in for elevation in dark mode.
    static let ring   = dyn(0x000000, 0xf2e8d8, 0, 0.09)

    /// For AppKit views — the note body's NSTextView.
    static let nsText   = dynNS(0x201e1d, 0xf2e8d8)
    static let nsAccent = dynNS(0xc67139, 0xd67f48)
    /// Links: the design's `a { color: accent-700 }`, readable in both themes.
    static let nsLink   = dynNS(0x8c491a, 0xffc6a5)

    private static func dyn(_ light: UInt32, _ dark: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
        Color(nsColor: dynNS(light, dark, la, da))
    }

    private static func dynNS(_ light: UInt32, _ dark: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
                           green: CGFloat((hex >> 8) & 0xff) / 255,
                           blue: CGFloat(hex & 0xff) / 255,
                           alpha: isDark ? da : la)
        }
    }
}

extension View {
    /// The design's rounded panel: a light fill, soft edge, generous radius.
    func panel(_ radius: CGFloat = 30) -> some View {
        background(Tok.neutral(100), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Tok.ring))
            .shadow(color: Tok.shadow.opacity(0.9), radius: 1, y: 1)
    }

    /// `--shadow-lg`: popovers and menus.
    /// Glass, tinted with the page colour so text on it stays readable.
    func floating(_ radius: CGFloat) -> some View {
        glass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: Tok.bg.opacity(0.7))
            .shadow(color: Tok.shadow, radius: 16, y: 12)
    }
}
