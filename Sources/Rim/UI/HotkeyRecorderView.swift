import SwiftUI
import Carbon

struct HotkeyRecorderView: View {
    @Binding var hotkey: HotkeyCombination?
    @State private var isRecording: Bool = false
    @State private var eventMonitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button(action: {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            }) {
                HStack(spacing: 5) {
                    if isRecording {
                        Text("Type Shortcut…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white)
                    } else if let hk = hotkey {
                        Text(hk.displayString)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)
                    } else {
                        Text("Record Shortcut")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isRecording ? Color.rimAccent : Color.primary.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
            .focusable(false)

            if hotkey != nil && !isRecording {
                Button(action: {
                    hotkey = nil
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("Clear shortcut")
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
                return nil
            }

            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard !flags.isEmpty else {
                return nil
            }

            let carbonMods = HotkeyCombination.carbonModifiers(from: flags)
            hotkey = HotkeyCombination(keyCode: UInt32(event.keyCode), carbonModifiers: carbonMods)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}

