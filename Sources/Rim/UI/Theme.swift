import SwiftUI
import AppKit

extension Color {
    /// The one accent: the color chosen in System Settings, used only for controls and links. Everything else is neutral.
    public static let rimAccent = Color(nsColor: .controlAccentColor)

    /// Translucent card surface, so the glass behind it stays visible.
    public static let rimCardFill = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.06)
            : NSColor.white.withAlphaComponent(0.55)
    })

    /// Subtle 1pt card border stroke.
    public static let rimCardBorder = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.09)
            : NSColor.black.withAlphaComponent(0.07)
    })
}

extension GestureConfiguration {
    /// Resolves the SwiftUI ColorScheme matching the configured appearance mode (`system`, `light`, or `dark`).
    public var colorScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
}
