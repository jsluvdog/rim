import SwiftUI

/// Preferences section: one strength, plus which edges, corners, and taps vibrate.
struct HapticSettingsSection: View {
    @Bindable var config = GestureConfiguration.shared

    var body: some View {
        RimSection("Haptic Feedback") {
            ControlSliderRow(
                icon: "waveform",
                title: "Strength",
                value: Binding(
                    get: { config.haptics.strength },
                    set: { config.haptics.strength = ($0 * 20).rounded() / 20 }
                ),
                range: HapticSettings.strengthRange,
                readout: "\(Int((config.haptics.strength * 100).rounded()))%"
            )
            RowDivider()
            chips("Slides", icon: "arrow.up.and.down", [(.left, "Left"), (.right, "Right"), (.top, "Top"), (.bottom, "Bottom")], selection: $config.haptics.edges)
            RowDivider()
            chips("Corner Double-Taps", icon: "hand.tap", [(.topLeft, "Top-L"), (.topRight, "Top-R"), (.bottomLeft, "Bot-L"), (.bottomRight, "Bot-R")], selection: $config.haptics.corners)
            RowDivider()
            ToggleRow(icon: "hand.raised.fingers.spread", title: "Three-Finger Tap", isOn: $config.haptics.threeFingerTap)
        } accessory: {
            Button("Try") { TrackpadGestureManager.shared.previewHaptic() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.rimAccent)
                .help("Keep a finger on the trackpad to feel it")
        }
    }

    private func chips<Item: Hashable>(_ title: String, icon: String, _ items: [(Item, String)], selection: Binding<Set<Item>>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                RowIcon(name: icon)
                Text(title).font(.system(size: 13))
            }
            HStack(spacing: 6) {
                ForEach(items, id: \.0) { item, label in
                    let isOn = selection.wrappedValue.contains(item)
                    Button {
                        if isOn { selection.wrappedValue.remove(item) } else { selection.wrappedValue.insert(item) }
                    } label: {
                        Text(label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isOn ? Color.white : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isOn ? Color.rimAccent : Color.primary.opacity(0.07)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.leading, 30)
        }
        .rimRowPadding()
    }
}
