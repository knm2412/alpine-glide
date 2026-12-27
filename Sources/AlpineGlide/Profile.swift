import Foundation
import simd

/// Ski graphics: colours for the left and right ski, and a shader pattern.
struct Skin {
    var name: String, left: F3, right: F3, pattern: Float, price = 0
    static let all: [Skin] = [
        Skin(name: "Classic", left: F3(0.01, 0.20, 0.95), right: F3(0.95, 0.025, 0.03), pattern: 0),
        Skin(name: "Ember", left: F3(1.0, 0.22, 0.01), right: F3(1.0, 0.45, 0.01), pattern: 1, price: 150),
        Skin(name: "Glacier", left: F3(0.10, 0.70, 0.95), right: F3(0.55, 0.85, 0.95), pattern: 3, price: 300),
        Skin(name: "Neon", left: F3(0.35, 0.95, 0.03), right: F3(0.95, 0.03, 0.50), pattern: 0, price: 500),
        Skin(name: "Checkmate", left: F3(0.85, 0.85, 0.85), right: F3(0.85, 0.85, 0.85), pattern: 2, price: 750),
        Skin(name: "Midnight", left: F3(0.22, 0.05, 0.75), right: F3(0.45, 0.06, 0.80), pattern: 1, price: 1000),
        Skin(name: "Coral Dots", left: F3(0.98, 0.16, 0.14), right: F3(0.02, 0.55, 0.50), pattern: 4, price: 1500),
        Skin(name: "Gold Medal", left: F3(0.95, 0.55, 0.06), right: F3(0.95, 0.55, 0.06), pattern: 5, price: 2500),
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
    var trail = 12, skin = 0, flag = 0
    var steering = 1, jump = 1, catching = 0, slowmo = 1, view = 0, quality = 1, numbers = 0, sound = 1
    var learned: Set<String> = []
    var best = 0, topSpeed = 0.0, longestAir = 0.0, distance = 0.0, caught = 0, wipeouts = 0, bestHills = 0
    // Coins: one for every 10 points. They buy skis.
    var coins = 0, spare = 0, owned: Set<Int> = [0]
    static let pointsPerCoin = 10
    mutating func earn(_ points: Int) { spare += points; coins += spare / Self.pointsPerCoin; spare %= Self.pointsPerCoin }
    /// Wears the skis, buying them first if they can be afforded. Returns how many coins are missing.
    mutating func choose(skin i: Int) -> Int {
        if !owned.contains(i) {
            guard coins >= Skin.all[i].price else { return Skin.all[i].price - coins }
            coins -= Skin.all[i].price; owned.insert(i)
        }
        skin = i; return 0
    }
    var times: [String: Double] = [:]          // best time on each mountain

    static let settings: [(key: WritableKeyPath<Profile, Int>, name: String, options: [String])] = [
        (\.steering, "Steering", ["Gentle", "Normal", "Quick"]),
        (\.jump, "Jump height", ["Low", "Normal", "High"]),
        (\.catching, "Catch timing", ["Relaxed", "Normal", "Strict"]),
        (\.slowmo, "Slow motion in the air", ["Off", "Light", "Strong"]),
        (\.view, "Camera", ["Third person", "First person"]),
        (\.quality, "Graphics", ["Smooth", "Balanced", "Sharp"]),
        (\.sound, "Sound", ["Off", "On"]),
        (\.numbers, "Performance numbers", ["Hide", "Show"]),
    ]
    var steerScale: Double { [0.72, 1, 1.4][steering] }
    var jumpScale: Double { [0.85, 1, 1.18][jump] }
    var window: Double { [0.18, 0.13, 0.08][catching] }
    var airTime: Double { [1, 0.75, 0.5][slowmo] }
    var maxScale: Double { [0.5, 0.65, 0.8][quality] }

    static func load() -> Profile {
        let d = UserDefaults.standard
        if let x = d.data(forKey: "profile"), var saved = try? JSONSerialization.jsonObject(with: x) as? [String: Any],
           let fresh = try? JSONEncoder().encode(Profile()), let base = try? JSONSerialization.jsonObject(with: fresh) as? [String: Any] {
            saved.merge(base) { old, _ in old }      // settings added since the last save get their defaults
            if let y = try? JSONSerialization.data(withJSONObject: saved), var p = try? JSONDecoder().decode(Profile.self, from: y) { p.owned.insert(p.skin); return p }      // skis chosen before the shop opened are kept
        }
        var p = Profile(); p.learned = Set(d.stringArray(forKey: "learned") ?? []); return p
    }
    func save() { if let x = try? JSONEncoder().encode(self) { UserDefaults.standard.set(x, forKey: "profile") } }
}
