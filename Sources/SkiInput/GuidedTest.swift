import Foundation

/// Walks the player through each control and records what the trackpad really did.
public final class GuidedTest {
    public enum Kind: String, Codable { case touch, left, right, plow, leftAhead, rightAhead, liftLeft, liftRight, still }
    public struct Step: Codable {
        public var kind: Kind, title: String, hint: String
        public var seconds: Double?      // nil until passed
        public var skipped = false
    }
    public static let controls: [Step] = [
        .init(kind: .touch, title: "Two fingers down", hint: "Rest one finger from each hand, or two from one hand, on the trackpad"),
        .init(kind: .left, title: "Carve left", hint: "Slide both fingers left"),
        .init(kind: .right, title: "Carve right", hint: "Slide both fingers right"),
        .init(kind: .plow, title: "Snowplow", hint: "Spread your fingers apart to brake"),
        .init(kind: .leftAhead, title: "Left ski ahead", hint: "Push your left finger forward and pull the right one back"),
        .init(kind: .rightAhead, title: "Right ski ahead", hint: "Push your right finger forward and pull the left one back"),
        .init(kind: .liftLeft, title: "Lift left ski", hint: "Lift only your left finger, then put it back"),
        .init(kind: .liftRight, title: "Lift right ski", hint: "Lift only your right finger, then put it back"),
        .init(kind: .still, title: "Hold still", hint: "Keep both fingers down and still for two seconds"),
    ]
    public private(set) var steps = GuidedTest.controls
    public private(set) var index = 0
    public private(set) var progress = 0.0
    public private(set) var jitterMM: Double?
    public var done: Bool { index >= steps.count }
    public var passed: Int { steps.filter { $0.seconds != nil }.count }

    private var clock = 0.0, held = 0.0, liftedID: Int?, wasLifted = false
    private var samples: [[SIMD2<Double>]] = []

    public init() {}

    public func skip() { if !done { steps[index].skipped = true; next() } }

    public func step(_ t: SkiTracker, dt: Double) {
        guard !done else { return }
        clock += dt
        let c = t.control, both = c.down[0] && c.down[1]
        switch steps[index].kind {
        case .touch: hold(both, 0.5, dt)
        case .left: reach(both ? -c.steer / 0.6 : 0)
        case .right: reach(both ? c.steer / 0.6 : 0)
        case .plow: reach(both ? c.wedge / 0.6 : 0)
        case .leftAhead: reach(both ? c.stagger / 0.5 : 0)
        case .rightAhead: reach(both ? -c.stagger / 0.5 : 0)
        case .liftLeft: lift(0, t)
        case .liftRight: lift(1, t)
        case .still:
            if both { samples.append(t.raw) }
            let still = both && spread() < 1.5
            if !still { samples.removeAll() }
            hold(still, 2, dt)
            if done { jitterMM = rms() }
        }
    }

    private func hold(_ ok: Bool, _ need: Double, _ dt: Double) {
        held = ok ? held + dt : 0
        progress = min(held / need, 1)
        if held >= need { pass() }
    }
    private func reach(_ v: Double) {
        progress = clamp(v, 0, 1)
        if v >= 1 { pass() }
    }
    /// Passes only if the finger that stayed down is still the same touch on the same ski.
    private func lift(_ s: Int, _ t: SkiTracker) {
        let o = 1 - s, d = t.control.down
        if !wasLifted {
            if d[0] && d[1] { liftedID = t.ids[o] }
            if !d[s] && d[o] && liftedID != nil && t.ids[o] == liftedID { wasLifted = true; progress = 0.5 }
        } else if t.ids[o] != liftedID {
            wasLifted = false; liftedID = nil; progress = 0
        } else if d[s] { pass() }
    }
    private func pass() { steps[index].seconds = clock; next() }
    private func next() { index += 1; clock = 0; held = 0; progress = 0; wasLifted = false; liftedID = nil }

    private func spread() -> Double {
        guard !samples.isEmpty else { return 0 }
        return (0..<2).map { s in
            let xs = samples.map { $0[s].x }, ys = samples.map { $0[s].y }
            return max(xs.max()! - xs.min()!, ys.max()! - ys.min()!)
        }.max()!
    }
    private func rms() -> Double? {
        guard samples.count > 1 else { return nil }
        let n = Double(samples.count)
        let v = (0..<2).map { s -> Double in
            let m = samples.reduce(SIMD2(0.0, 0.0)) { $0 + $1[s] } / n
            return samples.reduce(0.0) { let d = $1[s] - m; return $0 + d.x * d.x + d.y * d.y } / n
        }
        return (v.max()!).squareRoot()
    }
}
