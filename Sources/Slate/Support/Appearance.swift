import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max"
        case .dark:   return "moon"
        }
    }

    /// `nil` hands the decision back to macOS.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}

/// Applies the chosen appearance to a scene's content.
///
/// `@AppStorage` here rather than a singleton so every window — main, menu bar
/// popover, quick capture panel, settings — re-renders together when it changes.
struct Themed: ViewModifier {
    @AppStorage("appearance") private var appearance = AppAppearance.system

    func body(content: Content) -> some View {
        content.preferredColorScheme(appearance.colorScheme)
    }
}

extension View {
    func themed() -> some View { modifier(Themed()) }
}


/// Appearance switcher for the View menu (⌃⌘L / ⌃⌘D).
struct AppearanceCommands: View {
    @AppStorage("appearance") private var appearance = AppAppearance.system

    var body: some View {
        Picker("Appearance", selection: $appearance) {
            ForEach(AppAppearance.allCases) { option in
                Label(option.title, systemImage: option.symbol).tag(option)
            }
        }
        Button("Light Appearance") { appearance = .light }
            .keyboardShortcut("l", modifiers: [.command, .control])
        Button("Dark Appearance") { appearance = .dark }
            .keyboardShortcut("d", modifiers: [.command, .control])
    }
}
