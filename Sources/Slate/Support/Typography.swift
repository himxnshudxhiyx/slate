import SwiftUI

/// Poppins, bundled with the app.
///
/// Every text style goes through `Font.app` so the family is set in one place.
/// Poppins ships as separate files per weight rather than a variable font, so
/// SwiftUI's `.weight()` would do nothing — the weight has to pick the face.
enum Typography {
    static func face(for weight: Font.Weight) -> String {
        switch weight {
        case .black, .heavy, .bold: return "Poppins-Bold"
        case .semibold:             return "Poppins-SemiBold"
        case .medium:               return "Poppins-Medium"
        default:                    return "Poppins-Regular"
        }
    }
}

extension Font {
    /// `fixedSize` rather than `size` so it matches what `.system(size:)` did —
    /// these layouts are tuned to exact point sizes.
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(Typography.face(for: weight), fixedSize: size)
    }
}
