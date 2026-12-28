import Foundation

/// Takes over from ordinary skiing: a ski jumper on a jumping hill, or skis under a small parachute.
public protocol Flier: AnyObject { func step(_ c: SkiControl, _ m: SkiMotion, dt: Double) }

public func ease(_ t: Double) -> Double { let k = clamp(t, 0, 1); return k * k * (3 - 2 * k) }

// MARK: - Ski jumping
/// A jumping hill: a steep in-run, a curve, a flat table to take off from, then a landing slope that follows the flight.
/// Real hill sizes, with the shape worked out from the size by the usual proportions.
public struct JumpHill {
    /// Where a stretch starts, how far down it is there, how steep, and how quickly that changes. Must match profile() in Shaders.metal.
    public struct Piece { public var s, drop, slope, bend: Double }
    public let k: Double, size: Double            // the K point and the hill size, in metres of flight
    public private(set) var pieces: [Piece] = [], lip = 0.0, length = 0.0
    public private(set) var kAt = 0.0, sizeAt = 0.0      // the same two, as metres from the gate
    public private(set) var lift = 0.0            // set so that a good jump sails well past the K point
    public var flying: Bool { k >= 170 }

    /// How far past the K point a good jump goes.
    public static let carry = 1.2

    public init(k: Double, size: Double) {
        self.k = k; self.size = size
        let v = 10.5 + 1.31 * k.squareRoot(); var a = 20.0, b = 200.0
        for _ in 0..<30 { let q = (a + b) / 2; build(q, v); if runIn(0.0010) < v { a = q } else { b = q } }
        a = 0.001; b = 0.03
        for _ in 0..<30 { lift = (a + b) / 2; if fly(speed: v, kick: 0.8, wobble: 0.28) < k * Self.carry { a = lift } else { b = lift } }
    }
    private mutating func build(_ straight: Double, _ v: Double) {
        let steep = 0.70, table = 0.19, curve = 0.40 * v * v / 9; pieces = []; lip = straight + curve + 7
        var s = 0.0, h = 0.0
        func add(_ long: Double, _ m0: Double, _ m1: Double) { pieces.append(Piece(s: s, drop: h, slope: m0, bend: (m1 - m0) / long)); s += long; h += (m0 + m1) / 2 * long }
        add(straight, steep, steep); add(curve, steep, table); add(7, table, table); add(0.6, 5, 5)
        let n = k * 0.868 - 0.6; add(n * 0.35, 0.20, 0.62); add(n * 0.65, 0.62, 0.62); add(k * 0.95 + 30, 0.62, 0); add(200, 0, 0)
        length = s - 110; kAt = at(k); sizeAt = at(size)
    }
    public func drop(_ s: Double) -> Double {
        guard s > 0, let p = pieces.last(where: { s >= $0.s }) else { return 0 }
        let t = s - p.s; return p.drop + t * (p.slope + 0.5 * p.bend * t)
    }
    public func slope(_ s: Double) -> Double { guard s > 0, let p = pieces.last(where: { s >= $0.s }) else { return 0 }; return p.slope + p.bend * (s - p.s) }
    /// Metres of flight, measured straight from the lip as the judges do.
    public func metres(_ s: Double) -> Double { let a = s - lip, b = drop(s) - drop(lip - 0.001); return (a * a + b * b).squareRoot() }
    private func at(_ d: Double) -> Double { var a = lip, b = lip + d; for _ in 0..<40 { let q = (a + b) / 2; if metres(q) < d { a = q } else { b = q } }; return a }
    static func roll(_ v: Double, _ slope: Double, _ drag: Double, _ dt: Double) -> Double { let c = 1 / (1 + slope * slope).squareRoot(); return v + (9.81 * (slope * c - 0.03 * c) - drag * v * v) * dt }
    public func runIn(_ drag: Double) -> Double { var s = 0.0, v = 1.0; while s < lip { let m = slope(s); v = Self.roll(v, m, drag, 1 / 120); s += v / (1 + m * m).squareRoot() / 120 }; return v }
    /// How far a flight goes when the take-off and the balance stay as given.
    public func fly(speed v: Double, kick: Double, wobble r: Double) -> Double {
        var s = lip, y = -drop(lip - 0.001), (vx, vy) = JumpRun.leave(v, kick); let dt = 1 / 120.0
        while y > -drop(s) || s < lip + 1 { JumpRun.air(&vx, &vy, lift, r, dt); s += vx * dt; y += vy * dt; if s > lip + 3 * k { break } }
        return metres(s)
    }
    /// Points for each metre past the K point, as in competition.
    public var perMetre: Double { k < 60 ? 2.8 : k < 80 ? 2.2 : k < 100 ? 2.0 : k < 135 ? 1.8 : 1.2 }
}

/// One jump, from the gate to standing still at the bottom.
public final class JumpRun: Flier {
    public enum Phase { case gate, running, flying, landed, done }
    public struct Result {
        public var metres = 0.0, judges: [Double] = [], style = 0.0, points = 0.0, telemark = false, fell = false
    }
    public let hill: JumpHill
    public private(set) var phase = Phase.gate
    public private(set) var takeoff: (quality: Double, early: Double)?        // 0 poor ... 1 perfect, and how many seconds before the lip
    /// The jumper's balance: x is left and right, y is back and forward. The middle is steady, and past 1 it is lost.
    public private(set) var lean = SIMD2(0.0, 0.0)
    private var tipping = SIMD2(0.0, 0.0)
    public private(set) var lost = false, telemark = false
    public private(set) var metres = 0.0, pitch = 0.0, open = 0.0        // flight so far, nose-up angle of the skis, and how far the V is open
    public private(set) var result: Result?
    private var y = 0.0, vx = 0.0, vy = 0.0, time = 0.0, since = 0.0, wobble = 0.0, kicked = false, early: (q: Double, t: Double)?
    public var seed = 0.0
    public init(_ h: JumpHill) { hill = h }

    /// How well the jumper springs off alone when nobody throws.
    static let unaided = 0.7
    /// Seconds until the lip.
    public private(set) var toLip = 99.0
    public func go() { if phase == .gate { phase = .running } }
    static func leave(_ v: Double, _ kick: Double) -> (Double, Double) { let c = 0.982, s = 0.187, up = 2.4 * kick; return (v * c + up * s, -v * s + up * c) }
    /// Lift holds the jumper up, square to the path, and drag slows them. Both are best when balanced.
    static func air(_ vx: inout Double, _ vy: inout Double, _ lift: Double, _ r: Double, _ dt: Double) {
        let v = (vx * vx + vy * vy).squareRoot(), L = lift * v * (1 - 0.04 * r * r), D = lift * v * 0.60 * (1 + 0.15 * r * r)
        let ax = -vy * L - vx * D, ay = vx * L - vy * D - 9.81
        vx += ax * dt; vy += ay * dt
    }
    /// How good a push is, thrown `t` seconds before the lip. Best just before it.
    public static func timing(_ t: Double, power: Double) -> Double { let d = (t - 0.07) / (t > 0.07 ? 0.34 : 0.20); return exp(-d * d) * (0.65 + 0.35 * power) }

    /// The golden spot: a throw this many seconds before the lip gives an extra strong spring, however hard it is.
    public static let golden = 0.05...0.10
    static func spring(_ t: Double, power: Double) -> Double { golden.contains(t) ? 1.6 : max(timing(t, power: power), 0.8) }

    public func step(_ c: SkiControl, _ m: SkiMotion, dt: Double) {
        m.tookOff = nil; m.landed = nil; m.thump = nil; m.brushed = false; time += dt; since += dt
        let s = Snow.start - m.z, fingers = (c.offset[0] + c.offset[1]) / 2, both = c.down[0] && c.down[1]
        switch phase {
        case .gate:
            m.speed = 0; m.x = 0; m.heading = 0; pitch = -atan(hill.slope(s + 0.5))
            if both && fingers.y > 9 { go() }
        case .running:
            m.speed = max(m.speed, 1); let tuck = both ? clamp(-fingers.y / 12, 0, 1) : 0, slope = hill.slope(s)
            m.speed = JumpHill.roll(m.speed, slope, 0.0015 - 0.0010 * tuck, dt)
            let on = m.speed / (1 + slope * slope).squareRoot() * dt; m.z -= on; m.distance += m.speed * dt; pitch = -atan(slope)
            toLip = (hill.lip - s - on) / max(m.speed, 1); m.edge += (clamp(c.steer, -1, 1) * 0.15 - m.edge) * 6 * dt
            if let p = c.jump, toLip < 1.3, early == nil { early = (Self.spring(toLip, power: p), toLip) }      // any throw near the lip is a fair one
            if toLip <= 0 {
                y = -hill.drop(hill.lip - 0.001); (vx, vy) = Self.leave(m.speed, early?.q ?? Self.unaided); takeoff = early.map { ($0.q, $0.t) }; kicked = early != nil
                phase = .flying; since = 0; m.airborne = true; m.airTime = 0; m.peak = 0; m.tookOff = min(early?.q ?? 0, 1); toLip = 0; m.edge = 0
                tipping = SIMD2(sin(seed * 5.1) > 0 ? 0.25 : -0.25, sin(seed * 3.3) > 0 ? 0.2 : -0.2)
            }
        case .flying:
            // A push a moment too late still gives a little.
            if !kicked, since < 0.25, let p = c.jump { kicked = true; let q = max(Self.timing(-since, power: p), 0.8); vy += 2.4 * (q - Self.unaided); takeoff = (q, -since) }
            if !kicked && since >= 0.25 { kicked = true; takeoff = (0, -9) }
            balance(c, fingers, both, dt)
            let r = lost ? 1.35 : (lean.x * lean.x + lean.y * lean.y).squareRoot(); wobble += min(r, 1) * dt
            Self.air(&vx, &vy, hill.lift, r, dt); m.z -= vx * dt; y += vy * dt; m.x += lean.x * 1.6 * dt; m.x = clamp(m.x, -6, 6)
            m.speed = (vx * vx + vy * vy).squareRoot(); m.distance += m.speed * dt; m.airTime += dt; m.edge = lean.x
            open += ((since > 0.35 && !lost ? 1 : 0) - open) * (1 - exp(-3.5 * dt))
            let at = Snow.start - m.z, floor = -hill.drop(at); m.clearance = max(y - floor, 0); m.peak = max(m.peak, m.clearance); metres = hill.metres(at)
            pitch += (atan2(vy, vx) + 0.30 + lean.y * -0.35 - pitch) * (1 - exp(-6 * dt)); m.climb = vy + hill.slope(at) * vx
            if both && m.clearance < 9 && m.climb < 0 && abs(c.offset[0].y - c.offset[1].y) > 7 { telemark = true }
            if y <= floor { touchdown(m, at) }
        case .landed:
            // Down the rest of the hill, then a long slide to a stop.
            m.landed = nil; let slope = hill.slope(s); pitch = -atan(slope); open *= exp(-8 * dt)
            m.crash = max(m.crash - dt, 0); m.edge += (clamp(c.steer, -1, 1) - m.edge) * 8 * dt; m.heading = clamp(m.heading + (m.edge * 0.9 - m.heading * 0.9) * dt, -0.7, 0.7)
            let brake = slope < 0.12 ? 7.0 : 0, fall = result?.fell == true ? 9.0 : 0
            m.speed = max(JumpHill.roll(m.speed, slope, 0.002, dt) - (brake + fall) * dt, 0); let on = m.speed / (1 + slope * slope).squareRoot() * dt
            m.z -= on * cos(m.heading); m.x = clamp(m.x + on * sin(m.heading), -9, 9); m.distance += m.speed * dt
            if m.speed < 0.5 || since > 9 { m.speed = 0; phase = .done }
        case .done: m.speed = 0; m.crash = max(m.crash - dt, 0)
        }
    }
    /// Gusts push the jumper about, and the further over they are the faster they tip. Small moves of the fingers bring them back.
    private func balance(_ c: SkiControl, _ f: SIMD2<Double>, _ both: Bool, _ dt: Double) {
        guard !lost else { lean += tipping * dt; return }
        let settling = ease((since - 0.35) / 0.9), t = time + seed * 7      // time to put the fingers back first
        let gx = sin(t * 1.9 + seed) + 0.6 * sin(t * 3.7), gy = sin(t * 1.5 + 2 * seed) + 0.6 * sin(t * 3.1 + 1)
        let gust = SIMD2<Double>(gx * 0.30, gy * 0.30)
        let push = both ? SIMD2(clamp(f.x / 22, -1, 1), clamp(f.y / 22, -1, 1)) : SIMD2(0.0, 0.0)
        let over: SIMD2<Double> = (lean * 1.0 + gust) * settling, turn: SIMD2<Double> = push * 8 - tipping * 2.8
        tipping += (over + turn) * dt; lean += tipping * dt
        if (lean.x * lean.x + lean.y * lean.y) >= 1 { lost = true }
    }
    private func touchdown(_ m: SkiMotion, _ s: Double) {
        let slope = hill.slope(s), n = (1 + slope * slope).squareRoot(), hit = -(vy + slope * vx) / n, along = (vx - slope * vy) / n
        var r = Result(); r.metres = (metres * 2).rounded() / 2
        let off = (lean.x * lean.x + lean.y * lean.y).squareRoot(), rough = wobble / max(since, 0.1)
        r.fell = lost || off > 0.95 || hit > 11; r.telemark = telemark && !r.fell
        for j in 0..<5 {      // five judges, who never quite agree
            let mind = sin(seed * 12.9 + Double(j) * 78.2) * 0.55
            r.judges.append(clamp(((20 - rough * 5 - max(hit - 4, 0) * 0.35 - (r.telemark ? 0 : 2.5) - (r.fell ? 8 : 0) + mind) * 2).rounded() / 2, 0, 20))
        }
        r.style = r.judges.sorted()[1...3].reduce(0, +)
        r.points = max((hill.flying ? 120 : 60) + (r.metres - hill.k) * hill.perMetre + r.style, 0)
        result = r; metres = r.metres; phase = .landed; since = 0
        m.airborne = false; m.clearance = 0; m.climb = 0; m.lastAir = (m.airTime, m.peak); m.landed = min(max(hit, 0) * 0.5, 4); m.speed = max(along, 0); m.edge = 0
        if r.fell { m.crash = 1.4 }
    }
}

// MARK: - Speed flying
/// A course for skis and a small parachute: a steep, wide mountainside with cliffs, and rings to fly through.
public struct RingLine {
    public struct Ring { public var s, x, up: Double }       // metres down the course, metres across, and metres above the snow
    public var rings: [Ring] = []
    public static let radius = 3.6
    public init(length: Double, width: Double, seed: Double) {
        var s = 170.0, i = 0.0
        while s < length - 90 {
            let swing = sin(i * 1.13 + seed) * 0.62 + sin(i * 2.31 + 2 * seed) * 0.28, high = 0.5 + 0.5 * sin(i * 1.7 + 3 * seed)
            rings.append(Ring(s: s, x: swing * (width - 9), up: 3.2 + 7.5 * high * high)); s += 105; i += 1
        }
    }
}
public final class WingRun: Flier {
    public let line: RingLine
    public enum Mark { case ahead, hit, missed }
    public private(set) var marks: [Mark]
    public private(set) var score = 0, streak = 0, skim = 0.0, skimmed = 0.0      // skim: seconds of flying close to the snow, so far this time
    public private(set) var news: (text: String, points: Int)?                    // set for one step
    public private(set) var bank = 0.0, pitch = 0.0, brake = 0.0, grounded = true, fallen = false, path = -0.4        // path: which way it is really going, up or down
    private var y = 0.0, v = 6.0, started = false, tick = 0.0, still = 0.0
    public var hits: Int { marks.filter { $0 == .hit }.count }
    public init(_ l: RingLine) { line = l; marks = l.rings.map { _ in .ahead } }

    /// After a jump the wing looks after itself and the fingers are free for tricks. Seconds since that began, or nil.
    public private(set) var stunt: Double?
    public private(set) var wait = 0.0            // seconds until the next jump is ready
    public private(set) var tricked = 0           // points from tricks
    public static let rest = 1.2
    /// A little pop upwards in the middle of a stunt.
    func lift(_ t: Double, _ m: SkiMotion) {
        let along = max(v * cos(path), 1), rise = v * sin(path) + max(9.81 * t / 2 - m.clearance / t - m.climb, 0)
        m.climb += rise - v * sin(path); v = (along * along + rise * rise).squareRoot(); path = atan2(rise, along)
    }
    public func endStunt() { stunt = nil }
    public func award(_ points: Int, _ name: String) { score += points; tricked += points; news = (name, points) }

    static let lift = 0.0206, drag = 0.0082        // left alone it flies at 21 m/s and glides 2.5 m for each metre it drops
    private func ground(_ x: Double, _ z: Double) -> Double { Snow.bumps(x, z) + Snow.slope * z }
    /// Hit a tree or the snow too hard: dropped back over the middle of the course, already flying.
    public func recover(_ m: SkiMotion) {
        fallen = false; m.x = Snow.pathCenter(m.z); m.heading = Snow.bearing(m.z); y = ground(m.x, m.z) + 9; v = 14; path = -0.35; bank = 0; grounded = false; m.airborne = true; m.clearance = 9; m.speed = 14; still = 0
    }
    public func hit(_ m: SkiMotion) { fallen = true; stunt = nil; m.crash = 1.4; streak = 0; skim = 0; m.speed *= 0.2; v = 0 }
    public func step(_ c: SkiControl, _ m: SkiMotion, dt: Double) {
        m.tookOff = nil; m.landed = nil; m.thump = nil; m.brushed = false; news = nil
        if !started { started = true; y = ground(m.x, m.z); v = max(m.speed, 14) }
        if fallen {
            m.crash = max(m.crash - dt, 0); y = max(y - 9 * dt, ground(m.x, m.z)); m.clearance = y - ground(m.x, m.z); m.speed *= exp(-4 * dt)
            if m.crash == 0 { recover(m) }; return
        }
        let from = (x: m.x, y: y, z: m.z), over = Snow.start - m.z > Snow.shape.length
        wait = max(wait - dt, 0); if stunt != nil { stunt! += dt }
        let free = stunt != nil, pull = !free && (c.down[0] || c.down[1]) ? clamp(-(c.offset[0].y + c.offset[1].y) / 2 / 11, -1, 1) : 0
        brake += ((over ? 0.4 : pull) - brake) * (1 - exp(-13 * dt))
        let turn = over || free ? 0 : clamp(c.steer * 1.8, -1, 1); bank += (turn * 1.05 - bank) * (1 - exp(-9 * dt))
        // Pulling back adds lift and a lot of drag, pushing forward takes both away.
        let up = free ? 1.25 : brake > 0 ? 1 + 2.0 * brake : 1 + 0.72 * brake, slow = brake > 0 ? 1 + 1.0 * brake : 1 + 0.10 * brake
        let L = min(Self.lift * up * v * (brake > 0 ? v + (max(v, 21) - v) * brake : v), 34), D = Self.drag * slow * v * v * (grounded ? 0.6 : 1)
        let easy = -atan(Self.drag * slow / (Self.lift * up))      // where this much brake settles
        v += (-9.81 * sin(path) - D) * dt
        path += ((L * cos(bank) - 9.81 * cos(path)) / max(v, 5) - (grounded ? 0 : (path - easy) * (free ? 0.7 : brake > 0 ? 0.9 - 0.5 * brake : 0.9))) * dt; path = clamp(path, -1.35, 0.8)
        // Throwing both fingers off jumps, from the snow or in mid-air.
        if let p = c.jump, wait == 0, !over {
            let along = max(v * cos(path), 8), rise = max(v * sin(path), grounded ? -4 : -2) + 8.5 + 4.5 * p
            v = (along * along + rise * rise).squareRoot(); path = atan2(rise, along); if grounded { y += 0.15 }
            grounded = false; stunt = 0; wait = Self.rest; m.tookOff = max(p, 0.3); m.airTime = 0; m.peak = 0
        }
        // Under the wing the skis bank round. On the snow they carve as well.
        m.heading += (L * sin(bank) / max(v, 6) / max(cos(path), 0.4) * 2.5 + (grounded ? turn * 1.4 : 0) - m.heading * 0.10) * dt
        let off = m.x - Snow.pathCenter(m.z), rim = Snow.edge(m.z) + 8; if abs(off) > rim { m.heading -= (off > 0 ? 1 : -1) * min(abs(off) - rim, 8) * 0.22 * dt }     // wind off the ridges pushes back
        m.heading = clamp(m.heading, -1.2, 1.2)
        let flat = v * cos(path) * dt; m.x += sin(m.heading) * flat; m.z -= cos(m.heading) * flat; y += v * sin(path) * dt; m.distance += v * dt
        let g = ground(m.x, m.z), was = grounded
        if y <= g {
            let rise = flat > 1e-6 ? atan2(g - ground(from.x, from.z), flat) : path, hit = v * sin(rise - path)
            if !was { if hit > 13 { y = g; self.hit(m); m.airborne = false; m.clearance = 0; return }; m.landed = min(hit * 0.5, 4) }
            v = max(v * cos(min(abs(rise - path), 1.2)), 3); path = rise; y = g; grounded = true
            v = max(v - (0.25 + (over ? 6 : 0)) * dt, over ? 0 : 3)
        } else if y - g > 0.12 { if was { m.tookOff = 0.3 }; grounded = false }
        m.airborne = !grounded; m.clearance = grounded ? 0 : y - g; m.speed = v; m.edge = bank; m.climb = v * sin(path) - (g - ground(from.x, from.z)) / dt
        m.airTime = grounded ? 0 : m.airTime + dt; if grounded && !was { m.lastAir = (m.airTime, m.peak); m.peak = 0 }; m.peak = max(m.peak, m.clearance)
        pitch += ((grounded ? path : path * 0.6 + 0.10 * brake) - pitch) * (1 - exp(-10 * dt))
        if !over { rings(from, m); skimming(m, dt) }
    }
    private func rings(_ a: (x: Double, y: Double, z: Double), _ m: SkiMotion) {
        for (i, r) in line.rings.enumerated() where marks[i] == .ahead {
            let z = Snow.start - r.s; guard m.z <= z else { break }
            let k = clamp((a.z - z) / max(a.z - m.z, 1e-9), 0, 1), x = a.x + (m.x - a.x) * k, h = a.y + (y - a.y) * k + 1.2, X = Snow.pathCenter(z) + r.x
            let d = ((x - X) * (x - X) + pow(h - ground(X, z) - r.up, 2)).squareRoot()
            if d < RingLine.radius { marks[i] = .hit; streak += 1; let p = 40 + 10 * min(streak - 1, 6); score += p; news = (streak > 1 ? "\(streak) rings in a row" : "Ring", p) } else { marks[i] = .missed; streak = 0 }
        }
    }
    /// Flying within a couple of metres of the snow pays, and more the longer it lasts.
    private func skimming(_ m: SkiMotion, _ dt: Double) {
        if m.clearance > 0.25 && m.clearance < 2.6 && v > 11 { skim += dt; skimmed += dt; still = 0; tick += dt * (10 + 5 * min(skim, 4)); if tick >= 1 { score += Int(tick); tick -= floor(tick) } }
        else { still += dt; if still > 0.6 { skim = 0 } }
    }
}
