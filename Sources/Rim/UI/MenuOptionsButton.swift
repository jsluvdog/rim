import SwiftUI
import AppKit

/// A native AppKit pull-down menu button that avoids SwiftUI Menu focus and early-dismissal bugs inside NSPopover.
public struct MenuOptionsButton: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 22, height: 22), pullsDown: true)
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.imagePosition = .imageOnly

        if let cell = button.cell as? NSPopUpButtonCell {
            cell.arrowPosition = .noArrow
        }

        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let icon = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: "More Options")?
            .withSymbolConfiguration(config)
        button.image = icon
        button.contentTintColor = .secondaryLabelColor

        let menu = NSMenu()

        // Pull-down menus require an empty/dummy first item representing the button face
        let headerItem = NSMenuItem()
        headerItem.image = icon
        menu.addItem(headerItem)

        let resetItem = NSMenuItem(title: "Reset to Defaults", action: #selector(Coordinator.resetToDefaults), keyEquivalent: "")
        resetItem.target = context.coordinator
        menu.addItem(resetItem)

        menu.addItem(NSMenuItem.separator())

        let aboutItem = NSMenuItem(title: "About Rim", action: #selector(Coordinator.openAbout), keyEquivalent: "")
        aboutItem.target = context.coordinator
        menu.addItem(aboutItem)

        button.menu = menu
        button.toolTip = "More Options"

        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .vertical)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .vertical)

        return button
    }

    public func updateNSView(_ nsView: NSPopUpButton, context: Context) {
        nsView.contentTintColor = .secondaryLabelColor
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    @MainActor
    public final class Coordinator: NSObject {
        @objc func resetToDefaults() {
            GestureConfiguration.shared.resetToDefaults()
        }

        @objc func openAbout() {
            AppDelegate.shared?.openAboutWindow()
        }
    }
}
