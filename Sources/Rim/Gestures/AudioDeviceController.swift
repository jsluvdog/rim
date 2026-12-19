import Foundation
import CoreAudio
import AudioToolbox

/// Model representing a detected macOS audio device.
public struct AudioDevice: Identifiable, Equatable {
    public let id: AudioDeviceID
    public let name: String
    public let isOutput: Bool
    public let isInput: Bool
    public let transportType: UInt32

    /// Suggests an appropriate SF Symbol icon based on the device name and transport type.
    public var iconName: String {
        let lower = name.lowercased()
        if lower.contains("airpods pro") {
            return "airpodspro"
        } else if lower.contains("airpods max") {
            return "airpodsmax"
        } else if lower.contains("airpods") {
            return "airpods"
        } else if lower.contains("beats") || lower.contains("headphone") || lower.contains("headset") {
            return "headphones"
        }

        switch transportType {
        case kAudioDeviceTransportTypeBuiltIn:
            return isOutput ? "speaker.wave.2.fill" : "mic.fill"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return isOutput ? "headphones" : "mic.fill"
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI:
            return "display"
        case kAudioDeviceTransportTypeUSB:
            return isOutput ? "hifispeaker.fill" : "mic.fill"
        default:
            return isOutput ? "speaker.wave.2.fill" : "mic.fill"
        }
    }
}

/// Manages discovery and switching of macOS default audio output and input devices via native CoreAudio APIs.
public final class AudioDeviceController {
    public static let shared = AudioDeviceController()

    private var cachedOutputDevices: [AudioDevice] = []
    private var cachedInputDevices: [AudioDevice] = []
    private var deviceListenerBlock: AudioObjectPropertyListenerBlock?

    private init() {
        refreshDevices()
        registerDeviceChangeListener()
    }

    deinit {
        unregisterDeviceChangeListener()
    }

    // MARK: - Device Enumeration

    /// Refreshes and returns the list of available audio output devices.
    public func outputDevices() -> [AudioDevice] {
        refreshDevices()
        return cachedOutputDevices
    }

    /// Refreshes and returns the list of available audio input (microphone) devices.
    public func inputDevices() -> [AudioDevice] {
        refreshDevices()
        return cachedInputDevices
    }

    public func refreshDevices() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize)
        guard sizeStatus == noErr, dataSize > 0 else { return }

        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)
        let getStatus = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs)
        guard getStatus == noErr else { return }

        var outputs: [AudioDevice] = []
        var inputs: [AudioDevice] = []

        for id in deviceIDs {
            guard let name = deviceName(id: id) else { continue }
            let transport = deviceTransportType(id: id)
            let hasOutput = canBeDefaultDevice(id: id, isOutput: true)
            let hasInput = canBeDefaultDevice(id: id, isOutput: false)

            if hasOutput {
                outputs.append(AudioDevice(
                    id: id,
                    name: name,
                    isOutput: true,
                    isInput: false,
                    transportType: transport
                ))
            }

            if hasInput {
                inputs.append(AudioDevice(
                    id: id,
                    name: name,
                    isOutput: false,
                    isInput: true,
                    transportType: transport
                ))
            }
        }

        cachedOutputDevices = outputs
        cachedInputDevices = inputs
    }

    // MARK: - Default Device Inspection

    /// Current default audio output device ID.
    public func currentDefaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        guard status == noErr, deviceID != 0 else { return nil }
        return deviceID
    }

    /// Current default audio input device ID.
    public func currentDefaultInputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        guard status == noErr, deviceID != 0 else { return nil }
        return deviceID
    }

    // MARK: - Switching Default Device

    /// Returns the ID of the current default audio output device.
    public func defaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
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

    /// Sets the macOS default audio output device.
    @discardableResult
    public func setDefaultOutputDevice(id: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var targetID = id
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &targetID)
        return status == noErr
    }

    /// Sets the macOS default audio input (microphone) device.
    @discardableResult
    public func setDefaultInputDevice(id: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var targetID = id
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &targetID)
        return status == noErr
    }

    // MARK: - Device Helpers

    private func deviceName(id: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanagedName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &unmanagedName)
        guard status == noErr, let unmanaged = unmanagedName else { return nil }
        return unmanaged.takeRetainedValue() as String
    }

    private func deviceTransportType(id: AudioDeviceID) -> UInt32 {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport)
        return status == noErr ? transport : 0
    }

    private func canBeDefaultDevice(id: AudioDeviceID, isOutput: Bool) -> Bool {
        let scope = isOutput ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput

        // Check if device has streams for this direction
        var streamAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var streamSize: UInt32 = 0
        let streamStatus = AudioObjectGetPropertyDataSize(id, &streamAddress, 0, nil, &streamSize)
        guard streamStatus == noErr, streamSize > 0 else { return false }

        // Check if device can be default
        var canBeDefaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceCanBeDefaultDevice,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var canBeDefault: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(id, &canBeDefaultAddress, 0, nil, &size, &canBeDefault)
        if status == noErr {
            return canBeDefault != 0
        }

        // If specific check fails, having streams is sufficient
        return true
    }

    // MARK: - Realtime Device Change Listener

    private func registerDeviceChangeListener() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.global(qos: .userInitiated).async {
                self?.refreshDevices()
            }
        }
        self.deviceListenerBlock = block

        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.global(qos: .userInitiated),
            block
        )
    }

    private func unregisterDeviceChangeListener() {
        guard let block = deviceListenerBlock else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.global(qos: .userInitiated),
            block
        )
    }
}
