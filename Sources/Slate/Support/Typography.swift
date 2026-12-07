import SwiftUI

/// Figtree for text, Caprasimo for headings — both bundled with the app.
///
/// Figtree ships as separate files per weight rather than a variable font, so
/// SwiftUI's `.weight()` would do nothing — the weight has to pick the face.
enum Typography {
    static func face(for weight: Font.Weight) -> String {
        switch weight {
        case .black, .heavy, .bold: return "Figtree-Bold"
        case .semibold:             return "Figtree-SemiBold"
        case .medium:               return "Figtree-Medium"
        default:                    return "Figtree-Regular"
        }
    }
}

extension Font {
    /// `fixedSize` rather than `size` — these layouts are tuned to exact
    /// point sizes taken from the design.
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(Typography.face(for: weight), fixedSize: size)
    }

    /// Caprasimo, the only display voice. It has one weight.
    static func heading(_ size: CGFloat) -> Font {
        .custom("Caprasimo-Regular", fixedSize: size)
    }
}
