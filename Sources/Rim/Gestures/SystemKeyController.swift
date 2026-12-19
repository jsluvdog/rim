import AppKit
import ApplicationServices

/// Simulates the keyboard's volume/brightness keys so macOS applies the change itself and shows its native HUD.
/// Posting these keys requires the Accessibility permission.
public final class SystemKeyController {
    public static let shared = SystemKeyController()

    public enum Control: CaseIterable {
        case volume
        case brightness

        /// NX_KEYTYPE_* codes from IOKit's ev_keymap.h
        fileprivate var upKey: Int { self == .volume ? 0 : 2 }
        fileprivate var downKey: Int { self == .volume ? 1 : 3 }
    }

    /// ⇧⌥ + key moves a quarter of one of the 16 HUD segments.
    public static let stepSize: Float = 1.0 / 64.0
    /// Spacing between key presses: a full 0-100% swipe plays out in about one second.
    private static let keyInterval: TimeInterval = 0.016

    private let queue = DispatchQueue(label: "rim.systemkeys", qos: .userInteractive)
    private var pending: [Control: Int] = [:] // confined to queue
    private var isTicking = false // confined to queue

    private init() {}

    public var hasPermission: Bool { AXIsProcessTrusted() }

    /// Shows the system Accessibility prompt if permission is missing.
    public func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Signed change that is queued but not yet sent, as a 0...1 fraction.
    public func pendingChange(for control: Control) -> Float {
        queue.sync { Float(pending[control] ?? 0) * Self.stepSize }
    }

    /// Queues key presses: positive steps press "up", negative press "down". Opposite steps cancel out.
    public func press(_ control: Control, steps: Int) {
        guard steps != 0 else { return }
        queue.async { [self] in
            pending[control] = max(-66, min(66, (pending[control] ?? 0) + steps))
            if !isTicking {
                isTicking = true
                tick()
            }
        }
    }

    private func tick() {
        var didPost = false
        for control in Control.allCases {
            guard let count = pending[control], count != 0 else { continue }
            post(key: count > 0 ? control.upKey : control.downKey)
            pending[control] = count - count.signum()
            didPost = true
        }
        guard didPost else {
            isTicking = false
            return
        }
        queue.asyncAfter(deadline: .now() + Self.keyInterval) { [weak self] in self?.tick() }
    }

    private func post(key: Int) {
        for state in [0xA, 0xB] { // key down, key up
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)).union([.shift, .option]),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8, // NX_SUBTYPE_AUX_CONTROL_BUTTONS
                data1: (key << 16) | (state << 8),
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

/// Converts continuous finger movement into whole key presses, carrying the remainder between frames.
struct KeyStepper {
    private(set) var value: Float
    private var sent: Float

    init(start: Float) {
        value = max(0, min(1, start))
        sent = value
    }

    mutating func advance(by delta: Float) -> Int {
        let previous = value
        value = max(0, min(1, value + delta))
        var steps = Int(((value - sent) / SystemKeyController.stepSize).rounded(.towardZero))
        sent += Float(steps) * SystemKeyController.stepSize
        // On reaching an end, press a little further so rounding can't leave the system just short of 0% / 100%
        if value != previous {
            if value == 0 { steps -= 2 } else if value == 1 { steps += 2 }
        }
        return steps
    }
}
