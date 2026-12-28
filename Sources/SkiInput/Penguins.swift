import Foundation

/// Three penguins in a row, between a jump and the rails after it. They waddle side to side until you are near, then come straight for you. Go around them or over them.
public final class Penguins {
    public struct One {
        public var k: Int, x: Double, z: Double       // which round of the park, and where it stands
        public var facing: Double                      // radians: 0 is to the right, a quarter turn is uphill, towards you
        public var gait: Double, stride: Double        // steps taken, and how lively they are
        public var size: Double, slide: Double         // 1 when flat on its belly
    }
    public enum News { case hit, over, close }
    /// Metres after the start of a jump, how far they waddle either way, how fast, and the space between them.
    public static let at = 84.0, reach = 2.2, pace = 1.9, gap = 1.25, sizes = [1.12, 1.28, 0.98]
    /// From this far off they waddle around the line you are on, and from this near they run at you, no faster than they waddle. They come at most `upTo` metres up the hill, so there is always room to land.
    public static let curious = 115.0, hunting = 45.0, upTo = 7.0
    public static let half = 0.47, tall = 1.0          // half the widest penguin plus a ski, and how high clears them
    /// How close to the middle of a penguin of this size counts as touching it.
    static func touch(_ size: Double) -> Double { 0.24 * size + 0.16 }
    public private(set) var news: News?                // set for one step
    private struct Group { var middle = 0.0, x = 0.0, way = 1.0, facing = 0.0, gait = 0.0, stride = 0.0, up = 0.0, after = false, near = 9.0 }
    private var time = 0.0, groups: [Int: Group] = [:], fled: [Int: (at: Double, x: Double, z: Double, way: Double)] = [:], passed = -1

    public init() {}
    public func restart() { groups = [:]; fled = [:]; passed = -1; news = nil }
    /// In every other round, starting with the first.
    public static func lives(_ k: Int) -> Bool { Snow.lanes && k >= 0 && k % 2 == 0 }
    public static func line(_ k: Int) -> Double { Snow.start - Snow.rampFirst - Double(k) * Snow.rampEvery - at }
    /// The strip of snow they can cover before you reach them, from left to right.
    public func strip(_ k: Int) -> (from: Double, to: Double)? {
        guard Self.lives(k), fled[k] == nil else { return nil }
        let c = Snow.pathCenter(Self.line(k)); guard let g = groups[k], g.after else { let m = c + (groups[k]?.middle ?? 0), w = Self.reach + Self.gap; return (m - w, m + w) }
        let w = Self.gap + Self.half + Self.pace * min(g.near, 0.7); return (c + g.x - w, c + g.x + w)
    }
    public func trio(_ k: Int) -> [One] {
        guard Self.lives(k) else { return [] }
        let g = groups[k] ?? Group(), f = fled[k], z = f?.z ?? Self.line(k) + g.up, c = Snow.pathCenter(Self.line(k)), t = f.map { time - $0.at } ?? 0
        return (0..<3).compactMap { n in
            let side = Double(n - 1) * Self.gap, own = Double(n) * 0.37
            guard let f else { return One(k: k, x: c + g.x + side, z: z, facing: g.facing, gait: g.gait + own, stride: g.stride, size: Self.sizes[n], slide: 0) }
            // Away on their bellies, one just after the other.
            let u = max(t - 0.10 * Double(f.way > 0 ? 2 - n : n), 0), far = 9 * u * u / (u + 0.45); guard far < 45 else { return nil }
            return One(k: k, x: f.x + side + f.way * far, z: z, facing: f.way > 0 ? 0 : .pi, gait: g.gait + own, stride: 1, size: Self.sizes[n], slide: clamp(u / 0.28, 0, 1))
        }
    }
    public func near(_ z: Double, _ sight: Double) -> [One] {
        let k = Int(((Snow.start - z - Snow.rampFirst - Self.at) / Snow.rampEvery).rounded(.down)); return (k...k + Int(sight / Snow.rampEvery) + 1).flatMap(trio)
    }
    private func waddle(_ k: Int, _ m: SkiMotion, _ dt: Double) {
        let z = Self.line(k), off = m.z - z; guard Self.lives(k), fled[k] == nil, off < 330, off > -30 else { groups[k] = nil; return }
        var g = groups[k] ?? Group(way: k % 4 == 0 ? 1 : -1, facing: k % 4 == 0 ? 0 : .pi)
        g.gait += Self.pace * dt / 0.62; if off < Self.hunting && !m.airborne { g.after = true }
        if g.after && off > g.up { hunt(&g, m, off - g.up, dt); groups[k] = g; return }
        if off < Self.curious && off > Self.hunting { let to = clamp(m.x - Snow.pathCenter(m.z), -4, 4) - g.middle; g.middle += clamp(to, -1.2 * dt, 1.2 * dt) }
        if (g.x - g.middle) * g.way > Self.reach { g.way = -g.way }
        let face = g.way > 0 ? 0 : Double.pi; g.facing += clamp(face - g.facing, -7 * dt, 7 * dt)      // spins round by way of facing you
        let go = max(cos(g.facing) * g.way, 0); g.stride += ((go > 0.3 ? 1 : 0.3) - g.stride) * (1 - exp(-8 * dt))
        g.x += Self.pace * go * g.way * dt; groups[k] = g
    }
    /// Runs at the skier: sideways to get in the way, then up the hill to meet them.
    private func hunt(_ g: inout Group, _ m: SkiMotion, _ off: Double, _ dt: Double) {
        let aside = clamp(m.x - Snow.pathCenter(m.z), -12, 12) - g.x, right = clamp(aside * 1.6, -1, 1), up = g.up < Self.upTo ? (1 - right * right).squareRoot() : 0
        let want = atan2(max(up, 1e-6), right); g.facing += clamp(want - g.facing, -7 * dt, 7 * dt); g.near = off / max(m.speed, 1); g.way = aside > 0 ? 1 : -1
        let go = max(cos(want - g.facing), 0) * min(hypot(right, up), 1); g.stride += (max(go, 0.3) - g.stride) * (1 - exp(-8 * dt))
        g.x += Self.pace * go * cos(g.facing) * dt; g.up = min(g.up + Self.pace * go * sin(g.facing) * dt, Self.upTo); g.middle = g.x
    }
    /// The skis went from `from` to where they are now. `safe` ignores hits, just after a crash.
    public func step(_ m: SkiMotion, from: Double, dt: Double, safe: Bool) {
        time += dt; news = nil; let k = Int(((Snow.start - m.z - Snow.rampFirst - Self.at + 1.1 + Self.upTo) / Snow.rampEvery).rounded(.down))
        for n in max(k - 1, 0)...max(k + 3, 0) { waddle(n, m, dt) }
        guard k != passed, fled[k] == nil, Self.lives(k) else { return }
        let z = Self.line(k) + (groups[k]?.up ?? 0), three = trio(k), off = three.map { abs(m.x - $0.x) }.min() ?? 99, touched = three.contains { abs(m.x - $0.x) < Self.touch($0.size) }
        if m.z < z + 0.3 && from > z - 0.3 && touched && m.clearance < Self.tall && !safe {
            let x = Snow.pathCenter(Self.line(k)) + (groups[k]?.x ?? 0); fled[k] = (time, x, z, m.x > x ? -1 : 1); passed = k; news = .hit
        } else if m.z < z - 0.3 { passed = k; if m.crash == 0 && from > z - 3 { news = m.clearance > 0.3 && off < 0.62 ? .over : off < Self.half + 1 ? .close : nil } }
    }
}
