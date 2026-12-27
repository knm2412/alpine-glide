import Foundation

/// One finger on the trackpad, in millimetres from the bottom-left corner.
public struct Finger {
    public var id: Int
    public var pos: SIMD2<Double>
    public init(id: Int, pos: SIMD2<Double>) { self.id = id; self.pos = pos }
}

/// Speed-adaptive low-pass filter: steady when still, near-zero lag when moving fast.
struct OneEuro {
    var minCutoff = 4.0, beta = 0.12
    private var x: SIMD2<Double>?
    private var dx = SIMD2<Double>(0, 0)

    private static func alpha(_ cutoff: Double, _ dt: Double) -> Double {
        let r = 2 * Double.pi * cutoff * dt
        return r / (r + 1)
    }
    mutating func reset(_ v: SIMD2<Double>) { x = v; dx = .init(0, 0) }
    mutating func step(_ v: SIMD2<Double>, dt: Double) -> SIMD2<Double> {
        guard let p = x, dt > 0 else { if x == nil { x = v }; return x! }
        dx += ((v - p) / dt - dx) * Self.alpha(1.5, dt)
        let speed = (dx.x * dx.x + dx.y * dx.y).squareRoot()
        let n = p + (v - p) * Self.alpha(minCutoff + beta * speed, dt)
        x = n
        return n
    }
}

/// What the skis should do. All values come straight from finger positions.
public struct SkiControl {
    public var steer = 0.0          // -1 left ... +1 right
    public var wedge = 0.0          // 0 parallel ... 1 full snowplow
    public var stagger = 0.0        // -1 right ski ahead ... +1 left ski ahead
    public var offset: [SIMD2<Double>] = [.init(0, 0), .init(0, 0)]  // mm from neutral, [left, right]
    public var down = [false, false]
    public init() {}
}

/// Turns raw touches into a left ski and a right ski that never swap.
public final class SkiTracker {
    public static let left = 0, right = 1
    public static let steerRange = 28.0, wedgeRange = 26.0, staggerRange = 28.0   // mm for full input

    public var padSize = SIMD2<Double>(122, 74)
    public private(set) var ids: [Int?] = [nil, nil]
    public private(set) var raw: [SIMD2<Double>] = [.init(45, 37), .init(77, 37)]
    public private(set) var smooth: [SIMD2<Double>] = [.init(45, 37), .init(77, 37)]
    public private(set) var neutral: [SIMD2<Double>] = [.init(45, 37), .init(77, 37)]
    public private(set) var extraFingers = 0
    public private(set) var control = SkiControl()

    private var filters = [OneEuro(), OneEuro()]
    private var paired = false        // both fingers have been down together since the last full lift
    private var lastTime: Double?

    public init() {}

    /// Call for every trackpad event with every finger now touching.
    public func update(_ fingers: [Finger]) {
        let byID = Dictionary(fingers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for s in 0..<2 {
            guard let id = ids[s] else { continue }
            if let f = byID[id] { raw[s] = f.pos } else { ids[s] = nil }
        }
        if ids[0] == nil && ids[1] == nil { paired = false }

        let fresh = fingers.filter { $0.id != ids[0] && $0.id != ids[1] }.sorted { $0.pos.x < $1.pos.x }
        if ids[0] == nil && ids[1] == nil {
            if fresh.count >= 2 {
                claim(0, fresh[0]); claim(1, fresh[fresh.count - 1])
            } else if let f = fresh.first {
                claim(f.pos.x < padSize.x / 2 ? 0 : 1, f)
            }
        } else if let empty = [0, 1].first(where: { ids[$0] == nil }) {
            // A finger coming back: take the new touch closest to where that ski was left.
            let target = paired ? raw[empty] : nil
            let pick = target.map { t in fresh.min { dist($0.pos, t) < dist($1.pos, t) } } ?? fresh.first
            if let f = pick { claim(empty, f) }
        }

        if ids[0] != nil && ids[1] != nil && !paired {
            // First contact came down on the wrong half: sort it out before play starts.
            if raw[0].x > raw[1].x {
                ids.swapAt(0, 1); raw.swapAt(0, 1); smooth.swapAt(0, 1); filters.swapAt(0, 1)
            }
            paired = true
            setNeutral()
        }
        extraFingers = max(0, fingers.count - ids.compactMap { $0 }.count)
    }

    /// Call once per rendered frame. Advancing here (not on events) lets a still finger settle fully.
    @discardableResult
    public func advance(to time: Double) -> SkiControl {
        let dt = min(max(time - (lastTime ?? time), 0), 0.05)
        lastTime = time
        var c = SkiControl()
        c.down = [ids[0] != nil, ids[1] != nil]
        for s in 0..<2 {
            smooth[s] = filters[s].step(raw[s], dt: dt)
            if paired { c.offset[s] = smooth[s] - neutral[s] }
        }
        // With one finger lifted, the finger still down steers on its own.
        let dl = c.down[0] || !c.down[1] ? c.offset[0].x : c.offset[1].x
        let dr = c.down[1] || !c.down[0] ? c.offset[1].x : c.offset[0].x
        c.steer = clamp((dl + dr) / 2 / Self.steerRange, -1, 1)
        c.wedge = clamp((dr - dl) / Self.wedgeRange, 0, 1)
        if c.down[0] && c.down[1] {
            c.stagger = clamp((c.offset[0].y - c.offset[1].y) / Self.staggerRange, -1, 1)
        }
        control = c
        return c
    }

    public func releaseAll() { update([]) }

    private func claim(_ s: Int, _ f: Finger) {
        // Re-landing during play eases to the new spot; a fresh start snaps to it.
        ids[s] = f.id
        raw[s] = f.pos
        if !paired { filters[s].reset(f.pos); smooth[s] = f.pos }
    }

    /// Wherever the fingers land becomes "straight ahead", kept near the middle so there is room to turn.
    private func setNeutral() {
        let mid = (raw[0] + raw[1]) / 2, c = padSize / 2
        let m = SIMD2(clamp(mid.x, c.x - 18, c.x + 18), clamp(mid.y, c.y - 14, c.y + 14))
        neutral = [raw[0] + (m - mid), raw[1] + (m - mid)]
    }
    private func dist(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let d = a - b; return (d.x * d.x + d.y * d.y).squareRoot()
    }
}

public func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(max(v, a), b) }
