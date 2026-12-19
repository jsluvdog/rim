import CoreAudio
import Foundation

/// Mutes the output for a moment around a seek, because players can crackle when they jump, which is easy to hear in
/// quiet videos. Mutes once and unmutes once: fading with many volume changes would crackle itself.
final class SeekMute {
    static let shared = SeekMute(
        device: { AudioDeviceController.shared.defaultOutputDeviceID() },
        isMuted: { VolumeController.shared.isMuted(deviceID: $0) },
        setMuted: { VolumeController.shared.setMuted($0, deviceID: $1) }
    )

    static let leadTime: TimeInterval = 0.03
    static let holdTime: TimeInterval = 0.35
    /// Set while Rim holds the mute, so a crash in that moment can't leave the Mac silent.
    private static let activeKey = "rim_seek_mute_active"

    private let device: () -> AudioDeviceID?
    private let isMuted: (AudioDeviceID) -> Bool
    private let setMuted: (Bool, AudioDeviceID) -> Void
    private let defaults: UserDefaults
    private let queue = DispatchQueue(label: "rim.seekmute", qos: .userInteractive)

    // Confined to queue
    private var mutedDevice: AudioDeviceID?
    private var latest = 0

    init(
        device: @escaping () -> AudioDeviceID?, isMuted: @escaping (AudioDeviceID) -> Bool,
        setMuted: @escaping (Bool, AudioDeviceID) -> Void, defaults: UserDefaults = .standard
    ) {
        self.device = device
        self.isMuted = isMuted
        self.setMuted = setMuted
        self.defaults = defaults
    }

    /// True while the mute is Rim's own and not the user's.
    var isActive: Bool { queue.sync { mutedDevice != nil } }

    func perform(_ seek: @escaping () -> Void) {
        queue.async { [self] in
            latest += 1
            let current = latest
            // Leave a mute that the user set alone
            if mutedDevice == nil, let device = device(), !isMuted(device) {
                defaults.set(true, forKey: Self.activeKey)
                mutedDevice = device
                setMuted(true, device)
            }
            queue.asyncAfter(deadline: .now() + Self.leadTime) { [self] in
                seek()
                queue.asyncAfter(deadline: .now() + Self.holdTime) { [self] in
                    if current == latest { restore() }
                }
            }
        }
    }

    /// Call before quitting.
    func finish() {
        queue.sync { restore() }
    }

    /// Call at launch.
    func recoverFromCrash() {
        queue.async { [self] in
            guard mutedDevice == nil, defaults.bool(forKey: Self.activeKey) else { return }
            mutedDevice = device()
            restore()
        }
    }

    private func restore() {
        if let device = mutedDevice { setMuted(false, device) }
        mutedDevice = nil
        defaults.removeObject(forKey: Self.activeKey)
    }
}
