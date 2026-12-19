import Foundation
import AppKit
import CoreAudio
import AudioToolbox

/// Manages system-level actions triggered by trackpad corner double-taps:
/// Microphone mute, media playback controls (MediaRemote), lock screen, and audio mute.
public final class SystemActionController {
    public static let shared = SystemActionController()

    // MARK: - Private Framework Dynamic Symbols

    private typealias MRMediaRemoteSendCommandFunc = @convention(c) (Int32, UnsafeMutableRawPointer?) -> Bool
    private var mrSendCommand: MRMediaRemoteSendCommandFunc?

    private typealias SACLockScreenImmediateFunc = @convention(c) () -> Void
    private var lockScreenFunc: SACLockScreenImmediateFunc?

    private init() {
        loadMediaRemote()
        loadLoginFramework()
    }

    private func loadMediaRemote() {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY) else {
            return
        }
        if let sym = dlsym(lib, "MRMediaRemoteSendCommand") {
            mrSendCommand = unsafeBitCast(sym, to: MRMediaRemoteSendCommandFunc.self)
        }
    }

    private func loadLoginFramework() {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY) else {
            return
        }
        if let sym = dlsym(lib, "SACLockScreenImmediate") {
            lockScreenFunc = unsafeBitCast(sym, to: SACLockScreenImmediateFunc.self)
        }
    }

    // MARK: - Action Execution

    public func execute(_ action: TapAction) {
        switch action {
        case .none:
            break

        case .muteMic:
            toggleMicMute()

        case .muteVolume:
            VolumeController.shared.toggleMute()

        case .playPause:
            _ = mrSendCommand?(2, nil) // kMRTogglePlayPause = 2 (0 is kMRPlay, 1 is kMRPause)

        case .nextTrack:
            _ = mrSendCommand?(4, nil) // kMRNextTrack = 4

        case .previousTrack:
            _ = mrSendCommand?(5, nil) // kMRPreviousTrack = 5

        case .toggleAudioOutput:
            let devices = AudioDeviceController.shared.outputDevices()
            guard !devices.isEmpty else { break }
            let currentID = AudioDeviceController.shared.defaultOutputDeviceID()
            let currentIndex = devices.firstIndex(where: { $0.id == currentID }) ?? 0
            let nextIndex = (currentIndex + 1) % devices.count
            let nextDevice = devices[nextIndex]
            AudioDeviceController.shared.setDefaultOutputDevice(id: nextDevice.id)

        case .toggleNightShift:
            _ = NightShiftController.shared.toggle()

        case .hideActiveApp:
            NSWorkspace.shared.frontmostApplication?.hide()

        case .lockScreen:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.lockScreenFunc?()
            }
        }
    }

    /// Moves the playing app to an absolute position in seconds.
    func seek(to position: Double) {
        let options = ["kMRMediaRemoteOptionPlaybackPosition": position] as CFDictionary
        withExtendedLifetime(options) {
            _ = mrSendCommand?(24, Unmanaged.passUnretained(options).toOpaque()) // kMRSeekToPlaybackPosition = 24
        }
    }

    // MARK: - CoreAudio Microphone Management

    private var lastInputVolume: Float32 = 0.75

    private func defaultInputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    public func isMicMuted() -> Bool {
        guard let deviceID = defaultInputDeviceID() else { return false }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted)
        if status == noErr {
            return muted != 0
        }

        // Fallback: check input volume scalar
        address.mSelector = kAudioDevicePropertyVolumeScalar
        var vol: Float32 = 1.0
        size = UInt32(MemoryLayout<Float32>.size)
        let volStatus = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &vol)
        return volStatus == noErr && vol <= 0.001
    }

    public func setMicMuted(_ muted: Bool) {
        guard let deviceID = defaultInputDeviceID() else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &val)

        // Fallback if mute property not supported: preserve and restore previous volume
        if status != noErr {
            address.mSelector = kAudioDevicePropertyVolumeScalar
            if muted {
                var currentVol: Float32 = 1.0
                var volSize = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &volSize, &currentVol) == noErr, currentVol > 0.05 {
                    lastInputVolume = currentVol
                }
                var zero: Float32 = 0.0
                _ = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &zero)
            } else {
                var restore = max(0.2, lastInputVolume)
                _ = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &restore)
            }
        }
    }

    @discardableResult
    public func toggleMicMute() -> Bool {
        let newMuted = !isMicMuted()
        setMicMuted(newMuted)
        return newMuted
    }
}
