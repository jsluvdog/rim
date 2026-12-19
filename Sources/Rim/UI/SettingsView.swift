import SwiftUI
import ServiceManagement
import Carbon

/// Preferences page, shown inside the popover and in its own window.
public struct PreferencesView: View {
    @Bindable var config = GestureConfiguration.shared
    var onBack: () -> Void
    var onQuit: () -> Void
    @State private var showQuitConfirmation: Bool = false
    @State private var hasKeyPermission: Bool = SystemKeyController.shared.hasPermission
    private let permissionTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    public init(onBack: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.onBack = onBack
        self.onQuit = onQuit
    }

    public var body: some View {
        RimPane(
            title: "Preferences",
            navigationTitle: "Back",
            navigationIcon: "chevron.left",
            onNavigate: onBack,
            onQuit: { showQuitConfirmation = true },
            footnote: "Version \(Bundle.main.shortVersion)"
        ) {
            RimSection("Edge Slides") {
                ActionPickerRow(title: "Left Edge", action: $config.leftEdgeAction)
                RowDivider()
                ActionPickerRow(title: "Right Edge", action: $config.rightEdgeAction)
                RowDivider()
                ActionPickerRow(title: "Top Edge", action: $config.topEdgeAction)
                RowDivider()
                ActionPickerRow(title: "Bottom Edge", action: $config.bottomEdgeAction)
            }

            RimSection("While Sliding") {
                SettingsRow(
                    icon: "rectangle.bottomhalf.filled",
                    title: "Active Area",
                    subtitle: "Left and right edges",
                    info: "Limits the left and right edges to their lower part to prevent accidental palm triggers. The top and bottom edges always use their full length."
                ) {
                    Picker("Active Area", selection: $config.edgeZoneHeightMode) {
                        Text("Entire Edge").tag(0)
                        Text("Bottom Half").tag(1)
                        Text("Bottom Quarter").tag(2)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 130)
                }
                RowDivider()
                ToggleRow(
                    icon: "option",
                    title: "Require Fn or ⌥",
                    subtitle: "Only slide while holding a modifier",
                    isOn: $config.requireModifier
                )
                RowDivider()
                ToggleRow(
                    icon: "cursorarrow",
                    title: "Freeze Cursor",
                    subtitle: "Pointer stays put while sliding",
                    isOn: $config.isCursorFreezeEnabled
                )
                RowDivider()
                ToggleRow(
                    icon: "slider.horizontal.below.rectangle",
                    title: "Native HUD",
                    subtitle: config.isNativeHUDEnabled && !hasKeyPermission
                        ? "Needs Accessibility permission"
                        : "macOS volume & brightness bars",
                    isOn: $config.isNativeHUDEnabled
                )
                .onReceive(permissionTimer) { _ in
                    hasKeyPermission = SystemKeyController.shared.hasPermission
                }
                .onChange(of: config.isNativeHUDEnabled) { _, enabled in
                    if enabled && !SystemKeyController.shared.hasPermission {
                        SystemKeyController.shared.requestPermission()
                    }
                }
            }

            RimSection("Corner Double-Taps") {
                ActionPickerRow(title: "Top-Left", action: $config.topLeftAction)
                RowDivider()
                ActionPickerRow(title: "Top-Right", action: $config.topRightAction)
                RowDivider()
                ActionPickerRow(title: "Bottom-Left", action: $config.bottomLeftAction)
                RowDivider()
                ActionPickerRow(title: "Bottom-Right", action: $config.bottomRightAction)
            }

            RimSection("Three-Finger Tap") {
                ActionPickerRow(title: "Tap Anywhere", action: $config.threeFingerTapAction)
            }

            HapticSettingsSection()

            UpdateSettingsSection()
        }
        .alert("Quit Rim?", isPresented: $showQuitConfirmation) {
            Button("Quit Rim", role: .destructive) {
                onQuit()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Trackpad edge gestures will stop working until you relaunch Rim.")
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RimRequestQuitConfirmation"))) { _ in
            showQuitConfirmation = true
        }
    }
}

private struct UpdateSettingsSection: View {
    @Bindable private var config = GestureConfiguration.shared
    private let updates = UpdateChecker.shared

    var body: some View {
        RimSection("Updates") {
            ToggleRow(
                icon: "arrow.triangle.2.circlepath",
                title: "Check for Updates",
                subtitle: "Asks GitHub once a day",
                isOn: $config.checksForUpdates
            )
            .onChange(of: config.checksForUpdates) { updates.settingChanged() }
            RowDivider()
            SettingsRow(icon: "arrow.down.circle", title: statusText) {
                if updates.availableVersion != nil {
                    Button("Download") { updates.openDownloadPage() }
                } else {
                    Button("Check Now") { Task { await updates.checkNow() } }
                        .disabled(updates.status == .checking)
                }
            }
            .controlSize(.small)
        }
    }

    private var statusText: String {
        if let version = updates.availableVersion { return "Rim \(version) is available" }
        return switch updates.status {
        case .idle: "Version \(updates.currentVersion)"
        case .checking: "Checking…"
        case .upToDate: "Rim is up to date"
        case .failed: "Couldn't reach GitHub"
        }
    }
}

/// What an action picker needs to list an action.
private protocol PickableAction: CaseIterable, Identifiable, Hashable {
    var displayName: String { get }
    var iconName: String { get }
    static var none: Self { get }
}

extension EdgeAction: PickableAction {}
extension TapAction: PickableAction {}

/// Row that assigns an action to an edge, corner or tap.
private struct ActionPickerRow<Action: PickableAction>: View {
    let title: String
    @Binding var action: Action

    var body: some View {
        SettingsRow(icon: action.iconName, isIconDimmed: action == .none, title: title) {
            Picker(title, selection: $action) {
                ForEach(Array(Action.allCases)) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 155)
        }
    }
}

public typealias SettingsView = PreferencesView
