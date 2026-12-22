import Foundation
import AppKit
import CoreGraphics
import os

public final class TrackpadGestureManager {
    public static let shared = TrackpadGestureManager()

    public enum TrackpadCorner: String, Codable, CaseIterable {
        case topLeft
        case topRight
        case bottomLeft
        case bottomRight
    }

    public enum TrackpadEdge: String, Codable, CaseIterable {
        case left
        case right
        case top
        case bottom
    }

    private struct ActiveGesture {
        var action: EdgeAction
        var edge: TrackpadEdge?
        var isHorizontal: Bool
        let touchID: Int32
        let startX: Float
        let startY: Float
        var lastX: Float
        var lastY: Float
        var hasEngaged: Bool
        var lastHapticValue: Float
        let isCornerStart: Bool
        let initialCorner: TrackpadCorner?
        let touchStartTime: TimeInterval
        var maxLength: Float // longest contact ellipse so far
        var audioDevices: [AudioDevice] = []
        var selectedAudioIndex: Int = 0
        var audioAccumulatedDelta: Float = 0.0
        var hasHitMinBoundary: Bool = false
        var hasHitMaxBoundary: Bool = false
        var hasPlaybackProgress: Bool = false
        var keyStepper: KeyStepper? // set when this slide drives the system keys
    }

    /// For tuning the tap and slide limits. `NSLog` text is hidden in the system log, so these messages are marked public;
    /// they hold only the corner or edge, the reason, the contact size and the time since the last key press.
    private static let tapLog = Logger(subsystem: "io.github.jsluvdog.rim", category: "taps")

    private let bridge = MultitouchSupportBridge()
    private let brightnessController = BrightnessController.shared
    private let volumeController = VolumeController.shared
    private let keyboardController = KeyboardBrightnessController.shared
    private let nightShiftController = NightShiftController.shared
    private let playbackController = PlaybackPositionController.shared
    private let systemKeys = SystemKeyController.shared
    private let config = GestureConfiguration.shared

    private let queue = DispatchQueue(label: "rim.gestures", qos: .userInteractive)
    private lazy var clickFilter = TapClickFilter(queue: queue) // used on queue only
    private var palmFilter = PalmFilter()
    private var activeGesture: ActiveGesture?
    private var cornerTaps = CornerTapDetector<TrackpadCorner>()
    private var threeFingerTaps = ThreeFingerTapDetector()
    private var lastPalmTime: TimeInterval = -.infinity
    private var lastPalmTimeLeft: TimeInterval = -.infinity
    private var lastPalmTimeRight: TimeInterval = -.infinity
    private var sideSlides = SideSlideGuard()
    /// Time since any key was pressed. Only the time is available here, not the key, so it needs no permission.
    var secondsSinceKeyPress: () -> TimeInterval = {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
    }

    /// State for freezing the mouse cursor during edge sliding
    private var isCursorFrozen: Bool = false
    private var frozenCursorLocation: CGPoint? = nil

    /// Minimum movement before gesture engages (prevents accidental taps/clicks)
    private let engagementThreshold: Float = 0.020
    /// Contact time before a slide may engage, so a landing palm has spread enough to be recognized
    private let minEngagementDelay: TimeInterval = 0.05
    /// Scaling multiplier for natural feel across the physical trackpad height
    private let baseGain: Float = 1.4

    private init() {}

    deinit {
        unfreezeCursorIfNeeded()
    }

    public var isAvailable: Bool {
        bridge.isAvailable
    }

    public func start() {
        guard bridge.isAvailable else {
            NSLog("[Rim] MultitouchSupportBridge is not available on this system.")
            return
        }

        let started = bridge.start { [weak self] touches in
            self?.processFrame(touches)
        }

        if started {
            queue.async { [self] in clickFilter.installIfPossible() }
            NSLog("[Rim] TrackpadGestureManager started successfully.")
        } else {
            NSLog("[Rim] TrackpadGestureManager failed to start bridge.")
        }
    }

    public func stop() {
        bridge.stop()
        queue.sync {
            cancelGesture()
            threeFingerTaps = ThreeFingerTapDetector()
            cornerTaps.reset()
        }
        NSLog("[Rim] TrackpadGestureManager stopped.")
    }

    // MARK: - Cursor Freeze

    private func currentCursorLocation() -> CGPoint {
        if let loc = CGEvent(source: nil)?.location {
            return loc
        }
        let mouseLoc = NSEvent.mouseLocation
        let screenHeight = NSScreen.screens.first?.frame.height ?? 1080
        return CGPoint(x: mouseLoc.x, y: screenHeight - mouseLoc.y)
    }

    private func freezeCursor() {
        guard !isCursorFrozen else { return }
        let loc = currentCursorLocation()
        frozenCursorLocation = loc
        CGAssociateMouseAndMouseCursorPosition(0)
        CGWarpMouseCursorPosition(loc)
        isCursorFrozen = true
    }

    private func unfreezeCursorIfNeeded() {
        guard isCursorFrozen else { return }
        if let loc = frozenCursorLocation {
            CGWarpMouseCursorPosition(loc)
        }
        CGAssociateMouseAndMouseCursorPosition(1)
        isCursorFrozen = false
        frozenCursorLocation = nil
    }

    private func cancelGesture() {
        if activeGesture?.action == .nightShift {
            nightShiftController.commit()
        } else if let gesture = activeGesture, gesture.action == .playbackPosition, gesture.hasEngaged {
            playbackController.end()
        }
        activeGesture = nil
        unfreezeCursorIfNeeded()
    }

    // MARK: - Frame Processing

    private func processFrame(_ touches: [MTTouch]) {
        queue.async { [weak self] in
            guard let self else { return }
            self.handleTouches(touches)
        }
    }

    private func handleTouches(_ touches: [MTTouch]) {
        // Enforce pinned cursor position on every single frame while frozen
        if isCursorFrozen, let loc = frozenCursorLocation {
            CGWarpMouseCursorPosition(loc)
        }

        let now = ProcessInfo.processInfo.systemUptime

        // A palm neither slides nor taps
        palmFilter.update(touches, slidingTouch: activeGesture.flatMap { $0.hasEngaged ? $0.touchID : nil })
        if !palmFilter.rejected.isEmpty { lastPalmTime = now }
        for touch in touches where palmFilter.rejected.contains(touch.identifier) {
            if touch.normalized.position.x < 0.5 { lastPalmTimeLeft = now } else { lastPalmTimeRight = now }
        }
        sideSlides.update(touches, at: now)
        let fingers = touches.filter { $0.state >= 2 && $0.state <= 4 && !palmFilter.rejected.contains($0.identifier) }

        // MARK: - Three-Finger Tap Detection
        let isThreeFingerTap = threeFingerTaps.update(fingers, at: now)
        if threeFingerTaps.fingers.count > 1 { cornerTaps.reset() }
        let tapAction = config.threeFingerTapAction
        if isThreeFingerTap && tapAction != .none {
            clickFilter.tapRecognized(at: now)
            DispatchQueue.main.async {
                SystemActionController.shared.execute(tapAction)
            }
            if config.currentHaptics().threeFingerTap { playHaptic() }
            NSLog("[Rim] Three-finger tap executed: \(tapAction.displayName)")
        }

        let edgeWidth = Float(config.edgeZoneWidth)
        let edgeHeight = Float(max(config.edgeZoneWidth * 1.4, 0.05))

        if let gesture = activeGesture, palmFilter.rejected.contains(gesture.touchID) {
            cancelGesture()
            return
        }

        if var gesture = activeGesture {
            let tracked = touches.first(where: { $0.identifier == gesture.touchID })
            if let tracked, (2...4).contains(tracked.state) {
                gesture.maxLength = max(gesture.maxLength, tracked.majorAxis)
                activeGesture = gesture // a tap never engages, so this frame may not be stored further down
            }

            // Finger lifted (state 0 / 5 / 7) OR finger disappeared from the frame callback
            let isLifted = (tracked == nil) || (tracked!.state == 0 || tracked!.state >= 5)
            if isLifted {
                let endX = tracked?.normalized.position.x ?? gesture.lastX
                let endY = tracked?.normalized.position.y ?? gesture.lastY
                let totalTravel = hypot(endX - gesture.startX, endY - gesture.startY)

                // A quick corner tap may still move enough to engage a slide, so check for it first
                let isDoubleTap = gesture.initialCorner.map {
                    cornerTaps.fingerLifted(
                        from: $0, duration: now - gesture.touchStartTime, travel: totalTravel,
                        isOnlyFinger: threeFingerTaps.fingers.count <= 1 && !isAccidentalTap(gesture, in: $0, at: now), at: now
                    )
                } ?? false
                if isDoubleTap, let corner = gesture.initialCorner {
                    executeCornerAction(corner)
                } else if gesture.hasEngaged {
                    // Commit audio device selection on finger release
                    if gesture.action == .audioOutputSwitch, !gesture.audioDevices.isEmpty {
                        let dev = gesture.audioDevices[gesture.selectedAudioIndex]
                        AudioDeviceController.shared.setDefaultOutputDevice(id: dev.id)
                        playSlideHaptic(gesture)
                    } else if gesture.action == .audioInputSwitch, !gesture.audioDevices.isEmpty {
                        let dev = gesture.audioDevices[gesture.selectedAudioIndex]
                        AudioDeviceController.shared.setDefaultInputDevice(id: dev.id)
                        playSlideHaptic(gesture)
                    }
                }
                cancelGesture()
                return
            }

            guard let touch = tracked else {
                cancelGesture()
                return
            }

            // Check if user is doing a deliberate multi-finger gesture in the body of the trackpad
            let centerTouches = touches.filter { t in
                t.identifier != gesture.touchID &&
                t.state == 4 &&
                t.normalized.position.x > (edgeWidth * 1.5) &&
                t.normalized.position.x < (1.0 - (edgeWidth * 1.5)) &&
                t.normalized.position.y > (edgeHeight * 1.5) &&
                t.normalized.position.y < (1.0 - (edgeHeight * 1.5))
            }
            if centerTouches.count >= 2 {
                cancelGesture()
                return
            }

            let x = touch.normalized.position.x
            let y = touch.normalized.position.y

            if !gesture.hasEngaged {
                let dx = abs(x - gesture.startX)
                let dy = abs(y - gesture.startY)

                // If starting from a corner region where both horizontal and vertical edges are active,
                // dynamically resolve based on the user's initial slide direction!
                if gesture.isCornerStart {
                    let isTopActive = config.topEdgeAction != .none
                    let isBottomActive = config.bottomEdgeAction != .none
                    let isLeftActive = config.leftEdgeAction != .none
                    let isRightActive = config.rightEdgeAction != .none

                    if dx >= dy {
                        if gesture.startY >= (1.0 - edgeHeight * 1.5) && isTopActive {
                            gesture.action = config.topEdgeAction
                            gesture.edge = .top
                            gesture.isHorizontal = true
                        } else if gesture.startY <= (edgeHeight * 1.5) && isBottomActive {
                            gesture.action = config.bottomEdgeAction
                            gesture.edge = .bottom
                            gesture.isHorizontal = true
                        }
                    } else {
                        if gesture.startX <= (edgeWidth * 1.5) && isLeftActive {
                            gesture.action = config.leftEdgeAction
                            gesture.edge = .left
                            gesture.isHorizontal = false
                        } else if gesture.startX >= (1.0 - edgeWidth * 1.5) && isRightActive {
                            gesture.action = config.rightEdgeAction
                            gesture.edge = .right
                            gesture.isHorizontal = false
                        }
                    }
                }

                let primaryMovement = gesture.isHorizontal ? dx : dy

                // Directional inward drift rejection:
                // Cancel edge lock if finger is moving into the body of the trackpad
                let isDriftingInward: Bool
                if gesture.isHorizontal {
                    isDriftingInward = dy > (edgeHeight * 0.9) && dy > (dx * 1.2)
                } else {
                    isDriftingInward = dx > (edgeWidth * 0.9) && dx > (dy * 1.2)
                }

                if !gesture.isCornerStart && isDriftingInward {
                    cancelGesture()
                    return
                }

                if primaryMovement >= engagementThreshold && now - gesture.touchStartTime >= minEngagementDelay {
                    if gesture.action != .none, let edge = gesture.edge, edge == .left || edge == .right {
                        let sinceKeyPress = secondsSinceKeyPress()
                        if let reason = sideSlides.rejection(
                            of: gesture.touchID, among: fingers, length: gesture.maxLength, edgeWidth: edgeWidth,
                            sinceKeyPress: sinceKeyPress, lastPalm: edge == .left ? lastPalmTimeLeft : lastPalmTimeRight, at: now
                        ) {
                            Self.tapLog.notice("Ignored a slide at \(edge.rawValue, privacy: .public): \(reason.rawValue, privacy: .public), length \(gesture.maxLength, privacy: .public), \(sinceKeyPress, format: .fixed(precision: 2), privacy: .public) s after a key")
                            sideSlides.reject(gesture.touchID)
                            cancelGesture()
                            return
                        }
                        Self.tapLog.notice("Slide at \(edge.rawValue, privacy: .public), length \(gesture.maxLength, privacy: .public), \(sinceKeyPress, format: .fixed(precision: 2), privacy: .public) s after a key, \(now - gesture.touchStartTime, format: .fixed(precision: 2), privacy: .public) s after landing")
                    }
                    gesture.hasEngaged = true
                    gesture.lastX = x
                    gesture.lastY = y
                    gesture.lastHapticValue = currentValue(for: gesture.action)
                    if let control = systemKeyControl(for: gesture.action) {
                        gesture.keyStepper = KeyStepper(start: gesture.lastHapticValue + systemKeys.pendingChange(for: control))
                    }

                    if gesture.action == .playbackPosition {
                        playbackController.begin()
                    } else if gesture.action == .audioOutputSwitch {
                        let devices = AudioDeviceController.shared.outputDevices()
                        gesture.audioDevices = devices
                        if let defaultID = AudioDeviceController.shared.currentDefaultOutputDeviceID(),
                           let idx = devices.firstIndex(where: { $0.id == defaultID }) {
                            gesture.selectedAudioIndex = idx
                        } else {
                            gesture.selectedAudioIndex = 0
                        }
                    } else if gesture.action == .audioInputSwitch {
                        let devices = AudioDeviceController.shared.inputDevices()
                        gesture.audioDevices = devices
                        if let defaultID = AudioDeviceController.shared.currentDefaultInputDeviceID(),
                           let idx = devices.firstIndex(where: { $0.id == defaultID }) {
                            gesture.selectedAudioIndex = idx
                        } else {
                            gesture.selectedAudioIndex = 0
                        }
                    }

                    activeGesture = gesture

                    // Physical Force Touch click upon engagement (Actuation ID 6)
                    if gesture.action != .none {
                        playSlideHaptic(gesture)
                    }

                    // Freeze cursor strictly upon engagement so normal pointer movement is never hijacked
                    if config.isCursorFreezeEnabled && gesture.action != .none {
                        freezeCursor()
                    }
                }
            }

            if gesture.hasEngaged && gesture.action != .none {
                let deltaPos = gesture.isHorizontal ? (x - gesture.lastX) : (y - gesture.lastY)
                gesture.lastX = x
                gesture.lastY = y

                if abs(deltaPos) > 0.0001 {
                    let sensitivity: Float
                    switch gesture.action {
                    case .brightness: sensitivity = Float(config.brightnessSensitivity)
                    case .volume: sensitivity = Float(config.volumeSensitivity)
                    case .keyboardBacklight: sensitivity = Float(config.keyboardSensitivity)
                    case .nightShift: sensitivity = Float(config.nightShiftSensitivity)
                    case .playbackPosition: sensitivity = Float(config.volumeSensitivity)
                    case .audioOutputSwitch, .audioInputSwitch, .none: sensitivity = 1.0
                    }

                    let delta = deltaPos * sensitivity * baseGain

                    switch gesture.action {
                    case .brightness:
                        if slideWithSystemKeys(.brightness, delta: delta, gesture: &gesture) { break }
                        let newBrightness = brightnessController.adjustBrightness(by: delta)
                        handleSliderHaptics(newVal: newBrightness, gesture: &gesture)

                    case .volume:
                        if slideWithSystemKeys(.volume, delta: delta, gesture: &gesture) { break }
                        let newVolume = volumeController.adjustVolume(by: delta)
                        handleSliderHaptics(newVal: newVolume, gesture: &gesture)

                    case .keyboardBacklight:
                        let newKB = keyboardController.adjustBrightness(by: delta)
                        handleSliderHaptics(newVal: newKB, gesture: &gesture)

                    case .nightShift:
                        let newWarmth = nightShiftController.adjustWarmth(by: delta)
                        handleSliderHaptics(newVal: newWarmth, gesture: &gesture)

                    case .playbackPosition:
                        guard let progress = playbackController.adjust(by: delta) else { break }
                        if !gesture.hasPlaybackProgress {
                            gesture.hasPlaybackProgress = true
                            gesture.lastHapticValue = progress.slideUnits
                        }
                        handleSliderHaptics(newVal: progress.fraction, tickValue: progress.slideUnits, gesture: &gesture)

                    case .audioOutputSwitch, .audioInputSwitch:
                        guard !gesture.audioDevices.isEmpty else { break }
                        gesture.audioAccumulatedDelta += deltaPos
                        let stepThreshold: Float = 0.055
                        if abs(gesture.audioAccumulatedDelta) >= stepThreshold {
                            let steps = Int(gesture.audioAccumulatedDelta / stepThreshold)
                            gesture.audioAccumulatedDelta -= Float(steps) * stepThreshold

                            let oldIndex = gesture.selectedAudioIndex
                            let newIndex = max(0, min(gesture.audioDevices.count - 1, oldIndex + steps))
                            if newIndex != oldIndex {
                                gesture.hasHitMinBoundary = false
                                gesture.hasHitMaxBoundary = false
                                gesture.selectedAudioIndex = newIndex
                                playSlideHaptic(gesture)
                            } else {
                                // Boundary bump when attempting to slide past the list ends
                                let isAtStart = (oldIndex == 0 && steps < 0)
                                let isAtEnd = (oldIndex == gesture.audioDevices.count - 1 && steps > 0)
                                if isAtStart && !gesture.hasHitMinBoundary {
                                    gesture.hasHitMinBoundary = true
                                    playSlideHaptic(gesture)
                                } else if isAtEnd && !gesture.hasHitMaxBoundary {
                                    gesture.hasHitMaxBoundary = true
                                    playSlideHaptic(gesture)
                                }
                            }
                        }

                    case .none:
                        break
                    }
                }

                activeGesture = gesture
            }
        } else {
            // Idle state: Check if a finger lands strictly within an active edge zone or a configured corner
            guard fingers.count >= 1 && fingers.count <= 2 else { return }

            let isLeftActive = config.leftEdgeAction != .none
            let isRightActive = config.rightEdgeAction != .none
            let isTopActive = config.topEdgeAction != .none
            let isBottomActive = config.bottomEdgeAction != .none

            let isEdgeTouch: (MTTouch) -> Bool = { [weak self] t in
                guard let self else { return false }
                let px = t.normalized.position.x
                let py = t.normalized.position.y

                if isLeftActive && px <= edgeWidth { return true }
                if isRightActive && px >= (1.0 - edgeWidth) { return true }
                if isTopActive && py >= (1.0 - edgeHeight) { return true }
                if isBottomActive && py <= edgeHeight { return true }

                if let c = self.cornerFor(x: px, y: py, edgeWidth: edgeWidth) {
                    return self.actionFor(corner: c) != .none
                }
                return false
            }

            guard let touch = fingers.first(where: { !sideSlides.rejected.contains($0.identifier) && isEdgeTouch($0) }) else { return }

            let x = touch.normalized.position.x
            let y = touch.normalized.position.y

            let detectedCorner = cornerFor(x: x, y: y, edgeWidth: edgeWidth)
            let isCornerActionConfigured = detectedCorner.map { actionFor(corner: $0) != .none } ?? false

            // Check if modifier key is required
            if config.requireModifier && !isCornerActionConfigured {
                let flags = CGEventSource.flagsState(.hidSystemState)
                let hasRequiredModifier = flags.contains(.maskAlternate) || flags.contains(.maskSecondaryFn)
                if !hasRequiredModifier {
                    return
                }
            }

            // Determine matching rails based on touch location
            let inLeft = isLeftActive && x <= edgeWidth
            let inRight = isRightActive && x >= (1.0 - edgeWidth)
            let inTop = isTopActive && y >= (1.0 - edgeHeight)
            let inBottom = isBottomActive && y <= edgeHeight

            let detectedEdge: TrackpadEdge?
            let isHorizontal: Bool

            if inTop && !inLeft && !inRight {
                detectedEdge = .top
                isHorizontal = true
            } else if inBottom && !inLeft && !inRight {
                detectedEdge = .bottom
                isHorizontal = true
            } else if inLeft && !inTop && !inBottom {
                detectedEdge = .left
                isHorizontal = false
            } else if inRight && !inTop && !inBottom {
                detectedEdge = .right
                isHorizontal = false
            } else if inTop || inBottom {
                // In corner near top or bottom rail:
                // Check distance to horizontal rail vs vertical rail
                let distHoriz = inTop ? (1.0 - y) : y
                let distVert = (x <= 0.5) ? x : (1.0 - x)
                if distHoriz <= distVert {
                    detectedEdge = inTop ? .top : .bottom
                    isHorizontal = true
                } else {
                    detectedEdge = (x <= 0.5) ? .left : .right
                    isHorizontal = false
                }
            } else if inLeft || inRight {
                detectedEdge = inLeft ? .left : .right
                isHorizontal = false
            } else if isCornerActionConfigured {
                // Landed in a corner without an active slide rail (tap only)
                detectedEdge = nil
                isHorizontal = false
            } else {
                return
            }

            // Check Active Height Zone mode (applies ONLY to vertical side rails)
            let heightMode = config.edgeZoneHeightMode
            if !isHorizontal && !isCornerActionConfigured {
                if heightMode == 1 && y > 0.55 { return }
                if heightMode == 2 && y > 0.30 { return }
            }

            let edgeAction = detectedEdge.map { edgeActionFor(edge: $0) } ?? .none
            guard edgeAction != .none || isCornerActionConfigured else { return }

            let initialVal = currentValue(for: edgeAction)
            let now = ProcessInfo.processInfo.systemUptime

            activeGesture = ActiveGesture(
                action: edgeAction,
                edge: detectedEdge,
                isHorizontal: isHorizontal,
                touchID: touch.identifier,
                startX: x,
                startY: y,
                lastX: x,
                lastY: y,
                hasEngaged: false,
                lastHapticValue: initialVal,
                isCornerStart: isCornerActionConfigured || ((inTop || inBottom) && (inLeft || inRight)),
                initialCorner: detectedCorner,
                touchStartTime: now,
                maxLength: touch.majorAxis,
                hasHitMinBoundary: initialVal <= 0.001,
                hasHitMaxBoundary: initialVal >= 0.999
            )
        }
    }

    // MARK: - Native HUD (Simulated System Keys)

    /// The system control to drive for this action, or nil when Rim should set the value directly.
    private func systemKeyControl(for action: EdgeAction) -> SystemKeyController.Control? {
        guard config.isNativeHUDEnabled, systemKeys.hasPermission else { return nil }
        switch action {
        case .volume: return .volume
        case .brightness: return .brightness
        default: return nil
        }
    }

    private func slideWithSystemKeys(_ control: SystemKeyController.Control, delta: Float, gesture: inout ActiveGesture) -> Bool {
        guard var stepper = gesture.keyStepper else { return false }
        systemKeys.press(control, steps: stepper.advance(by: delta))
        gesture.keyStepper = stepper
        handleSliderHaptics(newVal: stepper.value, gesture: &gesture)
        return true
    }

    // MARK: - Haptics

    private func playHaptic() {
        bridge.performHaptic(strength: config.currentHaptics().strength)
    }

    private func playSlideHaptic(_ gesture: ActiveGesture) {
        guard let edge = gesture.edge, config.currentHaptics().edges.contains(edge) else { return }
        playHaptic()
    }

    /// Plays the haptic at the current strength so it can be tried from Preferences.
    public func previewHaptic() {
        playHaptic()
    }

    // MARK: - Haptic Slider & Boundary Handling

    /// - Parameter tickValue: scale used to space the ticks, when it differs from the 0...1 value.
    private func handleSliderHaptics(newVal: Float, tickValue: Float? = nil, gesture: inout ActiveGesture) {
        let tickValue = tickValue ?? newVal

        // 1. Min Boundary (0% hit)
        if newVal <= 0.001 {
            if !gesture.hasHitMinBoundary {
                gesture.hasHitMinBoundary = true
                gesture.lastHapticValue = tickValue
                playSlideHaptic(gesture)
            }
            return
        } else {
            gesture.hasHitMinBoundary = false
        }

        // 2. Max Boundary (100% hit)
        if newVal >= 0.999 {
            if !gesture.hasHitMaxBoundary {
                gesture.hasHitMaxBoundary = true
                gesture.lastHapticValue = tickValue
                playSlideHaptic(gesture)
            }
            return
        } else {
            gesture.hasHitMaxBoundary = false
        }

        // 3. Regular incremental tick
        if abs(tickValue - gesture.lastHapticValue) >= HapticSettings.tickSpacing {
            gesture.lastHapticValue = tickValue
            playSlideHaptic(gesture)
        }
    }

    // MARK: - Edge Helpers

    private func edgeActionFor(edge: TrackpadEdge) -> EdgeAction {
        switch edge {
        case .left: return config.leftEdgeAction
        case .right: return config.rightEdgeAction
        case .top: return config.topEdgeAction
        case .bottom: return config.bottomEdgeAction
        }
    }

    private func currentValue(for action: EdgeAction) -> Float {
        switch action {
        case .none, .playbackPosition: return 0.5
        case .brightness: return brightnessController.currentBrightness()
        case .volume: return volumeController.currentVolume()
        case .keyboardBacklight: return keyboardController.currentBrightness()
        case .nightShift: return nightShiftController.currentWarmth()
        case .audioOutputSwitch, .audioInputSwitch: return 0.0
        }
    }

    // MARK: - Corner Detection & Tap Handling

    private func cornerFor(x: Float, y: Float, edgeWidth: Float) -> TrackpadCorner? {
        let cornerW: Float = max(edgeWidth * 1.5, 0.08)
        let cornerH: Float = max(edgeWidth * 1.5, 0.09)
        let isLeft = x <= cornerW
        let isRight = x >= (1.0 - cornerW)
        let isTop = y >= (1.0 - cornerH)
        let isBottom = y <= cornerH

        if isTop && isLeft { return .topLeft }
        if isTop && isRight { return .topRight }
        if isBottom && isLeft { return .bottomLeft }
        if isBottom && isRight { return .bottomRight }
        return nil
    }

    /// Whether a touch in a top corner came from typing rather than from a deliberate tap.
    private func isAccidentalTap(_ gesture: ActiveGesture, in corner: TrackpadCorner, at now: TimeInterval) -> Bool {
        guard corner == .topLeft || corner == .topRight, now - gesture.touchStartTime <= CornerTapDetector<TrackpadCorner>.maxTapDuration,
              let reason = TypingTapGuard.rejection(
                  sinceKeyPress: secondsSinceKeyPress() - (now - gesture.touchStartTime),
                  sincePalm: gesture.touchStartTime - lastPalmTime, length: gesture.maxLength
              )
        else { return false }
        Self.tapLog.notice("Ignored a tap at \(corner.rawValue, privacy: .public): \(reason.rawValue, privacy: .public), length \(gesture.maxLength, privacy: .public), \(self.secondsSinceKeyPress(), format: .fixed(precision: 2), privacy: .public) s after a key")
        return true
    }

    private func actionFor(corner: TrackpadCorner) -> TapAction {
        switch corner {
        case .topLeft: return config.topLeftAction
        case .topRight: return config.topRightAction
        case .bottomLeft: return config.bottomLeftAction
        case .bottomRight: return config.bottomRightAction
        }
    }

    private func executeCornerAction(_ corner: TrackpadCorner) {
        let action = actionFor(corner: corner)
        guard action != .none else { return }
        SystemActionController.shared.execute(action)
        if config.currentHaptics().corners.contains(corner) { playHaptic() }
        Self.tapLog.notice("Double-tap at \(corner.rawValue, privacy: .public), length \(self.activeGesture?.maxLength ?? 0, privacy: .public), \(self.secondsSinceKeyPress(), format: .fixed(precision: 2), privacy: .public) s after a key")
    }
}
