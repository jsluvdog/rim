import Foundation

/// Follows each contact, from the first finger down to the last finger up, and tells three-finger taps from
/// three-finger drags.
///
/// A drag is often a series of strokes, with short touches in between while the fingers are repositioned. Those look
/// like taps, so taps are ignored for a moment after a drag.
struct ThreeFingerTapDetector {
    /// Longest tap, first finger down to last finger up.
    static let maxTapDuration: TimeInterval = 0.25
    /// Longest time for all three fingers to land.
    static let maxLandingSpread: TimeInterval = 0.10
    /// Farthest any finger may move during a tap.
    static let maxTapTravel: Float = 0.025
    /// A three-finger contact beyond either limit is a drag. In between it is neither: no tap, but no cooldown.
    static let dragTravel: Float = 0.05
    static let dragDuration: TimeInterval = 0.35
    /// How long after a drag a new contact cannot be a tap.
    static let dragCooldown: TimeInterval = 0.6

    /// Every finger that took part in the current contact or, between contacts, in the last one.
    private(set) var fingers: Set<Int32> = []
    private var isTouching = false
    private var origins: [Int32: (x: Float, y: Float)] = [:]
    private var firstLanding: TimeInterval = 0
    private var lastLanding: TimeInterval = 0
    private var travel: Float = 0
    private var lastDragEnd: TimeInterval = -.infinity

    /// - Parameter touching: fingers on the trackpad in this frame, without palms.
    /// - Returns: true when this frame completes a three-finger tap.
    mutating func update(_ touching: [MTTouch], at now: TimeInterval) -> Bool {
        if touching.isEmpty {
            guard isTouching else { return false }
            isTouching = false
            return contactEnded(at: now)
        }

        if !isTouching {
            isTouching = true
            fingers = []
            origins = [:]
            firstLanding = now
            travel = 0
        }
        for touch in touching {
            let position = touch.normalized.position
            if let origin = origins[touch.identifier] {
                travel = max(travel, hypot(position.x - origin.x, position.y - origin.y))
            } else {
                origins[touch.identifier] = (position.x, position.y)
                fingers.insert(touch.identifier)
                lastLanding = now
            }
        }
        return false
    }

    private mutating func contactEnded(at now: TimeInterval) -> Bool {
        let duration = now - firstLanding
        if fingers.count >= 3 && (travel > Self.dragTravel || duration > Self.dragDuration) {
            lastDragEnd = now
            return false
        }
        return fingers.count == 3
            && duration >= 0.04 && duration <= Self.maxTapDuration
            && lastLanding - firstLanding <= Self.maxLandingSpread
            && travel <= Self.maxTapTravel
            && firstLanding - lastDragEnd >= Self.dragCooldown
    }
}

/// Recognizes two quick taps on the same corner.
struct CornerTapDetector<Corner: Equatable> {
    /// Longest time between the two taps, finger-up to finger-up.
    static var maxInterval: TimeInterval { 0.24 }
    static var maxTapDuration: TimeInterval { 0.20 }
    static var maxTapTravel: Float { 0.03 }

    private var lastTap: (corner: Corner, time: TimeInterval)?

    /// Call when a finger that landed in a corner lifts.
    /// - Parameter isOnlyFinger: whether no other finger took part in the contact.
    /// - Returns: true when this completes a double-tap.
    mutating func fingerLifted(
        from corner: Corner, duration: TimeInterval, travel: Float, isOnlyFinger: Bool, at now: TimeInterval
    ) -> Bool {
        guard isOnlyFinger, duration <= Self.maxTapDuration, travel <= Self.maxTapTravel else {
            lastTap = nil
            return false
        }
        if let last = lastTap, last.corner == corner, now - last.time <= Self.maxInterval {
            lastTap = nil
            return true
        }
        lastTap = (corner, now)
        return false
    }

    /// Any other contact in between means the taps do not belong together.
    mutating func reset() { lastTap = nil }
}

/// Rejects accidental taps on the top corners, which lie right below the keyboard, where thumbs and palms brush the
/// trackpad while typing.
struct TypingTapGuard {
    /// How long after a key press a tap still counts as part of typing. Longer than the gaps between keys in steady
    /// typing, but short enough for a deliberate double-tap right after it; 1.5 s blocked those.
    static let typingCooldown: TimeInterval = 0.6
    /// How long after a palm touched the trackpad a tap may belong to the same resting hand.
    static let palmCooldown: TimeInterval = 0.5
    /// Longest contact ellipse of a fingertip. Fingers measured up to 9.5 (see `PalmFilter`); a thumb's side or the
    /// edge of a palm is often longer, even when it is too brief to be recognized as a palm.
    static let maxFingertipLength: Float = 9.6

    enum Reason: String { case typing, palmNearby = "palm nearby", largeContact = "large contact" }

    /// - Parameters:
    ///   - sinceKeyPress: time from the last key press to the moment the finger landed; negative if a key was pressed later.
    ///   - sincePalm: the same for the last moment a palm was on the trackpad.
    ///   - length: longest contact ellipse during the tap.
    static func rejection(sinceKeyPress: TimeInterval, sincePalm: TimeInterval, length: Float) -> Reason? {
        if sinceKeyPress < typingCooldown { return .typing }
        if sincePalm < palmCooldown { return .palmNearby }
        if length > maxFingertipLength { return .largeContact }
        return nil
    }
}
