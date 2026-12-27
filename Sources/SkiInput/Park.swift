import Foundation

/// Something to slide along. Straight in plan, with a snow wedge at the front so it can be ridden onto.
public struct Rail {
    public enum Kind: Int, CaseIterable {
        case rail, box, rainbow, kinked, log
        public var name: String { ["Rail", "Box", "Rainbow Rail", "Kinked Rail", "Log"][rawValue] }
        public var length: Double { [20, 16, 22, 24, 18][rawValue] }
        var points: Int { [100, 80, 200, 180, 120][rawValue] }
        /// Height above the slope, `t` metres along.
        public func height(_ t: Double) -> Double {
            switch self {
            case .rail: 0.55
            case .box: 0.45
            case .rainbow: 0.40 + 1.3 * sin(.pi * clamp(t / length, 0, 1))
            case .kinked: 1.0 - 0.55 * clamp((t - 8) / 8, 0, 1)
            case .log: 0.50
            }
        }
    }
    public static let wedge = 5.0, mouth = 1.3       // the snow ramp at the front: how long, and half as wide
    /// Small rails are narrow and tippy, and worth more. Big ones are wide and steady.
    public var small: Bool
    public var name: String { (small ? "Small " : "Big ") + kind.name }
    /// Half the width of the top.
    public static func width(_ k: Kind, small: Bool) -> Double { k == .box ? small ? 0.22 : 0.60 : small ? 0.075 : 0.30 }
    var topple: Double { small ? 15 : 4 }
    var sway: Double { small ? 2.0 : 0.8 }
    var points: Int { small ? kind.points * 2 : kind.points }
    public var id: Int, kind: Kind, x: Double, z: Double, bearing: Double, from: Double, to: Double     // from, to: height of the snow at each end

    public func top(_ t: Double) -> Double { from + (to - from) * t / kind.length + (t < 0 ? kind.height(0) * max(1 + t / Self.wedge, 0) : kind.height(t)) }
    /// Metres along and to the right of the rail.
    public func local(_ px: Double, _ pz: Double) -> (t: Double, side: Double) {
        let a = px - x, b = pz - z; return (a * sin(bearing) - b * cos(bearing), a * cos(bearing) + b * sin(bearing))
    }
    public func world(_ t: Double, _ side: Double) -> (x: Double, z: Double) { (x + t * sin(bearing) + side * cos(bearing), z - t * cos(bearing) + side * sin(bearing)) }
}

extension Snow {
    public static var park = true
    /// Two rails after each jump that has no mounds behind it.
    public static func rails(near z: Double) -> [Rail] {
        guard park, ramp > 0.5 else { return [] }
        let here = floor((start - z - rampFirst) / rampEvery); var out: [Rail] = []
        for k in stride(from: max(here - 1, 0), through: here + 2, by: 1) where rampAt(lip(k) + 1).k == k && (mogul < 0.05 || k.truncatingRemainder(dividingBy: 2) == 1) {
            for j in 0..<2 {
                let n = (mogul < 0.05 ? Int(k) : Int(k) / 2) * 2 + j, kind = Rail.Kind(rawValue: n % 5)!
                let rz = start - rampFirst - k * rampEvery - (j == 0 ? 54 : 91), b = atan2(pathCenter(rz - kind.length) - pathCenter(rz), kind.length)
                let rx = pathCenter(rz) + min(4, max(shape.width - 5.5, 0)) * sin(1.9 * Double(n) + 2), ex = rx + kind.length * sin(b), ez = rz - kind.length * cos(b)
                let from = smooth(rx, rz) + slope * rz, to = smooth(ex, ez) + slope * ez
                // Stand on legs tall enough for any hump of snow underneath.
                let hump = (1..<8).map { i -> Double in let q = Double(i) / 8, z = rz + (ez - rz) * q; return smooth(rx + (ex - rx) * q, z) + slope * z - (from + (to - from) * q) }.max()!, lift = max(hump - 0.12, 0)
                out.append(Rail(small: n % 2 == 1, id: Int(k) * 2 + j, kind: kind, x: rx, z: rz, bearing: b, from: from + lift, to: to + lift))
            }
        }
        return out
    }
}

/// Ski poles. Fingers are the hands: swipe back to push, or rest them on the pad to drag the poles and stay slow.
public final class Poles {
    public var out = false
    public private(set) var reach = [0.0, 0.0]      // -1 pushed right back ... +1 reaching forward
    public private(set) var planted = [false, false]
    public private(set) var pushing = 0.0           // seconds since the last push, counted down from 0.6
    public static let slow = 3.2, fastest = 14.0
    private var last: [SIMD2<Double>]?, session = -1

    public init() {}
    public func toggle() { out.toggle(); last = nil; pushing = 0 }
    /// The new speed, after pushing or dragging.
    func step(_ c: SkiControl, speed: Double, pull: Double, dt: Double) -> Double {
        guard out else { return speed }
        if c.session != session { session = c.session; last = nil }
        var v = speed; pushing = max(pushing - dt, 0)
        for s in 0..<2 {
            planted[s] = c.down[s]
            let y = c.down[s] ? clamp(c.offset[s].y / 26, -1, 1) : 0.7
            reach[s] += (y - reach[s]) * (1 - exp(-(c.down[s] ? 30 : 9) * dt))
            if c.down[s], let l = last {
                let back = l[s].y - c.offset[s].y
                if back / dt > 70 { pushing = 0.6; if v < Self.fastest { v += back * 0.075 } }
            }
        }
        last = c.down[0] && c.down[1] ? c.offset : nil
        if pushing == 0 && (c.down[0] || c.down[1]) && v > Self.slow { v = max(v - ((v - Self.slow) * 1.8 + 2 + max(pull, 0)) * dt, Self.slow) }
        return v
    }
}
