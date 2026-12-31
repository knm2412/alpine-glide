import Foundation
import simd
import SkiInput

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
    ] + extra

    // The player's own designs are numbered from `custom`, in the order they were made. `draft` is the one in the ski maker. The other patterns can only be bought.
    static let custom = 1000, draft = 999, makePrice = 10000
    static let paints: [F3] = [F3(0.90, 0.02, 0.03), F3(1.0, 0.20, 0.01), F3(1.0, 0.48, 0.01), F3(1.0, 0.80, 0.03), F3(0.45, 0.90, 0.03), F3(0.02, 0.50, 0.10), F3(0.03, 0.72, 0.45), F3(0.02, 0.50, 0.55),
                               F3(0.15, 0.72, 0.98), F3(0.01, 0.22, 0.95), F3(0.03, 0.05, 0.35), F3(0.30, 0.05, 0.80), F3(0.70, 0.08, 0.85), F3(0.98, 0.10, 0.45), F3(0.90, 0.90, 0.90), F3(0.06, 0.06, 0.07)]
    static let patterns: [(name: String, id: Float)] = [("Stripes", 0), ("Fade", 1), ("Checks", 2), ("Zigzag", 3), ("Dots", 4), ("Racing", 5), ("Arrows", 9), ("Plain", 13)]

    /// How much of the colour shows at a point on the ski, and which colour it is. Must match skiPaint in Shaders.metal.
    static func paint(_ pattern: Float, _ x: Float, _ z: Float, _ c: F3) -> (g: Float, c: F3) {
        func step(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(max((v - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        func part(_ v: Float) -> Float { v - v.rounded(.down) }
        func tri(_ v: Float) -> Float { abs(part(v) - 0.5) - 0.25 }
        if pattern > 22 { return more(Int(pattern), x, z, c) }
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
extension Skin {
    /// The same graphic on a snowboard: left colour at the nose, right colour at the tail. Must match boardPaint in Shaders.metal.
    func boardPaint(_ x: Float, _ z: Float) -> (g: Float, c: F3) {
        let p = Int(pattern), ends = [0, 1, 6, 16, 22, 59].contains(p), full = ends || [10, 11, 39, 55].contains(p)
        return Skin.paint(pattern, x / 2.4, ends ? -abs(z) * 1.13 : full ? z * 1.13 : z / 2.4, z + x * 0.5 < 0 ? left : right)
    }
}
/// Trail flags. `style` is the pattern. Add 10 (or 100) for a pennant and 200 for a swallowtail.
struct Flag {
    var name: String, a: F3, b: F3, style: Float
    static let all: [Flag] = [
        Flag(name: "Classic", a: F3(0.90, 0.03, 0.02), b: F3(0.02, 0.12, 0.80), style: 0),
        Flag(name: "Race", a: F3(0.95, 0.12, 0.01), b: F3(0.02, 0.30, 0.90), style: 3),
        Flag(name: "Finish Line", a: F3(0.01, 0.01, 0.012), b: F3(0.01, 0.01, 0.012), style: 1),
        Flag(name: "Pennant", a: F3(1.0, 0.50, 0.01), b: F3(0.90, 0.06, 0.02), style: 10),
        Flag(name: "Candy", a: F3(0.95, 0.05, 0.25), b: F3(0.95, 0.05, 0.25), style: 2),
        Flag(name: "Evergreen", a: F3(0.01, 0.35, 0.12), b: F3(0.01, 0.35, 0.12), style: 12),
        Flag(name: "Switzerland", a: F3(0.82, 0.01, 0.02), b: F3(0.82, 0.01, 0.02), style: 24),
        Flag(name: "France", a: F3(0.01, 0.05, 0.42), b: F3(0.01, 0.05, 0.42), style: 20),
        Flag(name: "Italy", a: F3(0.01, 0.32, 0.08), b: F3(0.01, 0.32, 0.08), style: 20),
        Flag(name: "Germany", a: F3(0.8, 0.02, 0.03), b: F3(0.8, 0.02, 0.03), style: 21),
        Flag(name: "Austria", a: F3(0.8, 0.02, 0.03), b: F3(0.8, 0.02, 0.03), style: 37),
        Flag(name: "Japan", a: F3(0.75, 0.01, 0.04), b: F3(0.75, 0.01, 0.04), style: 25),
        Flag(name: "Sweden", a: F3(0.01, 0.13, 0.45), b: F3(0.01, 0.13, 0.45), style: 22),
        Flag(name: "Finland", a: F3(0.01, 0.08, 0.4), b: F3(0.01, 0.08, 0.4), style: 23),
        Flag(name: "Snowflake", a: F3(0.02, 0.22, 0.8), b: F3(0.05, 0.5, 0.85), style: 35),
        Flag(name: "Superstar", a: F3(0.45, 0.05, 0.8), b: F3(0.95, 0.1, 0.42), style: 26),
        Flag(name: "Lightning", a: F3(0.02, 0.04, 0.25), b: F3(0.3, 0.03, 0.55), style: 29),
        Flag(name: "Pirate", a: F3(0.012, 0.012, 0.014), b: F3(0.012, 0.012, 0.014), style: 34),
        Flag(name: "Smiley", a: F3(0.02, 0.45, 0.75), b: F3(0.95, 0.1, 0.42), style: 32),
        Flag(name: "Love", a: F3(0.9, 0.02, 0.1), b: F3(0.9, 0.02, 0.1), style: 36),
        Flag(name: "Rainbow", a: F3(1, 1, 1), b: F3(1, 1, 1), style: 30),
        Flag(name: "Flame", a: F3(0.85, 0.03, 0.01), b: F3(0.85, 0.03, 0.01), style: 231),
        Flag(name: "Warning", a: F3(1, 0.45, 0.01), b: F3(0.012, 0.012, 0.014), style: 227),
        Flag(name: "Bubbles", a: F3(0.02, 0.55, 0.55), b: F3(0.95, 0.1, 0.42), style: 133),
    ]
    // These two must match flagShape and flagPaint in Shaders.metal. q runs from 0 to 1 across and up the flag.
    static func shape(_ st: Int, _ q: SIMD2<Float>) -> Bool {
        if (st >= 10 && st < 20) || (st >= 100 && st < 200) { return abs(q.y - 0.5) <= 0.5 * (1 - q.x) }
        return st < 200 || q.x < 0.72 + 0.56 * abs(q.y - 0.5)
    }
    static func paint(_ st: Int, _ q: SIMD2<Float>, _ c: F3) -> F3 {
        let k = st < 20 ? st % 10 : st % 100, w = F3(repeating: 0.88), dark = F3(repeating: 0.012), gold = F3(1.0, 0.62, 0.01), red = F3(0.80, 0.02, 0.03)
        func fract(_ v: Float) -> Float { v - v.rounded(.down) }
        typealias V = SIMD2<Float>
        let p = V((q.x - 0.5) * 1.44, q.y - 0.5), r: Float = length(p), t: Float = atan2(p.x, p.y)
        if k == 1 { return (floor(q.x * 6) + floor(q.y * 4)).truncatingRemainder(dividingBy: 2) > 0.5 ? c : w }
        if k == 2 { return fract(q.y * 3) > 0.5 ? c : w }
        if k == 3 { return q.y > q.x ? c : w }
        if k == 20 { return q.x < 0.3333 ? c : q.x < 0.6667 ? w : red }                                       // three upright bands
        if k == 21 { return q.y > 0.6667 ? dark : q.y > 0.3333 ? red : gold }
        if k == 22 || k == 23 { let on = abs(p.x + 0.17) < 0.09 || abs(p.y) < 0.09; return k == 22 ? (on ? gold : c) : (on ? c : w); }      // Nordic cross
        if k == 24 { return (abs(p.x) < 0.09 && abs(p.y) < 0.30) || (abs(p.y) < 0.09 && abs(p.x) < 0.30) ? w : c }
        if k == 37 { return abs(p.y) < 0.1667 ? w : c }
        if k == 25 { return r < 0.29 ? c : w }
        if k == 26 { let s = abs(fract(t / 1.256637 + 0.5) - 0.5) * 1.256637; return r * (cos(s) + 1.376 * sin(s)) < 0.36 ? w : c; }      // star
        if k == 27 { return fract((p.x + p.y) * 3.2) > 0.5 ? c : w }
        if k == 28 { return q.x < 0.62 * (1 - 2 * abs(q.y - 0.5)) ? gold : q.y > 0.5 ? c : w }
        if k == 29 { let m = p.y > 0 ? 0.42 * p.y - 0.09 : 0.42 * p.y + 0.09, h = p.y > 0 ? 0.02 + 0.12 * (1 - p.y * 0.8) : 0.15 * (1 + p.y / 0.42); return abs(p.y) < 0.42 && abs(p.x - m) < h ? gold : c; }      // lightning
        if k == 30 { let h: Float = q.y * 5.0; let v = F3(cos(h), cos(h - 2.094), cos(h + 2.094)) * 0.5 + 0.5; return v * v; }
        if k == 31 { return mix(gold, c, t: simd_smoothstep(0.15, 0.85, q.x + 0.10 * sin(q.y * 19))) }
        if k == 32 {      // smiley
            if length(V(abs(p.x) - 0.12, p.y - 0.10)) < 0.045 || (abs(length(p - V(0, 0.02)) - 0.23) < 0.028 && p.y < -0.06) { return dark }
            return r < 0.38 ? gold : c
        }
        if k == 33 { return length(V(fract(q.x * 4), fract(q.y * 3)) - 0.5) < 0.30 ? w : c }
        if k == 34 {      // skull and crossbones
            let s = p - V(0, 0.07)
            if length(V(abs(s.x) - 0.075, s.y + 0.01)) < 0.045 || (abs(s.x) < 0.018 && abs(s.y + 0.10) < 0.022) { return dark }
            if length(s) < 0.19 || (abs(s.x) < 0.10 && s.y < 0 && s.y > -0.23) { return w }
            return abs(p.x) < 0.42 && abs(abs(p.x) * 0.45 - abs(p.y + 0.20)) < 0.032 ? w : c
        }
        if k == 35 {      // snowflake
            let s = abs(fract(t / 1.047198 + 0.5) - 0.5) * 1.047198, x = r * sin(s), y = r * cos(s)
            return y < 0.40 && (x < 0.022 || (abs(y - 0.20 - x * 0.7) < 0.026 && x < 0.10) || (abs(y - 0.30 - x * 0.7) < 0.024 && x < 0.07)) ? w : c
        }
        if k == 36 { let x = p.x / 0.30, y = (p.y + 0.02) / 0.30, v = x * x + y * y - 1; return v * v * v - x * x * y * y * y < 0 ? c : w; }
        return c
    }
}

/// Everything saved between sessions.
struct Profile: Codable {
    var trail = 12, skin = 0, flag = 0
    var ride = 0                  // 0 skis, 1 snowboard. Both wear the same skins.
    var lessons: [Lesson] { Lesson.list(board: ride == 1) }
    var steering = 1, jump = 1, catching = 0, slowmo = 1, view = 0, quality = 1, numbers = 0, sound = 1
    var learned: Set<String> = []
    var best = 0, topSpeed = 0.0, longestAir = 0.0, distance = 0.0, caught = 0, wipeouts = 0, bestHills = 0, bestTraining = 0
    // Coins are earned with points, or come from the coin shop where there is one, and buy skis.
    var coins = 0, spare = 0, owned: Set<Int> = [0]
    static let pointsPerCoin = 25, mostCoins = 999_999_999
    // The prices are pretend. The game has no way to pay, and a click just adds the coins.
    static let packs: [(name: String, coins: Int, price: String)] = [("Pocketful", 25, "$0.99"), ("Handful", 50, "$1.99"), ("Bag", 100, "$2.99"), ("Chest", 250, "$4.99"), ("Vault", 500, "$9.99"), ("Mountain", 1_000, "$19.99")]
    /// Adds a pack. Returns how many coins went in.
    mutating func take(pack i: Int) -> Int { let was = coins; coins = min(coins + Self.packs[i].coins, Self.mostCoins); return coins - was }
    mutating func earn(_ points: Int) { spare += points; coins = min(coins + spare / Self.pointsPerCoin, Self.mostCoins); spare %= Self.pointsPerCoin }
    /// Wears the skis, buying them first if they can be afforded. Returns how many coins are missing.
    mutating func choose(skin i: Int) -> Int {
        if i < Skin.custom && !owned.contains(i) {
            guard coins >= Skin.all[i].price else { return Skin.all[i].price - coins }
            coins -= Skin.all[i].price; owned.insert(i)
        }
        skin = i; return 0
    }
    var mine = [9, 3, 6]          // the skis in the ski maker: left colour, right colour, pattern
    var made: [[Int]] = []        // saved designs
    /// Pays for the design in the ski maker and keeps it. Returns how many coins are missing.
    mutating func saveDesign() -> Int {
        if let i = made.firstIndex(of: mine) { skin = Skin.custom + i; return 0 }        // never charged twice for the same skis
        guard coins >= Skin.makePrice else { return Skin.makePrice - coins }
        coins -= Skin.makePrice; made.append(mine); skin = Skin.custom + made.count - 1; return 0
    }
    func has(_ i: Int) -> Bool { i >= Skin.custom ? made.indices.contains(i - Skin.custom) : owned.contains(i) }
    func design(_ i: Int) -> Skin {
        if Skin.all.indices.contains(i) { return Skin.all[i] }
        let n = i - Skin.custom, d = made.indices.contains(n) ? made[n] : mine
        return Skin(name: i == Skin.draft ? "Make your own" : "Custom \(n + 1)", left: Skin.paints[d[0]], right: Skin.paints[d[1]], pattern: Skin.patterns[d[2]].id)
    }
    var jumps: [String: [Double]] = [:]        // on each jumping hill: longest standing jump, most points
    var wings: [String: Int] = [:]             // best score on each speed flying course
    var times: [String: Double] = [:]          // best time on each mountain
    var points: [String: Int] = [:]            // most points in one run down each mountain
    /// A trail skied to the bottom. The best time and the best points can come from different runs.
    mutating func finished(_ trail: String, time: Double, points p: Int) {
        times[trail] = min(time, times[trail] ?? .infinity); if p > points[trail] ?? 0 { points[trail] = p }
    }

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
            if let y = try? JSONSerialization.data(withJSONObject: saved), var p = try? JSONDecoder().decode(Profile.self, from: y) {
                if p.skin >= Skin.custom && p.made.isEmpty { p.made = [p.mine]; p.skin = Skin.custom }      // skis made while it was free are kept
                if p.skin < Skin.custom { p.owned.insert(p.skin) }; return p
            }      // skis chosen before the shop opened are kept
        }
        var p = Profile(); p.learned = Set(d.stringArray(forKey: "learned") ?? []); return p
    }
    func save() { if let x = try? JSONEncoder().encode(self) { UserDefaults.standard.set(x, forKey: "profile") } }
}
