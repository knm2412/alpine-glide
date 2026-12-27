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
    /// On a snowboard, offset and down are [front, back]. How far the pair has been turned, in mm, + is clockwise, and which way the front finger lies from the back one.
    public var twist = 0.0, axis = SIMD2(0.0, 1.0)
    public var stagger = 0.0        // -1 right ski ahead ... +1 left ski ahead
    public var offset: [SIMD2<Double>] = [.init(0, 0), .init(0, 0)]  // mm from neutral, [left, right]
    public var down = [false, false]
    public var jump: Double?        // set for one frame when both fingers are thrown: 0 hop ... 1 biggest
    public var poles = false        // set for one frame by a two-finger double tap
    public var session = 0          // changes whenever neutral is reset, so visuals can blend the change
    public init() {}
}

/// Both fingers leaving the trackpad together, whether or not it was fast enough to jump.
public struct Release: Codable {
    public var forward: Double, sideways: Double   // mm/s
    public var gap: Double                         // seconds between the two fingers leaving
    public var jump: Double?                       // nil if it was only a lift
}

/// Turns raw touches into a left ski and a right ski that never swap.
public final class SkiTracker {
    public static let left = 0, right = 1
    public static let steerRange = 28.0, wedgeRange = 26.0, staggerRange = 28.0   // mm for full input
    public static let throwMin = 90.0, throwMax = 650.0   // mm/s forward for the smallest and biggest jump
    /// Snowboard: the fingers are the front and back foot, one above the other. Side by side also works, and then the left one is the front.
    public var frontBack = false { didSet { if frontBack != oldValue { releaseAll() } } }
    private func leads(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Bool { frontBack && abs(a.y - b.y) > 6 ? a.y > b.y : a.x < b.x }
    private var axis: SIMD2<Double> {
        let d = neutral[0] - neutral[1], n = (d.x * d.x + d.y * d.y).squareRoot(); return frontBack && n > 5 ? d / n : SIMD2(0, 1)
    }
    static let throwGap = 0.16                             // both fingers must leave within this many seconds

    public var steerScale = 1.0      // above 1 turns more for the same finger movement
    public var padSize = SIMD2<Double>(122, 74)
    public private(set) var ids: [Int?] = [nil, nil]
    public private(set) var raw: [SIMD2<Double>] = [.init(45, 37), .init(77, 37)]
    public private(set) var smooth: [SIMD2<Double>] = [.init(45, 37), .init(77, 37)]
    public private(set) var neutral: [SIMD2<Double>] = [.init(45, 37), .init(77, 37)]
    public private(set) var extraFingers = 0
    public private(set) var control = SkiControl()

    public private(set) var releases: [Release] = []

    private var history: [[(t: Double, p: SIMD2<Double>)]] = [[], []]
    private var exits: [(t: Double, v: SIMD2<Double>)?] = [nil, nil]
    private var pendingJump: Double?, session = 0
    private var tapStart: (t: Double, p: [SIMD2<Double>])?, lastTap = -10.0, pendingPoles = false
    private var filters = [OneEuro(), OneEuro()]
    private var paired = false        // both fingers have been down together since the last full lift
    private var lastTime: Double?
    private var lastOff = 0.0, pace = 0.0, rested = 0.0, still = 0.0      // how fast the fingers slide, and seconds since they landed and since they last moved

    public init() {}

    /// Call for every trackpad event with every finger now touching.
    public func update(_ fingers: [Finger], at time: Double? = nil) {
        let now = time ?? lastTime ?? 0
        let byID = Dictionary(fingers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for s in 0..<2 {
            guard let id = ids[s] else { continue }
            if let f = byID[id] {
                raw[s] = f.pos
                history[s].append((now, f.pos)); history[s].removeAll { $0.t < now - 0.15 }
            } else {
                ids[s] = nil; exits[s] = (now, exitVelocity(s, now))
            }
        }
        if ids[0] == nil && ids[1] == nil && paired { paired = false; session += 1; judgeRelease(); judgeTap(now) }

        let fresh = fingers.filter { $0.id != ids[0] && $0.id != ids[1] }.sorted { leads($0.pos, $1.pos) }
        if ids[0] == nil && ids[1] == nil {
            if fresh.count >= 2 {
                claim(0, fresh[0]); claim(1, fresh[fresh.count - 1])
            } else if let f = fresh.first {
                claim(frontBack ? (f.pos.y > padSize.y / 2 ? 0 : 1) : f.pos.x < padSize.x / 2 ? 0 : 1, f)
            }
        } else if let empty = [0, 1].first(where: { ids[$0] == nil }) {
            // A finger coming back: take the new touch closest to where that ski was left.
            let target = paired ? raw[empty] : nil
            let pick = target.map { t in fresh.min { dist($0.pos, t) < dist($1.pos, t) } } ?? fresh.first
            if let f = pick { claim(empty, f) }
        }

        if ids[0] != nil && ids[1] != nil && !paired {
            // First contact came down on the wrong half: sort it out before play starts.
            if !leads(raw[0], raw[1]) {
                ids.swapAt(0, 1); raw.swapAt(0, 1); smooth.swapAt(0, 1); filters.swapAt(0, 1); history.swapAt(0, 1)
            }
            paired = true; session += 1; tapStart = (now, raw)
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
        c.session = session; c.jump = pendingJump; pendingJump = nil; c.poles = pendingPoles; pendingPoles = false
        for s in 0..<2 {
            smooth[s] = filters[s].step(raw[s], dt: dt)
            if paired { c.offset[s] = smooth[s] - neutral[s] }
        }
        // With one finger lifted, the finger still down steers on its own.
        let dl = c.down[0] || !c.down[1] ? c.offset[0].x : c.offset[1].x
        let dr = c.down[1] || !c.down[0] ? c.offset[1].x : c.offset[0].x
        let off = (dl + dr) / 2
        // Straight ahead is where the fingers come to rest, not where they first touch: they roll and slide a little as they settle.
        // Later, hands creep. Fingers holding still this close to straight ahead become straight ahead.
        if paired && c.down[0] && c.down[1] && dt > 0 {
            let v = (off - lastOff) / dt; pace += (v - pace) * (1 - exp(-6 * dt)); rested += dt      // trembling averages out, a slow turn does not
            still = abs(pace) < 1.2 ? still + dt : 0
            let rate = rested < 0.40 && abs(pace) < 45 ? 7.0 : still > 0.35 && abs(off) < 4.5 && abs(dr - dl) < 6 ? 1.0 : 0
            if rate > 0 { let k = (1 - exp(-rate * dt)) * off; for s in 0..<2 { neutral[s].x += k } }
        } else { rested = 0; still = 0; pace = 0 }
        lastOff = off
        // Gentle around the middle, so a small shift of a resting finger hardly turns, and full strength from about 6 mm.
        let soft = off * off / (off * off + 5)
        c.steer = clamp(off / range(off) * soft * steerScale, -1, 1)
        if frontBack {
            c.axis = axis; let d = c.offset[0] - c.offset[1]; if c.down[0] && c.down[1] { c.twist = d.x * c.axis.y - d.y * c.axis.x }
        } else { c.wedge = clamp((dr - dl) / Self.wedgeRange, 0, 1) }
        if c.down[0] && c.down[1] {
            c.stagger = clamp((c.offset[0].y - c.offset[1].y) / Self.staggerRange, -1, 1)
        }
        control = c
        return c
    }

    public func releaseAll() { update([]); pendingJump = nil; pendingPoles = false; lastTap = -10 }

    /// Fastest forward movement in the moments before the finger left. A finger that paused first counts as still.
    private func exitVelocity(_ s: Int, _ now: Double) -> SIMD2<Double> {
        let h = history[s].filter { $0.t > now - 0.10 }
        guard let last = h.last, now - last.t < 0.06 else { return .init(0, 0) }
        var best = SIMD2(0.0, 0.0)
        for i in h.indices { for j in h.indices where h[j].t - h[i].t >= 0.02 {
            let v = (h[j].p - h[i].p) / (h[j].t - h[i].t)
            if v.y > best.y { best = v }
        } }
        return best
    }
    /// Two quick two-finger taps in a row, without sliding.
    private func judgeTap(_ now: Double) {
        guard let a = tapStart else { return }; tapStart = nil
        guard now - a.t < 0.25, dist(raw[0], a.p[0]) < 5, dist(raw[1], a.p[1]) < 5, pendingJump == nil else { lastTap = -10; return }
        if now - lastTap < 0.5 { pendingPoles = true; lastTap = -10 } else { lastTap = now }
    }
    /// A two-finger double click does the same as a double tap.
    public func doubleClicked() { pendingPoles = true; lastTap = -10 }
    private func judgeRelease() {
        guard let a = exits[0], let b = exits[1] else { return }
        let v = (a.v + b.v) / 2, gap = abs(a.t - b.t)
        let thrown = gap <= (frontBack ? 0.22 : Self.throwGap) && v.y >= Self.throwMin && min(a.v.y, b.v.y) > Self.throwMin / 2 && v.y > abs(v.x)
        let power = thrown ? clamp((v.y - Self.throwMin) / (Self.throwMax - Self.throwMin), 0, 1) : nil
        releases.append(Release(forward: v.y, sideways: v.x, gap: gap, jump: power))
        if let power { pendingJump = power }
        exits = [nil, nil]
    }

    private func claim(_ s: Int, _ f: Finger) {
        // Re-landing during play eases to the new spot; a fresh start snaps to it.
        ids[s] = f.id
        // One finger coming back somewhere else carries on from the other's turn, and does not start one.
        if paired, ids[1 - s] != nil { neutral[s] = f.pos - SIMD2(raw[1 - s].x - neutral[1 - s].x, 0); filters[s].reset(f.pos); smooth[s] = f.pos; session += 1 }
        raw[s] = f.pos; history[s] = []
        if !paired { filters[s].reset(f.pos); smooth[s] = f.pos }
    }

    /// Makes the current finger positions "straight ahead". Used on landing, so a trick never turns into a sudden carve.
    public func recenter() {
        guard paired, ids[0] != nil, ids[1] != nil else { return }
        neutral = raw; session += 1; rested = 0; lastOff = 0; pace = 0
    }

    /// Wherever the fingers land becomes "straight ahead", anywhere on the pad.
    private func setNeutral() { neutral = raw; rested = 0; lastOff = 0; pace = 0 }
    /// Fingers that land near an edge get a full turn from the room they have.
    private func range(_ off: Double) -> Double {
        let room = off < 0 ? min(neutral[0].x, neutral[1].x) - 3 : padSize.x - 3 - max(neutral[0].x, neutral[1].x)
        return clamp(room, 12, Self.steerRange)
    }
    private func dist(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let d = a - b; return (d.x * d.x + d.y * d.y).squareRoot()
    }
}

public func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(max(v, a), b) }
