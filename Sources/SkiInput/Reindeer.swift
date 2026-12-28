import Foundation

/// Reindeer that wander across the training park, in the open snow between a jump and the rails after it. Go around them or over them.
public final class Reindeer {
    public struct One {
        public var k: Int, x: Double, z: Double       // which round of the park, and where it stands
        public var facing: Double                      // radians: 0 is to the right, a quarter turn is uphill, towards you
        public var gait: Double, stride: Double        // how far through a step, and how big the steps are
    }
    public enum News { case hit, over, close }
    /// Metres after the start of a jump, how far they wander from the middle, and how fast.
    public static let at = 84.0, reach = 4.5, pace = 1.6
    /// It ambles over to your line from this far off, and from this near it stops dead and stares at you.
    public static let curious = 115.0, frozen = 38.0
    public static let tall = 1.35                      // how high clears its back
    public private(set) var news: News?                // set for one step
    private struct Walker { var x: Double, goal: Double, facing: Double, gait = 0.0, stride = 0.0 }       // x and goal are from the middle of the park
    private var time = 0.0, herd: [Int: Walker] = [:], fled: [Int: (at: Double, x: Double, way: Double)] = [:], passed = -1

    public init() {}
    public func restart() { herd = [:]; fled = [:]; passed = -1; news = nil }
    /// One in every other round, starting with the first.
    public static func lives(_ k: Int) -> Bool { Snow.lanes && k >= 0 && k % 2 == 0 }
    public static func line(_ k: Int) -> Double { Snow.start - Snow.rampFirst - Double(k) * Snow.rampEvery - at }
    /// How near the middle of it the skis can pass: it is long from the side and narrow from the front.
    static func half(_ facing: Double) -> Double { 0.65 + 0.6 * abs(cos(facing)) }

    public func one(_ k: Int) -> One? {
        guard Self.lives(k) else { return nil }
        let z = Self.line(k)
        if let f = fled[k] {      // running for the trees
            let t = time - f.at, far = 8 * t * t / (t + 0.5); guard far < 45 else { return nil }
            return One(k: k, x: f.x + f.way * far, z: z, facing: f.way > 0 ? 0 : .pi, gait: far / 2.6, stride: 1.5)
        }
        let w = herd[k] ?? Self.fresh(k); return One(k: k, x: Snow.pathCenter(z) + w.x, z: z, facing: w.facing, gait: w.gait, stride: w.stride)
    }
    private static func fresh(_ k: Int) -> Walker { let way = k % 4 == 0 ? 1.0 : -1; return Walker(x: -way * 3, goal: way * reach, facing: way > 0 ? 0 : .pi) }
    private func walk(_ k: Int, _ m: SkiMotion, _ dt: Double) {
        let z = Self.line(k), gap = m.z - z; guard Self.lives(k), fled[k] == nil, gap < 330, gap > -30 else { herd[k] = nil; return }
        var w = herd[k] ?? Self.fresh(k); let stare = gap < Self.frozen && gap > 0
        if gap < Self.curious && gap > 0 { if !stare { w.goal = clamp(m.x - Snow.pathCenter(m.z), -Self.reach - 1, Self.reach + 1) } } else if abs(w.goal - w.x) < 0.1 { w.goal = w.x > 0 ? -Self.reach : Self.reach }
        let there = abs(w.goal - w.x) < 0.25, face: Double = stare || there ? Double.pi / 2 : w.goal > w.x ? 0 : Double.pi
        w.facing += clamp(face - w.facing, -2.6 * dt, 2.6 * dt)       // always turns by way of facing you
        let go = !stare && !there && abs(face - w.facing) < 0.5
        w.stride += ((go ? 1 : 0) - w.stride) * (1 - exp(-6 * dt)); let moved = Self.pace * w.stride * dt * cos(w.facing); w.x += moved; w.gait += abs(moved) / 1.25; herd[k] = w
    }
    public func near(_ z: Double, _ sight: Double) -> [One] {
        let k = Int(((Snow.start - z - Snow.rampFirst - Self.at) / Snow.rampEvery).rounded(.down)); return (k...k + Int(sight / Snow.rampEvery) + 1).compactMap(one)
    }
    /// The skis went from `from` to where they are now. `safe` ignores hits, just after a crash.
    public func step(_ m: SkiMotion, from: Double, dt: Double, safe: Bool) {
        time += dt; news = nil; let k = Int(((Snow.start - m.z - Snow.rampFirst - Self.at + 1.1) / Snow.rampEvery).rounded(.down))
        for n in max(k - 1, 0)...max(k + 3, 0) { walk(n, m, dt) }
        guard k != passed, fled[k] == nil, let r = one(k) else { return }
        let off = abs(m.x - r.x), half = Self.half(r.facing), deep = 0.5 + 0.5 * abs(sin(r.facing))
        if m.z < r.z + deep && from > r.z - deep && off < half && m.clearance < Self.tall && !safe {
            fled[k] = (time, r.x, m.x > r.x ? -1 : 1); passed = k; news = .hit
        } else if m.z < r.z - deep { passed = k; if m.crash == 0 && from > r.z - 3 { news = off < half ? .over : off < half + 1.2 ? .close : nil } }
    }
}
