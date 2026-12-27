import Foundation

public enum Trick: String, Codable, CaseIterable {
    case oneSki, tailPress, nosePress, butter                          // on the snow
    case jump, spin, backflip, frontflip, spread, cross, daffy         // in the air

    public var name: String {
        switch self {
        case .oneSki: "One-Ski Glide"; case .tailPress: "Tail Press"; case .nosePress: "Nose Press"; case .butter: "Butter 360"
        case .jump: "Jump"; case .spin: "360 Spin"; case .backflip: "Backflip"; case .frontflip: "Front Flip"
        case .spread: "Spread Eagle"; case .cross: "Iron Cross"; case .daffy: "Daffy"
        }
    }
    public var inAir: Bool { ![.oneSki, .tailPress, .nosePress, .butter].contains(self) }
    var points: Int {
        switch self {
        case .oneSki, .tailPress, .nosePress: 100; case .butter: 300; case .jump: 50; case .spin: 300
        case .backflip, .frontflip: 500; case .spread: 200; case .cross, .daffy: 250
        }
    }
}

/// Something worth telling the player about.
public struct TrickResult {
    public var tricks: [Trick], title: String, points: Int, sketchy = false
}

/// Reads finger movement as tricks and says how the skis should be posed.
/// In the air, movement is measured from wherever the fingers touched back down.
public final class TrickEngine {
    // Pose, for drawing
    public private(set) var spin = 0.0          // total turns to the right; never wraps, so grooves stay continuous
    public private(set) var flip = 0.0          // turns, + is a backflip
    public private(set) var spread = 0.0, cross = 0.0   // 0...1
    public private(set) var daffy = 0.0         // -1 right ski forward ... +1 left ski forward
    public private(set) var press = 0.0         // -1 nose ... +1 tail

    public private(set) var result: TrickResult?        // set for one step
    public private(set) var score = 0
    public private(set) var active: Trick?              // what is happening right now
    public var enabled = true

    static let swipe = 13.0, again = 26.0               // mm to start a rotation, and to add another turn
    static let minAir = 0.32                            // seconds needed for one full turn

    private struct Rotation { var trick: Trick, dir: Double, goal: Double, done = 0.0, rate = 0.0 }
    private var rot: Rotation?, base: [SIMD2<Double>]?, session = -1
    private var air: [(Trick, Int)] = [], held: [Trick: Double] = [:]
    private var twist: [(t: Double, d: Double)] = [], twistReady = true, clock = 0.0
    private var hold: (trick: Trick, time: Double)?, settle = 0.0, flipSettle = 0.0

    public init() {}

    public func step(_ c: SkiControl, _ m: SkiMotion, dt: Double) {
        clock += dt; result = nil
        guard enabled else { rot = nil; relax(dt, all: true); active = nil; return }
        let both = c.down[0] && c.down[1]
        if c.session != session { session = c.session; base = nil; twist = [] }
        if both && base == nil { base = c.offset }

        if m.tookOff != nil { finishHold(); rot = nil; air = []; held = [:]; base = both ? c.offset : nil }
        if m.airborne { inAir(c, both, m, dt) } else {
            if m.landed != nil { land(m) }
            onSnow(c, both, m, dt)
        }
        turn(m, dt)
        active = rot?.trick ?? hold.flatMap { $0.time > 0.3 ? $0.trick : nil } ?? (m.airborne ? shape : nil)
        // Leftover rotation from a sketchy landing unwinds the short way.
        let k = 1 - exp(-12 * dt)
        spin += settle * k; settle -= settle * k; flip += flipSettle * k; flipSettle -= flipSettle * k
        if rot == nil && abs(flipSettle) < 0.001 { flip = 0; flipSettle = 0 }
    }

    // MARK: air
    private var shape: Trick? { spread > 0.4 ? .spread : cross > 0.4 ? .cross : abs(daffy) > 0.4 ? .daffy : nil }

    private func inAir(_ c: SkiControl, _ both: Bool, _ m: SkiMotion, _ dt: Double) {
        press += -press * (1 - exp(-14 * dt))
        guard both, let b = base else { relax(dt); return }
        let l = c.offset[0] - b[0], r = c.offset[1] - b[1], mean = (l + r) / 2, half = (r - l) / 2
        let together = hypot(mean.x, mean.y), apart = hypot(half.x, half.y)

        if var q = rot {
            // Keep swiping the same way to add another turn, if there is air left for it.
            let along = q.trick == .spin ? mean.x * q.dir : -mean.y * q.dir
            if along > Self.again && q.goal < 3 && m.airLeft > (q.goal + 1 - q.done) * Self.minAir { q.goal += 1; rot = q; base = c.offset }
        } else if together > Self.swipe && together > apart * 1.3 && m.airLeft > Self.minAir {
            let side = abs(mean.x) > abs(mean.y)
            rot = Rotation(trick: side ? .spin : mean.y < 0 ? .backflip : .frontflip, dir: side ? (mean.x > 0 ? 1 : -1) : (mean.y < 0 ? 1 : -1), goal: 1)
            base = c.offset
        }
        // Poses follow the fingers directly.
        let k = 1 - exp(-20 * dt), wide = abs(half.x) >= abs(half.y)
        spread += ((wide ? clamp((half.x - 4) / 8, 0, 1) : 0) - spread) * k
        cross += ((wide ? clamp((-half.x - 3) / 5, 0, 1) : 0) - cross) * k
        daffy += ((wide ? 0 : clamp(-half.y / 11, -1, 1)) - daffy) * k
        if let s = shape {
            held[s, default: 0] += dt
            if held[s]! >= 0.22 && !air.contains(where: { $0.0 == s }) { air.append((s, 1)) }
        }
    }

    private func turn(_ m: SkiMotion, _ dt: Double) {
        guard var q = rot else { return }
        // Pace the rotation to finish just before touchdown, within human-looking limits.
        let left = q.goal - q.done, time = m.airborne ? max(m.airLeft - 0.10, 0.05) : left * 0.8
        q.rate += (clamp(left / time, 1.45, 1 / 0.27) - q.rate) * (1 - exp(-18 * dt))
        let d = min(q.rate * dt, left); q.done += d
        if q.trick == .spin || q.trick == .butter { spin += d * q.dir } else { flip += d * q.dir }
        rot = q
        if q.goal - q.done < 1e-6 {
            rot = nil; flip = 0
            if q.trick == .butter { score(TrickResult(tricks: [.butter], title: Trick.butter.name, points: Trick.butter.points)) }
            else { air.append((q.trick, Int(q.goal))) }
        }
    }

    private func land(_ m: SkiMotion) {
        var sketchy = false
        if let q = rot {
            let turns = floor(q.done), left = q.done - turns, up = left > 0.5
            let close = left > 0.88 || left < 0.05
            let whole = Int(turns) + (left > 0.88 ? 1 : 0)
            if whole > 0 { air.append((q.trick, whole)) }
            let fix = ((up ? 1 : 0) - left) * q.dir
            if q.trick == .spin { settle += fix } else { flip = left * q.dir; flipSettle = fix; if up { flip -= q.dir; flipSettle = -flip } }
            sketchy = !close; rot = nil
        }
        if sketchy { m.stumble() }
        let names = air.map { t, n -> String in
            let word = n == 2 ? "Double " : n >= 3 ? "Triple " : ""
            return t == .spin ? "\(n * 360) Spin" : word + t.name
        }
        let base = air.reduce(0) { $0 + $1.0.points * $1.1 }
        if air.isEmpty {
            score(TrickResult(tricks: sketchy ? [] : [.jump], title: sketchy ? "Sketchy landing" : "Jump", points: sketchy ? 0 : Trick.jump.points, sketchy: sketchy))
        } else {
            score(TrickResult(tricks: air.map { $0.0 }, title: names.joined(separator: " + "), points: base * air.count / (sketchy ? 2 : 1), sketchy: sketchy))
        }
        air = []; held = [:]
    }

    // MARK: snow
    private func onSnow(_ c: SkiControl, _ both: Bool, _ m: SkiMotion, _ dt: Double) {
        relax(dt)
        var want = 0.0, now: Trick?
        if both, var b = base {
            let y = (c.offset[0].y - b[0].y + c.offset[1].y - b[1].y) / 2, d = (c.offset[0].y - c.offset[1].y) - (b[0].y - b[1].y)
            // Fingers wander while skiing. Forget slow drift so it never turns into a press.
            if abs(y) < 8 { let k = 0.6 * dt; b[0].y += y * k; b[1].y += y * k; base = b }
            if rot == nil && abs(d) < 14 { want = clamp((abs(y) - 9) / 8, 0, 1) * (y < 0 ? 1 : -1) }
            if abs(want) > 0.5 && m.speed > 2 { now = want > 0 ? .tailPress : .nosePress }

            // Butter: a quick twist, one finger forward and the other back.
            twist.append((clock, d)); twist.removeAll { $0.t < clock - 0.22 }
            if abs(d) < 12 { twistReady = true }
            if twistReady, rot == nil, m.speed > 2, let first = twist.first, abs(d) > 24, abs(d - first.d) > 22, abs(d) > abs(first.d), abs(c.steer) < 0.5 {
                rot = Rotation(trick: .butter, dir: d > 0 ? 1 : -1, goal: 1); twistReady = false; twist = []
            }
        } else if c.down[0] != c.down[1] && m.speed > 2 { now = .oneSki }
        press += (want - press) * (1 - exp(-12 * dt))

        if let n = now, rot == nil {
            if hold?.trick == n { hold!.time += dt } else { finishHold(); hold = (n, dt) }
        } else { finishHold() }
    }
    private func finishHold() {
        guard let h = hold else { return }; hold = nil
        guard h.time >= 0.7 else { return }
        score(TrickResult(tricks: [h.trick], title: String(format: "%@ %.1f s", h.trick.name, h.time), points: Int(min(h.time, 10) * Double(h.trick.points))))
    }

    private func relax(_ dt: Double, all: Bool = false) {
        let k = exp(-14 * dt); spread *= k; cross *= k; daffy *= k; if all { press *= k; flip = 0; hold = nil }
    }
    private func score(_ r: TrickResult) { result = r; score += r.points }
}
