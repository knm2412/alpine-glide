import Foundation
import simd

struct Hill {
    enum Grade: String { case green = "Easy", blue = "Medium", black = "Hard" }
    var name: String, note: String, grade: Grade, mood: Int
    var slope: Double, curve: Double, bump: Double, trees: Float

    static let all: [Hill] = [
        Hill(name: "Sunrise Meadow", note: "Wide and gentle", grade: .green, mood: 0, slope: 0.20, curve: 0.6, bump: 0.7, trees: 0.45),
        Hill(name: "Glacier Dawn", note: "Open and rolling", grade: .green, mood: 5, slope: 0.23, curve: 0.4, bump: 1.7, trees: 0.18),
        Hill(name: "Bluebird Bowl", note: "Smooth and sunny", grade: .blue, mood: 1, slope: 0.27, curve: 1.0, bump: 1.0, trees: 0.78),
        Hill(name: "Aurora Ridge", note: "Winding, by headlamp", grade: .blue, mood: 2, slope: 0.29, curve: 1.4, bump: 1.0, trees: 0.80),
        Hill(name: "Alpenglow Chute", note: "Steep and tight", grade: .black, mood: 4, slope: 0.36, curve: 1.7, bump: 1.1, trees: 1.0),
        Hill(name: "Whiteout", note: "Rough, in a storm", grade: .black, mood: 3, slope: 0.33, curve: 1.2, bump: 2.0, trees: 0.85),
    ]
}
/// Ski graphics: colours for the left and right ski, and a shader pattern.
struct Skin {
    var name: String, left: F3, right: F3, pattern: Float
    static let all: [Skin] = [
        Skin(name: "Classic", left: F3(0.01, 0.20, 0.95), right: F3(0.95, 0.025, 0.03), pattern: 0),
        Skin(name: "Ember", left: F3(1.0, 0.22, 0.01), right: F3(1.0, 0.45, 0.01), pattern: 1),
        Skin(name: "Glacier", left: F3(0.10, 0.70, 0.95), right: F3(0.55, 0.85, 0.95), pattern: 3),
        Skin(name: "Neon", left: F3(0.35, 0.95, 0.03), right: F3(0.95, 0.03, 0.50), pattern: 0),
        Skin(name: "Checkmate", left: F3(0.85, 0.85, 0.85), right: F3(0.85, 0.85, 0.85), pattern: 2),
        Skin(name: "Midnight", left: F3(0.22, 0.05, 0.75), right: F3(0.45, 0.06, 0.80), pattern: 1),
        Skin(name: "Coral Dots", left: F3(0.98, 0.16, 0.14), right: F3(0.02, 0.55, 0.50), pattern: 4),
        Skin(name: "Gold Medal", left: F3(0.95, 0.55, 0.06), right: F3(0.95, 0.55, 0.06), pattern: 5),
    ]
}
/// Trail flags. `style` is the pattern, plus 10 for a pennant shape.
struct Flag {
    var name: String, a: F3, b: F3, style: Float
    static let all: [Flag] = [
        Flag(name: "Classic", a: F3(0.90, 0.03, 0.02), b: F3(0.02, 0.12, 0.80), style: 0),
        Flag(name: "Race", a: F3(0.95, 0.12, 0.01), b: F3(0.02, 0.30, 0.90), style: 3),
        Flag(name: "Finish Line", a: F3(0.01, 0.01, 0.012), b: F3(0.01, 0.01, 0.012), style: 1),
        Flag(name: "Pennant", a: F3(1.0, 0.50, 0.01), b: F3(0.90, 0.06, 0.02), style: 10),
        Flag(name: "Candy", a: F3(0.95, 0.05, 0.25), b: F3(0.95, 0.05, 0.25), style: 2),
        Flag(name: "Evergreen", a: F3(0.01, 0.35, 0.12), b: F3(0.01, 0.35, 0.12), style: 12),
    ]
}

/// Everything saved between sessions.
struct Profile: Codable {
    var hill = 2, skin = 0, flag = 0
    var steering = 1, jump = 1, catching = 0, slowmo = 1, view = 0, quality = 1, numbers = 0
    var learned: Set<String> = []
    var best = 0, topSpeed = 0.0, longestAir = 0.0, distance = 0.0, caught = 0, wipeouts = 0

    static let settings: [(key: WritableKeyPath<Profile, Int>, name: String, options: [String])] = [
        (\.steering, "Steering", ["Gentle", "Normal", "Quick"]),
        (\.jump, "Jump height", ["Low", "Normal", "High"]),
        (\.catching, "Catch timing", ["Relaxed", "Normal", "Strict"]),
        (\.slowmo, "Slow motion in the air", ["Off", "Light", "Strong"]),
        (\.view, "Camera", ["Third person", "First person"]),
        (\.quality, "Graphics", ["Smooth", "Balanced", "Sharp"]),
        (\.numbers, "Performance numbers", ["Hide", "Show"]),
    ]
    var steerScale: Double { [0.72, 1, 1.4][steering] }
    var jumpScale: Double { [0.85, 1, 1.18][jump] }
    var window: Double { [0.21, 0.15, 0.09][catching] }
    var airTime: Double { [1, 0.75, 0.5][slowmo] }
    var maxScale: Double { [0.5, 0.65, 0.8][quality] }

    static func load() -> Profile {
        let d = UserDefaults.standard
        if let x = d.data(forKey: "profile"), let p = try? JSONDecoder().decode(Profile.self, from: x) { return p }
        var p = Profile(); p.learned = Set(d.stringArray(forKey: "learned") ?? []); return p
    }
    func save() { if let x = try? JSONEncoder().encode(self) { UserDefaults.standard.set(x, forKey: "profile") } }
}
