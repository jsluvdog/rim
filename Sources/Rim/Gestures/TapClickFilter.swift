import ApplicationServices
import Foundation

/// Decides which mouse clicks belong to a three-finger tap.
struct TapClickMatcher {
    /// The click was measured 3-10 ms after the tap is recognized.
    static let window: TimeInterval = 0.15

    private var tapTime: TimeInterval?
    private var isDroppingClick = false

    mutating func tapRecognized(at time: TimeInterval) { tapTime = time }

    /// At most one click is dropped per tap.
    mutating func shouldDropMouseDown(at time: TimeInterval) -> Bool {
        isDroppingClick = tapTime.map { time - $0 <= Self.window } ?? false
        tapTime = nil
        return isDroppingClick
    }

    /// A mouse-up is dropped only together with its mouse-down, so no button is left stuck.
    mutating func shouldDropMouseUp() -> Bool {
        defer { isDroppingClick = false }
        return isDroppingClick
    }
}

/// With Tap to Click or three-finger drag on, macOS also turns a three-finger tap into a click at the pointer. Over a
/// video that click toggles playback again and cancels out Play / Pause, so it is swallowed here.
/// Requires the Accessibility permission; without it clicks pass through unchanged.
final class TapClickFilter {
    private let queue: DispatchQueue
    private var matcher = TapClickMatcher() // confined to queue
    private var port: CFMachPort? // confined to queue

    /// - Parameter queue: the gesture queue. Clicks wait for it, so a tap whose frames are still queued is seen first.
    init(queue: DispatchQueue) {
        self.queue = queue
    }

    /// Call on the gesture queue.
    func tapRecognized(at time: TimeInterval) {
        installIfPossible()
        matcher.tapRecognized(at: time)
    }

    /// Call on the gesture queue. Does nothing once installed or while permission is missing.
    func installIfPossible() {
        guard port == nil, AXIsProcessTrusted() else { return }
        let mask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue) | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
        guard let newPort = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let filter = Unmanaged<TapClickFilter>.fromOpaque(refcon).takeUnretainedValue()
                return filter.shouldDrop(type) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        port = newPort

        // Own thread, so a busy main thread can never delay the user's clicks
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, newPort, 0), .commonModes)
            CGEvent.tapEnable(tap: newPort, enable: true)
            CFRunLoopRun()
        }
        thread.name = "rim.clickfilter"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private func shouldDrop(_ type: CGEventType) -> Bool {
        queue.sync {
            switch type {
            case .leftMouseDown:
                return matcher.shouldDropMouseDown(at: ProcessInfo.processInfo.systemUptime)
            case .leftMouseUp:
                return matcher.shouldDropMouseUp()
            case .tapDisabledByTimeout, .tapDisabledByUserInput:
                if let port { CGEvent.tapEnable(tap: port, enable: true) }
                return false
            default:
                return false
            }
        }
    }
}
