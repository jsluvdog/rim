import Foundation
import CoreAudio
import AudioToolbox

/// Controls macOS system audio volume and mute state via native CoreAudio APIs.
public final class VolumeController {
    public static let shared = VolumeController()

    public var onVolumeChanged: ((Float, Bool) -> Void)?

    // MARK: - Throttled Ramp State

    /// Minimum spacing between volume writes. Writing on every trackpad frame (~100 Hz) causes audible crackle.
    private static let writeInterval: TimeInterval = 0.04
    /// Largest volume change per write, so a fast swipe becomes a short ramp instead of one big jump.
    private static let maxStepPerWrite: Float = 0.10

    private struct Ramp {
        let deviceID: AudioDeviceID
        var applied: Float
        var target: Float
    }

    private let rampQueue = DispatchQueue(label: "rim.volume", qos: .userInteractive)
    private let lock = NSLock()
    private var ramp: Ramp? // guarded by lock
    private var isTicking = false // guarded by lock

    private init() {}

    /// Retrieves default audio output device ID via shared AudioDeviceController.
    private func defaultOutputDeviceID() -> AudioDeviceID? {
        AudioDeviceController.shared.defaultOutputDeviceID()
    }

    /// Current system output volume (0.0 ... 1.0). While a ramp is in flight this is the value being ramped to,
    /// so relative adjustments accumulate from the requested volume and not from the lagging hardware value.
    public func currentVolume() -> Float {
        guard let deviceID = defaultOutputDeviceID() else { return 0.5 }
        let pending = lock.withLock { ramp?.deviceID == deviceID ? ramp?.target : nil }
        return pending ?? hardwareVolume(of: deviceID)
    }

    private func hardwareVolume(of deviceID: AudioDeviceID) -> Float {
        // Primary: Virtual Main Volume
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var volume: Float32 = 0.0
        var size = UInt32(MemoryLayout<Float32>.size)
        var status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume)

        if status == noErr {
            return max(0.0, min(1.0, volume))
        }

        // Secondary fallback: scalar volume on channel 1 (Left/Master)
        address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume)
        if status == noErr {
            return max(0.0, min(1.0, volume))
        }

        return 0.5
    }

    /// Sets system output volume (0.0 ... 1.0). Writes are throttled and smoothed; the returned value is the target.
    @discardableResult
    public func setVolume(_ value: Float) -> Float {
        let clamped = max(0.0, min(1.0, value))
        guard let deviceID = defaultOutputDeviceID() else { return clamped }

        // Unmute if raising volume above 0 while muted
        if clamped > 0 && isMuted() {
            setMuted(false)
        }

        let startTicking = lock.withLock { () -> Bool in
            if ramp?.deviceID == deviceID {
                ramp?.target = clamped
            } else {
                ramp = Ramp(deviceID: deviceID, applied: hardwareVolume(of: deviceID), target: clamped)
            }
            defer { isTicking = true }
            return !isTicking
        }
        if startTicking {
            rampQueue.async { [weak self] in self?.tick() }
        }
        return clamped
    }

    /// Writes the next ramp step, then reschedules itself until the latest target has been applied.
    private func tick() {
        let step = lock.withLock { () -> (deviceID: AudioDeviceID, volume: Float)? in
            guard var current = ramp, current.applied != current.target else {
                ramp = nil
                isTicking = false
                return nil
            }
            let diff = current.target - current.applied
            if abs(diff) <= Self.maxStepPerWrite {
                current.applied = current.target
            } else {
                current.applied += diff > 0 ? Self.maxStepPerWrite : -Self.maxStepPerWrite
            }
            ramp = current
            return (current.deviceID, current.applied)
        }
        guard let step else { return }

        writeVolume(step.volume, to: step.deviceID)
        rampQueue.asyncAfter(deadline: .now() + Self.writeInterval) { [weak self] in self?.tick() }
    }

    private func writeVolume(_ value: Float, to deviceID: AudioDeviceID) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var volume = Float32(value)
        let size = UInt32(MemoryLayout<Float32>.size)

        let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &volume)
        if status != noErr {
            // Fallback: set channel 1 and channel 2 if available
            for channel: UInt32 in [1, 2] {
                var chanAddress = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: channel
                )
                _ = AudioObjectSetPropertyData(deviceID, &chanAddress, 0, nil, size, &volume)
            }
        }

        onVolumeChanged?(value, isMuted())
    }

    /// Adjusts volume by a relative delta.
    @discardableResult
    public func adjustVolume(by delta: Float) -> Float {
        let current = currentVolume()
        let target = current + delta
        return setVolume(target)
    }

    /// Checks if default output device is muted. The short mute around a seek doesn't count.
    public func isMuted() -> Bool {
        guard let deviceID = defaultOutputDeviceID() else { return false }
        return isMuted(deviceID: deviceID) && !SeekMute.shared.isActive
    }

    func isMuted(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted)
        return status == noErr && muted != 0
    }

    /// Mutes or unmutes default output device.
    public func setMuted(_ muted: Bool) {
        guard let deviceID = defaultOutputDeviceID() else { return }
        if muted {
            // Drop any in-flight ramp so it can't keep changing the volume after muting
            lock.withLock { ramp = nil }
        }
        setMuted(muted, deviceID: deviceID)
        onVolumeChanged?(currentVolume(), muted)
    }

    func setMuted(_ muted: Bool, deviceID: AudioDeviceID) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        _ = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &val)
    }

    /// Toggles mute state of default output device.
    @discardableResult
    public func toggleMute() -> Bool {
        let newMuted = !isMuted()
        setMuted(newMuted)
        return newMuted
    }
}

