import SwiftUI
import AppKit

/// The Rim mark: a trackpad outline with a bright right edge.
struct RimMark: View {
    var size: CGFloat = 22

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            shape.strokeBorder(Color.primary.opacity(0.28), lineWidth: size * 0.09)
            shape.strokeBorder(Color.primary, lineWidth: size * 0.14)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black, location: 0.85)],
                                     startPoint: .leading, endPoint: .trailing))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Main menu-bar dropdown view.
public struct MenuBarPopupView: View {
    /// Size shared by the popover and the Preferences window.
    static let size = CGSize(width: 340, height: 580)

    @Bindable var config = GestureConfiguration.shared

    @State private var showSettings: Bool = false
    @State private var showQuitConfirmation: Bool = false

    public init() {}

    public var body: some View {
        Group {
            if showSettings {
                SettingsView(
                    onBack: { showSettings = false },
                    onQuit: { NSApp.terminate(nil) }
                )
            } else {
                mainContent
            }
        }
        .preferredColorScheme(config.colorScheme)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RimResetToMain"))) { _ in
            showSettings = false
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RimToggleSettings"))) { _ in
            showSettings.toggle()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RimShowSettings"))) { _ in
            showSettings = true
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RimRequestQuitConfirmation"))) { _ in
            if !showSettings {
                showQuitConfirmation = true
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var mainContent: some View {
        RimPane(
            title: "Rim",
            navigationTitle: "Preferences",
            navigationIcon: "slider.horizontal.3",
            onNavigate: { showSettings = true },
            onQuit: { showQuitConfirmation = true }
        ) {
            UpdateSection()
            LevelsSection()

            RimSection("Gestures") {
                ControlSliderRow(
                    icon: "gauge.with.needle",
                    title: "Sensitivity",
                    value: Binding(
                        get: { config.brightnessSensitivity },
                        set: {
                            let stepped = round($0 * 10) / 10
                            config.brightnessSensitivity = stepped
                            config.volumeSensitivity = stepped
                            config.keyboardSensitivity = stepped
                            config.nightShiftSensitivity = stepped
                        }
                    ),
                    range: 0.4...2.6,
                    readout: String(format: "%.1f×", config.brightnessSensitivity)
                )
                RowDivider()
                ControlSliderRow(
                    icon: "arrow.left.and.right",
                    title: "Edge Width",
                    value: Binding(
                        get: { config.edgeZoneWidth },
                        set: { config.edgeZoneWidth = round($0 * 100) / 100 }
                    ),
                    range: 0.04...0.15,
                    readout: "\(Int(round(config.edgeZoneWidth * 100)))%"
                )
            }

            RimSection("General") {
                SettingsRow(icon: "circle.lefthalf.filled", title: "Appearance") {
                    Picker("Appearance", selection: $config.appearanceMode) {
                        Text("Auto").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
                RowDivider()
                SettingsRow(icon: "keyboard", title: "Shortcut") {
                    HotkeyRecorderView(hotkey: $config.hotkey)
                }
                RowDivider()
                ToggleRow(icon: "power", title: "Open at Login", isOn: Binding(
                    get: { config.launchAtLogin },
                    set: { config.launchAtLogin = $0 }
                ))
            }
        }
        .alert("Quit Rim?", isPresented: $showQuitConfirmation) {
            Button("Quit Rim", role: .destructive) {
                NSApp.terminate(nil)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Trackpad edge gestures will stop working until you relaunch Rim.")
        }
    }
}

/// Shown only while a newer version is available.
private struct UpdateSection: View {
    private let updates = UpdateChecker.shared

    var body: some View {
        if let version = updates.availableVersion {
            RimSection {
                SettingsRow(icon: "arrow.down.circle", title: "Rim \(version) is available", subtitle: "You have \(updates.currentVersion)") {
                    Button("Download") {
                        updates.openDownloadPage()
                        AppDelegate.shared?.closePopover()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(.rimAccent)
                }
            }
        }
    }
}

/// One slider per level that an edge controls. A view of its own, so a moving level redraws only this section.
private struct LevelsSection: View {
    private struct Row: Identifiable {
        let id: LevelMonitor.Level
        let icon: String
        let title: String
        let edge: String
    }

    @Bindable private var config = GestureConfiguration.shared
    @State private var monitor = LevelMonitor()

    var body: some View {
        let rows = self.rows
        if !rows.isEmpty {
            RimSection("Levels") {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { RowDivider() }
                    let value = monitor.shown[row.id] ?? 0
                    ControlSliderRow(
                        icon: row.icon, title: row.title, detail: row.edge,
                        value: Binding(get: { Double(value) }, set: { monitor.set(row.id, to: Float($0)) }),
                        readout: "\(Int(round(value * 100)))%"
                    )
                }
            }
            .background(FrameTicker { monitor.tick(at: $0, active: rows.map(\.id)) })
            .onAppear { monitor.tick(at: ProcessInfo.processInfo.systemUptime, active: rows.map(\.id)) }
        }
    }

    private var rows: [Row] {
        var rows: [Row] = []
        if let edge = edgeLabel(for: .brightness) {
            rows.append(Row(id: .brightness, icon: "sun.max.fill", title: "Brightness", edge: edge))
        }
        if let edge = edgeLabel(for: .volume) {
            let isMuted = monitor.isMuted
            rows.append(Row(id: .volume, icon: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            title: isMuted ? "Muted" : "Volume", edge: edge))
        }
        if let edge = edgeLabel(for: .keyboardBacklight), KeyboardBrightnessController.shared.isSupported {
            rows.append(Row(id: .keyboard, icon: "keyboard.fill", title: "Keyboard", edge: edge))
        }
        if let edge = edgeLabel(for: .nightShift), NightShiftController.shared.isSupported {
            rows.append(Row(id: .warmth, icon: "sun.horizon.fill", title: "Warmth", edge: edge))
        }
        return rows
    }

    /// Where an action is assigned, such as "Left edge", or nil if no edge uses it.
    private func edgeLabel(for action: EdgeAction) -> String? {
        let edges = [
            ("Left", config.leftEdgeAction), ("Right", config.rightEdgeAction),
            ("Top", config.topEdgeAction), ("Bottom", config.bottomEdgeAction)
        ].filter { $0.1 == action }.map(\.0)
        guard !edges.isEmpty else { return nil }
        return edges.joined(separator: ", ") + (edges.count == 1 ? " edge" : " edges")
    }
}
