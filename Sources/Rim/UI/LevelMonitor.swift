import AppKit
import Observation
import SwiftUI

/// A displayed value that glides toward the real one, hiding the small steps in which system levels change.
struct SmoothedLevel {
    /// Time to cover about two thirds of the remaining distance.
    static let timeConstant: TimeInterval = 0.05

    private(set) var shown: Float = 0
    private var target: Float = 0
    private var holdUntil: TimeInterval = 0

    /// Takes a value read from the system. Ignored right after the user dragged the slider, since reads lag behind.
    mutating func read(_ value: Float, at now: TimeInterval) {
        if now >= holdUntil { target = value }
    }

    /// Shows a value the user just picked.
    mutating func set(_ value: Float, at now: TimeInterval) {
        shown = value
        target = value
        holdUntil = now + 0.3
    }

    mutating func advance(by elapsed: TimeInterval) {
        let next = shown + (target - shown) * Float(1 - exp(-elapsed / Self.timeConstant))
        shown = abs(target - next) < 0.001 ? target : next
    }

    mutating func snap() { shown = target }
}

/// Keeps the levels shown in the popup in step with the system, once per display frame while the popup is visible.
@MainActor @Observable
final class LevelMonitor {
    enum Level: CaseIterable { case brightness, volume, keyboard, warmth }

    /// What the sliders show. Changes only when a value actually moved, so an idle popup is not redrawn.
    private(set) var shown: [Level: Float] = [:]
    private(set) var isMuted = false

    @ObservationIgnored private var levels: [Level: SmoothedLevel] = [:]
    @ObservationIgnored private var lastTick: TimeInterval = -.infinity
    @ObservationIgnored private var lastRead: TimeInterval = -.infinity
    private static let readInterval: TimeInterval = 1.0 / 30

    /// - Parameter active: levels that have a slider; the others are not read.
    func tick(at now: TimeInterval, active: [Level]) {
        let elapsed = now - lastTick
        lastTick = now
        let isReopened = elapsed > 0.3

        if isReopened || now - lastRead >= Self.readInterval - 0.002 {
            lastRead = now
            for level in active { levels[level, default: SmoothedLevel()].read(Self.systemValue(of: level), at: now) }
            if active.contains(.volume) {
                let muted = VolumeController.shared.isMuted()
                if muted != isMuted { isMuted = muted }
            }
        }
        for level in active {
            if isReopened || shown[level] == nil {
                levels[level]?.snap()
            } else {
                levels[level]?.advance(by: elapsed)
            }
            publish(level)
        }
    }

    func set(_ level: Level, to value: Float) {
        let applied: Float
        switch level {
        case .brightness: applied = BrightnessController.shared.setBrightness(value)
        case .volume:
            applied = VolumeController.shared.setVolume(value)
            isMuted = VolumeController.shared.isMuted()
        case .keyboard: applied = KeyboardBrightnessController.shared.setBrightness(value)
        case .warmth: applied = NightShiftController.shared.setWarmth(value)
        }
        levels[level, default: SmoothedLevel()].set(applied, at: ProcessInfo.processInfo.systemUptime)
        publish(level)
    }

    private func publish(_ level: Level) {
        guard let value = levels[level]?.shown, shown[level] != value else { return }
        shown[level] = value
    }

    private static func systemValue(of level: Level) -> Float {
        switch level {
        case .brightness: return BrightnessController.shared.currentBrightness()
        case .volume: return VolumeController.shared.currentVolume()
        case .keyboard: return KeyboardBrightnessController.shared.currentBrightness()
        case .warmth: return NightShiftController.shared.currentWarmth()
        }
    }
}

/// Invisible view that calls back on every display frame. macOS pauses it while its window is not visible.
struct FrameTicker: NSViewRepresentable {
    let onFrame: (TimeInterval) -> Void

    func makeNSView(context: Context) -> TickerView { TickerView() }
    func updateNSView(_ view: TickerView, context: Context) { view.onFrame = onFrame }
    static func dismantleNSView(_ view: TickerView, coordinator: ()) { view.stop() }

    final class TickerView: NSView {
        var onFrame: ((TimeInterval) -> Void)?
        private var link: CADisplayLink?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            link = displayLink(target: self, selector: #selector(frame(_:)))
            // Uncapped, the link was measured firing at 240 Hz on a 120 Hz display
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link?.add(to: .main, forMode: .common)
        }

        /// The link keeps this view alive, so it has to be invalidated.
        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc private func frame(_ link: CADisplayLink) {
            onFrame?(ProcessInfo.processInfo.systemUptime)
        }
    }
}
