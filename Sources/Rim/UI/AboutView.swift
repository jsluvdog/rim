import SwiftUI
import AppKit

/// Dedicated About window for Rim.
public struct AboutView: View {
    var onClose: () -> Void
    @State private var showQuitConfirmation: Bool = false
    private var config = GestureConfiguration.shared

    public init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 14) {
            // App Icon
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
                .padding(.top, 4)

            // Title & Version
            VStack(spacing: 4) {
                Text("Rim")
                    .font(.system(size: 22, weight: .semibold))

                Text("Version \(Bundle.main.shortVersion)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Text("Trackpad Edge Gestures & Multi-Touch Controls")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.top, 2)
            }

            RimSection {
                FeatureRow(icon: "slider.horizontal.3", title: "Edge Slides",
                           subtitle: "Brightness, volume, keyboard backlight, warmth & playback position")
                RowDivider()
                FeatureRow(icon: "hand.tap", title: "Corner & Three-Finger Taps",
                           subtitle: "Mic mute, media playback, audio device & lock screen")
                RowDivider()
                FeatureRow(icon: "waveform", title: "Haptics & Native HUD",
                           subtitle: "A click every 3%, with the macOS volume & brightness bars")
                RowDivider()
                FeatureRow(icon: "lock.shield", title: "Accessibility Permission",
                           subtitle: "Only needed for the native HUD and to block stray clicks from three-finger taps")
            }

            LinkPill(
                icon: "chevron.left.forwardslash.chevron.right",
                title: "github.com/jsluvdog",
                url: "https://github.com/jsluvdog"
            )

            Text("© 2026 j.s")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            // Close button
            Button(action: onClose) {
                Text("Close").frame(width: 70)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 4)
            .padding(.bottom, 4)
        }
        .tint(Color.rimAccent)
        .preferredColorScheme(config.colorScheme)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(width: 380)
        .background(GlassBackground().ignoresSafeArea())
        .alert("Quit Rim?", isPresented: $showQuitConfirmation) {
            Button("Quit Rim", role: .destructive) {
                NSApp.terminate(nil)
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

private struct FeatureRow: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        SettingsRow(icon: icon, title: title, subtitle: subtitle) { EmptyView() }
    }
}

private struct LinkPill: View {
    let icon: String
    let title: String
    let url: String

    var body: some View {
        Button(action: {
            if let link = URL(string: url) {
                NSWorkspace.shared.open(link)
            }
        }) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(Color.rimAccent)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.rimAccent.opacity(0.10))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
