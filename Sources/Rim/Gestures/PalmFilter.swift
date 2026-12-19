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
