import SwiftUI
import AppKit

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

/// Applies the chosen appearance app-wide. `NSApp.appearance` rather than
/// `preferredColorScheme`: SwiftUI's `nil` doesn't reliably hand a window back
/// to the system once it has been forced light or dark.
struct Themed: ViewModifier {
    @AppStorage("appearance") private var appearance = AppAppearance.system

    func body(content: Content) -> some View {
        content.onChange(of: appearance, initial: true) { NSApp.appearance = appearance.nsAppearance }
    }
}

extension View {
    func themed() -> some View { modifier(Themed()) }
}

extension AppAppearance {
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light:  return NSAppearance(named: .aqua)
        case .dark:   return NSAppearance(named: .darkAqua)
        }
    }

    /// Switches with a crossfade: dynamic colours can't animate, so a snapshot
    /// of the window in the old theme fades out over the new one.
    @MainActor static func choose(_ next: AppAppearance) {
        let cover = NSApp.windows.filter(\.isVisible).compactMap { window -> NSView? in
            guard let view = window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
            view.cacheDisplay(in: view.bounds, to: rep)
            let image = NSImage(size: view.bounds.size)
            image.addRepresentation(rep)
            let shot = NSImageView(frame: view.bounds)
            shot.image = image
            shot.imageScaling = .scaleAxesIndependently
            shot.autoresizingMask = [.width, .height]
            view.addSubview(shot)
            return shot
        }
        UserDefaults.standard.set(next.rawValue, forKey: "appearance")
        NSApp.appearance = next.nsAppearance
        // A beat for the new theme to draw underneath first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.4
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                cover.forEach { $0.animator().alphaValue = 0 }
            } completionHandler: { cover.forEach { $0.removeFromSuperview() } }
        }
    }
}

/// System, Light, Dark — a glass pill in the header; the selection slides.
struct ThemeSwitch: View {
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppAppearance.allCases) { option in
                let on = appearance == option
                Button { if !on { AppAppearance.choose(option) } } label: {
                    Image(systemName: option.symbol)
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(width: 32, height: 28)
                        .foregroundStyle(on ? Tok.text : Tok.muted)
                        .background {
                            if on { Capsule().fill(Tok.surface).matchedGeometryEffect(id: "on", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(option.title)
            }
        }
        .padding(3)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: appearance)
        .glass(Capsule(), interactive: true)
    }
}

/// Appearance switcher for the View menu (⌃⌘S / ⌃⌘L / ⌃⌘D).
struct AppearanceCommands: View {
    @AppStorage("appearance") private var appearance = AppAppearance.system

    var body: some View {
        Picker("Appearance", selection: Binding(get: { appearance }, set: { AppAppearance.choose($0) })) {
            ForEach(AppAppearance.allCases) { option in
                Label(option.title, systemImage: option.symbol).tag(option)
            }
        }
        Button("System Appearance") { AppAppearance.choose(.system) }
            .keyboardShortcut("s", modifiers: [.command, .control])
        Button("Light Appearance") { AppAppearance.choose(.light) }
            .keyboardShortcut("l", modifiers: [.command, .control])
        Button("Dark Appearance") { AppAppearance.choose(.dark) }
            .keyboardShortcut("d", modifiers: [.command, .control])
    }
}
