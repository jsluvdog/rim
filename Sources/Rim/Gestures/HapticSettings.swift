import Foundation

/// Haptic preferences, stored as one JSON value. Every haptic is the same single click;
/// the user picks how strong it is and which edges, corners, and taps play it.
public struct HapticSettings: Codable, Equatable {
    public typealias Edge = TrackpadGestureManager.TrackpadEdge
    public typealias Corner = TrackpadGestureManager.TrackpadCorner

    public static let strengthRange: ClosedRange<Double> = 0.1...2.0
    /// Change in value (0...1) between two ticks while sliding.
    static let tickSpacing: Float = 0.03

    public var strength: Double = 1.0
    public var edges: Set<Edge> = Set(Edge.allCases)
    public var corners: Set<Corner> = Set(Corner.allCases)
    public var threeFingerTap: Bool = true

    public init() {}

    static func load(from defaults: UserDefaults, key: String) -> HapticSettings {
        if let data = defaults.data(forKey: key), var saved = try? JSONDecoder().decode(HapticSettings.self, from: data) {
            saved.strength = min(max(saved.strength, strengthRange.lowerBound), strengthRange.upperBound)
            return saved
        }

        // Carry over the original single setting (0: Off, 1: Subtle, 2: Strong)
        var settings = HapticSettings()
        switch defaults.object(forKey: "glide_haptic_strength") as? Int {
        case 0:
            settings.edges = []
            settings.corners = []
            settings.threeFingerTap = false
        case 1:
            settings.strength = 0.5
        default:
            break
        }
        return settings
    }

    func save(to defaults: UserDefaults, key: String) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: key) }
    }
}
