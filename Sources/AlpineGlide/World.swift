import Foundation
import simd
import SkiInput

struct Inst { var m: float4x4, color: F4 }
struct Part { var p: F4, c: F4 }

/// Everything that moves: skis, camera, spray, scenery and the current mood.
final class World {
    static let window = 24.0
    var skiColors = [F4](repeating: .one, count: 2), flag = Flag.all[0], menuPage: Bool?      // nil while playing

    let tracker = SkiTracker()
    let motion = SkiMotion(), tricks = TrickEngine()
    var lastMark: (mark: CatchMark, time: Float)?
    var lastTrick: (result: TrickResult, time: Float)?
    var time: Float = 0
    var firstPerson = false
    var origin = SIMD2<Double>(0, 0)
    private var aloft: Float = 0       // 1 in the air over mounds
    var rivals: [(mats: [float4x4], colors: [F4])] = []      // the other players' skis, placed in the world
    var skiMat = [float4x4](repeating: matrix_identity_float4x4, count: 2)
    var skiGPU = [F4](repeating: .zero, count: 2)       // rel x, z, yaw, edge
    var skiDown = F4(1, 1, 0, 0)                        // 2 is a snowboard, which leaves one wide groove
    /// One snowboard instead of two skis. It rides the same; only its looks and the tricks differ.
    var board = false { didSet { tricks.board = board; tracker.frontBack = board; if board != oldValue { laid = 0; lift = [0, 0]; blend = [.zero, .zero] } } }
    var laid: Float = 0, bend: Float = 0                // eurocarve lean, and the little the board turns under your feet before it slides
    var focus = F3.zero
    var eye = F3.zero, right = F3(1, 0, 0), up = F3(0, 1, 0), fwd = F3(0, 0, -1), tanY: Float = 0.6
    var parts: [Part] = []

    struct P { var p: F3, v: F3, age: Float, life: Float, size: Float }
    var spray: [P] = [], emit: Float = 0, scrub: Float = 0, rng = RNG(77)
    var shown = [SIMD2<Double>](repeating: .zero, count: 2), blend = [SIMD2<Double>](repeating: .zero, count: 2), session = 0
    var dip: Float = 0, dipV: Float = 0, airPitch: Float = 0
    var lift = [Float](repeating: 0, count: 2), camYaw: Float = 0, camRoll: Float = 0, view: Float = 0
    var moodFrom = 0, moodTo = 0, moodT: Float = 1
    typealias Prop = (kind: Int, side: Double, z: Double, m: float4x4, rank: Float)
    var rows: [Int: [Prop]] = [:]
    var terrain = Terrain.freeSki, trees = Terrain.freeSki.trees, menuMix: Float = 0

    var mood: Mood { let t = moodT; return Mood.blend(Mood.all[moodFrom], Mood.all[moodTo], t * t * (3 - 2 * t)) }
    var peak = Terrain.freeSki.peak, wasted: Float = 0
    /// Free Ski, Trails and Training change the sky every 250 m.
    static let skyEvery = 250.0
    var skyCycle = false
    var skies = 0
    var runStart = 0.0
    var runDistance: Double { motion.distance - runStart }
    let moguls = MogulRun()
    var turn: (streak: Int, points: Int, time: Float)?
    func nextSky() {        // a scrambled order, so neighbours look very different
        let order = [0, 1, 6, 5, 4, 8, 7, 2, 3], i = order.firstIndex(of: moodTo) ?? 0
        if moodT > 0.5 { moodFrom = moodTo }; moodTo = order[(i + 1) % order.count]; moodT = 0; skies += 1
    }

    func setMood(_ i: Int) { moodFrom = i; moodTo = i; moodT = 1 }
    func setTerrain(_ t: Terrain) {
        sport = nil; jumper = nil; wing = nil; motion.flier = nil; Snow.jump = nil; Snow.steps = 0; sportParts = [[], []]; chairs = [[Inst]](repeating: [], count: 17)
        trail = nil; Snow.shape = t.shape; Snow.next = nil; Snow.start = 0; finished = false; trailTime = 0
        terrain = t; setMood(t.mood); trees = t.trees; peak = t.peak
        Snow.slope = t.slope; Snow.curve = t.curve; Snow.bump = t.bump; Snow.mogul = t.mogul; Snow.ramp = t.ramp; Snow.patches = t.patches; Snow.lanes = t.lanes; motion.hillChanged(centerShift: 0)
    }
    /// Ski jumping or speed flying, when not simply skiing. See Sports.swift.
    var sport: Sport?, jumper: JumpRun?, wing: WingRun?, sportParts: [[Inst]] = [[], []], sportFell = false
    var stuntRest = 0.0, stuntTurn = simd_quatf(angle: 0, axis: F3(0, 1, 0))
    var camBack: Float = 0, camHigh: Float = 0, wingRoll: Float = 0, viewPitch: Float = 0, crowd: [(x: Double, z: Double, tone: Int)] = [], ringNews: (text: String, points: Int, time: Float)?
    // MARK: chairlift
    /// Seconds into the ride up to the start of a trail, or nil when skiing.
    var ride: Double?
    var chairs = [[Inst]](repeating: [], count: 17)        // chairs, towers, cable, top station, riders, their heads, then whoever sits next to you: body, upper arm, a waving or peace sign forearm, and head; the gondolas, chairs close by, safety bars, people on their feet, gondola doors, and the huts
    static let rideTime = 9.0, liftX = -17.0, liftFrom = -92.0, liftTo = 4.0
    func startLift() { restart(); ride = 0; gaze = .zero; aim = .zero; held = nil; hello = 0; people = [:]; buddyOff = nil; buddy = Int.random(in: 0..<3) == 0 ? nil : Int.random(in: 0..<32); stepLift(0) }
    /// Two rides in three, someone sits next to you. The number decides the side, the greeting and the clothes. They greet you when you look at them.
    var buddy: Int?
    var hello: Float = 0        // 0 hands in lap ... 1 greeting you
    func sitBeside(_ b: Int, _ c: float4x4, _ dt: Float) {
        if let off = buddyOff, off > Self.away.last!.at { return }
        let side: Float = b % 2 == 0 ? 1 : -1, peace = b / 2 % 2 == 1, coats: [F3] = [F3(0.02, 0.48, 0.56), F3(0.85, 0.42, 0.02), F3(0.72, 0.04, 0.24), F3(0.80, 0.68, 0.06)], coat = coats[b / 4 % 4], hat = coats[(b / 4 + 1 + b / 16) % 4], tone = Float(b * 7 % 32) / 31
        // Built for the seat on your right, and mirrored for the left.
        let body = c * basis(F3(side, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(-0.64 * side, -2.43, gondola ? -0.75 : -0.10)), head = (body * F4(0, 0.78, -0.10, 1)).xyz
        if let off = buddyOff, off > 0 {      // off the chair as well, and away to the other side
            let b = stand(spot(Self.away, off), seat: -0.64 * side, big: 1, beat: 0, along: off, from: c, 1 - simd_smoothstep(0, 1.6, Float(off)))
            chairs[14].append(Inst(m: b, color: F4(coat, 1))); chairs[5].append(Inst(m: b * basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(0, 0.66, -0.10)), color: F4(hat, tone))); return
        }
        let seen = dot(normalize(head - eye), fwd) > 0.80; hello += ((seen ? 1 : 0) - hello) * easing(seen ? 6 : 3, dt)
        let g = hello * hello * (3 - 2 * hello), beat = sin(time * (peace ? 2.2 : 9)) * g
        chairs[6] = [Inst(m: body, color: F4(coat, 1))]
        let turn = 0.25 * sin(time * 0.5) * (1 - g) + 1.25 * g, nod = 0.10 * sin(time * 3.2) * g
        chairs[10].append(Inst(m: body * basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(0, 0.66, -0.10)) * float4x4(simd_quatf(angle: turn, axis: F3(0, 1, 0)) * simd_quatf(angle: nod, axis: F3(1, 0, 0))), color: F4(hat, tone)))
        let shoulder = F3(-0.185, 0.505, -0.118), elbow = mix(F3(-0.27, 0.30, 0.06), F3(-0.36, 0.34, 0.12), t: g), wrist = mix(F3(-0.17, 0.30, 0.36), F3(-0.30, 0.64, 0.24 + (peace ? 0.015 : 0.085) * beat), t: g)
        func arm(_ a: F3, _ b: F3, _ palm: F3, long: Float) -> float4x4 { let y = normalize(b - a), z = normalize(cross(palm, y)), x = cross(y, z); return body * basis(x, y * long, z, a) }
        chairs[7] = [Inst(m: arm(shoulder, elbow, F3(1, 0, 0), long: length(elbow - shoulder)), color: F4(coat, 1))]
        chairs[peace ? 9 : 8] = [Inst(m: arm(elbow, wrist, normalize(mix(F3(0.2, -1, 0), F3(1, 0, -0.25), t: g)), long: 1), color: F4(coat, 1))]
    }
    /// Height of the cable, sharing the shape of the hill but none of its bumps, and coming down at each end.
    func cable(_ z: Double) -> Float {
        let g = [-16.0, -8, 0, 8, 16].reduce(0) { $0 + Double(height(Float(Self.liftX - origin.x), Float(z + $1 - origin.y))) } / 5, k = max(clamp((z - Self.liftTo + 26) / 26, 0, 1), clamp((foot + 22 - z) / 22, 0, 1))
        return Float(g + 9.6 - 5.9 * k * k * (3 - 2 * k))
    }
    /// Looking around from the chair: right and up, in radians. Fingers drag the view, which stays where it is left.
    var gaze = SIMD2<Float>(0, 0)
    var held: (session: Int, at: SIMD2<Double>)?
    var aim = SIMD2<Float>(0, 0)
    func look(_ dt: Float) {
        gaze += (aim - gaze) * easing(18, dt)
        let on = (0..<2).filter { tracker.ids[$0] != nil }; guard !on.isEmpty else { held = nil; return }
        let at = on.reduce(SIMD2(0.0, 0.0)) { $0 + tracker.raw[$1] } / Double(on.count), id = on.reduce(0) { $0 &* 100003 &+ tracker.ids[$1]! &+ 1 }       // one finger or two
        if let h = held, h.session == id { let d = at - h.at; aim += SIMD2(Float(d.x) * 0.045, Float(d.y) * 0.026); aim = simd_clamp(aim, SIMD2(-3.0, -0.95), SIMD2(3.0, 0.85)) }
        held = (id, at)
    }
    // The lift is one closed loop: up the near cable, round the big wheel at the top, down the far one and round the wheel at the bottom.
    // Places along it are metres, level with z on the way up.
    var liftAt = liftFrom, liftSpeed = 0.0       // where the chair you ride is, also after you get off
    static let wheel = liftTo + 9, wheelR = 2.0
    /// The longest trails have gondolas instead of chairs.
    var gondola: Bool { trail != nil && Snow.shape.length >= 2400 }
    var foot = -110.7                            // the bottom wheel
    var loop: Double { 2 * (Self.wheel - foot + .pi * Self.wheelR) }
    /// The loop has to be a whole number of gaps between chairs. Of the lengths that are, takes the one whose bottom station is furthest from the trail.
    func placeFoot() {
        func room(_ z: Double) -> Double { stride(from: -8.0, through: 6, by: 2).map { abs(Snow.pathCenter(z + $0) - Self.liftX - 2) - Snow.edge(z + $0) }.min()! }
        foot = [260.0, 286, 312, 338].map { Self.wheel + .pi * Self.wheelR - $0 / 2 }.max { room($0) < room($1) }!
    }
    /// The lift stays in view, and keeps turning, until you have skied past the bottom of it.
    var liftShown: Bool { trail != nil && skyCycle && motion.z > foot - 25 }
    func chairAt(_ s: Double, _ sway: Float) -> float4x4 {
        let half = Double.pi * Self.wheelR, a = clamp((s - Self.wheel) / Self.wheelR, 0, .pi), low = clamp((foot - s) / Self.wheelR, 0, .pi), over = s - Self.wheel - half
        let z = over > 0 ? Self.wheel - over : s < foot ? foot - Self.wheelR * sin(low) : min(s, Self.wheel) + Self.wheelR * sin(a), x = Self.liftX + Self.wheelR * (1 - cos(a + low))
        // Turns with the wheel and swings out a little as it goes round.
        let f = F3(Float(sin(a) - sin(low)), 0, Float(cos(a + low))), side = F3(f.z, 0, -f.x), swing = -0.13 * Float(sin(a + low))
        // Chairs rock along the cable. Cabins stay level that way, or they look as if they tip downhill, and only sway a little from side to side.
        let turn = gondola ? simd_quatf(angle: sway * 0.3 + swing * 0.4, axis: f) : simd_quatf(angle: sway, axis: side) * simd_quatf(angle: swing, axis: f)
        return basis(turn.act(side), turn.act(F3(0, 1, 0)), turn.act(f), F3(Float(x - origin.x), cable(min(max(z, foot), Self.wheel)), Float(z - origin.y)))
    }
    /// For screenshots: looks at one end of the lift from the side.
    func watchLift(top: Bool, from o: F3) {
        let z = top ? Self.wheel : foot, hub = F3(Float(Self.liftX + 2 - origin.x), cable(z) - 1.8, Float(z - origin.y))
        eye = hub + o; fwd = normalize(-o); right = normalize(cross(fwd, F3(0, 1, 0))); up = cross(right, fwd); tanY = tan(50 * .pi / 360); focus = hub
    }
    /// Places every chair, the people on them, and the towers. Returns the chair you ride.
    @discardableResult func drawLift() -> float4x4 {
        let grey = F4(0.16, 0.20, 0.25, 1), red = F4(0.60, 0.03, 0.03, 1), X = Self.liftX, cabins = gondola, gap = cabins ? 26.0 : 13.0, top = Self.wheel, first = foot - .pi * Self.wheelR
        chairs = [[Inst]](repeating: [], count: 17)
        // One to three people to a chair, all dressed differently, glancing about. They stay on all the way round.
        func seat(_ n: Int, _ c: float4x4, _ s: Double) {
            let off = people[n], wait = s < foot + 1 ? foot + 1 - s : nil        // skiing away, or still in the queue
            if let off, off > Self.away.last!.at { return }
            var r = RNG((n + 400) &* 7717 &+ (trail ?? 0) &* 131 &+ 5); let many = n == 1 ? 2 : 1 + Int(r.next() * 2.99), skip = Int(r.next() * 2.99)
            let coats: [F3] = [F3(0.02, 0.22, 0.62), F3(0.85, 0.42, 0.02), F3(0.03, 0.42, 0.26), F3(0.72, 0.04, 0.24), F3(0.80, 0.68, 0.06), F3(0.30, 0.08, 0.50), F3(0.02, 0.48, 0.56), F3(0.70, 0.72, 0.75)]
            for (i, seat) in [Float(-0.64), 0, 0.64].enumerated() where many == 3 || (many == 2 ? i != skip : i == skip) {
                let coat = coats[Int(r.next() * 7.99)], hat = coats[Int(r.next() * 7.99)], big = 0.94 + 0.12 * r.next(), beat = r.next() * 6.28, turn = 0.75 * sin(time * 0.45 + beat) * abs(sin(time * 0.21 + beat * 2)), nod = 0.10 * sin(time * 0.7 + beat)
                let body: float4x4
                if let off { body = stand(spot(Self.away, off), seat: seat, big: big, beat: beat, along: off, from: c, 1 - simd_smoothstep(0, 1.6, Float(off))) }
                else if let wait { let l = Self.queue.last!.at, q = spot(Self.queue, max(l - wait * 1.25, 0)); body = stand((q.p + SIMD2(0, foot + 1), q.d), seat: seat, big: big, beat: beat, along: wait, from: c, 1 - simd_smoothstep(0, 1.6, Float(wait))) }
                else { body = c * basis(F3(big, 0, 0), F3(0, big, 0), F3(0, 0, big), F3(seat, -2.43, cabins ? -0.75 : -0.10)) }
                chairs[off == nil && wait == nil ? 4 : 14].append(Inst(m: body, color: F4(coat, 1)))
                let q = float4x4(simd_quatf(angle: turn, axis: F3(0, 1, 0)) * simd_quatf(angle: nod, axis: F3(1, 0, 0))), h = body * basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(0, 0.66, -0.10)) * q
                chairs[5].append(Inst(m: h, color: F4(hat, r.next())))
            }
        }
        let mine = chairAt(liftAt > foot + loop - .pi * Self.wheelR ? liftAt - loop : liftAt, 0.035 * sin(time * 1.3))
        let paints = [F4(0.60, 0.03, 0.03, 1), F4(0.02, 0.16, 0.50, 1), F4(0.85, 0.50, 0.02, 1), F4(0.02, 0.34, 0.20, 1)], paint = paints[(trail ?? 0) % 4]
        for n in 0..<Int((loop / gap).rounded()) {      // number 0 is yours, and each keeps its own people all the way round
            let along = first + (liftAt - first + Double(n) * gap).truncatingRemainder(dividingBy: loop), c = n == 0 ? mine : chairAt(along, 0.03 * sin(time * 1.2 + Float(n) * 2)); let near = length(c.columns.3.xyz - eye) < 22
            chairs[cabins ? 11 : near ? 12 : 0].append(Inst(m: c, color: cabins ? paint : red)); let open = barLift(along)
            if cabins {      // doors slide apart at the stations
                for (x, z) in [(Float(1), Float(1)), (1, -1), (-1, 1), (-1, -1)] { chairs[15].append(Inst(m: c * basis(F3(x, 0, 0), F3(0, 1, 0), F3(0, 0, z), F3(x * 0.05 * min(open * 6, 1), 0, z * 0.47 * open)), color: paint)) }
            } else { chairs[13].append(Inst(m: c * basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(0, -2.05, -0.40)) * float4x4(simd_quatf(angle: -1.75 * open, axis: F3(1, 0, 0))), color: red)) }
            if n != 0 && (n + 400) % 5 != 2 { seat(n, c, along) }
        }
        func at(_ x: Double, _ z: Double) -> F3 { F3(Float(x - origin.x), cable(z), Float(z - origin.y)) }
        // Towers keep off the trail where it bends under the cable.
        chairs[1] = stride(from: Self.liftTo - 24, to: foot + 14, by: -28).filter { abs(X + 2 - Snow.pathCenter($0)) > Snow.edge($0) + 0.5 }.map { Inst(m: basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), at(X + 2, $0)), color: grey) }
        let dark = F4(0.03, 0.03, 0.035, 1)
        chairs[2] = [X, X + 4].flatMap { x in stride(from: foot, to: top, by: 4).map { a in let p = at(x, a); return Inst(m: basis(F3(1, 0, 0), F3(0, 1, 0), at(x, min(a + 4, top)) - p, p), color: dark) } }
        let hub = at(X + 2, top), R = Float(Self.wheelR)
        chairs[2] += (0..<16).map { let a = Float($0) / 16 * .pi, b = Float($0 + 1) / 16 * .pi, p = hub + F3(-cos(a) * R, 0, sin(a) * R), q = hub + F3(-cos(b) * R, 0, sin(b) * R); return Inst(m: basis(normalize(cross(F3(0, 1, 0), q - p)), F3(0, 1, 0), q - p, p), color: dark) }
        let base = at(X + 2, foot), out: Float = Snow.pathCenter(foot) > X + 2 ? -1 : 1       // the bottom hut stands away from the trail
        chairs[2] += (0..<16).map { let a = Float($0) / 16 * .pi, b = Float($0 + 1) / 16 * .pi, p = base + F3(-cos(a) * R, 0, -sin(a) * R), q = base + F3(-cos(b) * R, 0, -sin(b) * R); return Inst(m: basis(normalize(cross(F3(0, 1, 0), q - p)), F3(0, 1, 0), q - p, p), color: dark) }
        chairs[3] = [Inst(m: basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), hub), color: red), Inst(m: basis(F3(out, 0, 0), F3(0, 1, 0), F3(0, 0, -1), base), color: red)]
        chairs[16] = [(X + 8.2, top + 1), (X + 2 + 6.2 * Double(out), foot - 1)].map { x, z in let px = Float(x - origin.x), pz = Float(z - origin.y); return Inst(m: basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(px, height(px, pz), pz)), color: red) }
        return mine
    }
    // MARK: getting off
    /// Seconds since you slid off the chair, until you reach the start.
    var offAt: Double?
    var way: [(p: SIMD2<Double>, at: Double)] = [], gone = 0.0, drop: Float = 0
    /// Down off the chair, round in front of the station and into the start area.
    func getOff() {
        let from = (eye, fwd), chair = liftAt, b = buddy, crowd = people
        restart(); restartedAt = gondola ? time : -10; liftAt = chair; liftSpeed = 0.9; buddy = b; people = crowd; buddyOff = (b ?? 0) % 2 == 0 ? 0 : -6; offAt = 0; gone = 0
        let X = Self.liftX, c: [SIMD2<Double>] = gondola ? [SIMD2(X + 4.5, 6.5), SIMD2(X + 11, 8.5), SIMD2(0, 10), SIMD2(0, 0)] : [SIMD2(X, Self.liftTo + 1), SIMD2(X, 9.5), SIMD2(0, 13), SIMD2(0, 0)]
        way = []; var last = c[0], sum = 0.0
        for i in 0...80 { let t = Double(i) / 80, u = 1 - t, p = c[0] * (u * u * u) + c[1] * (3 * u * u * t) + c[2] * (3 * u * t * t) + c[3] * (t * t * t); sum += simd_distance(p, last); last = p; way.append((p, sum)) }
        for i in way.indices { way[i].p.x += Snow.pathCenter(0) * way[i].at / sum }
        drop = gondola ? 0 : 0.55; seatView = gondola ? nil : from; camYaw = gondola ? 1.3 : 2.5
    }
    var seatView: (eye: F3, fwd: F3)?        // the view from the chair, which the camera pulls away from
    func slideOff(_ dt: Double) {
        let t = offAt! + dt, L = way.last!.at; offAt = t
        let v = min(2.6 + 5.4 * min(gone / (L * 0.6), 1), 8); gone += v * dt
        let i = min(way.firstIndex { $0.at >= gone } ?? way.count - 1, way.count - 1), a = way[max(i - 1, 0)], b = way[max(i, 1)], k = clamp((gone - a.at) / max(b.at - a.at, 1e-6), 0, 1), p = a.p + (b.p - a.p) * k, d = b.p - a.p
        motion.place((p.x, p.y), heading: atan2(d.x, -d.y), speed: v); drop *= exp(-6 * Float(dt))
        if gone >= L { offAt = nil; seatView = nil; motion.place((Snow.pathCenter(0), 0), heading: 0, speed: 8); runStart = motion.distance; restartedAt = time - 0.45; tracker.recenter() }
    }
    // Everyone else gets off too, and skis away on the far side of the station. Below, the next ones slide in and sit down as their chair comes round.
    var people: [Int: Double] = [:], buddyOff: Double?       // metres each chair's riders have gone since getting off
    static func lane(_ p: [SIMD2<Double>]) -> [(p: SIMD2<Double>, at: Double)] {
        var out: [(p: SIMD2<Double>, at: Double)] = [], sum = 0.0
        for i in 0..<p.count - 1 { for n in 0..<12 {
            let a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, p.count - 1)], t = Double(n) / 12
            let q0: SIMD2<Double> = b * 2 + (c - a) * t, q1: SIMD2<Double> = a * 2 - b * 5 + c * 4 - d, q2: SIMD2<Double> = (b - c) * 3 + d - a, q = (q0 + q1 * (t * t) + q2 * (t * t * t)) * 0.5
            if let l = out.last { sum += simd_distance(l.p, q) }; out.append((q, sum))
        } }
        return out
    }
    static let away = lane([SIMD2(-17, 4), SIMD2(-18.2, 8), SIMD2(-23, 10), SIMD2(-30, 6.5), SIMD2(-35, -4), SIMD2(-39, -18), SIMD2(-47, -34), SIMD2(-60, -50), SIMD2(-74, -62)])
    static let queue = lane([SIMD2(-52, -20), SIMD2(-40, -15), SIMD2(-28, -11), SIMD2(-20, -7), SIMD2(-17, -2), SIMD2(-17, 0)])       // from the bottom wheel
    func spot(_ l: [(p: SIMD2<Double>, at: Double)], _ s: Double) -> (p: SIMD2<Double>, d: SIMD2<Double>) {
        let i = min(max(l.firstIndex { $0.at >= s } ?? l.count - 1, 1), l.count - 1), a = l[i - 1], b = l[i]; return (a.p + (b.p - a.p) * clamp((s - a.at) / max(b.at - a.at, 1e-6), 0, 1), simd_normalize(b.p - a.p))
    }
    /// Someone on their feet, leaning into the bends. `seat` is where they sat, and they keep to that side.
    func stand(_ q: (p: SIMD2<Double>, d: SIMD2<Double>), seat: Float, big: Float, beat: Float, along s: Double, from c: float4x4?, _ mix_: Float) -> float4x4 {
        let wide = Double(seat) * 1.5 + 0.35 * sin(s * 0.35 + Double(beat)), side = SIMD2(q.d.y, -q.d.x), at = q.p + side * wide, x = Float(at.x - origin.x), z = Float(at.y - origin.y)
        let d = F3(Float(q.d.x), 0, Float(q.d.y)), f = normalize(F3(d.x, (height(x + d.x * 0.6, z + d.z * 0.6) - height(x - d.x * 0.6, z - d.z * 0.6)) / 1.2, d.z))
        let r = normalize(cross(F3(0, 1, 0), f)), u = simd_quatf(angle: 0.10 * Float(sin(s * 0.35 + Double(beat))), axis: f).act(cross(f, r)), R = normalize(cross(u, f))
        var p = F3(x, height(x, z), z) + u * (0.955 * big); if let c { p = mix(p, (c * F4(seat, -2.43, gondola ? -0.75 : -0.10, 1)).xyz, t: mix_) }
        return basis(R * big, u * big, f * big, p)
    }
    func movePeople(_ dt: Double) {
        let gap = gondola ? 26.0 : 13.0, first = foot - .pi * Self.wheelR
        for n in 0..<Int((loop / gap).rounded()) {
            let s = first + (liftAt - first + Double(n) * gap).truncatingRemainder(dividingBy: loop)
            if s <= Self.liftTo { people[n] = nil } else { people[n] = people[n].map { $0 + 5 * dt } ?? s - Self.liftTo }
        }
        if let b = buddyOff { buddyOff = b + 4.5 * dt }
    }
    /// The bar lifts before the top and stays up all the way to the bottom, where it comes down over the next riders.
    func barLift(_ s: Double) -> Float { let k = Float(s < foot + 14 ? 1 - clamp((s - foot - 6) / 7, 0, 1) : clamp((s - Self.liftTo + 11) / 7, 0, 1)); return k * k * (3 - 2 * k) }
    /// After you get off, the lift picks up speed again and carries on.
    func runLift(_ dt: Float) {
        guard liftShown else { if !chairs[2].isEmpty { chairs = [[Inst]](repeating: [], count: 17) }; return }
        movePeople(Double(dt)); liftSpeed += ((offAt.map { $0 < 1.8 } ?? false ? 0.9 : 6) - liftSpeed) * Double(easing(0.8, dt)); liftAt += liftSpeed * Double(dt); if liftAt > foot + loop { liftAt -= loop }
        let c = drawLift(); if let b = buddy { sitBeside(b, c, dt) }
    }
    func stepLift(_ dt: Float) {
        look(dt)
        let t = min(ride! + Double(dt), Self.rideTime); ride = t
        if t >= Self.rideTime { getOff(); return }
        origin = .zero; spray = []; parts = []; skiDown = .zero
        let k = t / Self.rideTime, z = Self.liftFrom + (Self.liftTo - Self.liftFrom) * (k < 0.8 ? k * 10 / 9 : 1 - pow((1 - k) / 0.2, 2) / 9)      // slows down for the top
        liftAt = z; liftSpeed = 3; movePeople(Double(dt)); let mine = drawLift()

        // Skis hang from the seat, tips up a little, each swinging on its own.
        func at(_ p: F3) -> F3 { (mine * F4(p, 1)).xyz }
        for s in 0..<2 {
            let side: Float = s == 0 ? 1 : -1, w = sin(time * 1.5 + Float(s) * 1.3)      // facing uphill, left is +x
            let f = normalize(F3(side * 0.05 + 0.03 * w, 0.10 + 0.05 * w, 1)), r = normalize(cross(f, F3(0, 1, 0))), u = cross(r, f)
            skiMat[s] = basis(r, u, -f, at(F3(side * 0.17, -3.02 + 0.02 * w, 1.02)))
        }
        if board {      // hangs from one boot, turned a little across the seat
            let w = sin(time * 1.3), f = normalize(F3(0.42 + 0.05 * w, 0.08 + 0.05 * w, 1)), r = normalize(cross(f, F3(0.10, 1, 0))), u = cross(r, f)
            skiMat[0] = basis(r, u, -f, at(F3(0.10, -3.02 + 0.02 * w, 0.95)))
        }
        if gondola {      // your skis ride in the rack outside the door
            for s in 0..<2 { let r = (mine * F4(0, 0, 1, 0)).xyz, u = (mine * F4(0, 1, 0, 0)).xyz; skiMat[s] = basis(r, cross(-u, r), -u, at(F3(-1.10, -2.10, s == 0 ? 0.12 : -0.08))) }
        }
        let X = Float(Self.liftX); eye = at(F3(0, -1.72, gondola ? -0.77 : -0.12)); focus = F3(X, height(X, Float(z)), Float(z))
        let g = gaze.x + 0.05 * sin(time * 0.35), p = min(max((gondola ? 0 : -0.13) + gaze.y, -1.2), 1.0), v = F3(-sin(g) * cos(p), sin(p), cos(g) * cos(p)), r = normalize(cross(v, F3(0, 1, 0)))
        fwd = v; right = r; up = cross(r, v); tanY = tan(70 * .pi / 360)
        if let b = buddy { sitBeside(b, mine, dt) }
    }

    // MARK: trails
    var trail: Int?, finished = false, trailTime = 0.0
    var finishedNow = false        // set for one step
    static let startLine = 30.0
    /// Metres down the trail, from the start.
    var along: Double { Snow.start - motion.z }
    func setTrail(_ i: Int) { setTerrain(Mountain.all[i].terrain); trail = i; placeFoot() }
    static func after(_ i: Int) -> Int { (i + 1) % Mountain.all.count }
    /// How far the last run in the training park got.
    var reached = 0.0
    /// Runs in the training park go on until the first crash.
    var training: Bool { Snow.lanes && skyCycle }
    func runTrail(_ dt: Float) {
        finishedNow = false
        if training && !finished { reached = runDistance; if motion.crash > 0.25 { finished = true; finishedNow = true } }
        guard trail != nil, !finished else { return }
        if along > Self.startLine { trailTime += Double(dt) }
        if along >= Snow.shape.length { finished = true; finishedNow = true; if motion.crash == 0 { tricks.bank() } }
    }
    /// Start and finish gates that are near enough to see.
    func gates() -> [[Inst]] {
        guard trail != nil || wing != nil else { return [[], []] }
        func at(_ s: Double, _ c: F4) -> [Inst] {
            let z = Snow.start - s; guard z < motion.z + 15, z > motion.z - 420 else { return [] }
            return [Inst(m: basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(Float(Snow.pathCenter(z) - origin.x), Float(Snow.smooth(Snow.pathCenter(z), z) + Snow.slope * (z - origin.y)), Float(z - origin.y))), color: c)]
        }
        let green = F4(0.01, 0.30, 0.13, 1), red = F4(0.55, 0.015, 0.02, 1)
        return [at(Self.startLine, green), at(Snow.shape.length, red)]
    }
    /// Trees line a cut trail closely, and stand further back on open slopes.
    func treeSide(_ side: Double, _ z: Double) -> Double { (side < 0 ? -1 : 1) * (Snow.edge(z) + (abs(side) - 13) * (1 - 0.35 * Snow.inTrail(z))) }

    var stackNews: (points: Int, time: Float)?      // the last stack banked (+) or lost (-)
    var restartedAt: Float = -10, polesAt: Float = -10
    var missedAt: Float = -10
    var rollOff: Float = 0        // 0 to 1 through a roll off the side of a rail
    var railTurn: Float = 0        // -1 or 1 with the skis across a rail
    var railMix: Float = 0        // 1 while riding a rail
    // MARK: focus
    /// Slows time while it is on. The charge drains as it is used and builds back up by itself.
    var focusing = false, charge = 1.0, focusGlow: Float = 0
    func toggleFocus() { if focusing { focusing = false } else if charge > 0.08 { focusing = true } }
    /// `dt` is real time, not slowed time.
    var onRail = false; var offRail = false      // in the air after leaving a rail
    func runFocus(_ dt: Double) {
        let on = motion.rail != nil
        if onRail && !on { focusing = false; offRail = true }; onRail = on      // focus ends with the rail
        if on || !motion.airborne { offRail = false }
        if focusing { charge -= dt / 5; if charge <= 0 { charge = 0; focusing = false } } else { charge = min(charge + dt / 40, 1) }
        focusGlow += ((focusing ? 1 : motion.rail != nil ? 0.55 : 0) - focusGlow) * easing(offRail ? 25 : 8, Float(dt)); skiDown.w = focusGlow
    }
    var polesOut: Float = 0, sink: Float = 0.078
    var poleMat: [float4x4] = []
    /// Starts the run again from the top, with nothing left over from before.
    func restart() {
        Snow.start = 0; finished = false; trailTime = 0; ride = nil; offAt = nil; seatView = nil; focusing = false; onRail = false; offRail = false; rollOff = 0; stuntRest = 0; stuntTurn = simd_quatf(angle: 0, axis: F3(0, 1, 0)); sportFell = false; ringNews = nil; railMix = 0; railTurn = 0
        tracker.releaseAll(); motion.restart(); tricks.restart(); runStart = motion.distance; skies = 0; wasted = 0; turn = nil; setMood(terrain.mood)
        spray = []; lift = [0, 0]; shown = [.zero, .zero]; blend = shown; dip = 0; dipV = 0; airPitch = 0; camYaw = 0; camRoll = 0
        treeSafe = 0; knocked = [:]; penguins.restart(); moguls.leave(); lastTrick = nil; lastMark = nil; stackNews = nil; restartedAt = time
        if sport != nil { startSport() }
    }
    /// The camera rises about half as much as the mounds, like knees soaking up part of each one.
    func calm(_ x: Float, _ z: Float) -> Float { Float(Snow.smooth(Double(x) + origin.x, Double(z) + origin.y) + Snow.moguls(Double(z) + origin.y) * (0.15 + 0.5 * Snow.mound(Double(x) + origin.x, Double(z) + origin.y))) + Float(Snow.slope) * z }
    func setSkin(_ k: Skin) { skiColors = [F4(k.left, k.pattern), F4(k.right, k.pattern)] }

    /// Where the skis are on screen, for the catch ring.
    func markPoint(_ size: CGSize) -> CGPoint {
        let d = (skiMat[0].columns.3.xyz + skiMat[1].columns.3.xyz) / 2 - eye, z = max(dot(d, fwd), 0.3), tx = tanY * Float(size.width / size.height)
        let x = CGFloat(dot(d, right) / z / tx), y = CGFloat(dot(d, up) / z / tanY)
        return CGPoint(x: min(max(size.width * (x + 1) / 2, 160), size.width - 160), y: min(max(size.height * (y + 1) / 2, size.height * 0.30), size.height * 0.62))
    }

    func height(_ x: Float, _ z: Float) -> Float {
        Float(Snow.bumps(Double(x) + origin.x, Double(z) + origin.y)) + Float(Snow.slope) * z
    }

    func step(_ input: SkiControl, dt: Float, fingerDt: Double? = nil) {
        var c = input; if finished && !motion.airborne { c.steer = 0; c.wedge = 1; c.jump = nil }       // pull up after the finish
        time += dt; moodT = min(moodT + dt / 3, 1)
        if ride != nil { stepLift(dt); return }
        if sport != nil { stepSport(c, dt, fingerDt); return }
        if offAt != nil && dt > 0 { c = SkiControl(); c.down = [true, true]; c.steer = motion.heading > 0.2 && motion.heading < 2.9 ? -0.5 : 0 }
        if skyCycle && runDistance > Double(skies + 1) * Self.skyEvery { nextSky() }
        motion.roam = skyCycle
        if board { motion.poles.out = false }      // snowboarders ride without poles
        if c.poles && !board && motion.feel == nil && skyCycle && !motion.airborne && motion.rail == nil && !finished && time - polesAt > 0.6 { motion.poles.toggle(); polesAt = time; tracker.recenter() }
        let from = SIMD2(motion.x, motion.z)
        motion.step(c, dt: Double(dt)); if offAt != nil && dt > 0 { slideOff(Double(dt)) }
        tricks.step(c, motion, dt: Double(dt), fingerDt: fingerDt)
        runTrail(dt); knockFlags(from); treeSafe = max(treeSafe - dt, 0)
        if skyCycle && offAt == nil && treeSafe == 0 && !motion.returning && motion.crash == 0 && hitsTree(from) { tricks.hitTree(motion); treeSafe = 2.5 }
        if skyCycle { meetPenguins(from.y, dt); }
        if let k = tricks.mark { lastMark = (k, time) }
        if motion.landed != nil { tracker.recenter() }
        let hurt: Float = motion.crash > 0.25 ? 1 : 0; wasted += (hurt - wasted) * easing(hurt > 0 ? 9 : 5, dt)
        if Snow.mogul > 0 && skyCycle && Snow.moguls(motion.z) == 0 { moguls.leave() } else if Snow.mogul > 0 && skyCycle { moguls.step(motion, dt: Double(dt)); if let p = moguls.points { tricks.addScore(p); turn = (moguls.streak, p, time) } }
        if let r = tricks.result { lastTrick = (r, time) }
        if let p = tricks.lost { stackNews = (-p, time) } else if let p = tricks.banked { stackNews = (p, time) }

        let o = SIMD2(floor(motion.x / Self.window), floor(motion.z / Self.window)) * Self.window
        if o != origin {
            let d = F3(Float(origin.x - o.x), Float(origin.y - o.y) * Float(Snow.slope), Float(origin.y - o.y))
            for i in spray.indices { spray[i].p += d }
            origin = o
        }
        runLift(dt)
        let x = Float(motion.x - origin.x), z = Float(motion.z - origin.y), yaw = Float(motion.heading)
        let R = F3(cos(yaw), 0, sin(yaw)), F = F3(sin(yaw), 0, -cos(yaw)), edge = Float(motion.edge), wedge = motion.airborne ? 0 : Float(c.wedge)
        focus = F3(x, height(x, z), z)
        let clear = Float(motion.clearance), onRail = motion.rail != nil, air = motion.airborne || onRail
        sink += ((onRail ? -0.004 : air ? -0.02 : board ? 0.048 : 0.078) - sink) * easing(16, dt)       // deep in the powder, or on top of steel
        // Skis rest on the ramp and hang straight over its lip. In the air, only the plain snow below counts.
        let onRamp = !air && Snow.rampAt(motion.z).s < Snow.rampLength, lifted = air && !onRail ? clear + Float(Snow.kicker(motion.x, motion.z)) : 0
        let onto = motion.rail; if motion.missed { missedAt = time }; let holding = onRail && !motion.onRamp; railMix += ((holding ? 1 : 0) - railMix) * easing(holding ? 14 : 8, dt)
        // Sideways across the rail once off its ramp. A twist of the fingers picks which way they face.
        let across: Float = onto.map { $0.local(motion.x, motion.z).t < 0 ? 0 : tricks.slide < -0.4 ? -1 : tricks.slide > 0.4 ? 1 : railTurn < -0.1 ? -1 : railTurn > 0.1 || $0.id % 2 == 0 ? 1 : -1 } ?? 0
        // Off the side of a rail the skis are still across the hill: they roll on like a log, then swing round to the front.
        let rolled = Float(motion.rolled); if motion.rolling > 0 { rollOff = rolled } else if rollOff > 0 { rollOff = 0 }
        railTurn += (across - railTurn) * easing(motion.rolling > 0 ? (rolled < 0.62 ? 0 : 9) : across == 0 ? 7 : 30, dt); let tipped = Float(motion.balance) * railMix
        aloft += ((motion.airborne && Snow.moguls(motion.z) > 0 ? 1 : 0) - aloft) * easing(16, dt); let middle = height(x, z) - Float(Snow.kicker(motion.x, motion.z))
        func under(_ x: Float, _ z: Float) -> Float {
            let X = Double(x) + origin.x, Z = Double(z) + origin.y
            if let r = onto { return Float(r.top(r.local(X, Z).t) - motion.settle - Snow.slope * origin.y) }        // flat on the steel, not following the snow below
            let h = height(x, z) - Float(Snow.kicker(X, Z)) + (air ? 0 : Float(Snow.kicker(X, Z, held: onRamp))); guard aloft > 0.01 else { return h }
            return mixf(h, middle + Float(Snow.smooth(X, Z) - Snow.smooth(motion.x, motion.z) + Snow.slope * (Z - motion.z)), aloft)      // in the air only the hill itself counts, not the mounds passing below
        }
        if motion.tookOff != nil && motion.offRamp { airPitch = Float(Snow.rampPitch(from.x, from.y)) }
        // Tips rise on the way up and drop to meet the snow on the way down.
        airPitch += ((air ? onRail ? 0 : max(min(Float(motion.climb) * 0.055, 0.30), -0.16) : 0) - airPitch) * easing(air ? 9 : 22, dt)
        if c.session != session { session = c.session; for s in 0..<2 { blend[s] = shown[s] - c.offset[s] } }

        let yawS = yaw + Float(tricks.spin) * 2 * .pi, SR = F3(cos(yawS), 0, sin(yawS)), SF = F3(sin(yawS), 0, -cos(yawS))
        let spread = Float(tricks.spread), cross_ = Float(tricks.cross), daffy = Float(tricks.daffy), press = Float(tricks.press)
        let crash = Float(motion.crash / 1.4), wreck = crash * crash        // skis thrown apart in a wipeout
        let pivot = focus + F3(0, clear + 0.45, 0), flip = simd_quatf(angle: Float(tricks.flip) * 2 * .pi, axis: SR) * simd_quatf(angle: Float(tricks.cork) * 2 * .pi, axis: normalize(SF + F3(0, -1.1, 0)))
        let logs = simd_smoothstep(0, 0.80, rollOff) * 4 * .pi, tumble = simd_quatf(angle: -logs, axis: SR), belly = focus + F3(0, clear + 0.16, 0)
        let roll = Float(tricks.roll) * 2 * .pi, shove = Float(tricks.shove) * 2 * .pi, slide = Float(tricks.slide)
        // A snowboard goes through the same steps once, in the middle, with a few moves of its own added.
        laid = Float(tricks.laid); bend += ((board && !air ? Float(clamp(c.twist, -9, 9)) * 0.016 : 0) - bend) * easing(14, dt)
        let noseUp = Float(tricks.noseGrab), tailUp = Float(tricks.tailGrab)
        let turnMore = bend * (1 - abs(slide)) + spread * 0.55 + daffy * 1.35 + laid * 0.18, edgeMore = laid * 0.80 + spread * 0.75 - cross_ * 0.60 + (noseUp - tailUp) * 0.22
        let up1 = board ? spread * 0.34 + (cross_ + noseUp + tailUp) * 0.26 + abs(laid) * 0.10 : 0, nose1 = board ? cross_ * 0.14 - spread * 0.42 + noseUp * 0.62 - tailUp * 0.62 : 0
        var faces = F3()      // which way the tops of the skis face, before they turn about themselves
        for s in 0..<(board ? 1 : 2) {
            let side: Float = board ? 0 : s == 0 ? -1 : 1, off = board ? (c.offset[0] + c.offset[1] + blend[0] + blend[1]) / 2 : c.offset[s] + blend[s]
            if board { shown[1] = c.offset[1] + blend[1]; blend[1] *= Double(exp(-9 * dt)) }
            shown[s] = c.offset[s] + blend[s]; blend[s] *= Double(exp(-9 * dt))
            // A single lifted finger raises that ski. With no fingers down both skis just glide.
            let raised: Float = !board && !air && !c.down[s] && c.down[1 - s] ? 1 : 0
            lift[s] += (raised - lift[s]) * easing(16, dt)
            let sq = 1 - railMix       // on a rail the skis come together over the middle
            let lat = side * mixf(0.17, 0.15, sq) + Float(clamp(off.x, -50, 50)) * 0.011 * sq, fore = Float(clamp(off.y, -40, 40)) * 0.012 * sq
            let y = yawS + (board ? turnMore * sq : 0) + slide * 1.30 * sq + railTurn * 1.42 + edge * 0.16 * sq - side * wedge * 0.30 * sq + side * spread * 0.50 - side * cross_ * 0.62 + side * wreck * (1.5 + Float(s) * 0.5), e = (board ? edgeMore * sq : 0) + edge * 0.72 * sq - side * wedge * 0.38 * sq + side * wreck * 0.5 + slide * 0.40 * sq
            let f0 = F3(sin(y), 0, -cos(y)), r0 = F3(cos(y), 0, sin(y))
            let apart = normalize(mix(SR, r0, t: railMix))      // one ski in front of the other when sideways
            var p = F3(x, 0, z) + apart * (lat + side * (spread * 0.16 - cross_ * 0.04 + wreck * 0.45)) + SF * (fore + side * wreck * 0.4)
            let a = p + f0 * 0.65, b = p - f0 * 0.65, l = p - r0 * 0.12, r = p + r0 * 0.12
            let ha = under(a.x, a.z), hb = under(b.x, b.z)
            p.y = max((ha + hb) / 2, air ? -.infinity : under(p.x, p.z)) - sink + lift[s] * 0.16 + lifted + abs(press) * 0.15 + (s == 1 ? cross_ * 0.09 : 0) + up1
            var f = normalize(F3(f0.x, (ha - hb) / 1.3 + lift[s] * 0.10 + airPitch + (air ? 0 : 0.015) + press * 0.24 - side * daffy * 0.85 + nose1 - dot(f0, SR) * tipped * 0.42, f0.z))
            if board && onto == nil { ride(&p, &f) }
            let g = normalize(F3(r0.x, (under(r.x, r.z) - under(l.x, l.z)) / 0.24, r0.z))
            let n = normalize(cross(g, f)), g2 = cross(f, n)
            let rr = g2 * cos(e) - n * sin(e), uu = n * cos(e) + g2 * sin(e)
            p += uu * 0.004 + n * abs(sin(e)) * 0.02
            // Skateboard tricks turn each ski about itself. One rides higher so they never pass through each other.
            let own = simd_quatf(angle: -shove, axis: uu) * simd_quatf(angle: roll, axis: f)
            p += n * (abs(sin(shove / 2)) * (s == 1 ? 0.26 : 0.02) + abs(sin(roll / 2)) * 0.05) + rr * side * abs(sin(roll / 2)) * 0.05
            p = pivot + flip.act(p - pivot); faces += flip.act(uu)
            if offAt != nil { p.y += drop }
            if logs > 0 {
                p = belly + tumble.act(p - belly) + F3(0, 0.14 * abs(sin(logs / 2)), 0); let q = tumble * flip
                skiMat[s] = basis(q.act(own.act(rr)), q.act(own.act(uu)), q.act(own.act(-f)), p); skiGPU[s] = F4(p.x, p.z, y, e); skiDown[s] = clear < 0.03 ? 1 : 0; continue
            }
            skiMat[s] = basis(flip.act(own.act(rr)), flip.act(own.act(uu)), flip.act(own.act(-f)), p)
            if board && !air { skiMat[0].columns.3.y += max(dug(skiMat[0]) - mixf(sink, 0.015, simd_smoothstep(0.05, 0.25, abs(sin(e)))), 0) }      // leaning over, it stands on its edge instead of sinking through
            skiGPU[s] = F4(p.x, p.z, y, e)
            skiDown[s] = lift[s] < 0.15 && clear < 0.03 ? 1 : 0
        }
        if logs == 0 { keepApart(up: faces, flying: motion.airborne, dt) }
        oneBoard()
        posePoles(yaw, clear, dt)
        if let p = motion.tookOff { burst(90 + Int(160 * p), 1.2 + Float(p) * 1.2, F, R) }
        if let v = motion.landed { burst(140 + Int(v * 90), 1.2 + Float(v) * 0.45, F, R); dipV -= Float(v) * 0.42 }
        if let q = motion.thump { if motion.rail == nil { burst(160 + Int(300 * q), 1.8 + Float(q) * 2.6, F, R); camRoll += Float(q) * (motion.shove > 0 ? 0.09 : -0.09) }; dipV -= Float(q) * (motion.rail == nil ? 7.0 : 2.6) }
        if motion.brushed { burst(70, 1.5, F, R); dipV -= 1.6 }
        if motion.rolling > 0 && clear < 0.1 && rolled < 0.8 { burst(5, 1.6, F, R) }
        if motion.crash > 1.3 { burst(260, 3.4, F, R) }
        scrub = max(wedge, abs(slide)); updateSpray(edge: edge, wedge: scrub, R: R, F: F, dt: dt)
        updateCamera(edge: edge, yaw: yaw, dt: dt)
    }

    /// Lifts the board's nose or tail wherever the snow rises to meet it, so the ends always ride on top.
    func ride(_ p: inout F3, _ f: inout F3) {
        func need(_ z: Float) -> Float {      // how far below where it belongs the board is, this far towards the nose
            let q = p + f * z, end = simd_smoothstep(0.42, 0.74, abs(z))
            return height(q.x, q.z) - sink + (sink + 0.02) * end - q.y - MeshBuilder.boardShape(z).y
        }
        func most(_ s: Float) -> Float { min(max([0.32, 0.45, 0.56, 0.66, 0.77].map { need($0 * s) }.max()!, 0), 0.5) }
        let nose = most(1), tail = most(-1); p.y += (nose + tail) / 2; f = normalize(f + F3(0, (nose - tail) / 1.35, 0))
        p.y += min(max([-0.77, -0.6, -0.3, 0, 0.3, 0.6, 0.77].map { need($0) }.max()!, 0), 0.5)
    }
    /// How far the deepest point of either edge of the board is under the snow.
    func dug(_ m: float4x4) -> Float {
        var deep: Float = -1
        for z in [-0.77, -0.70, -0.60, -0.45, -0.3, -0.15, 0, 0.15, 0.3, 0.45, 0.60, 0.70, 0.77] as [Float] { let b = MeshBuilder.boardShape(z); for side: Float in [-1, 1] { let q = m * F4(side * b.w, b.y, z, 1); deep = max(deep, height(q.x, q.z) - q.y) } }
        return deep
    }
    /// How far the nose of the board is above the snow, for tests.
    var noseGap: Float { let q = (skiMat[0] * F4(0, MeshBuilder.boardShape(0.77).y, -0.77, 1)).xyz; return q.y - height(q.x, q.z) }

    /// The second ski follows the board, so anything that looks at both still finds the middle.
    func oneBoard() { if board { skiMat[1] = skiMat[0]; skiGPU[1] = skiGPU[0]; skiDown[0] *= 2; skiDown[1] = 0 } }

    /// Poles stand either side of the skis and follow the fingers. They rise out of the snow when taken out.
    func posePoles(_ yaw: Float, _ clear: Float, _ dt: Float) {
        let p = motion.poles; polesOut += ((p.out ? 1 : 0) - polesOut) * easing(p.out ? 9 : 12, dt); poleMat = []
        guard polesOut > 0.02 else { return }
        let R = F3(cos(yaw), 0, sin(yaw)), F = F3(sin(yaw), 0, -cos(yaw)), len: Float = 1.2
        for s in 0..<2 {
            let side: Float = s == 0 ? -1 : 1, y = Float(p.reach[s]), up: Float = p.planted[s] && !motion.airborne ? 0 : 0.16
            var tip = focus + R * side * 0.52 + F * (0.05 + 0.55 * y); tip.y = height(tip.x, tip.z) - 0.08 + up + clear - (1 - polesOut) * 1.3
            // Leaning forwards at the end of a push, so the tip trails behind the hand.
            let lean = 0.18 - 0.42 * y, d = normalize(F * lean + F3(0, 1, 0) - R * side * 0.06), x = normalize(cross(d, F)), z = cross(x, d)
            poleMat.append(basis(x, d * (len / 1.2), z, tip))
        }
    }
    /// Rails close enough to see, one list for each kind.
    func rails() -> [[Inst]] {
        var out = [[Inst]](repeating: [], count: Rail.Kind.allCases.count * 2 + 1)
        guard skyCycle else { return out }
        for r in Snow.rails(near: motion.z) {
            let b = Float(r.bearing), drop = Float((r.to - r.from) / r.kind.length), o = F3(Float(r.x - origin.x), Float(r.from - Snow.slope * origin.y), Float(r.z - origin.y))
            out[r.kind.rawValue * 2 + (r.small ? 1 : 0)].append(Inst(m: basis(F3(cos(b), 0, sin(b)), F3(0, 1, 0), F3(-sin(b), -drop, cos(b)), o), color: r.small ? F4(0.78, 0.025, 0.035, 1) : F4(0.02, 0.17, 0.80, 1)))
            let top = Float(r.from + r.kind.height(0) - 0.02 - Snow.slope * origin.y), foot = Float(r.foot - 0.02 - Snow.slope * origin.y)      // the snow ramp, tilted to join the two
            out[out.count - 1].append(Inst(m: basis(F3(cos(b), 0, sin(b)), F3(0, 1, 0), F3(-sin(b), (foot - top) / Float(Rail.wedge), cos(b)), F3(o.x, top, o.z)), color: F4(1, 1, 1, 1)))
        }
        return out
    }

    /// Snow thrown out from under both skis at take-off and landing.
    func burst(_ n: Int, _ power: Float, _ F: F3, _ R: F3) {
        for i in 0..<n * 2 / 5 where spray.count < 1200 {
            let g = rng.next() * 6.283, k = rng.next()
            var p = (skiMat[i % 2] * F4((rng.next() - 0.5) * (board ? 0.30 : 0.12), 0, -0.8 + rng.next() * 1.6, 1)).xyz; p.y = height(p.x, p.z) + 0.02
            let v = F * Float(motion.speed) * (0.35 + 0.35 * rng.next()) + (R * cos(g) + F * sin(g)) * power * (0.4 + 0.9 * k)
            spray.append(P(p: p, v: v + F3(0, power * (0.3 + 0.8 * rng.next()) - Float(motion.speed) * 0.14, 0), age: 0, life: 0.45 + 0.8 * rng.next(), size: 0.010 + 0.040 * k * k))
        }
    }

    func updateSpray(edge: Float, wedge: Float, R: F3, F: F3, dt: Float) {
        let v = Float(motion.speed)
        for s in 0..<2 where skiDown[s] > 0 {
            let power = min(abs(edge) * 1.1 + wedge * 0.9 + 0.30, 1.4) * min(v / 12, 1.8)
            emit += power * (board ? 700 : 350) * dt
            while emit > 1 {
                emit -= 1; guard spray.count < 1200 else { continue }
                let m = skiMat[s], along = -0.75 + rng.next() * 1.35
                let straight = abs(edge) < 0.2 && wedge < 0.2      // running straight, powder parts to both sides
                let out: Float = straight ? (rng.next() < 0.5 ? -1 : 1) : wedge > abs(edge) ? (board ? (rng.next() < 0.5 ? -1 : 1) : s == 0 ? -1 : 1) : (edge > 0 ? -1 : 1)
                let p = (m * F4(-out * (board ? 0.12 : 0.04), 0.0, along, 1)).xyz
                let j = F3(rng.next() - 0.5, rng.next() - 0.5, rng.next() - 0.5), k = rng.next()
                let vel = F * v * (0.25 + 0.4 * k) + R * out * (0.6 + 2.6 * power * rng.next()) + F3(0, 0.2 + 1.5 * power * k * rng.next() - v * 0.14, 0) + j * 1.0
                spray.append(P(p: p, v: vel, age: 0, life: 0.35 + 0.6 * rng.next(), size: 0.010 + 0.034 * k * k * min(power, 1)))
            }
        }
        parts.removeAll(keepingCapacity: true)
        var i = 0
        while i < spray.count {
            var q = spray[i]; q.age += dt
            q.v.y -= 6.5 * dt; q.v *= exp(-1.8 * dt); q.p += q.v * dt
            if q.age > q.life { spray.swapAt(i, spray.count - 1); spray.removeLast(); continue }
            let g = height(q.p.x, q.p.z); if q.p.y < g { q.p.y = g; q.v *= 0.6 }
            spray[i] = q; i += 1
            let t = q.age / q.life
            parts.append(Part(p: F4(q.p, q.size * (1 + 3.0 * t)), c: F4((1 - t) * min(q.age * 30, 1) * (q.size > 0.03 ? 0.30 : 0.6), 0, 0, 0)))
        }
    }

    /// Slides the camera out sideways when it would sit inside a tree's branches.
    func clearOfTrees(_ eye: F3) -> F3 {
        var e = eye; let z = Double(e.z) + origin.y
        guard skyCycle, abs(Double(e.x) + origin.x - Snow.pathCenter(z)) > Snow.edge(z) - 2 else { return e }
        for _ in 0..<2 {
            for t in (Int(floor(z / 5)) - 1...Int(floor(z / 5)) + 1).flatMap(row) where t.kind != 2 && trees - t.rank > 0.05 {
                let c = SIMD2(Float(Snow.pathCenter(t.z) + treeSide(t.side, t.z) - origin.x), Float(t.z - origin.y)), size = length(t.m.columns.0)
                let d = SIMD2(e.x, e.z) - c, l = max(length(d), 0.01), r = 2.3 * size * max(1 - (e.y - height(c.x, c.y)) / (8 * size), 0)
                if l < r { e.x += d.x / l * (r - l); e.z += d.y / l * (r - l) }
            }
        }
        return e
    }
    func updateCamera(edge: Float, yaw: Float, dt: Float) {
        if motion.crash == 0 { camYaw += (yaw * 0.80 - camYaw) * easing(treeSafe > 0 ? 2 : 5, dt) }      // hold the view during a crash
        camRoll += (edge * 0.10 - camRoll) * easing(6, dt)
        view += ((firstPerson ? 1 : 0) - view) * easing(7, dt)
        let speed = Float(motion.speed) / 25, clear = Float(motion.clearance + Snow.kicker(motion.x, motion.z))     // above the plain snow, so the lip causes no jolt
        // Knees soaking up the landing: a damped spring.
        dipV += (-dip * 130 - dipV * 15) * dt; dip = max(dip + dipV * dt, -0.45)
        let F = F3(sin(camYaw), 0, -cos(camYaw)), focus = F3(focus.x, calm(focus.x, focus.z), focus.z)
        var e3 = focus - F * (2.75 + speed * 0.5 - min(clear, 1) * 0.35) + F3(0, 1.62 + clear * 0.70 + dip * 0.6, 0)
        // Steeper than an easy slope: higher behind, so the snow there does not hide the hill. The view itself stays level, which is what makes the hill look steep.
        let steep = max(Float(Snow.slope) - 0.30, 0); e3.y += steep * 1.9
        e3 = clearOfTrees(e3); e3.y = max(e3.y, height(e3.x, e3.z) + 0.6 + 0.45 * Float(Snow.moguls(motion.z)))      // clear over the top of a mound
        // Closer and to one side on a rail, to see the skis on the steel.
        let S = F3(cos(camYaw), 0, sin(camYaw)); e3 += (F * 0.75 + S * 0.62 + F3(0, -0.32, 0)) * railMix
        let l3 = focus + F * (3.4 - 1.2 * railMix) + F3(0, -0.02 + clear * 0.78 + dip * 0.4, 0)
        var e1 = focus - F * 0.35 + F3(edge * 0.12 * cos(yaw), 1.42 + clear + dip, 0)
        var l1 = e1 + F * 3 + F3(0, -1.60 - steep * 0.8, 0)
        // In first person the view goes around with the skis.
        let turn = simd_quatf(angle: Float(tricks.flip) * 2 * .pi, axis: F3(cos(camYaw), 0, sin(camYaw))) * simd_quatf(angle: -Float(tricks.spin) * 2 * .pi, axis: F3(0, 1, 0))
        let pivot = focus + F3(0, clear + 0.45, 0)
        e1 = pivot + turn.act(e1 - pivot); l1 = pivot + turn.act(l1 - pivot)
        let low = height(e1.x, e1.z) + 0.3 - e1.y; if low > 0 { e1.y += low; l1.y += low }
        let sky = view > 0.5 ? turn.act(F3(0, 1, 0)) : F3(0, 1, 0)
        eye = mix(e3, e1, t: view)
        var look = mix(l3, l1, t: view)
        // The start screen: a slow drift around the skis, kept clear of the options on the left.
        menuMix += ((menuPage == nil ? 0 : 1) - menuMix) * easing(3.5, dt)
        if menuMix > 0.001 {
            let a = camYaw + 0.55 + 0.35 * sin(time * 0.12), B = F3(sin(a), 0, -cos(a)), S = F3(cos(a), 0, sin(a))
            var e = focus - B * 2.7 + F3(0, 1.05 + 0.15 * sin(time * 0.17), 0); e.y = max(e.y, height(e.x, e.z) + 0.55)
            let t = menuMix * menuMix * (3 - 2 * menuMix)
            eye = mix(eye, e, t: t); look = mix(look, focus - S * 0.62 + F3(0, menuPage == true ? -0.42 : 0.22, 0), t: t)
        }
        fwd = normalize(look - eye)
        if let v = seatView, let t = offAt {      // out of the seat and in behind the skis
            let k = simd_smoothstep(0.15, 1.7, Float(t)), shift = F3(0, 0, 0.9 * Float(t) * (1 - k)), seat = v.eye - F3(Float(origin.x), Float(Snow.slope * origin.y), Float(origin.y)); eye = mix(seat + shift, eye, t: k); fwd = normalize(mix(v.fwd, normalize(focus + F3(0, 0.5, 0) - eye), t: simd_smoothstep(0, 0.45, Float(t)) * 0.75) * (1 - k) + fwd * k)
        }
        let r = normalize(cross(fwd, sky)), u = cross(r, fwd)
        right = r * cos(camRoll) - u * sin(camRoll); up = cross(right, fwd)
        tanY = tan((mixf(50, 68, view) + min(speed * 1.6, 1.3) * 10 - focusGlow * 7) * .pi / 360)
    }

    /// Trees and trail flags near the camera, generated from their row number so they never change.
    func scenery() -> [[Inst]] {
        var out: [[Inst]] = [[], [], []]
        let sight = jumper != nil ? 620.0 : wing != nil ? 440 : ride == nil ? 280 : 250, first = Int(floor((motion.z - sight) / 5)), last = Int(ceil((motion.z + (ride == nil ? 22 : 170)) / 5))
        rows = rows.filter { $0.key >= first && $0.key <= last }
        for k in first...last {
            let away = motion.z - Double(k) * 5      // long views thin out with distance
            for t in row(k) where (t.kind != 2 || Self.flagged(k)) && (away < 260 || t.kind == 2 && k % 4 == 0 || t.kind != 2 && t.rank < 0.42) {
                if let j = Snow.jump, t.kind == 2 ? -t.z < j.lip + 12 : -t.z > j.sizeAt + j.k * 0.15 && abs(t.side) < 34 { continue }
                let grow = t.kind == 2 ? 1 : min(max((trees - t.rank) * 12, 0), 1); if grow <= 0 { continue }     // trees rise and sink as hills change
                var m = t.m; let x = Float(Snow.pathCenter(t.z) + (t.kind == 2 ? t.side * (Snow.edge(t.z) - 0.8) : treeSide(t.side, t.z)) - origin.x), z = Float(t.z - origin.y)
                if t.kind != 2 && (underLift(Double(x) + origin.x, t.z) || onLane(Double(x) + origin.x, t.z)) { continue }      // the lift has its own clearing
                m.columns.0 *= grow; m.columns.1 *= grow; m.columns.2 *= grow
                if t.kind == 2 { m = bend(k * 2 + (t.side > 0 ? 1 : 0)) * m }
                m.columns.3 = F4(x, height(x, z) - 0.1, z, 1)
                out[t.kind].append(Inst(m: m, color: t.kind == 2 ? F4((Snow.shape.isOpen ? k % 8 == 0 : k % 4 == 0) ? flag.a : flag.b, flag.style) : F4(1, 1, 1, 1)))
            }
        }
        if Snow.ramp > 0 {      // orange flags either side of each lip
            for n in -1...3 {
                let k = Snow.rampAt(motion.z).k + Double(n); if k < 0 { continue }
                let z = Snow.lip(k); if Snow.rampAt(z + 1).k != k { continue }
                for (l, side) in Snow.flagList {
                    let px = Float(Snow.pathCenter(z) + Snow.rampSide(k) + Double(l) * Snow.laneGap + side * 3.7 - origin.x), pz = Float(z - origin.y)
                    var m = bend(Self.rampFlag(k, side, l)) * basis(F3(Float(side), 0, 0), F3(0, 1, 0), F3(0, 0, Float(side)), .zero)
                    m.columns.3 = F4(px, height(px, pz) - 0.1, pz, 1)
                    out[2].append(Inst(m: m, color: l == 0 ? F4(1, 0.36, 0.02, 0) : l < 0 ? F4(0.02, 0.50, 0.16, 0) : F4(0.75, 0.02, 0.04, 0)))       // green for small, orange, red for big
                }
            }
        }
        return out
    }
    // MARK: bendy flags
    var knocked: [Int: (at: Float, yaw: Float)] = [:]
    var flagHit = false, flagHits = 0      // flagHit is set for one step
    static func rampFlag(_ k: Double, _ side: Double, _ lane: Int) -> Int { 1_000_000_000 + (Int(k) * 3 + lane + 1) * 2 + (side > 0 ? 1 : 0) }
    /// How far any flag is bent over right now, in radians.
    var flagBend: Double { knocked.values.map { abs(BendyPole.angle(Double(time - $0.at))) }.max() ?? 0 }
    /// Leans a flag over in the direction it was hit, down to the slope.
    func bend(_ id: Int) -> float4x4 {
        guard let q = knocked[id] else { return matrix_identity_float4x4 }
        let a = Float(BendyPole.angle(Double(time - q.at))) * (1 + atan(Float(Snow.slope)) * cos(q.yaw) / Float(BendyPole.flat))
        return float4x4(simd_quatf(angle: -a, axis: F3(cos(q.yaw), 0, sin(q.yaw))))
    }
    func knockFlags(_ from: SIMD2<Double>) {
        flagHit = false; knocked = knocked.filter { Double(time - $0.value.at) < BendyPole.rest }
        guard motion.speed > 1, motion.clearance < 1.3 else { return }
        let to = SIMD2(motion.x, motion.z), d = to - from
        func test(_ x: Double, _ z: Double, _ id: Int) {
            let c = SIMD2(x, z), u = clamp(simd_dot(c - from, d) / max(simd_length_squared(d), 1e-9), 0, 1)
            guard simd_distance(from + d * u, c) < 0.5, knocked[id].map({ time - $0.at > 0.5 }) ?? true else { return }
            knocked[id] = (time, Float(motion.heading)); flagHit = true; flagHits += 1
        }
        let k = Int((motion.z / 10).rounded()) * 2, z = Double(k) * 5
        for side in [-1.0, 1.0] where Self.flagged(k) { test(Snow.pathCenter(z) + side * (Snow.edge(z) - 0.8), z, k * 2 + (side > 0 ? 1 : 0)) }
        let r = Snow.rampAt(motion.z), lip = Snow.lip(r.k)
        if Snow.ramp > 0 && r.k >= 0 { for (l, side) in Snow.flagList { test(Snow.pathCenter(lip) + Snow.rampSide(r.k) + Double(l) * Snow.laneGap + side * 3.7, lip, Self.rampFlag(r.k, side, l)) } }
    }
    func row(_ k: Int) -> [Prop] { if let r = rows[k] { return r }; let r = makeRow(k); rows[k] = r; return r }
    var treeSafe: Float = 0         // seconds before a tree can stop the skis again, so one crash never becomes several
    /// The lift has its own clearing among the trees.
    func underLift(_ x: Double, _ z: Double) -> Bool { (ride != nil || liftShown) && z > foot - 7 && abs(x - Self.liftX - 2) < 6 }
    /// Keeps trees out of the way of people skiing off, as far as you can see them.
    func onLane(_ x: Double, _ z: Double) -> Bool { (ride != nil || liftShown) && z > -42 && z < 16 && x < -18 && Self.away.contains { abs($0.p.y - z) < 2.6 && abs($0.p.x - x) < 2.8 } }
    /// Did the last step go through a tree? Trees narrow with height, so a big enough jump clears them.
    var overWay: Int?             // how the skis are moving apart: sideways, the second one up, or the second one down
    var telemark: Float = 0       // one ski ahead of the other, landing a ski jump
    var overMix: Float = 0        // 1 when the skis move apart upwards, 0 when sideways
    static var apart = true       // off only to compare
    let penguins = Penguins()
    /// One mound slows you down. Four in a row, with no weaving in between, knock you over. Stretches between the jumps are met at full speed, so they allow six.
    func meetPenguins(_ from: Double, _ dt: Float) {
        guard Snow.lanes, !finished else { return }
        penguins.step(motion, from: from, dt: Double(dt), safe: treeSafe > 0 || motion.crash > 0)
        guard let n = penguins.news else { return }
        if n == .hit { tricks.hitPenguins(motion); treeSafe = 2.5; return }
        let p = n == .over ? 500 : 150; tricks.addScore(p); lastTrick = (TrickResult.bonus(n == .over ? "Over the penguins!" : "Close call!", p), time)
    }
    /// Bodies, then flippers, then feet.
    func drawPenguins() -> [[Inst]] {
        var out: [[Inst]] = [[], [], []]; guard Snow.lanes, skyCycle else { return out }
        func turn(_ a: Float, _ x: Float, _ y: Float, _ z: Float) -> float4x4 { float4x4(simd_quatf(angle: a, axis: F3(x, y, z))) }
        func move(_ x: Float, _ y: Float, _ z: Float) -> float4x4 { basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(x, y, z)) }
        for q in penguins.near(motion.z + 12, 260) {
            let x = Float(q.x - origin.x), z = Float(q.z - origin.y), a = Float(q.facing), d = F3(cos(a), 0, sin(a)), up = F3(0, 1, 0), big = Float(q.size), s = Float(q.stride), g = Float(q.gait) * .pi, belly = Float(q.slide * q.slide * (3 - 2 * q.slide))
            let f = normalize(F3(d.x, height(x + d.x * 0.3, z + d.z * 0.3) - height(x - d.x * 0.3, z - d.z * 0.3) + 0, d.z) * F3(1, 1 / 0.6, 1)), R = normalize(cross(up, f)), u = cross(f, R), w = F4(1, 1, 1, 1)
            let ground = basis(R * big, u * big, f * big, F3(x, height(x, z) - 0.02, z)), rock = 0.17 * s * sin(g) * (1 - belly)      // tips from foot to foot
            let body = ground * move(0, 0.22 * belly + 0.025 * s * abs(sin(g)) * (1 - belly), -0.45 * belly) * turn(rock, 0, 0, 1) * turn(1.45 * belly + 0.05, 1, 0, 0) * turn(0.10 * s * cos(g) * (1 - belly), 0, 1, 0)
            out[0].append(Inst(m: body, color: w))
            for side: Float in [-1, 1] {
                let flap = 0.28 + 0.16 * s * sin(g * 2 + side) + 0.75 * belly
                out[1].append(Inst(m: body * move(side * 0.185, 0.78, -0.01) * turn(side * flap, 0, 0, 1) * basis(F3(side, 0, 0), up, F3(0, 0, 1), .zero), color: w))
                let step = sin(g + (side > 0 ? 0 : .pi)), foot = belly > 0.3 ? body * move(side * 0.09, 0.02, -0.06) * turn(1.3, 1, 0, 0) : ground * move(side * 0.10, 0.02 + 0.07 * s * max(-step, 0), 0.05 + 0.09 * s * cos(g + (side > 0 ? 0 : .pi)))
                out[2].append(Inst(m: foot, color: w))
            }
        }
        return out
    }
    func hitsTree(_ from: SIMD2<Double>) -> Bool {
        guard abs(motion.x - Snow.pathCenter(motion.z)) > Snow.edge(motion.z) else { return false }
        let to = SIMD2(motion.x, motion.z), d = to - from, k = Int(floor(motion.z / 5))
        for t in (k - 1...k + 1).flatMap(row) where t.kind != 2 && trees - t.rank > 0.05 {
            let c = SIMD2(Snow.pathCenter(t.z) + treeSide(t.side, t.z), t.z), size = Double(length(t.m.columns.0)); if underLift(c.x, c.y) || onLane(c.x, c.y) { continue }; let radius = 0.95 * size * (1 - motion.clearance / (7.5 * size))
            let u = clamp(simd_dot(c - from, d) / max(simd_length_squared(d), 1e-9), 0, 1)
            if radius > 0, simd_distance(from + d * u, c) < radius { return true }
        }
        return false
    }
    /// Trail flags every 20 m on open slopes and every 10 m along a cut trail.
    static func flagged(_ k: Int) -> Bool { k % 4 == 0 || !Snow.shape.isOpen }
    func makeRow(_ k: Int) -> [Prop] {
        var r = RNG(k &* 7919 &+ 13), a: [Prop] = []
        for side in [-1.0, 1.0] {
            for i in 0..<7 {
                let z = (Double(k) + Double(r.next())) * 5
                let spread = 15.5 + pow(Double(r.next()), 1.3) * (i < 3 ? 14 : 75)
                let s = 0.55 + 0.85 * r.next(), g = r.next() * 6.28, tilt = (r.next() - 0.5) * 0.08, rank = r.next()
                let y = normalize(F3(tilt, 1, tilt * 0.5)), xx = normalize(cross(y, F3(sin(g), 0, cos(g)))), zz = cross(xx, y)
                a.append((r.next() < 0.5 ? 0 : 1, side * spread, z, basis(xx * s, y * s * (0.9 + 0.35 * r.next()), zz * s, .zero), rank))
            }
            if k % 2 == 0 { a.append((2, side, Double(k) * 5, basis(F3(Float(side), 0, 0), F3(0, 1, 0), F3(0, 0, Float(side)), .zero), 0)) }
        }
        return a
    }
}
