import Foundation

/// Recognizes palm contacts (such as the thumb-side heel of the hand) by the length of their contact ellipse.
///
/// Measured on a MacBook trackpad: finger slides peaked at 9.5, while palms reached 11 or more within 50 ms.
struct PalmFilter {
    /// Contacts at least this long are palms.
    static let palmLength: Float = 10.8
    /// Once a slide is running, a finger may flatten a little more before it is taken for a palm.
    static let palmLengthWhileSliding: Float = 12.5

    /// Touches identified as palms. They stay rejected until they lift, even if the contact shrinks again.
    private(set) var rejected: Set<Int32> = []

    mutating func update(_ touches: [MTTouch], slidingTouch: Int32?) {
        // Identifiers are reused: forget touches that lifted or have only just begun
        rejected.formIntersection(touches.filter { $0.state == 3 || $0.state == 4 }.map(\.identifier))
        for touch in touches where touch.state >= 2 && touch.state <= 4 {
            let limit = touch.identifier == slidingTouch ? Self.palmLengthWhileSliding : Self.palmLength
            if touch.majorAxis >= limit { rejected.insert(touch.identifier) }
        }
    }
}

/// Decides, just before a slide on the left or right edge takes effect, whether it is a thumb or palm drifting along
/// the edge instead of a deliberate slide.
struct SideSlideGuard {
    struct Landing {
        let x: Float
        let y: Float
        let time: TimeInterval
    }

    /// How far another finger has to move to count as pointing or scrolling. Less than a slide needs to take effect,
    /// so a pointing finger is noticed first even if both start together.
    static let pointingTravel: Float = 0.01

    enum Reason: String {
        case typing, palmNearby = "palm nearby", largeContact = "large contact"
        case otherFinger = "another finger is moving", fromInside = "came from the middle"
    }

    /// Where and when each touch on the trackpad landed.
    private(set) var landings: [Int32: Landing] = [:]
    /// Touches that were turned down. They stay so until they lift, or a resting hand would get through later.
    private(set) var rejected: Set<Int32> = []

    mutating func update(_ touches: [MTTouch], at now: TimeInterval) {
        let present = touches.filter { $0.state >= 2 && $0.state <= 4 }
        let ids = Set(present.map(\.identifier))
        landings = landings.filter { ids.contains($0.key) }
        rejected.formIntersection(ids)
        for touch in present where landings[touch.identifier] == nil {
            landings[touch.identifier] = Landing(x: touch.normalized.position.x, y: touch.normalized.position.y, time: now)
        }
    }

    mutating func reject(_ id: Int32) { rejected.insert(id) }

    /// - Parameters:
    ///   - fingers: every touch in this frame that isn't a palm.
    ///   - length: longest contact ellipse of the touch so far.
    ///   - lastPalm: the last moment a palm was on the same half of the trackpad.
    func rejection(
        of id: Int32, among fingers: [MTTouch], length: Float, edgeWidth: Float,
        sinceKeyPress: TimeInterval, lastPalm: TimeInterval, at now: TimeInterval
    ) -> Reason? {
        guard let landing = landings[id] else { return nil }
        if sinceKeyPress - (now - landing.time) < TypingTapGuard.typingCooldown { return .typing }
        if landing.time - lastPalm < TypingTapGuard.palmCooldown { return .palmNearby }
        if length > TypingTapGuard.maxFingertipLength { return .largeContact }
        if min(landing.x, 1 - landing.x) > max(edgeWidth * 2, 0.08) { return .fromInside }
        let isPointing = fingers.contains { finger in
            guard finger.identifier != id, let start = landings[finger.identifier] else { return false }
            return hypot(finger.normalized.position.x - start.x, finger.normalized.position.y - start.y) > Self.pointingTravel
        }
        return isPointing ? .otherFinger : nil
    }
}
