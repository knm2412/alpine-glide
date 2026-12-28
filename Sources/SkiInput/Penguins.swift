import Foundation

/// Three penguins in a row that waddle side to side across the training park, between a jump and the rails after it. Go around them or over them.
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
    /// From this far off they start to waddle around the line you are on.
    public static let curious = 115.0, settled = 45.0
    public static let half = 0.62, tall = 1.25         // half a penguin plus a ski, and how high clears their heads
    public private(set) var news: News?                // set for one step
    private struct Group { var middle = 0.0, x = 0.0, way = 1.0, facing = 0.0, gait = 0.0, stride = 0.0 }
    private var time = 0.0, groups: [Int: Group] = [:], fled: [Int: (at: Double, x: Double, way: Double)] = [:], passed = -1

    public init() {}
    public func restart() { groups = [:]; fled = [:]; passed = -1; news = nil }
    /// In every other round, starting with the first.
    public static func lives(_ k: Int) -> Bool { Snow.lanes && k >= 0 && k % 2 == 0 }
    public static func line(_ k: Int) -> Double { Snow.start - Snow.rampFirst - Double(k) * Snow.rampEvery - at }
    /// The strip of snow they cover, from the leftmost to the rightmost they get.
    public func strip(_ k: Int) -> (from: Double, to: Double)? {
        guard Self.lives(k), fled[k] == nil else { return nil }
        let m = Snow.pathCenter(Self.line(k)) + (groups[k]?.middle ?? 0), w = Self.reach + Self.gap; return (m - w, m + w)
    }
    public func trio(_ k: Int) -> [One] {
        guard Self.lives(k) else { return [] }
        let z = Self.line(k), g = groups[k] ?? Group(), f = fled[k], t = f.map { time - $0.at } ?? 0
        return (0..<3).compactMap { n in
            let side = Double(n - 1) * Self.gap, own = Double(n) * 0.37
            guard let f else { return One(k: k, x: Snow.pathCenter(z) + g.x + side, z: z, facing: g.facing, gait: g.gait + own, stride: g.stride, size: Self.sizes[n], slide: 0) }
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
        if off < Self.curious && off > Self.settled { let to = clamp(m.x - Snow.pathCenter(m.z), -4, 4) - g.middle; g.middle += clamp(to, -1.2 * dt, 1.2 * dt) }
        if (g.x - g.middle) * g.way > Self.reach { g.way = -g.way }
        let face = g.way > 0 ? 0 : Double.pi; g.facing += clamp(face - g.facing, -7 * dt, 7 * dt)      // spins round by way of facing you
        let go = max(cos(g.facing) * g.way, 0); g.stride += ((go > 0.3 ? 1 : 0.3) - g.stride) * (1 - exp(-8 * dt))
        g.x += Self.pace * go * g.way * dt; g.gait += Self.pace * dt / 0.62; groups[k] = g
    }
    /// The skis went from `from` to where they are now. `safe` ignores hits, just after a crash.
    public func step(_ m: SkiMotion, from: Double, dt: Double, safe: Bool) {
        time += dt; news = nil; let k = Int(((Snow.start - m.z - Snow.rampFirst - Self.at + 1.1) / Snow.rampEvery).rounded(.down))
        for n in max(k - 1, 0)...max(k + 3, 0) { waddle(n, m, dt) }
        guard k != passed, fled[k] == nil, Self.lives(k) else { return }
        let z = Self.line(k), off = trio(k).map { abs(m.x - $0.x) }.min() ?? 99
        if m.z < z + 0.5 && from > z - 0.5 && off < Self.half && m.clearance < Self.tall && !safe {
            let x = Snow.pathCenter(z) + (groups[k]?.x ?? 0); fled[k] = (time, x, m.x > x ? -1 : 1); passed = k; news = .hit
        } else if m.z < z - 0.5 { passed = k; if m.crash == 0 && from > z - 3 { news = off < Self.half ? .over : off < Self.half + 1 ? .close : nil } }
    }
}
