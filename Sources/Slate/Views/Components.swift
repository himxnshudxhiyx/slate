import SwiftUI

/// The design's chrome: a fill, a hover tint and a pressed tint, on a rounded
/// shape (999 = pill).
struct Chrome: ButtonStyle {
    var fill: Color = .clear
    var hover: Color = Tok.text.opacity(0.08)
    var pressed: Color?
    var radius: CGFloat = 999

    func makeBody(configuration: Configuration) -> some View {
        ChromeBody(configuration: configuration, style: self)
    }
}

private struct ChromeBody: View {
    let configuration: ButtonStyleConfiguration
    let style: Chrome
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.radius, style: .continuous)
        configuration.label
            .contentShape(shape)
            .background(shape.fill(configuration.isPressed ? (style.pressed ?? style.hover) : hovering ? style.hover : style.fill))
            .opacity(enabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.14), value: hovering)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

/// Solid terracotta, in the display face.
struct PrimaryButton: View {
    let title: String
    var icon: String?
    var height: CGFloat = 38
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 13, weight: .bold)) }
                Text(title).font(.heading(14))
            }
            .padding(.horizontal, 18)
            .frame(height: height)
            .foregroundStyle(Tok.bg)
        }
        .buttonStyle(Chrome(fill: Tok.accent, hover: Tok.accent(600), pressed: Tok.accent(700)))
    }
}

struct IconButton: View {
    let symbol: String
    var help = ""
    var size: CGFloat = 38
    var fill: Color = .clear
    var tint: Color = Tok.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.4, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .foregroundStyle(tint)
        }
        .buttonStyle(Chrome(fill: fill))
        .help(help)
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.app(11)).tracking(0.9).foregroundStyle(Tok.text.opacity(0.6))
    }
}

extension View {
    /// Liquid Glass on macOS 26+, frosted material before it.
    @ViewBuilder
    func glass(_ shape: some Shape, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            glassEffect(interactive ? Glass.regular.tint(tint).interactive() : Glass.regular.tint(tint), in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Tok.ring))
        }
    }
}
