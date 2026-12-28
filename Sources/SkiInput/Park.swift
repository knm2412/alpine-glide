import Foundation

/// Something to slide along. Straight in plan, with a snow wedge at the front so it can be ridden onto.
public struct Rail {
    public enum Kind: Int, CaseIterable {
        case rail, box, rainbow, kinked, log
        public var name: String { ["Rail", "Box", "Rainbow Rail", "Kinked Rail", "Log"][rawValue] }
        public var length: Double { [20, 16, 22, 24, 18][rawValue] }
        var points: Int { [100, 80, 200, 180, 120][rawValue] }
        /// Rounded bumps to ride over, by their distance along.
        public var bumps: [Double] { Array(stride(from: 6.0, to: length - 3, by: 6)) }
        public func bump(_ t: Double) -> Double { bumps.reduce(0) { let d = abs(t - $1) / 1.2; return $0 + (d < 1 ? 0.10 * (1 + cos(.pi * d)) : 0) } }
        /// Height above the slope, `t` metres along.
        public func height(_ t: Double) -> Double { bar(t) + bump(t) }
        private func bar(_ t: Double) -> Double {
            switch self {
            case .rail: 0.55
            case .box: 0.45
            case .rainbow: 0.40 + 1.3 * sin(.pi * clamp(t / length, 0, 1))
            case .kinked: 1.0 - 0.55 * clamp((t - 8) / 8, 0, 1)
            case .log: 0.50
            }
        }
    }
    public static let wedge = 5.0, mouth = 1.8       // the snow ramp at the front: how long, and half as wide
    /// Small rails are narrow and tippy, and worth more. Big ones are wide and steady.
    public var small: Bool
    public var name: String { (small ? "Small " : "Big ") + kind.name }
    /// Half the width of the top.
    public static func width(_ k: Kind, small: Bool) -> Double { k == .box ? small ? 0.22 : 0.60 : small ? 0.075 : 0.30 }
    /// How near the middle of the ramp the skis have to be at the top to get on.
    public var reach: Double { (small ? 0.50 : 0.80) + (Snow.lanes ? 0.35 : 0) }
    var topple: Double { small ? 10 : 4 }
    var jolt: Double { small ? 0.8 : 0.7 }       // how hard a bump knocks you sideways
    var sway: Double { small ? 1.4 : 0.8 }
    var points: Int { small ? kind.points * 2 : kind.points }
    public var id: Int, kind: Kind, x: Double, z: Double, bearing: Double, from: Double, to: Double, foot: Double     // heights: the bar's base at each end, and the snow where the ramp begins

    public func top(_ t: Double) -> Double { t < 0 ? foot + (from + kind.height(0) - foot) * max(1 + t / Self.wedge, 0) : from + (to - from) * t / kind.length + kind.height(t) }
    /// Metres along and to the right of the rail.
    public func local(_ px: Double, _ pz: Double) -> (t: Double, side: Double) {
        let a = px - x, b = pz - z; return (a * sin(bearing) - b * cos(bearing), a * cos(bearing) + b * sin(bearing))
    }
    public func world(_ t: Double, _ side: Double) -> (x: Double, z: Double) { (x + t * sin(bearing) + side * cos(bearing), z - t * cos(bearing) + side * sin(bearing)) }
}

extension Snow {
    public static var park = true
    /// One rail after each jump that has no mounds behind it, with room to land first, line it up, and get ready for the next jump.
    public static func rails(near z: Double) -> [Rail] {
        guard park, ramp > 0.5 else { return [] }
        let here = floor((start - z - rampFirst) / rampEvery); var out: [Rail] = []
        for k in stride(from: max(here - 1, 0), through: here + 2, by: 1) where rampAt(lip(k) + 1).k == k && (lanes || mogul < 0.05 || k.truncatingRemainder(dividingBy: 2) == 1) {
            if lanes {      // one in every lane, of three different kinds. The middle one is always big and steady
                let rz = start - rampFirst - k * rampEvery - railAt
                for l in laneList { let n = Int(k) * 3 + l + 1; out.append(rail(id: n, kind: Rail.Kind(rawValue: (Int(k) * 2 + l + 1) % 5)!, small: l != 0 && (Int(k) + l + 1) / 2 % 2 == 0, x: pathCenter(rz) + Double(l) * railGap, z: rz)) }
            } else {
                let n = mogul < 0.05 ? Int(k) : Int(k) / 2, rz = start - rampFirst - k * rampEvery - 100
                out.append(rail(id: Int(k), kind: Rail.Kind(rawValue: n % 5)!, small: n % 2 == 1, x: pathCenter(rz) + min(4, max(shape.width - 5.5, 0)) * sin(1.9 * Double(n) + 2), z: rz))
            }
        }
        return out
    }
    private static func rail(id: Int, kind: Rail.Kind, small: Bool, x rx: Double, z rz: Double) -> Rail {
        let b = atan2(pathCenter(rz - kind.length) - pathCenter(rz), kind.length), ex = rx + kind.length * sin(b), ez = rz - kind.length * cos(b)
        let from = smooth(rx, rz) + slope * rz, to = smooth(ex, ez) + slope * ez
        // Stand on legs tall enough for any hump of snow underneath.
        let hump = (1..<8).map { i -> Double in let q = Double(i) / 8, z = rz + (ez - rz) * q; return smooth(rx + (ex - rx) * q, z) + slope * z - (from + (to - from) * q) }.max()!, lift = max(hump - 0.12, 0)
        let fx = rx - Rail.wedge * sin(b), fz = rz + Rail.wedge * cos(b)       // the ramp starts on the real snow, however tall the legs are
        return Rail(small: small, id: id, kind: kind, x: rx, z: rz, bearing: b, from: from + lift, to: to + lift, foot: smooth(fx, fz) + slope * fz)
    }
}

/// Ski poles. Fingers are the hands: swipe back to push, or rest them on the pad to drag the poles and stay slow.
public final class Poles {
    public var out = false
    public private(set) var reach = [0.0, 0.0]      // -1 pushed right back ... +1 reaching forward
    public private(set) var planted = [false, false]
    public private(set) var pushing = 0.0           // seconds since the last push, counted down from 0.6
    public static let slow = 3.2, fastest = 17.0
    private var last: [SIMD2<Double>]?, session = -1

    public init() {}
    public func toggle() { out.toggle(); last = nil; pushing = 0 }
    /// The new speed, after pushing or dragging.
    func step(_ c: SkiControl, speed: Double, pull: Double, dt: Double) -> Double {
        guard out else { return speed }
        if c.session != session { session = c.session; last = nil }
        // A push helps less the faster you go, and stops helping near 180 km/h on the dial. Only a steep hill lets you push on to 200.
        let top = Self.fastest + 2.4 * clamp((Snow.slope - 0.52) / 0.06, 0, 1)
        var v = speed; pushing = max(pushing - dt, 0)
        for s in 0..<2 {
            planted[s] = c.down[s]
            let y = c.down[s] ? clamp(c.offset[s].y / 26, -1, 1) : 0.7
            reach[s] += (y - reach[s]) * (1 - exp(-(c.down[s] ? 30 : 9) * dt))
            if c.down[s], let l = last {
                let back = l[s].y - c.offset[s].y
                if back / dt > 70 { pushing = 0.6; if v < top { v += back * 0.024 * (1 - pow(v / top, 5)) } }
            }
        }
        last = c.down[0] && c.down[1] ? c.offset : nil
        if pushing == 0 && (c.down[0] || c.down[1]) && v > Self.slow { v = max(v - ((v - Self.slow) * 1.8 + 2 + max(pull, 0)) * dt, Self.slow) }
        return v
    }
}
