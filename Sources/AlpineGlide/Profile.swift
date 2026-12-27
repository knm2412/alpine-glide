import Foundation
import simd

/// Ski graphics: colours for the left and right ski, and a shader pattern.
struct Skin {
    var name: String, left: F3, right: F3, pattern: Float, price = 0
    // Saved games remember skis by their place in this list, so new ones go at the end.
    static let all: [Skin] = [
        Skin(name: "Classic", left: F3(0.01, 0.20, 0.95), right: F3(0.95, 0.025, 0.03), pattern: 0, price: 0),
        Skin(name: "Ember", left: F3(1.0, 0.22, 0.01), right: F3(1.0, 0.45, 0.01), pattern: 1, price: 500),
        Skin(name: "Glacier", left: F3(0.10, 0.70, 0.95), right: F3(0.55, 0.85, 0.95), pattern: 3, price: 900),
        Skin(name: "Neon", left: F3(0.35, 0.95, 0.03), right: F3(0.95, 0.03, 0.50), pattern: 0, price: 1500),
        Skin(name: "Checkmate", left: F3(0.85, 0.85, 0.85), right: F3(0.85, 0.85, 0.85), pattern: 2, price: 2200),
        Skin(name: "Midnight", left: F3(0.22, 0.05, 0.75), right: F3(0.45, 0.06, 0.80), pattern: 1, price: 3000),
        Skin(name: "Coral Dots", left: F3(0.98, 0.16, 0.14), right: F3(0.02, 0.55, 0.50), pattern: 4, price: 4500),
        Skin(name: "Gold Medal", left: F3(0.95, 0.55, 0.06), right: F3(0.95, 0.55, 0.06), pattern: 5, price: 7500),
        Skin(name: "Mint", left: F3(0.08, 0.80, 0.42), right: F3(0.30, 0.90, 0.62), pattern: 1, price: 700),
        Skin(name: "Arrow", left: F3(0.02, 0.28, 0.90), right: F3(1.0, 0.30, 0.01), pattern: 9, price: 1200),
        Skin(name: "Bubblegum", left: F3(0.98, 0.22, 0.48), right: F3(0.35, 0.60, 0.98), pattern: 4, price: 1800),
        Skin(name: "Candy Cane", left: F3(0.90, 0.02, 0.04), right: F3(0.88, 0.88, 0.88), pattern: 3, price: 2600),
        Skin(name: "Backcountry", left: F3(0.20, 0.32, 0.07), right: F3(0.42, 0.27, 0.11), pattern: 8, price: 4000),
        Skin(name: "Superstar", left: F3(0.98, 0.62, 0.03), right: F3(0.92, 0.92, 0.95), pattern: 7, price: 5500),
        Skin(name: "Thunder", left: F3(1.0, 0.72, 0.02), right: F3(0.05, 0.55, 1.0), pattern: 11, price: 6500),
        Skin(name: "Wildfire", left: F3(1.0, 0.16, 0.01), right: F3(1.0, 0.16, 0.01), pattern: 6, price: 9000),
        Skin(name: "Frostbite", left: F3(0.45, 0.88, 1.0), right: F3(0.80, 0.94, 1.0), pattern: 11, price: 12000),
        Skin(name: "Rainbow", left: F3(0.90, 0.10, 0.60), right: F3(0.05, 0.60, 0.80), pattern: 10, price: 18000),
        Skin(name: "Galaxy", left: F3(0.50, 0.07, 0.90), right: F3(0.03, 0.32, 0.90), pattern: 12, price: 25000),
        Skin(name: "Tiger", left: F3(1.0, 0.30, 0.01), right: F3(1.0, 0.30, 0.01), pattern: 14, price: 8000),
        Skin(name: "Zebra", left: F3(0.90, 0.90, 0.90), right: F3(0.90, 0.90, 0.90), pattern: 14, price: 8500),
        Skin(name: "Moo", left: F3(0.90, 0.90, 0.88), right: F3(0.90, 0.90, 0.88), pattern: 15, price: 3500),
        Skin(name: "Sunset", left: F3(0.70, 0.02, 0.42), right: F3(0.95, 0.06, 0.20), pattern: 16, price: 10000),
        Skin(name: "Dragon", left: F3(0.02, 0.60, 0.16), right: F3(0.85, 0.05, 0.03), pattern: 17, price: 11000),
        Skin(name: "Retro", left: F3(0.98, 0.05, 0.62), right: F3(0.02, 0.75, 0.95), pattern: 18, price: 5000),
        Skin(name: "Valentine", left: F3(0.95, 0.03, 0.12), right: F3(0.98, 0.30, 0.50), pattern: 19, price: 2800),
        Skin(name: "Magma", left: F3(1.0, 0.10, 0.01), right: F3(1.0, 0.10, 0.01), pattern: 20, price: 15000),
        Skin(name: "Toxic", left: F3(0.20, 0.95, 0.02), right: F3(0.20, 0.95, 0.02), pattern: 20, price: 13000),
        Skin(name: "Lumberjack", left: F3(0.80, 0.03, 0.03), right: F3(0.80, 0.03, 0.03), pattern: 21, price: 2000),
        Skin(name: "Bumblebee", left: F3(1.0, 0.66, 0.01), right: F3(1.0, 0.66, 0.01), pattern: 9, price: 1000),
        Skin(name: "Arctic", left: F3(0.80, 0.86, 0.92), right: F3(0.45, 0.66, 0.85), pattern: 8, price: 4800),
        Skin(name: "Blackout", left: F3(0.13, 0.13, 0.15), right: F3(0.13, 0.13, 0.15), pattern: 5, price: 6000),
        Skin(name: "Royal", left: F3(0.42, 0.06, 0.85), right: F3(0.98, 0.62, 0.03), pattern: 7, price: 7000),
        Skin(name: "Blue Flame", left: F3(0.02, 0.16, 1.0), right: F3(0.02, 0.16, 1.0), pattern: 22, price: 20000),
    ]
    static let shop = all.indices.sorted { all[$0].price < all[$1].price }

    // The player's own design. The other patterns can only be bought.
    static let custom = 1000
    static let paints: [F3] = [F3(0.90, 0.02, 0.03), F3(1.0, 0.20, 0.01), F3(1.0, 0.48, 0.01), F3(1.0, 0.80, 0.03), F3(0.45, 0.90, 0.03), F3(0.02, 0.50, 0.10), F3(0.03, 0.72, 0.45), F3(0.02, 0.50, 0.55),
                               F3(0.15, 0.72, 0.98), F3(0.01, 0.22, 0.95), F3(0.03, 0.05, 0.35), F3(0.30, 0.05, 0.80), F3(0.70, 0.08, 0.85), F3(0.98, 0.10, 0.45), F3(0.90, 0.90, 0.90), F3(0.06, 0.06, 0.07)]
    static let patterns: [(name: String, id: Float)] = [("Stripes", 0), ("Fade", 1), ("Checks", 2), ("Zigzag", 3), ("Dots", 4), ("Racing", 5), ("Arrows", 9), ("Plain", 13)]

    /// How much of the colour shows at a point on the ski, and which colour it is. Must match skiPaint in Shaders.metal.
    static func paint(_ pattern: Float, _ x: Float, _ z: Float, _ c: F3) -> (g: Float, c: F3) {
        func step(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(max((v - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        func part(_ v: Float) -> Float { v - v.rounded(.down) }
        func tri(_ v: Float) -> Float { abs(part(v) - 0.5) - 0.25 }
        switch Int(pattern) {
        case 1: return (step(0.35, -0.75, z), c)
        case 2: return ((floor(z / 0.03 + 100) + floor(x / 0.03 + 100)).truncatingRemainder(dividingBy: 2), c)
        case 3: return (step(0.004, 0, abs(x - tri(z * 6) * 0.13) - 0.010), c)
        case 4: return (step(0.022, 0.019, length(SIMD2(x, (part(z * 12) - 0.5) / 12))), c)
        case 5: return (step(0.013, 0.011, abs(x)) + step(0.003, 0.001, abs(abs(x) - 0.026)), c)
        case 6:
            let f = z + 0.50 - 0.42 * abs(part(x * 26 + 0.5) - 0.5) * 2 * (0.65 + 0.35 * sin(x * 95 + 1))
            return (step(0.012, 0, f), mix(c, F3(1.0, 0.72, 0.04), t: step(-0.03, -0.30, f)))
        case 7:
            let q = (part(z * 9) - 0.5) / 9, k = abs(part(atan2(x, -q) * 0.795775) - 0.5) * 2
            return (step(0.002, 0, length(SIMD2(x, q)) - 0.014 - 0.022 * pow(k, 1.5)), c)
        case 8:
            let v = sin(x * 70 + sin(z * 9) * 2) + sin(z * 23 + sin(x * 60) * 1.5)
            return (0.22 + 0.33 * step(-0.42, -0.36, v) + 0.45 * step(0.50, 0.56, v), c)
        case 9: return (step(0.03, 0, abs(part((z - abs(x) * 1.5) * 7) - 0.5) - 0.22), c)
        case 10:
            let h = z * 0.75 * 6.28318, r = F3(cos(h), cos(h + 2.094), cos(h + 4.189)) * 0.5 + 0.5
            return (1, r * r)
        case 11:
            let d = abs(x - tri(z * 3.1) * 0.10 - tri(z * 10.7 + 0.3) * 0.045)
            return (step(0.007, 0.004, d) + 0.35 * exp(-d * 70), mix(c, F3(repeating: 1), t: 0.7 * step(0.004, 0.001, d)))
        case 12:
            let cloud = 0.5 + 0.25 * sin(z * 11 + sin(x * 50) * 1.2) + 0.25 * sin(z * 5 - x * 45), a = floor(z * 95), b = floor(x * 95), n = part(sin(a * 12.9898 + b * 78.233) * 437.585)
            let star = n > 0.90 ? step(0.0042, 0.0015, length(SIMD2(x - (b + 0.5) / 95, z - (a + 0.5) / 95))) : 0
            return (max(cloud * cloud, star), mix(c, F3(repeating: 1), t: star))
        case 13: return (1, c)
        case 14:        // stripes in from both edges, tapering to points
            let v = abs(part(z * 9 + abs(x) * 9 + (x > 0 ? 0.35 : 0) + 0.12 * sin(z * 31)) - 0.5)
            return (step(0, 0.05, v - 0.30 * step(0.004, 0.045, abs(x))), c)
        case 15: return (1 - step(0.62, 0.70, sin(x * 55 + sin(z * 7) * 3) + sin(z * 17 + sin(x * 40) * 2)), c)
        case 16: return (1, mix(c, F3(1.0, 0.62, 0.05), t: step(-0.75, 0.70, z)))
        case 17:
            let row = (z / 0.026).rounded(.down), u = part(x / 0.030 + 0.5 * (row - 2 * (row / 2).rounded(.down))) - 0.5, v = part(z / 0.026)
            return (0.12 + 0.88 * step(1.05, 0.25, length(SIMD2(u * 1.7, v))), c)
        case 18: return (max(step(0.40, 0.46, abs(part(x * 32) - 0.5)), step(0.43, 0.47, abs(part(z * 15) - 0.5))) + 0.12, c)
        case 19:
            let u = x / 0.024, v = 0.15 - (part(z * 10) - 0.5) / 0.24, k = u * u + v * v - 1
            return (step(0.05, -0.05, k * k * k - u * u * v * v * v), c)
        case 20:
            let d = abs(sin(x * 62 + sin(z * 12) * 2) + sin(z * 26 + sin(x * 50) * 2))
            return (step(0.50, 0.05, d), mix(c, F3(1.0, 0.85, 0.15), t: step(0.22, 0.02, d)))
        case 21: return (0.10 + 0.45 * step(0.02, 0, abs(part(x * 18 + 0.25) - 0.5) - 0.24) + 0.45 * step(0.02, 0, abs(part(z * 10) - 0.5) - 0.24), c)
        case 22:
            let f = z + 0.50 - 0.42 * abs(part(x * 26 + 0.5) - 0.5) * 2 * (0.65 + 0.35 * sin(x * 95 + 1))
            return (step(0.012, 0, f), mix(c, F3(0.45, 0.92, 1.0), t: step(-0.03, -0.30, f)))
        default: return (z > 0.05 ? 0 : step(0.004, 0, abs(part((z + x * 1.6) * 5) - 0.5) - 0.13 * step(0.1, -0.85, z)), c)
        }
    }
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
    // Coins are earned with points and buy skis.
    var coins = 0, spare = 0, owned: Set<Int> = [0]
    static let pointsPerCoin = 25
    mutating func earn(_ points: Int) { spare += points; coins += spare / Self.pointsPerCoin; spare %= Self.pointsPerCoin }
    /// Wears the skis, buying them first if they can be afforded. Returns how many coins are missing.
    mutating func choose(skin i: Int) -> Int {
        if i != Skin.custom && !owned.contains(i) {
            guard coins >= Skin.all[i].price else { return Skin.all[i].price - coins }
            coins -= Skin.all[i].price; owned.insert(i)
        }
        skin = i; return 0
    }
    var mine = [9, 3, 6]          // the player's own skis: left colour, right colour, pattern
    func design(_ i: Int) -> Skin {
        if Skin.all.indices.contains(i) { return Skin.all[i] }
        return Skin(name: "Your own", left: Skin.paints[mine[0]], right: Skin.paints[mine[1]], pattern: Skin.patterns[mine[2]].id)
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
            if let y = try? JSONSerialization.data(withJSONObject: saved), var p = try? JSONDecoder().decode(Profile.self, from: y) { if p.skin != Skin.custom { p.owned.insert(p.skin) }; return p }      // skis chosen before the shop opened are kept
        }
        var p = Profile(); p.learned = Set(d.stringArray(forKey: "learned") ?? []); return p
    }
    func save() { if let x = try? JSONEncoder().encode(self) { UserDefaults.standard.set(x, forKey: "profile") } }
}
