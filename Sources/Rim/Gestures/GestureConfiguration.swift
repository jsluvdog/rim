import Foundation
import SwiftUI
import ServiceManagement

/// Actions that can be assigned to edge slide gestures.
public enum EdgeAction: String, CaseIterable, Identifiable, Codable {
    case none = "none"
    case brightness = "brightness"
    case volume = "volume"
    case keyboardBacklight = "keyboard_backlight"
    case nightShift = "night_shift"
    case playbackPosition = "playback_position"
    case audioOutputSwitch = "audio_output_switch"
    case audioInputSwitch = "audio_input_switch"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Off"
        case .brightness: return "Display Brightness"
        case .volume: return "Volume"
        case .keyboardBacklight: return "Keyboard Light"
        case .nightShift: return "Night Shift Warmth"
        case .playbackPosition: return "Playback Position"
        case .audioOutputSwitch: return "Audio Output Switcher"
        case .audioInputSwitch: return "Microphone Switcher"
        }
    }

    public var iconName: String {
        switch self {
        case .none: return "slash.circle"
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.3.fill"
        case .keyboardBacklight: return "keyboard.fill"
        case .nightShift: return "sun.horizon.fill"
        case .playbackPosition: return "goforward"
        case .audioOutputSwitch: return "headphones"
        case .audioInputSwitch: return "mic.fill"
        }
    }
}

/// Actions triggered by discrete tap gestures (corner double-taps, three-finger tap).
public enum TapAction: String, CaseIterable, Identifiable, Codable {
    case none = "none"
    case muteMic = "mute_mic"
    case muteVolume = "mute_volume"
    case playPause = "play_pause"
    case nextTrack = "next_track"
    case previousTrack = "previous_track"
    case toggleAudioOutput = "toggle_audio_output"
    case toggleNightShift = "toggle_night_shift"
    case hideActiveApp = "hide_active_app"
    case lockScreen = "lock_screen"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Off"
        case .muteMic: return "Mute Microphone"
        case .muteVolume: return "Mute Volume"
        case .playPause: return "Play / Pause Media"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .toggleAudioOutput: return "Toggle Audio"
        case .toggleNightShift: return "Toggle Night Shift"
        case .hideActiveApp: return "Hide Frontmost App"
        case .lockScreen: return "Lock Screen"
        }
    }

    public var iconName: String {
        switch self {
        case .none: return "slash.circle"
        case .muteMic: return "mic.slash.fill"
        case .muteVolume: return "speaker.slash.fill"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .toggleAudioOutput: return "headphones"
        case .toggleNightShift: return "sun.horizon.fill"
        case .hideActiveApp: return "eye.slash.fill"
        case .lockScreen: return "lock.fill"
        }
    }
}

public typealias CornerAction = TapAction
public typealias ThreeFingerTapAction = TapAction

/// Persistent user configuration for Rim trackpad gestures.
@Observable
public final class GestureConfiguration {
    public static let shared = GestureConfiguration()

    // MARK: - Keys
    public static let brightnessSensitivityKey = "glide_brightness_sensitivity"
    public static let volumeSensitivityKey = "glide_volume_sensitivity"
    public static let edgeZoneWidthKey = "glide_edge_zone_width"
    public static let nativeHUDEnabledKey = "glide_native_hud_enabled"
    public static let cursorFreezeEnabledKey = "glide_cursor_freeze_enabled"
    public static let hapticsKey = "glide_haptics"
    private static let legacySwapSidesKey = "glide_swap_sides"
    public static let edgeZoneHeightModeKey = "glide_edge_zone_height_mode" // 0: Entire Edge, 1: Bottom Half, 2: Bottom Quarter
    public static let requireModifierKey = "glide_require_modifier"
    public static let appearanceKey = "glide_appearance" // "system", "light", "dark"
    public static let topLeftActionKey = "glide_top_left_action"
    public static let topRightActionKey = "glide_top_right_action"
    public static let bottomLeftActionKey = "glide_bottom_left_action"
    public static let bottomRightActionKey = "glide_bottom_right_action"
    public static let leftEdgeActionKey = "glide_left_edge_action"
    public static let rightEdgeActionKey = "glide_right_edge_action"
    public static let topEdgeActionKey = "glide_top_edge_action"
    public static let bottomEdgeActionKey = "glide_bottom_edge_action"
    public static let keyboardSensitivityKey = "glide_keyboard_sensitivity"
    public static let nightShiftSensitivityKey = "glide_night_shift_sensitivity"
    public static let threeFingerTapActionKey = "glide_three_finger_tap_action"
    public static let checksForUpdatesKey = "glide_check_for_updates"
    public static let hotkeyEnabledKey = "glide_hotkey_enabled"
    public static let hotkeyKeyCodeKey = "glide_hotkey_key_code"
    public static let hotkeyModifiersKey = "glide_hotkey_modifiers"

    // MARK: - Defaults
    public static let defaultBrightnessSensitivity: Double = 0.8
    public static let defaultVolumeSensitivity: Double = 0.8
    public static let defaultKeyboardSensitivity: Double = 0.8
    public static let defaultNightShiftSensitivity: Double = 0.8
    public static let defaultHotkeyEnabled: Bool = true
    public static let defaultHotkeyKeyCode: UInt32 = 15 // kVK_ANSI_R
    public static let defaultHotkeyModifiers: UInt32 = 4096 | 2048 // controlKey | optionKey (⌃⌥)
    public static let defaultEdgeZoneWidth: Double = 0.04 // 4% of trackpad width
    public static let defaultNativeHUDEnabled: Bool = true
    public static let defaultCursorFreezeEnabled: Bool = true
    public static let defaultEdgeZoneHeightMode: Int = 0 // Entire Edge
    public static let defaultRequireModifier: Bool = false
    public static let defaultAppearance: String = "system"
    public static let defaultChecksForUpdates: Bool = true
    public static let defaultTopLeftAction: TapAction = .previousTrack
    public static let defaultTopRightAction: TapAction = .nextTrack
    public static let defaultBottomLeftAction: TapAction = .muteVolume
    public static let defaultBottomRightAction: TapAction = .lockScreen
    public static let defaultThreeFingerTapAction: TapAction = .playPause
    public static let defaultLeftEdgeAction: EdgeAction = .brightness
    public static let defaultRightEdgeAction: EdgeAction = .volume
    public static let defaultTopEdgeAction: EdgeAction = .none
    public static let defaultBottomEdgeAction: EdgeAction = .playbackPosition

    // MARK: - Observable Properties with UserDefaults backing

    public var brightnessSensitivity: Double {
        didSet { UserDefaults.standard.set(brightnessSensitivity, forKey: Self.brightnessSensitivityKey) }
    }

    public var volumeSensitivity: Double {
        didSet { UserDefaults.standard.set(volumeSensitivity, forKey: Self.volumeSensitivityKey) }
    }

    public var edgeZoneWidth: Double {
        didSet { UserDefaults.standard.set(edgeZoneWidth, forKey: Self.edgeZoneWidthKey) }
    }

    /// Slide volume/brightness through simulated system keys so macOS shows its own HUD.
    public var isNativeHUDEnabled: Bool {
        didSet { UserDefaults.standard.set(isNativeHUDEnabled, forKey: Self.nativeHUDEnabledKey) }
    }

    public var isCursorFreezeEnabled: Bool {
        didSet { UserDefaults.standard.set(isCursorFreezeEnabled, forKey: Self.cursorFreezeEnabledKey) }
    }

    /// Haptic strength and which edges, corners, and taps vibrate.
    public var haptics: HapticSettings {
        didSet {
            hapticsLock.withLock { hapticsSnapshot = haptics }
            haptics.save(to: .standard, key: Self.hapticsKey)
        }
    }

    // The gesture queue reads haptics while the UI edits them, so it gets a locked copy.
    @ObservationIgnored private let hapticsLock = NSLock()
    @ObservationIgnored private var hapticsSnapshot: HapticSettings

    /// Thread-safe copy of `haptics` for use outside the main thread.
    public func currentHaptics() -> HapticSettings {
        hapticsLock.withLock { hapticsSnapshot }
    }

    public var edgeZoneHeightMode: Int {
        didSet { UserDefaults.standard.set(edgeZoneHeightMode, forKey: Self.edgeZoneHeightModeKey) }
    }

    public var requireModifier: Bool {
        didSet { UserDefaults.standard.set(requireModifier, forKey: Self.requireModifierKey) }
    }

    public var appearanceMode: String {
        didSet {
            UserDefaults.standard.set(appearanceMode, forKey: Self.appearanceKey)
            NotificationCenter.default.post(name: Notification.Name("RimAppearanceChanged"), object: nil)
        }
    }

    /// Ask GitHub once a day whether a newer version exists.
    public var checksForUpdates: Bool {
        didSet { UserDefaults.standard.set(checksForUpdates, forKey: Self.checksForUpdatesKey) }
    }

    public var topLeftAction: TapAction {
        didSet { UserDefaults.standard.set(topLeftAction.rawValue, forKey: Self.topLeftActionKey) }
    }

    public var topRightAction: TapAction {
        didSet { UserDefaults.standard.set(topRightAction.rawValue, forKey: Self.topRightActionKey) }
    }

    public var bottomLeftAction: TapAction {
        didSet { UserDefaults.standard.set(bottomLeftAction.rawValue, forKey: Self.bottomLeftActionKey) }
    }

    public var bottomRightAction: TapAction {
        didSet { UserDefaults.standard.set(bottomRightAction.rawValue, forKey: Self.bottomRightActionKey) }
    }

    public var threeFingerTapAction: TapAction {
        didSet { UserDefaults.standard.set(threeFingerTapAction.rawValue, forKey: Self.threeFingerTapActionKey) }
    }

    public var leftEdgeAction: EdgeAction {
        didSet { UserDefaults.standard.set(leftEdgeAction.rawValue, forKey: Self.leftEdgeActionKey) }
    }

    public var rightEdgeAction: EdgeAction {
        didSet { UserDefaults.standard.set(rightEdgeAction.rawValue, forKey: Self.rightEdgeActionKey) }
    }

    public var topEdgeAction: EdgeAction {
        didSet { UserDefaults.standard.set(topEdgeAction.rawValue, forKey: Self.topEdgeActionKey) }
    }

    public var bottomEdgeAction: EdgeAction {
        didSet { UserDefaults.standard.set(bottomEdgeAction.rawValue, forKey: Self.bottomEdgeActionKey) }
    }

    public var keyboardSensitivity: Double {
        didSet { UserDefaults.standard.set(keyboardSensitivity, forKey: Self.keyboardSensitivityKey) }
    }

    public var nightShiftSensitivity: Double {
        didSet { UserDefaults.standard.set(nightShiftSensitivity, forKey: Self.nightShiftSensitivityKey) }
    }

    public var hotkey: HotkeyCombination? {
        didSet {
            if let hotkey {
                UserDefaults.standard.set(true, forKey: Self.hotkeyEnabledKey)
                UserDefaults.standard.set(Int(hotkey.keyCode), forKey: Self.hotkeyKeyCodeKey)
                UserDefaults.standard.set(Int(hotkey.carbonModifiers), forKey: Self.hotkeyModifiersKey)
            } else {
                UserDefaults.standard.set(false, forKey: Self.hotkeyEnabledKey)
            }
            GlobalHotkeyManager.shared.register(hotkey: hotkey)
        }
    }

    public var launchAtLogin: Bool {
        get {
            SMAppService.mainApp.status == .enabled
        }
        set {
            do {
                if newValue {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } else {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    }
                }
            } catch {
                NSLog("[Rim] Failed to toggle launch at login: \(error.localizedDescription)")
            }
        }
    }

    private init() {
        let defaults = UserDefaults.standard

        let bSens = defaults.double(forKey: Self.brightnessSensitivityKey)
        self.brightnessSensitivity = bSens > 0 ? bSens : Self.defaultBrightnessSensitivity

        let vSens = defaults.double(forKey: Self.volumeSensitivityKey)
        self.volumeSensitivity = vSens > 0 ? vSens : Self.defaultVolumeSensitivity

        let eWidth = defaults.double(forKey: Self.edgeZoneWidthKey)
        self.edgeZoneWidth = eWidth > 0 ? eWidth : Self.defaultEdgeZoneWidth

        self.isNativeHUDEnabled = defaults.object(forKey: Self.nativeHUDEnabledKey) as? Bool ?? Self.defaultNativeHUDEnabled
        self.isCursorFreezeEnabled = defaults.object(forKey: Self.cursorFreezeEnabledKey) as? Bool ?? Self.defaultCursorFreezeEnabled
        let savedHaptics = HapticSettings.load(from: defaults, key: Self.hapticsKey)
        self.haptics = savedHaptics
        self.hapticsSnapshot = savedHaptics
        self.edgeZoneHeightMode = defaults.object(forKey: Self.edgeZoneHeightModeKey) as? Int ?? Self.defaultEdgeZoneHeightMode
        self.requireModifier = defaults.object(forKey: Self.requireModifierKey) as? Bool ?? Self.defaultRequireModifier
        self.appearanceMode = defaults.string(forKey: Self.appearanceKey) ?? Self.defaultAppearance
        self.checksForUpdates = defaults.object(forKey: Self.checksForUpdatesKey) as? Bool ?? Self.defaultChecksForUpdates

        if let raw = defaults.string(forKey: Self.topLeftActionKey), let action = TapAction(rawValue: raw) {
            self.topLeftAction = action
        } else {
            self.topLeftAction = Self.defaultTopLeftAction
        }

        if let raw = defaults.string(forKey: Self.topRightActionKey), let action = TapAction(rawValue: raw) {
            self.topRightAction = action
        } else {
            self.topRightAction = Self.defaultTopRightAction
        }

        if let raw = defaults.string(forKey: Self.bottomLeftActionKey), let action = TapAction(rawValue: raw) {
            self.bottomLeftAction = action
        } else {
            self.bottomLeftAction = Self.defaultBottomLeftAction
        }

        if let raw = defaults.string(forKey: Self.bottomRightActionKey), let action = TapAction(rawValue: raw) {
            self.bottomRightAction = action
        } else {
            self.bottomRightAction = Self.defaultBottomRightAction
        }

        if let raw = defaults.string(forKey: Self.threeFingerTapActionKey), let action = TapAction(rawValue: raw) {
            self.threeFingerTapAction = action
        } else {
            self.threeFingerTapAction = Self.defaultThreeFingerTapAction
        }

        let legacySwap = defaults.bool(forKey: Self.legacySwapSidesKey)
        if let raw = defaults.string(forKey: Self.leftEdgeActionKey), let action = EdgeAction(rawValue: raw) {
            self.leftEdgeAction = action
        } else {
            self.leftEdgeAction = legacySwap ? .volume : Self.defaultLeftEdgeAction
        }

        if let raw = defaults.string(forKey: Self.rightEdgeActionKey), let action = EdgeAction(rawValue: raw) {
            self.rightEdgeAction = action
        } else {
            self.rightEdgeAction = legacySwap ? .brightness : Self.defaultRightEdgeAction
        }

        if let raw = defaults.string(forKey: Self.topEdgeActionKey), let action = EdgeAction(rawValue: raw) {
            self.topEdgeAction = action
        } else {
            self.topEdgeAction = Self.defaultTopEdgeAction
        }

        if let raw = defaults.string(forKey: Self.bottomEdgeActionKey), let action = EdgeAction(rawValue: raw) {
            self.bottomEdgeAction = action
        } else {
            self.bottomEdgeAction = Self.defaultBottomEdgeAction
        }

        let kSens = defaults.double(forKey: Self.keyboardSensitivityKey)
        self.keyboardSensitivity = kSens > 0 ? kSens : Self.defaultKeyboardSensitivity

        let nsSens = defaults.double(forKey: Self.nightShiftSensitivityKey)
        self.nightShiftSensitivity = nsSens > 0 ? nsSens : Self.defaultNightShiftSensitivity

        let hkEnabled = defaults.object(forKey: Self.hotkeyEnabledKey) as? Bool ?? Self.defaultHotkeyEnabled
        if hkEnabled {
            let code = defaults.object(forKey: Self.hotkeyKeyCodeKey) as? Int ?? Int(Self.defaultHotkeyKeyCode)
            let mods = defaults.object(forKey: Self.hotkeyModifiersKey) as? Int ?? Int(Self.defaultHotkeyModifiers)
            self.hotkey = HotkeyCombination(keyCode: UInt32(code), carbonModifiers: UInt32(mods))
        } else {
            self.hotkey = nil
        }
    }

    public func resetToDefaults() {
        brightnessSensitivity = Self.defaultBrightnessSensitivity
        volumeSensitivity = Self.defaultVolumeSensitivity
        keyboardSensitivity = Self.defaultKeyboardSensitivity
        nightShiftSensitivity = Self.defaultNightShiftSensitivity
        edgeZoneWidth = Self.defaultEdgeZoneWidth
        isNativeHUDEnabled = Self.defaultNativeHUDEnabled
        isCursorFreezeEnabled = Self.defaultCursorFreezeEnabled
        haptics = HapticSettings()
        edgeZoneHeightMode = Self.defaultEdgeZoneHeightMode
        requireModifier = Self.defaultRequireModifier
        appearanceMode = Self.defaultAppearance
        checksForUpdates = Self.defaultChecksForUpdates
        topLeftAction = Self.defaultTopLeftAction
        topRightAction = Self.defaultTopRightAction
        bottomLeftAction = Self.defaultBottomLeftAction
        bottomRightAction = Self.defaultBottomRightAction
        threeFingerTapAction = Self.defaultThreeFingerTapAction
        leftEdgeAction = Self.defaultLeftEdgeAction
        rightEdgeAction = Self.defaultRightEdgeAction
        topEdgeAction = Self.defaultTopEdgeAction
        bottomEdgeAction = Self.defaultBottomEdgeAction
        hotkey = HotkeyCombination(keyCode: Self.defaultHotkeyKeyCode, carbonModifiers: Self.defaultHotkeyModifiers)
    }
}

