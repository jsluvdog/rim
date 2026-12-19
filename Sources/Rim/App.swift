import SwiftUI
import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    public static private(set) var shared: AppDelegate?

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    static func main() {

        let app = NSApplication.shared
        let delegate = AppDelegate()
        AppDelegate.shared = delegate
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self

        // Offer to move to /Applications if running from Downloads/Desktop
        if InstallToApplications.promptAndMoveIfNeeded() {
            return
        }

        // Ensure accessory app without dock icon
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        setupMainMenu()
        installLocalKeyMonitor()
        updateAppearance()

        NotificationCenter.default.addObserver(
            forName: Notification.Name("RimAppearanceChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateAppearance()
            }
        }

        // Start trackpad gesture manager
        SeekMute.shared.recoverFromCrash()
        TrackpadGestureManager.shared.start()
        if GestureConfiguration.shared.isNativeHUDEnabled && !SystemKeyController.shared.hasPermission {
            SystemKeyController.shared.requestPermission()
        }

        // Register global hotkey
        GlobalHotkeyManager.shared.onHotKeyTriggered = { [weak self] in
            Task { @MainActor in
                self?.togglePopoverFromHotkey()
            }
        }
        GlobalHotkeyManager.shared.register(hotkey: GestureConfiguration.shared.hotkey)

        UpdateChecker.shared.onAvailabilityChange = { [weak self] in self?.updateStatusIcon() }
        UpdateChecker.shared.start()

        NSLog("[Rim] Application initialized.")
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeGlobalClickMonitor()
        if let m = localKeyMonitor {
            NSEvent.removeMonitor(m)
            localKeyMonitor = nil
        }
        TrackpadGestureManager.shared.stop()
        SeekMute.shared.finish()
    }

    // MARK: - Status Item & Menu Bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        guard let button = statusItem?.button else { return }

        // Render crisp menu bar template icon
        updateStatusIcon()
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseUp])
    }

    private func updateStatusIcon() {
        let version = UpdateChecker.shared.availableVersion
        statusItem?.button?.image = Self.menuBarIcon(hasUpdate: version != nil)
        statusItem?.button?.toolTip = version.map { "Rim \($0) is available" }
    }

    /// - Parameter hasUpdate: adds a dot in the middle.
    static func menuBarIcon(hasUpdate: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            let outline = CGPath(roundedRect: CGRect(x: 2, y: 2, width: 14, height: 14), cornerWidth: 4, cornerHeight: 4, transform: nil)
            ctx.setStrokeColor(gray: 0, alpha: 0.45)
            ctx.addPath(outline)
            ctx.setLineWidth(1.5)
            ctx.strokePath()

            // Bright right edge that fades out toward the left, the Rim mark
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.setStrokeColor(gray: 0, alpha: 1)
            ctx.addPath(outline)
            ctx.setLineWidth(2.2)
            ctx.strokePath()
            ctx.setBlendMode(.destinationIn)
            if let fade = CGGradient(
                colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [0, 0, 0, 1], locations: [0.5, 0.8], count: 2
            ) {
                ctx.drawLinearGradient(fade, start: .zero, end: CGPoint(x: 18, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            ctx.endTransparencyLayer()

            if hasUpdate {
                ctx.setFillColor(gray: 0, alpha: 1)
                ctx.fillEllipse(in: CGRect(x: 6.5, y: 6.5, width: 5, height: 5))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - Popover

    private func setupPopover() {
        let p = NSPopover()
        p.contentSize = MenuBarPopupView.size
        p.behavior = .applicationDefined
        p.animates = true
        p.delegate = self
        p.contentViewController = NSHostingController(rootView: MenuBarPopupView())
        self.popover = p
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let p = popover else { return }

        let currentEvent = NSApp.currentEvent
        if currentEvent?.type == .rightMouseUp || currentEvent?.type == .rightMouseDown {
            showContextMenu(button: button)
            return
        }

        if p.isShown {
            closePopover()
        } else {
            openPopover(button: button)
        }
    }

    public func togglePopoverFromHotkey() {
        guard let button = statusItem?.button, let p = popover else { return }
        if p.isShown {
            closePopover()
        } else {
            openPopover(button: button)
        }
    }

    private func openPopover(button: NSStatusBarButton) {
        guard let p = popover else { return }
        updateAppearance()
        // Always reset to main tab when opening
        NotificationCenter.default.post(name: Notification.Name("RimResetToMain"), object: nil)
        p.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if let window = p.contentViewController?.view.window {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        installGlobalClickMonitor()
    }

    func closePopover() {
        guard let p = popover else { return }
        p.close()
        removeGlobalClickMonitor()
        NotificationCenter.default.post(name: Notification.Name("RimResetToMain"), object: nil)
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        removeGlobalClickMonitor()
        NotificationCenter.default.post(name: Notification.Name("RimResetToMain"), object: nil)
    }

    // MARK: - Appearance & Theme Synchronization

    func updateAppearance() {
        let mode = GestureConfiguration.shared.appearanceMode
        let appKitAppearance: NSAppearance? = switch mode {
        case "light": NSAppearance(named: .aqua)
        case "dark": NSAppearance(named: .darkAqua)
        default: nil
        }

        NSApp.appearance = appKitAppearance
        popover?.appearance = appKitAppearance
        aboutWindow?.appearance = appKitAppearance
        settingsWindow?.appearance = appKitAppearance
    }

    // MARK: - Main Menu & Keyboard Monitors

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Rim")

        let aboutItem = NSMenuItem(title: "About Rim", action: #selector(openAboutWindow), keyEquivalent: "")
        let settingsItem = NSMenuItem(title: "Preferences…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        let closeItem = NSMenuItem(title: "Close Window", action: #selector(closeActiveWindow), keyEquivalent: "w")
        let quitItem = NSMenuItem(title: "Quit Rim", action: #selector(requestQuitConfirmation), keyEquivalent: "q")

        appMenu.addItem(aboutItem)
        appMenu.addItem(settingsItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(closeItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(quitItem)

        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func installLocalKeyMonitor() {
        if localKeyMonitor != nil { return }

        // Persistent local monitor: handles ⌘Q, ⌘W, ⌘,, and Escape across all Rim windows and popovers
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            let isCmd = event.modifierFlags.contains(.command)
            let char = event.charactersIgnoringModifiers?.lowercased()

            // ⌘Q: Request quit with confirmation dialog
            if isCmd && char == "q" {
                self.requestQuitConfirmation()
                return nil
            }

            // ⌘W: Close frontmost window or popover
            if isCmd && char == "w" {
                self.closeActiveWindow()
                return nil
            }

            // ⌘,: Toggle Settings
            if isCmd && char == "," {
                NotificationCenter.default.post(name: Notification.Name("RimToggleSettings"), object: nil)
                return nil
            }

            // Escape: Dismiss active window or popover
            if event.keyCode == 53 {
                self.closeActiveWindow()
                return nil
            }

            return event
        }
    }

    // MARK: - Outside Click Monitor

    private func installGlobalClickMonitor() {
        removeGlobalClickMonitor()

        // Global monitor: dismisses popover when user clicks outside
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, let p = self.popover else { return }
            guard p.isShown && (p.contentViewController?.view.window?.isVisible == true) else { return }

            let mouseLoc = NSEvent.mouseLocation

            // If click is on the status item button itself, ignore (togglePopover handles it)
            if let button = self.statusItem?.button, let win = button.window {
                let rectInWin = button.convert(button.bounds, to: nil)
                let buttonScreenRect = win.convertToScreen(rectInWin)
                if buttonScreenRect.contains(mouseLoc) {
                    return
                }
            }

            // If click is inside the popover window, do not dismiss
            if let popWin = p.contentViewController?.view.window, popWin.frame.contains(mouseLoc) {
                return
            }

            // If click is inside any visible window belonging to Rim (e.g. popover, popup menu, dialogs), do not dismiss
            for win in NSApp.windows where win.isVisible {
                if win.frame.contains(mouseLoc) {
                    return
                }
            }

            DispatchQueue.main.async {
                self.closePopover()
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let m = globalClickMonitor {
            NSEvent.removeMonitor(m)
            globalClickMonitor = nil
        }
    }

    // MARK: - Context Menu & Actions

    private func showContextMenu(button: NSStatusBarButton) {
        let menu = NSMenu()
        if let version = UpdateChecker.shared.availableVersion {
            menu.addItem(NSMenuItem(title: "Download Rim \(version)…", action: #selector(openDownloadPage), keyEquivalent: ""))
            menu.addItem(NSMenuItem.separator())
        }
        menu.addItem(NSMenuItem(title: "Preferences…", action: #selector(openSettingsWindow), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "About Rim…", action: #selector(openAboutWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Rim", action: #selector(requestQuitConfirmation), keyEquivalent: "q"))
        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc func closeActiveWindow() {
        if let win = aboutWindow, win.isVisible {
            win.close()
            return
        }
        if let win = settingsWindow, win.isVisible {
            win.close()
            return
        }
        if let p = popover, p.isShown {
            closePopover()
            return
        }
    }

    @objc private func openDownloadPage() {
        UpdateChecker.shared.openDownloadPage()
    }

    @objc func openSettingsWindow() {
        closePopover()
        if settingsWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(origin: .zero, size: MenuBarPopupView.size),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.center()
            win.title = "Rim Preferences"
            win.titlebarAppearsTransparent = true
            win.isReleasedWhenClosed = false
            let hosting = NSHostingView(
                rootView: SettingsView(
                    onBack: { [weak win] in win?.close() },
                    onQuit: { [weak self] in self?.quitApp() }
                )
                .background(GlassBackground().ignoresSafeArea())
            )
            win.contentView = hosting
            settingsWindow = win
        }
        updateAppearance()
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func openAboutWindow() {
        closePopover()
        if aboutWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 460),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.center()
            win.title = "About Rim"
            win.titlebarAppearsTransparent = true
            win.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: AboutView(onClose: { [weak win] in win?.close() }))
            win.contentView = hosting
            aboutWindow = win
        }
        updateAppearance()
        aboutWindow?.center()
        aboutWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func quitApp() {
        requestQuitConfirmation()
    }

    @objc func requestQuitConfirmation() {
        let isAnyViewVisible = (popover?.isShown == true) || (aboutWindow?.isVisible == true) || (settingsWindow?.isVisible == true)
        if isAnyViewVisible {
            NotificationCenter.default.post(name: Notification.Name("RimRequestQuitConfirmation"), object: nil)
        } else {
            let alert = NSAlert()
            alert.messageText = "Quit Rim?"
            alert.informativeText = "Trackpad edge gestures will stop working until you relaunch Rim."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Quit Rim")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                NSApp.terminate(nil)
            }
        }
    }
}
