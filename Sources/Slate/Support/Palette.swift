import SwiftUI

/// Stable colours for tags.
///
/// A tag keeps the same colour for the life of the app: the hue comes from a
/// seeded hash of its name, not from insertion order, so adding `#billing`
/// never recolours `#auth`. Hues are snapped to a 12-step wheel and skip the
/// muddy yellow-green band, which keeps a screen full of tags legible instead
/// of merely distinct.
enum Palette {
    private static let hues: [Double] = [
        0.00, 0.04, 0.08,        // red → orange
        0.12,                    // amber
        0.33, 0.38,              // green
        0.45, 0.50, 0.55,        // teal → cyan
        0.60, 0.66,              // blue → indigo
        0.75, 0.82, 0.92         // purple → pink
    ]

    static func hue(for name: String) -> Double {
        var hash: UInt64 = 5381
        for byte in name.lowercased().utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        return hues[Int(hash % UInt64(hues.count))]
    }

    /// Readable as a foreground colour in both light and dark.
    static func color(for name: String) -> Color {
        Color(hue: hue(for: name), saturation: 0.62, brightness: 0.82)
    }

    /// The colour that identifies a task: its first tag, else its priority.
    static func accent(for task: TaskItem) -> Color {
        if let tag = task.tags.first { return color(for: tag) }
        return task.priority == .none ? .secondary : task.priority.tint
    }
}
