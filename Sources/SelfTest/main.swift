import Foundation
import SkiInput

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok    \(what)" : "  FAIL  \(what)"); if !ok { failures += 1 } }

final class Rig {
    let t = SkiTracker(); var now = 0.0
    func set(_ f: [(Int, Double, Double)], frames: Int = 60) {
        t.update(f.map { Finger(id: $0.0, pos: .init($0.1, $0.2)) })
        for _ in 0..<frames { now += 1 / 60.0; t.advance(to: now) }
    }
    var c: SkiControl { t.control }
}

print("Finger assignment!")
do {
    let r = Rig(); r.set([(9, 80, 37), (3, 45, 37)])
    check(r.t.ids[0] == 3 && r.t.ids[1] == 9, "leftmost finger is the left ski whatever the touch order")
    check(abs(r.c.steer) < 0.001 && r.c.wedge == 0, "landing spot is neutral")
}
do {
    let r = Rig(); r.set([(1, 70, 37)]); r.set([(1, 70, 37), (2, 95, 37)])
    check(r.t.ids[0] == 1 && r.t.ids[1] == 2, "first finger on the wrong half is corrected when the second lands")
}
do {
    let r = Rig(); r.set([(1, 45, 37), (2, 75, 37)])
    r.set([(2, 75, 37)])
    check(!r.c.down[0] && r.t.ids[1] == 2, "lifting left leaves the right ski alone")
    r.set([(2, 75, 37), (7, 48, 30)])
    check(r.t.ids[0] == 7 && r.t.ids[1] == 2, "a returning finger gets its own ski back")
    r.set([(2, 20, 37), (7, 60, 30)])
    check(r.t.ids[0] == 7 && r.t.ids[1] == 2, "skis never swap mid-run, even if fingers cross")
}
do {
    let r = Rig(); r.set([(1, 45, 37), (2, 75, 37)]); r.set([(1, 45, 37), (2, 75, 37), (5, 100, 5)])
    check(r.t.ids[0] == 1 && r.t.ids[1] == 2 && r.t.extraFingers == 1, "a third finger or palm is ignored")
    r.set([(1, 45, 37), (5, 100, 5)], frames: 1)
    check(r.t.ids[0] == 1, "left ski survives right finger lifting with a palm down")
}

print("Controls")
do {
    let r = Rig(); r.set([(1, 45, 37), (2, 75, 37)])
    r.set([(1, 17, 37), (2, 47, 37)]); check(r.c.steer < -0.98 && r.c.wedge < 0.02, "both left: full left, no brake")
    r.set([(1, 73, 37), (2, 103, 37)]); check(r.c.steer > 0.98 && r.c.wedge < 0.02, "both right: full right, no brake")
    r.set([(1, 32, 37), (2, 88, 37)]); check(r.c.wedge > 0.98 && abs(r.c.steer) < 0.02, "spread: snowplow, no steering")
    r.set([(1, 45, 51), (2, 75, 23)]); check(r.c.stagger > 0.98 && abs(r.c.steer) < 0.02, "left ahead: stagger only")
    r.set([(1, 45, 37), (2, 75, 37)]); r.set([(1, 53, 37), (2, 83, 37)], frames: 240); check(r.c.steer > 0.22, "a held turn of 8 mm stays a turn")
}

print("No turning by itself")
do {
    // Fingers that roll 3 mm to one side as they settle, then rest there with a little tremble.
    let r = Rig(); var most = 0.0
    for i in 0..<240 { let q = 3 * min(Double(i) / 18, 1), n = 0.12 * sin(Double(i) * 1.7); r.set([(1, 45 - q + n, 37), (2, 75 - q - n, 37)], frames: 1); if i > 40 { most = max(most, abs(r.c.steer)) } }
    check(most < 0.03 && abs(r.c.steer) < 0.003, String(format: "fingers that roll as they land do not turn the skis (most %.3f)", most))
    for i in 0..<120 { let q = 3 + 2.5 * min(Double(i) / 10, 1); r.set([(1, 45 - q, 37), (2, 75 - q, 37)], frames: 1) }
    r.set([(1, 39.5, 37), (2, 69.5, 37)], frames: 240); check(abs(r.c.steer) < 0.01, "a resting hand that slips a little becomes straight again")
    let q = Rig(); q.set([(1, 45, 37), (2, 75, 37)]); for i in 0..<180 { let x = Double(i) * 0.05; q.set([(1, 45 + x, 37), (2, 75 + x, 37)], frames: 1) }
    check(q.c.steer > 0.25, String(format: "a slow turn on purpose is not mistaken for a resting hand (%.2f)", q.c.steer))
}
do {
    // Hands off, or held still: the skis follow a winding trail without leaving it, and favour neither side.
    let old = Snow.shape; Snow.shape = TrailShape(amp1: 18, len1: 85, amp2: 5, len2: 42, width: 7.5, length: 1300, phase: 1.1); Snow.start = 0; Snow.bump = 0; let m = SkiMotion(); m.restart()
    var far = 0.0, sum = 0.0, n = 0.0; for _ in 0..<3600 where -m.z < 1100 { m.step(SkiControl(), dt: 1 / 60); let o = m.x - Snow.pathCenter(m.z); far = max(far, abs(o)); sum += o; n += 1 }
    check(far < 7.5 && abs(sum / n) < 1.5, String(format: "with still fingers the skis follow the trail: %.1f m at most from the middle, %.2f m on average", far, sum / n)); Snow.shape = old; Snow.bump = 1
}

print("Ski jumping")
do {
    let h = JumpHill(k: 125, size: 140), v = h.runIn(0.0010); Snow.jump = h; Snow.slope = 0; Snow.bump = 1; Snow.shape = TrailShape(amp1: 0, len1: 90, amp2: 0, len2: 40, width: 11, length: h.length, phase: 0)
    check(h.pieces.count == 8, "the hill has the eight pieces the shader expects")
    var gap = 0.0; for i in 1..<Int(h.length * 10) { gap = max(gap, abs(h.drop(Double(i) / 10) - h.drop(Double(i - 1) / 10))) }; check(gap < 0.6, "the hill has no holes in it")
    check(abs(Snow.bumps(0, -h.kAt) + h.drop(h.kAt)) < 0.001 && abs(h.metres(h.kAt) - 125) < 0.01, "the K line is painted 125 m from the lip")
    let ok = h.fly(speed: v, kick: 0.8, wobble: 0.28), best = h.fly(speed: v + 0.8, kick: 1, wobble: 0.05), poor = h.fly(speed: v - 0.5, kick: 0.7, wobble: 0.6)
    check(abs(ok - 125 * JumpHill.carry) < 1 && best > ok + 3 && best < 185 && poor > 125 && poor < ok, String(format: "a poor jump goes %.0f m, a good one %.0f m, a superb one %.0f m", poor, ok, best))
    check(JumpRun.timing(0.07, power: 1) > 0.99 && JumpRun.timing(0.9, power: 1) < 0.05 && JumpRun.timing(-0.4, power: 1) < 0.05, "timing: best at the lip, nothing for far too early or late")
    func leap(_ at: Double) -> Double { let j = JumpRun(h), m = SkiMotion(); m.flier = j; m.restart(); j.go(); var t = 0.0, c = SkiControl(), done = false
        while j.phase != .done && t < 60 { c.jump = !done && j.toLip < at ? 0.5 : nil; if c.jump != nil { done = true }; m.step(c, dt: 1 / 120); t += 1 / 120 }; return j.result!.fell ? 0 : j.result!.metres }
    let gold = leap(0.09), green = leap(0.3), soon = leap(1.0); check(gold > green + 6 && gold > soon + 6 && green > 125 && soon > 125, String(format: "the golden spot goes furthest: %.0f m against %.0f m in the green and %.0f m far too early", gold, green, soon))
    let j = JumpRun(h), m = SkiMotion(); m.flier = j; m.restart(); j.go(); var t = 0.0; while j.phase != .done && t < 60 { m.step(SkiControl(), dt: 1 / 60); t += 1 / 60 }
    check(j.result?.fell == false && m.x.isFinite && m.speed == 0, "with no hands at all the jumper still gets down")
    Snow.jump = nil
}

print("Speed flying")
do {
    Snow.slope = 0.5; Snow.steps = 0; Snow.bump = 0; Snow.shape = TrailShape(amp1: 0, len1: 90, amp2: 0, len2: 40, width: 30, length: 5000, phase: 0)
    func fly(_ pull: Double, _ secs: Double) -> (SkiMotion, WingRun) {
        let m = SkiMotion(), w = WingRun(RingLine(length: 5000, width: 30, seed: 1)); m.flier = w; m.restart(); var c = SkiControl(); c.down = [true, true]; c.offset = [SIMD2(0, -pull * 16), SIMD2(0, -pull * 16)]
        for _ in 0..<Int(secs * 60) { m.step(c, dt: 1 / 60) }; return (m, w)
    }
    let rest = fly(0, 12).0, dive = fly(-1, 12).0, slow = fly(1, 12).0
    check(rest.airborne && rest.clearance > 5, String(format: "left alone it lifts off and glides: %.0f m up", rest.clearance))
    check(dive.clearance < 1 && dive.speed > rest.speed, String(format: "pushing forward keeps the skis on the snow and is faster: %.0f against %.0f m/s", dive.speed, rest.speed))
    check(slow.speed < rest.speed && slow.speed > 6, String(format: "pulling back slows it to %.0f m/s without stalling", slow.speed))
    func lone(_ secs: Double, _ f: (Double, inout SkiControl) -> Void) -> (SkiMotion, WingRun) {
        let m = SkiMotion(), w = WingRun(RingLine(length: 5000, width: 30, seed: 1)); m.flier = w; m.restart(); var c = SkiControl(); c.down = [true, true]
        for i in 0..<Int(secs * 60) { c.jump = nil; f(Double(i) / 60, &c); m.step(c, dt: 1 / 60) }; return (m, w)
    }
    let climb = lone(2.5) { _, c in c.offset = [SIMD2(0, -10), SIMD2(0, -10)] }.0, none = lone(2.5) { _, _ in }.0
    check(climb.clearance > none.clearance + 3 && climb.clearance > 6, String(format: "a 10 mm pull climbs quickly: %.0f m up after 2.5 s, against %.0f m", climb.clearance, none.clearance))
    let turned = lone(3) { t, c in c.steer = t > 2 ? 0.4 : 0 }.0
    check(turned.heading > 0.45, String(format: "a small slide turns %.0f degrees in a second", turned.heading * 57.3))
    var tops = 0.0; let hop = lone(1.2) { t, c in if t == 0 { c.jump = 0.5 } }.0; tops = hop.clearance
    let twice = lone(3.2) { t, c in if t == 0 || abs(t - 2) < 0.001 { c.jump = 0.5 } }, once = lone(3.2) { t, c in if t == 0 { c.jump = 0.5 } }.0
    check(tops > 5 && twice.0.clearance > once.clearance + 5, String(format: "a throw jumps from the snow (%.0f m) and again in mid-air (%.0f m against %.0f m)", tops, twice.0.clearance, once.clearance))
    Snow.slope = 0.38; Snow.bump = 1; Snow.shape = .open
}

print("Smoothing")
do {
    let r = Rig(); r.set([(1, 45, 37), (2, 75, 37)])
    var frames = 0
    r.t.update([Finger(id: 1, pos: .init(65, 37)), Finger(id: 2, pos: .init(95, 37))])
    while r.c.steer < 0.9 * 20 / 28 && frames < 60 { r.now += 1 / 60.0; r.t.advance(to: r.now); frames += 1 }
    check(frames <= 3, "fast 20 mm flick reaches 90% in \(frames) frames (limit 3)")
    var lo = 1e9, hi = -1e9
    r.set([(1, 45, 37), (2, 75, 37)])
    for i in 0..<120 {
        let n = i % 2 == 0 ? 0.1 : -0.1
        r.set([(1, 45 + n, 37), (2, 75 + n, 37)], frames: 1)
        if i > 20 { lo = min(lo, r.t.smooth[0].x); hi = max(hi, r.t.smooth[0].x) }
    }
    check(hi - lo < 0.1, String(format: "0.20 mm sensor noise is cut to %.3f mm", hi - lo))
}

print("Motion")
do {
    var c = SkiControl(); let m = SkiMotion()
    for _ in 0..<600 { m.step(c, dt: 1 / 60.0) }
    let cruise = m.speed; check(cruise > 10 && cruise < 16 && m.shownKPH > 110, String(format: "gravity cruise speed %.1f m/s, shown as %.0f km/h", cruise, m.shownKPH))
    c.wedge = 1; for _ in 0..<240 { m.step(c, dt: 1 / 60.0) }
    check(m.speed < 1, String(format: "full snowplow stops within 4 s (%.1f m/s)", m.speed))
    let r = SkiMotion(); c.wedge = 0; c.steer = 1; for _ in 0..<60 { r.step(c, dt: 1 / 60.0) }
    check(r.heading > 0.3 && r.x > 0, "steering right turns right")
}

print("Jumps")
/// Slides both fingers by (vx, vy) mm/s for `ms`, then lifts them `gap` seconds apart. Samples at the measured 76 Hz.
func throwFingers(_ r: Rig, vx: Double = 0, vy: Double, ms: Double = 110, gap: Double = 0, pause: Double = 0) -> Double? {
    var x = 0.0, y = 0.0, jump: Double?; let h = 1 / 76.0
    func feed(_ n: Int) { r.t.update((n > 1 ? [Finger(id: 1, pos: .init(45 + x, 15 + y))] : []) + (n > 0 ? [Finger(id: 2, pos: .init(75 + x, 15 + y))] : []), at: r.now)
        if let j = r.t.advance(to: r.now).jump { jump = j } }
    r.now += h; feed(2); r.now += 0.5
    for _ in 0..<Int(ms / 1000 / h) { r.now += h; x += vx * h; y += vy * h; feed(2) }
    r.now += pause + h / 2; if gap > 0 { feed(1); r.now += gap }; feed(0); return jump
}
do {
    let soft = throwFingers(Rig(), vy: 200), mid = throwFingers(Rig(), vy: 380), hard = throwFingers(Rig(), vy: 700, ms: 80)
    check(soft != nil && mid != nil && hard != nil && soft! < mid! && mid! < hard!, "faster throws jump higher")
    check((hard ?? 0) > 0.98, "a hard throw is a full jump")
    check(throwFingers(Rig(), vy: 0) == nil, "just lifting both fingers does not jump")
    check(throwFingers(Rig(), vy: -400) == nil, "pulling back does not jump")
    check(throwFingers(Rig(), vx: 500, vy: 150) == nil, "a sideways flick does not jump")
    check(throwFingers(Rig(), vy: 400, pause: 0.2) == nil, "sliding forward, stopping, then lifting does not jump")
    check(throwFingers(Rig(), vy: 400, gap: 0.05) != nil, "fingers may leave 50 ms apart")
    check(throwFingers(Rig(), vy: 400, gap: 0.3) == nil, "one finger leaving much later does not jump")
    let r = Rig(); _ = throwFingers(r, vy: 400)
    check(r.t.advance(to: r.now + 0.02).jump == nil, "one throw gives one jump")
}
func fly(_ power: Double) -> SkiMotion {
    let m = SkiMotion(); var c = SkiControl(); for _ in 0..<300 { m.step(c, dt: 1 / 60.0) }
    c.jump = power; m.step(c, dt: 1 / 60.0); c.jump = nil; c.wedge = 1; let v = m.speed
    var n = 0; while m.airborne && n < 600 { m.step(c, dt: 1 / 60.0); n += 1 }
    check(!m.airborne && m.landed != nil && m.clearance == 0 && v - m.speed < 5, String(format: "power %.1f: %.2f s, %.2f m high, lands at %.1f m/s", power, m.lastAir!.time, m.lastAir!.height, m.landed!))
    return m
}
do { let a = fly(0), b = fly(1); check(b.lastAir!.height > a.lastAir!.height * 3, "big jumps are clearly bigger") }
do {
    let m = SkiMotion(); var c = SkiControl(); c.jump = 0; m.step(c, dt: 1 / 60.0); c.jump = nil
    while m.climb > -2.2 { m.step(c, dt: 1 / 60.0) }
    c.jump = 1; m.step(c, dt: 1 / 60.0); c.jump = nil; var again = false
    for _ in 0..<12 { m.step(c, dt: 1 / 60.0); if m.tookOff != nil { again = true } }
    check(again, "a throw just before landing jumps again")
}

print("Tricks")
/// The full chain the game runs each frame.
final class Sim {
    init(board: Bool = false) { e.board = board; t.frontBack = board }
    let t = SkiTracker(), m = SkiMotion(), e = TrickEngine(); var now = 0.0, results: [TrickResult] = []
    func frame(_ f: [Finger]) {
        now += 1 / 60.0; t.update(f, at: now); let c = t.advance(to: now)
        m.step(c, dt: 1 / 60.0); e.step(c, m, dt: 1 / 60.0); if m.landed != nil { t.recenter() }
        if let r = e.result { results.append(r) }
    }
    func pair(_ id: Int, _ l: SIMD2<Double>, _ r: SIMD2<Double>) -> [Finger] { [Finger(id: id, pos: l), Finger(id: id + 1, pos: r)] }
    func jump() {
        for _ in 0..<30 { frame(pair(1, .init(46, 14), .init(76, 14))) }
        for i in 1...6 { let y = 14 + Double(i) * 9.5; frame(pair(1, .init(46, y), .init(76, y))) }
        for _ in 0..<15 { frame([]) }
    }
    func move(_ id: Int, _ a: [SIMD2<Double>], _ b: [SIMD2<Double>], _ frames: Int = 9) {
        for i in 0...frames { let k = Double(i) / Double(frames); frame(pair(id, a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k)) }
    }
    func rest(_ id: Int, _ p: [SIMD2<Double>], _ n: Int = 120) { for _ in 0..<n { frame(pair(id, p[0], p[1])) } }
}
for l in Lesson.all + Lesson.boards {
    let board = l.board
    let s = Sim(board: board), school = School(l); var n = 0
    while school.phase == .demo && n < 1500 { school.step(s.m, s.e.cue, dt: 1 / 60.0); s.frame(school.demoFingers); n += 1 }
    check(school.phase == .practice && s.results.count == 1 && s.results[0].tricks == [l.trick] && !s.results[0].wipeout,
          "\(l.trick.name) demo performs exactly that: \(s.results.map { $0.title })")
    // The player copying the demo passes the lesson.
    for _ in 0..<School.needed { let r = School(l); while r.phase == .demo { r.step(s.m, s.e.cue, dt: 1 / 60.0); s.frame(r.demoFingers); school.saw(s.e.result) } }
    check(school.phase == .done, "  copying it twice passes the lesson")
}
let A: [SIMD2<Double>] = [.init(46, 58), .init(76, 58)], B: [SIMD2<Double>] = [.init(46, 16), .init(76, 16)], tap = School.tap
extension Sim {
    /// Swipe, let go, then catch `late` seconds after the perfect moment for `turns`.
    func rotate(_ a: [SIMD2<Double>], _ b: [SIMD2<Double>], swipe: Int = 6, turns: Int = 1, late: Double = 0) {
        if swipe > 0 { move(9, a, b, swipe) }; var n = 0, wait = 999.0
        while m.airborne && n < 200 && wait > 0 {
            frame([]); n += 1
            if wait == 999, let c = e.cue, c.turns == turns, c.closing > 0.97 || late < 0 && c.closing > 0.97 + late * 1.5 { wait = max(late, 0) }
            if wait != 999 { wait -= 1 / 60.0; if late <= 0 { break } }
        }
    }
}
print("Tricks close to the snow")
do {
    /// The smallest hop there is, with the swipe made when only `left` seconds of air remain. Then a catch at the right moment.
    func low(_ way: SIMD2<Double>, board: Bool, left: Double, again: Int = 1, scale: Double = 1) -> (titles: [String], wiped: Bool, high: Double, tricks: Int) {
        let m = SkiMotion(), e = TrickEngine(), dt = 1 / 60.0; e.board = board; m.jumpScale = scale; m.restart(); var c = SkiControl(), out: [TrickResult] = [], high = 0.0, done = 0; c.down = [true, true]; c.session = 1
        func go() { m.step(c, dt: dt); e.step(c, m, dt: dt); c.jump = nil; if let r = e.result { out.append(r) }; high = max(high, m.clearance) }
        for _ in 0..<30 { go() }; c.jump = 0; go(); c.session = 2; while m.airborne && m.airLeft > left { go() }
        for _ in 0..<again {
            guard m.airborne else { break }
            for i in 1...5 where m.airborne { c.offset = [way * (Double(i) * 6), way * (Double(i) * 6)]; go() }
            c.down = [false, false]; var n = 0; while m.airborne && (e.cue?.closing ?? 0) < 0.97 && n < 200 { go(); n += 1 }
            c.offset = [.zero, .zero]; c.down = [true, true]; c.session += 1; go(); if e.caught { done += 1 }; while again > 1 && m.airborne && m.airLeft > left { go() }
        }
        for _ in 0..<120 { go() }; return (out.map { $0.title }, out.contains { $0.wipeout }, high, done)
    }
    let ways: [SIMD2<Double>] = [.init(1, 0), .init(-1, 0), .init(0, 1), .init(0, -1), .init(0.8, 0.8), .init(-0.8, 0.8), .init(0.8, -0.8)]
    for board in [false, true] {
        let all = [0.5, 0.35, 0.2, 0.12].flatMap { l in ways.map { low($0, board: board, left: l) } }
        check(all.allSatisfy { !$0.wiped && $0.tricks == 1 && $0.titles.count == 1 }, "\(board ? "board" : "skis"): \(all.count) flips and spins started just above the snow can all be finished")
        check(all.allSatisfy { $0.high < 1.6 }, String(format: "  and the pop stays small: %.1f m at most", all.map { $0.high }.max()!))
    }
    // Grabs, and the parachute.
    for board in [false, true] {
        let m = SkiMotion(), e = TrickEngine(), dt = 1 / 60.0; e.board = board; m.restart(); var c = SkiControl(), out: [TrickResult] = []; c.down = [true, true]; c.session = 1
        func go() { m.step(c, dt: dt); e.step(c, m, dt: dt); c.jump = nil; if let r = e.result { out.append(r) } }
        for _ in 0..<30 { go() }; c.jump = 0; go(); c.session = 2; while m.airborne && m.airLeft > 0.25 { go() }
        for i in 1...16 { let k = min(Double(i) / 5, 1) * 14; c.offset = [.init(-k, 0), .init(k, 0)]; go() }; for i in 1...4 { let k = 14 - Double(i) * 3.5; c.offset = [.init(-k, 0), .init(k, 0)]; go() }; for _ in 0..<90 { go() }
        check(out.count == 1 && !out[0].wipeout && !out[0].tricks[0].isJump, "\(board ? "board" : "skis"): a grab started a quarter of a second above the snow: \(out.map { $0.title })")
    }
    do {
        let was = (Snow.slope, Snow.shape, Snow.steps); Snow.slope = 0.48; Snow.shape = TrailShape(amp1: 0, len1: 90, amp2: 0, len2: 40, width: 30, length: 2000, phase: 0); defer { (Snow.slope, Snow.shape, Snow.steps) = was }
        var good = 0, high = 0.0; let all = [0.5, 0.3, 0.15].flatMap { l in ways.map { (l, $0) } }
        for (left, way) in all {
            let m = SkiMotion(), e = TrickEngine(), w = WingRun(RingLine(length: 2000, width: 30, seed: 3)), dt = 1 / 60.0; m.restart(); m.flier = w; var c = SkiControl(), fell = false; c.down = [true, true]; c.session = 1
            func go() { m.step(c, dt: dt); e.step(c, m, dt: dt); c.jump = nil; if e.result?.wipeout == true || w.fallen { fell = true } }
            for _ in 0..<60 { go() }; c.jump = 0; go(); c.session = 2; c.offset = [.init(0, 12), .init(0, 12)]; e.enabled = false      // dives until it is just above the snow
            var wait = 0; while wait < 900 && m.airborne && (m.climb > 0 || m.airLeft > left) { go(); wait += 1 }; e.enabled = true; c.offset = [.zero, .zero]; c.session = 3; let from = m.clearance
            for i in 1...5 where m.airborne { c.offset = [way * (Double(i) * 6), way * (Double(i) * 6)]; go() }
            c.down = [false, false]; var n = 0; while m.airborne && (e.cue?.closing ?? 0) < 0.97 && n < 200 { go(); high = max(high, m.clearance - from); n += 1 }
            c.offset = [.zero, .zero]; c.down = [true, true]; c.session += 1; go(); if e.caught && !fell { good += 1 }
        }
        check(good == all.count && high < 3, String(format: "under the parachute: %d of %d low tricks finished, %.1f m up at most", good, all.count, high))
    }
    let tiny = low(.init(0, -1), board: false, left: 0.12, scale: 0.6), many = low(.init(1, 0), board: false, left: 0.3, again: 12)
    check(!tiny.wiped && tiny.tricks == 1, "even from the lowest jump setting: \(tiny.titles)")
    check(many.tricks <= 6, "but it doesn't let you hover for ever: \(many.tricks) tricks in one hop")
}
print("Catching")
do {
    let s = Sim(); s.jump(); s.rotate(A, B); s.rest(21, tap)
    check(s.results.last?.title == "Backflip" && s.results.last!.perfect, "a well-timed catch is perfect: +\(s.results.last?.points ?? 0)")
    check(abs(s.e.flip) < 0.01 && s.m.crash == 0, "skis finish level")
    let o = Sim(); o.jump(); o.rotate(A, B, late: 0.10); o.rest(21, tap)
    check(o.results.last?.title == "Backflip" && !o.results.last!.perfect, "a slightly late catch still counts, but is not perfect")
    let n = Sim(); n.jump(); n.move(9, A, B, 6); for _ in 0..<140 { n.frame([]) }
    check(n.results.last?.wipeout == true && n.m.speed < 9, "never catching is a wipeout")
    let k = Sim(); k.jump(); k.move(9, A, B, 6); k.rest(9, B, 140)
    check(k.results.last?.wipeout == true, "leaving the fingers down is not a catch")
    let q = Sim(); q.jump(); q.move(9, A, B, 6); for _ in 0..<4 { q.frame([]) }; q.rest(21, tap, 130)
    check(q.results.last?.title == "Backflip" && !q.results.last!.perfect, "even far too early counts if the fingers stay down, but is not perfect")
    let r = Sim(); r.jump(); r.move(9, A, B, 6); for _ in 0..<8 { r.frame([]) }; r.rest(21, tap, 3); r.rotate([], [], swipe: -1); r.rest(31, tap)
    check(r.results.last?.title == "Backflip", "after an early try you can let go and catch again")
    // Catches the game used to refuse.
    let early = Sim(); early.jump(); early.move(9, A, B, 6); var w = 0; while (early.e.cue?.closing ?? 0) < 0.55 && w < 90 { early.frame([]); w += 1 }; early.rest(21, tap)
    check(early.results.last?.title == "Backflip" && !early.results.last!.perfect, "fingers down a bit early and kept there still catch it: \(early.results.map { $0.title })")
    let one = Sim(); one.jump(); one.move(9, A, B, 6); w = 0; while (one.e.cue?.closing ?? 0) < 0.97 && w < 90 { one.frame([Finger(id: 9, pos: B[0])]); w += 1 }; for _ in 0..<90 { one.frame([Finger(id: 9, pos: B[0]), Finger(id: 22, pos: B[1])]) }
    check(one.results.last?.title == "Backflip", "lifting only one finger and putting it back catches too: \(one.results.map { $0.title })")
    let last = Sim(); last.jump(); last.move(9, A, B, 6); w = 0; while last.m.airborne && last.m.airLeft > 0.06 && w < 200 { last.frame([]); w += 1 }; last.rest(21, tap)
    check(last.results.last?.wipeout == false && last.results.last?.title.contains("Backflip") == true, "a catch just above the snow counts when there is no time for another turn: \(last.results.map { $0.title })")
    for _ in 0..<200 { n.frame([]) }; check(n.m.crash == 0 && n.m.speed > 4, "you get going again after a wipeout")
}
print("Stacked points")
do {
    let s = Sim(); s.jump(); s.rotate(A, B); s.rest(21, tap); let one = s.e.stack
    check(one > 0 && s.e.score == 0, "a trick stacks its points first: \(one)")
    s.jump(); s.rotate(A, B); s.rest(21, tap); let two = s.e.stack
    check(two > one && s.e.stacked >= 2 && s.e.score == 0, "the next trick adds to the stack: \(two)")
    let left = TrickEngine.patience - s.e.idle
    for _ in 0..<Int((left - 0.3) * 60) { s.frame([]) }; check(s.e.score == 0 && s.e.stack == two, "still at risk just before 5 seconds")
    for _ in 0..<40 { s.frame([]) }; check(s.e.score == two && s.e.stack == 0, "banked after 5 seconds without a trick: \(s.e.score)")
    s.jump(); s.rotate(A, B); s.rest(21, tap); let risk = s.e.stack
    s.jump(); s.move(9, A, B, 6); for _ in 0..<140 { s.frame([]) }
    check(risk > 0 && s.e.stack == 0 && s.e.score == two, "a wipeout loses the stack, and keeps what was banked")
    let k = Sim(); k.jump(); k.rotate(A, B); k.rest(21, tap); k.e.hitTree(k.m); for _ in 0..<400 { k.frame([]) }
    check(k.e.stack == 0 && k.e.score == 0, "hitting a tree loses the stack too")
}
do {
    let s = Sim(); s.jump(); s.rotate([.init(20, 37), .init(50, 37)], [.init(80, 37), .init(110, 37)], swipe: 5, turns: 2); s.rest(21, tap)
    check(s.results.last?.title == "720 Spin", "a hard swipe caught on the second turn is a 720: \(s.results.last?.title ?? "nothing")")
    check(abs(s.t.control.steer) < 0.01, "a spin does not turn into a carve on landing")
    check(abs(s.e.spin.rounded() - s.e.spin) < 0.01, "skis finish pointing forward")
}
do {
    let wide: [SIMD2<Double>] = [.init(32, 58), .init(90, 58)]
    let s = Sim(); s.jump(); s.move(9, A, wide, 6); s.rest(9, wide, 12); s.rotate(wide, [.init(32, 16), .init(90, 16)]); s.rest(21, tap)
    check(s.results.last?.tricks == [.spread, .backflip], "tricks combine: \(s.results.last?.title ?? "nothing"), \(s.results.last?.points ?? 0) points")
    // Sloppy swipes: 20 degrees off straight is still the straight trick.
    for (dx, dy, want) in [(24.0, 8.0, Trick.spin), (-8, -24, .backflip), (8, 24, .frontflip), (-20, 20, .kickflip), (20, 18, .heelflip), (-20, -18, .shoveIt)] {
        let q = Sim(), o: [SIMD2<Double>] = [.init(46, 37), .init(76, 37)]; q.jump(); q.rotate(o, o.map { $0 + .init(dx, dy) }); q.rest(21, tap)
        check(q.results.last?.tricks == [want], "swipe (\(Int(dx)), \(Int(dy))) is a \(want.name)")
    }
    let p = Sim(); p.jump(); p.move(9, A, wide, 6); p.rest(9, wide, 140)
    check(p.results.last?.wipeout == true, "landing with the skis still spread is a wipeout")
}
print("Snowboard")
do {
    check(Lesson.boards.count == 19 && Set(Lesson.boards.map { $0.trick }).count == 19, "19 different snowboard lessons")
    let mine = Lesson.boards.map { $0.trick }.filter { t in !Lesson.all.contains { $0.trick == t } }; check(mine.count == 15, "\(mine.count) of them exist only on a snowboard")
    typealias P = SIMD2<Double>
    let F = P(61, 50), K = P(61, 24)
    func hold(_ f: P, _ b: P, _ n: Int = 90) -> Sim { let s = Sim(board: true); s.rest(1, [F, K], 40); s.move(1, [F, K], [F + f, K + b], 24); s.rest(1, [F + f, K + b], n); return s }
    // Whichever finger lands first, and whichever is numbered first, the higher one is the front.
    let o = Sim(board: true); o.frame([Finger(id: 7, pos: K)]); o.frame([Finger(id: 7, pos: K), Finger(id: 3, pos: F)]); o.frame([Finger(id: 7, pos: K), Finger(id: 3, pos: F)])
    check(o.t.raw[0] == F && o.t.raw[1] == K, "the finger higher up the trackpad is the front one")
    let side = Sim(board: true); side.rest(1, [P(46, 37), P(76, 39)], 3); check(side.t.raw[0].x == 46, "side by side, the left finger is the front one")
    let s = Sim(), b = Sim(board: true)
    for i in 0..<900 { let x = sin(Double(i) / 40) * 20; s.frame(s.pair(1, P(46 + x, 37), P(76 + x, 37))); b.frame(b.pair(1, F + P(x, 0), K + P(x, 0))) }
    check(abs(s.m.x - b.m.x) < 2 && abs(s.m.speed - b.m.speed) < 0.5 && b.results.isEmpty, String(format: "sliding both fingers steers it like the skis: %.1f m apart after 15 s", abs(s.m.x - b.m.x)))
    let straight = hold(P(0, 0), P(0, 0)), right = hold(P(13, 0), P(-13, 0)), left = hold(P(-13, 0), P(13, 0))
    check(right.e.slide > 0.9 && left.e.slide < -0.9 && right.m.speed < 4 && straight.m.speed > 9, String(format: "twisting turns the board sideways and brakes: %.0f against %.0f m/s", right.m.speed, straight.m.speed))
    check(hold(P(3, 1), P(-3, -1)).e.slide == 0, "a slight twist does not brake")
    let wobble = Sim(board: true); for i in 0..<1200 { let q = Double(i) * 0.011; wobble.frame(wobble.pair(1, F + P(sin(q * 3) * 4 + min(q, 6), sin(q * 5) * 3), K + P(sin(q * 2) * 4 - min(q, 6), cos(q * 4) * 3))) }
    check(wobble.results.isEmpty, "wandering fingers never set off a trick")
    let p = Sim(board: true); p.jump(); p.rest(9, [F, K], 6); p.move(9, [F, K], [F + P(0, 14), K], 6); p.rest(9, [F + P(0, 14), K], 140)
    check(p.results.last?.wipeout == true, "landing in the middle of a grab is a wipeout")
    let g = Sim(board: true); g.jump(); g.rest(9, [F, K], 4); g.move(9, [F, K], [F + P(0, 14), K], 5); g.rest(9, [F + P(0, 14), K], 16); g.move(9, [F + P(0, 14), K], [F, K], 6); g.rest(9, [F, K], 90)
    check(g.results.last?.tricks == [.noseGrab], "pushing only the front finger is a \(g.results.last?.title ?? "nothing")")
}
do {
    let s = Sim(); s.jump(); s.rest(9, [.init(50, 30), .init(80, 34)]); check(s.results.map { $0.title } == ["Jump"], "just putting fingers back is only a jump")
    let g = Sim(); let h: [SIMD2<Double>] = [.init(46, 37), .init(76, 37)]
    g.rest(1, h); for x in [-20.0, 20, -25, 0] { g.move(1, h, [h[0] + .init(x, 3), h[1] + .init(x, -3)], 12); g.move(1, [h[0] + .init(x, 3), h[1] + .init(x, -3)], h, 12) }
    g.move(1, h, [h[0] - .init(14, 0), h[1] + .init(14, 0)], 12); g.rest(1, [h[0] - .init(14, 0), h[1] + .init(14, 0)], 60)
    check(g.results.isEmpty, "carving and braking never set off a trick")
    let d = Sim(); for i in 0..<1800 { let y = 37 - Double(i) * 0.012; d.frame(d.pair(1, .init(46, y), .init(76, y))) }
    check(d.results.isEmpty && abs(d.e.press) < 0.2, "slow finger drift never becomes a press")
}

print("Hills")
do {
    Snow.mogul = 1.6; Snow.slope = 0.54; Snow.curve = 0.45
    func ride(_ weave: Double) -> (SkiMotion, MogulRun) {
        let m = SkiMotion(), g = MogulRun(); var c = SkiControl()
        for i in 0..<900 { c.steer = weave * sin(Double(i) / 60 * 2 * .pi / 1.7); m.step(c, dt: 1 / 60.0); g.step(m, dt: 1 / 60.0) }
        return (m, g)
    }
    let a = ride(0.9), b = ride(0)
    check(a.1.streak >= 12, "weaving links turns: \(a.1.streak) in 15 s"); check(b.1.streak == 0, "going straight links none")
    check(a.0.speed > 6 && a.0.speed < 26 && b.0.speed > 6, String(format: "mounds keep speeds sensible: weaving %.0f, straight %.0f m/s", a.0.speed, b.0.speed))
    let s = Sim(); s.jump(); s.rotate(A, B); s.rest(21, tap); check(s.results.last?.title == "Backflip", "tricks can be caught over mounds: \(s.results.map { $0.title })")
    Snow.mogul = 0; Snow.slope = 0.38; Snow.curve = 1
}
print("Ski jumps")
do {
    Snow.ramp = 1.4; Snow.curve = 0; Snow.bump = 0; Snow.park = false
    // Rides straight at the first jump, `aside` metres from its middle.
    func ride(_ aside: Double, speed slope: Double = 0.38, thrown: Bool = false, _ fingers: ((SkiMotion, inout SkiControl) -> Void)? = nil) -> (air: Double, height: Double, out: [TrickResult], ramp: Bool) {
        Snow.slope = slope
        let m = SkiMotion(), e = TrickEngine(); var c = SkiControl(), out: [TrickResult] = [], used = false; m.restart(); c.down = [true, true]; c.session = 1
        m.hillChanged(centerShift: Snow.rampSide(0) + aside)
        for _ in 0..<1500 where m.z > -170 {
            c.jump = nil; if thrown && !used && Snow.rampAt(m.z).s > 4 && Snow.rampAt(m.z).k == 0 { c.jump = 1; used = true }
            fingers?(m, &c); m.step(c, dt: 1 / 60.0); e.step(c, m, dt: 1 / 60.0); if let r = e.result { out.append(r) }
        }
        return (m.lastAir?.time ?? 0, m.lastAir?.height ?? 0, out, m.offRamp)
    }
    let a = ride(0), b = ride(0, thrown: true), c = ride(6), slow = ride(0, speed: 0.17), fast = ride(0, speed: 0.40)
    check(a.ramp && a.air > 1.2, String(format: "riding off a ramp launches: %.1f s, %.1f m high", a.air, a.height))
    check(b.air > a.air + 0.5, String(format: "throwing on the ramp goes higher: %.1f s, %.1f m", b.air, b.height))
    check(!c.ramp && c.air == 0, "skiing past a ramp does nothing")
    check(slow.air > 0.8 && fast.air > slow.air && fast.air < 4, String(format: "faster means longer: %.1f s gentle, %.1f s steep", slow.air, fast.air))
    check(a.out.count == 1 && a.out[0].title.hasPrefix("Big Air"), "one clean landing: \(a.out.map { $0.title })")
    let d = ride(0) { m, c in   // 20 mm of slow steering while in the air
        if m.airborne { let x = min(m.airTime * 60, 20); c.offset = [.init(x, 0), .init(x, 0)] }
    }
    check(d.out.allSatisfy { !$0.wipeout }, "slow steering off a ramp is not a trick: \(d.out.map { $0.title })")
    for (when, want) in [(1.0, "Backflip"), (0.3, "Backflip")] {    // a flick, let go, then a catch on time or too early
        let m = SkiMotion(), e = TrickEngine(); var c = SkiControl(), title = ""; Snow.slope = 0.38; m.restart(); c.down = [true, true]; c.session = 1
        m.hillChanged(centerShift: Snow.rampSide(0))
        for _ in 0..<1500 where title.isEmpty {
            if m.airborne {
                let y = -28 * min(max(m.airTime - 0.1, 0) / 0.08, 1)
                if m.airTime < 0.25 { c.offset = [.init(0, y), .init(0, y)] } else if c.session == 1 { c.down = [false, false] }
                if let q = e.cue, q.loose, q.closing >= when - 0.03 { c.down = [true, true]; c.session = 2; c.offset = [.zero, .zero] }
            }
            m.step(c, dt: 1 / 60.0); e.step(c, m, dt: 1 / 60.0); if let r = e.result { title = r.title }
        }
        check(title == want, "flick off a ramp, caught at \(Int(when * 100))% of the turn: \(title)")
    }
    Snow.ramp = 0; Snow.curve = 1; Snow.bump = 1; Snow.slope = 0.38; Snow.park = true
}
do {    // A player who can see the mounds should be able to get round nearly all of them.
    Snow.mogul = 1.6; Snow.slope = 0.54; Snow.curve = 0.45
    func hits(_ dodge: Bool, ahead: Double = 0) -> (n: Int, v: Double) {
        let m = SkiMotion(); m.restart(); var c = SkiControl(), n = 0, v = 0.0
        for i in 0..<1800 {
            if dodge {      // in time with the rows
let d = max(m.speed * 0.35, 2), want = clamp((atan2(Snow.swing(m.z - d, wide: ahead) - m.x, d) - m.heading) * 3, -1, 1); c.steer += (want - c.steer) * 0.25
            }
            m.step(c, dt: 1 / 60.0); if m.thump != nil { n += 1 }; if i > 300 { v += m.speed / 1500 }
        }
        return (n, v)
    }
    let tries = [0.7, 0.9, 1.1, 1.4].map { hits(true, ahead: $0) }, b = hits(false), a = tries.min { $0.n < $1.n }!       // the best of a few widths of swing
    check(a.n * 3 < b.n, String(format: "steering round them works: %d mounds hit in 30 s at %.0f m/s, against %d going straight", a.n, a.v, b.n))
    check(b.n > 10, "and hitting them is felt")
    Snow.mogul = 0; Snow.slope = 0.38; Snow.curve = 1
}
print("Moguls on trails, and trees")
do {
    Snow.ramp = 1.3; Snow.mogul = 0.6; Snow.patches = true
    let z = stride(from: 0.0, to: -800, by: -0.5).map { $0 }
    let on = z.filter { Snow.moguls($0) > 0 }
    check(on.count > 200 && on.count < z.count / 2, String(format: "mounds come in stretches: %.0f m of every 800 m", Double(on.count) / 2))
    check(on.allSatisfy { let s = Snow.rampAt($0).s; return s > 60 && s < 120 }, "and never on a jump or right where one lands")
    var worst = 0.0
    for curve in [0.45, 1.0] {
        Snow.curve = curve; let m = SkiMotion(); m.roam = true; m.restart()
        for _ in 0..<5400 { m.step(SkiControl(), dt: 1 / 60.0); worst = max(worst, abs(m.x - Snow.pathCenter(m.z))) }
    }
    check(worst < 15, String(format: "hands off, the skis stay out of the trees (%.1f m from the middle)", worst))
    func lean(_ roam: Bool) -> Double {
        Snow.curve = 1; let m = SkiMotion(); m.roam = roam; m.restart(); var c = SkiControl(), far = 0.0; c.steer = 0.95
        for _ in 0..<600 { m.step(c, dt: 1 / 60.0); far = max(far, m.x - Snow.pathCenter(m.z)) }; return far
    }
    check(lean(true) > 18 && lean(true) < 80 && lean(false) < 22, String(format: "leaning hard leaves the trail: %.0f m, but %.0f m in lessons", lean(true), lean(false)))
    let s = Sim(); s.jump(); s.move(9, A, B, 6); for _ in 0..<12 { s.frame([]) }
    let n = s.results.count; s.e.hitTree(s.m); let hit = s.e.result?.wipeout == true
    for _ in 0..<240 { s.frame([]) }
    check(hit && !s.m.airborne && s.results.count == n && abs(s.e.flip) < 0.01 && s.m.crash == 0, "a tree in mid-flip is one wipeout, then the skis recover")
    do {
        let m = SkiMotion(), e = TrickEngine(); m.roam = true; m.restart(); var c = SkiControl(), t = 0.0; c.steer = 0.95
        while m.x - Snow.pathCenter(m.z) < 25 && t < 20 { m.step(c, dt: 1 / 60.0); t += 1 / 60.0 }
        e.hitTree(m); t = 0; while m.returning && t < 20 { m.step(c, dt: 1 / 60.0); t += 1 / 60.0 }
        check(t < 8 && abs(m.x - Snow.pathCenter(m.z)) < 8.1, String(format: "after a crash 25 m out, back on the trail in %.1f s even while still leaning", t))
    }
    Snow.ramp = 0; Snow.mogul = 0; Snow.patches = false; Snow.curve = 1
}
print("Bendy flags")
do {
    let a = stride(from: 0.0, through: 3.0, by: 0.01).map { BendyPole.angle($0) }
    check(a[7...39].allSatisfy { $0 > 1.45 }, "flat while the skis pass"); check(a[45...80].contains { $0 < -0.1 }, "whips back past upright")
    check(abs(a[200]) < 0.02 && BendyPole.angle(5) == 0, "and stands still again within 2 s")
}
print("Cut trails")
do {
    let easy = TrailShape(amp1: 18, len1: 82, amp2: 5, len2: 42, width: 7.5, length: 1300, phase: 1), hard = TrailShape(amp1: 34, len1: 79, amp2: 9.1, len2: 38, width: 5.3, length: 2500, phase: 4)
    let double = TrailShape(amp1: 37, len1: 82, amp2: 10.3, len2: 37, width: 4.8, length: 2700, phase: 2)
    Snow.next = easy; Snow.patches = true
    // Trees beside the narrowest trails: control has to come back soon, wherever the crash was.
    var locked = 0.0
    for t in [easy, hard, double] { for side in [-1.0, 1] { for at in [300.0, 700, 1100] {
        Snow.shape = t; let m = SkiMotion(), e = TrickEngine(); m.roam = true; m.place((Snow.pathCenter(-at) + side * (t.width + 2), -at), heading: 0, speed: 12); e.hitTree(m)
        var s = 0.0; while (m.returning || m.crash > 0) && s < 20 { m.step(SkiControl(), dt: 1 / 60.0); s += 1 / 60.0 }; locked = max(locked, s)
    } } }
    check(locked < 5, String(format: "after hitting a tree on any trail, you steer again within %.1f s", locked))
    for (name, t, slope, mogul, ramp) in [("easy", easy, 0.27, 0.0, 1.0), ("hard", hard, 0.54, 1.25, 1.6), ("double black", double, 0.62, 1.45, 1.75)] {
        Snow.shape = t; Snow.start = 0; Snow.slope = slope; Snow.mogul = mogul; Snow.ramp = ramp
        var jump = 0.0, last = Snow.pathCenter(0)
        for i in 1..<4000 { let c = Snow.pathCenter(-Double(i) * 0.5); jump = max(jump, abs(c - last)); last = c }
        check(jump < 0.8, String(format: "%@: one unbroken path into the next trail (%.2f m a step)", name, jump))
        check(abs(Snow.pathCenter(-t.length)) < 0.01 && abs(Snow.edge(-t.length) - 13) < 0.01, "\(name): the finish is straight and wide")
        check(stride(from: 0.0, to: 90, by: 1).allSatisfy { Snow.kicker(Snow.pathCenter(-t.length + $0), -t.length + $0) == 0 && Snow.moguls(-t.length - $0) == 0 }, "\(name): nothing in the way at the finish")
        func ski(_ steered: Bool, reach: Double = 0.5) -> (time: Double, off: Double) {
            let m = SkiMotion(); var c = SkiControl(), t0 = 0.0, off = -99.0; m.roam = true; m.restart()
            while Snow.start - m.z < t.length && t0 < 300 {
                let look = max(8, m.speed * reach); c.steer = steered ? clamp((atan2(Snow.pathCenter(m.z - look) - m.x, look) - m.heading) * 4, -1, 1) : 0
                if steered && m.rail != nil { c.steer = clamp(-(m.balance * 0.9 + m.tipping * 0.35), -1, 1) }
                m.step(c, dt: 1 / 60.0); t0 += 1 / 60.0; off = max(off, abs(m.x - Snow.pathCenter(m.z)) - Snow.edge(m.z))
            }
            return (t0, off)
        }
        let a = ski(true), b = ski(false)
        check(a.off < 0 && a.time < 230, String(format: "%@: steered down in %.0f s without leaving the trail (%.1f m to spare)", name, a.time, -a.off))
        check(b.time < 300, String(format: "%@: hands off takes %.0f s and strays %.1f m past the edge", name, b.time, b.off))
    }
    Snow.shape = .open; Snow.next = nil; Snow.patches = false; Snow.mogul = 0; Snow.ramp = 0; Snow.slope = 0.38
}
print("Training park")
do {
    Snow.lanes = true; Snow.ramp = 1.3; Snow.slope = 0.40; Snow.bump = 0.35; Snow.start = 0; Snow.shape = TrailShape(amp1: 5, len1: 130, amp2: 0, len2: 40, width: 17, length: 1e7, phase: 0)
    let every = (0..<40).map { k in Snow.rails(near: Snow.lip(Double(k)) - 60).filter { $0.id / 3 == k } }
    check(every.allSatisfy { $0.count == 3 && Set($0.map { $0.kind }).count == 3 && !$0[1].small }, "three different rails in every round, the middle one big")
    check(Set(every.joined().map { $0.name }).count == 10, "all ten rails turn up")
    check(Set(every.joined().map { $0.id }).count == 120, "every rail has its own number")
    var flown = [Double]()
    for lane in Snow.laneList { for thrown in [false, true] {
        let m = SkiMotion(); var c = SkiControl(), from = 0.0, to = 0.0, used = false; c.down = [true, true]; c.session = 1
        let z = Snow.lip(1) + 24; m.place((Snow.pathCenter(z) + Double(lane) * Snow.laneGap, z), heading: Snow.bearing(z), speed: 17)
        for _ in 0..<600 where to == 0 { c.jump = nil; if thrown && !used && Snow.rampAt(m.z).s > 4 && Snow.rampAt(m.z).s < 9 { c.jump = 1; used = true }; let air = m.airborne; m.step(c, dt: 1 / 60.0); if m.airborne && !air { from = m.z }; if m.landed != nil || m.rail != nil && air { to = m.z } }
        flown.append(from - to)
    } }
    check(flown[0] > 8 && flown[2] > flown[0] + 8 && flown[4] > flown[2] + 5, "bigger jumps fly further: \(flown.map { Int($0) }) m, each without and with a throw")
    check(flown.allSatisfy { $0 < 70 }, "and all of them land before the rails")
    // Steering hard right up to the rail must not throw you straight off it, but leaning on it for good still does.
    for r in every[1] {
        var on = [0.0, 0.0]
        for forever in [0, 1] {
            let m = SkiMotion(); var c = SkiControl(); c.down = [true, true]; c.session = 1; m.place(r.world(-7, -0.8), heading: r.bearing + 0.15, speed: 16)
            for _ in 0..<240 { if m.rail != nil && !m.onRamp { on[forever] += 1 / 60.0; c.steer = forever == 1 || on[0] < 0.25 ? 0.8 : clamp(-(m.balance * 0.9 + m.tipping * 0.35), -1, 1) } else { c.steer = on[forever] == 0 ? 0.4 : 0 }; m.step(c, dt: 1 / 60.0) }
        }
        check(on[0] > (r.kind.length - 1.5) / 18 && on[1] < on[0], String(format: "%@: %.1f s to the end after steering onto it, %.1f s when leaning over", r.name, on[0], on[1]))
    }
    // Penguins.
    do {
        let herd = Penguins(), still = SkiMotion(); still.place((0, 0), heading: 0, speed: 0); var x = [Double](), jump = 0.0, last = herd.trio(0)[1]
        for _ in 0..<2400 { herd.step(still, from: 0, dt: 1 / 60.0, safe: false); let r = herd.trio(0)[1]; jump = max(jump, abs(r.x - last.x)); last = r; x.append(r.x - Snow.pathCenter(r.z)) }
        var turns = 0, way = 0.0, still2 = 0, longest = 0
        for i in 1..<x.count { let d: Double = x[i] - x[i - 1]; if abs(d) < 0.001 { still2 += 1; longest = max(longest, still2) } else { still2 = 0; if d * way < 0 { turns += 1 }; way = d } }
        check(x.min()! < -2.1 && x.max()! > 2.1 && jump < 0.04 && turns > 10 && longest < 30, "three penguins waddle side to side without stopping: \(turns) turns in 40 s")
        check(Penguins.lives(0) && !Penguins.lives(1) && Penguins.lives(2) && herd.trio(0).count == 3 && herd.trio(1).isEmpty, "in every other round")
        func meet(_ aside: Double, up: Double = 0) -> (news: [Penguins.News], title: String?, crash: Bool, off: Double) {
            let h = Penguins(), m = SkiMotion(), e = TrickEngine(); var c = SkiControl(), out: [Penguins.News] = [], title: String?, crash = false; c.down = [true, true]; let z = Penguins.line(0); for _ in 0..<40 { h.step(still, from: 0, dt: 1 / 60.0, safe: false) }
            m.place((h.trio(0)[1].x + aside, z + 6), heading: 0, speed: 16); if up > 0 { c.jump = up }; let was = h.trio(0)[1].x
            for _ in 0..<120 { let from = m.z; m.step(c, dt: 1 / 60.0); c.jump = nil; h.step(m, from: from, dt: 1 / 60.0, safe: m.crash > 0); if let n = h.news { out.append(n); if n == .hit { e.hitPenguins(m); title = e.result?.title } }; if m.crash > 0 { crash = true } }
            return (out, title, crash, abs(h.trio(0)[1].x - was))
        }
        let all = stride(from: -6.0, through: 6, by: 0.25).map { ($0, meet($0)) }, over = meet(0.6, up: 1), hits = all.filter { $0.1.news == [.hit] }
        check(hits.count > 9 && hits.allSatisfy { $0.1.title == "Hit the penguins" && $0.1.crash && $0.1.off > 3 }, "skiing into them is a crash, once, and they slide away")
        check(all.contains { $0.1.news == [.close] } && all.filter { $0.1.news != [.hit] }.allSatisfy { !$0.1.crash } && all.first!.1.news.isEmpty && all.last!.1.news.isEmpty, "just missing them is a close call, and going well around is nothing")
        check(over.news == [.over] && !over.crash, "a throw clears them")
        for lane in [-4.0, 0, 4] {      // skied straight at from a jump away
            let h = Penguins(), m = SkiMotion(), z = Penguins.line(0)
            for i in 0..<600 { let q = z + 110 - Double(i) * 17 / 60; m.place((Snow.pathCenter(q) + lane, q), heading: 0, speed: 17); h.step(m, from: q + 17 / 60, dt: 1 / 60.0, safe: true); if q - z < 1 { break } }
            let p = h.strip(0)!, at = Snow.pathCenter(z) + lane; check(p.from < at && p.to > at, String(format: "%.0f m from the middle, your line runs through where they waddle", lane))
        }
        // They run at you: hold a line, or drift, and they get you. Turn late and they don't. They never go faster than they waddle.
        func chase(_ path: (Double) -> Double) -> (hit: Bool, fastest: Double, up: Double) {
            let h = Penguins(), m = SkiMotion(), z = Penguins.line(0); var out = (hit: false, fastest: 0.0, up: 0.0), last = h.trio(0)[1]
            for i in 0..<900 {
                let q = z + 110 - Double(i) * 13 / 60, from = q + 13 / 60; if q < z - 2 { break }; m.place((Snow.pathCenter(q) + path(q - z), q), heading: 0, speed: 13); h.step(m, from: from, dt: 1 / 60.0, safe: false)
                if h.news == .hit { out.hit = true; break }; let p = h.trio(0)[1]; if i > 0 { out.fastest = max(out.fastest, hypot(p.x - last.x, p.z - last.z) * 60) }; out.up = max(out.up, p.z - z); last = p
            }
            return out
        }
        let held = [-6.0, -3, 0, 3, 6].map { x in chase { _ in x } }, drift = [-1.0, 1].map { s in chase { s * (4 - $0 / 25) } }, late = [-1.0, 1].map { s in chase { s * min(max(24 - $0, 0) * 0.35, 6) } }
        check((held + drift).allSatisfy { $0.hit }, "the penguins run into you if you hold your line or only drift")
        check(late.allSatisfy { !$0.hit }, "a late turn gets around them")
        check((held + drift + late).allSatisfy { $0.fastest < Penguins.pace + 0.01 && $0.up <= Penguins.upTo + 0.01 } && held[2].up > 3, String(format: "they come up the hill to meet you, no faster than they waddle: %.2f m/s", held[2].fastest))
        // Off a jump, even the longest flight lands before it.
        check(flown.allSatisfy { $0 + Snow.rampLength < Penguins.at - 15 }, "there is room to dodge after every landing")
    }
    Snow.lanes = false; Snow.ramp = 0; Snow.slope = 0.38; Snow.bump = 1; Snow.shape = .open
}
print("Rails")
do {
    Snow.ramp = 1.0; Snow.curve = 0.3; Snow.slope = 0.22
    let all = (0..<14).flatMap { k in Snow.rails(near: Snow.lip(Double(k)) - 20) }, one = Dictionary(all.map { ($0.kind, $0) }, uniquingKeysWith: { a, _ in a })
    check(one.count == 5, "all five kinds turn up: \(one.keys.map { $0.name }.sorted())")
    func slideOn(_ r: Rail, aside: Double = 0, balanced: Bool = true, _ fingers: ((SkiMotion, inout SkiControl) -> Void)? = nil) -> (out: [TrickResult], on: Double, still: Bool) {
        let m = SkiMotion(), e = TrickEngine(); var c = SkiControl(), out: [TrickResult] = [], on = 0.0; c.down = [true, true]; c.session = 1
        m.place(r.world(-7, aside), heading: r.bearing, speed: 12)
        for _ in 0..<240 { c.jump = nil; if balanced && m.rail != nil { c.steer = clamp(-(m.balance * 0.9 + m.tipping * 0.35), -1, 1) } else { c.steer = 0 }; fingers?(m, &c); m.step(c, dt: 1 / 60.0); e.step(c, m, dt: 1 / 60.0); if m.rail != nil { on += 1 / 60.0 }; if let q = e.result { out.append(q) }; if on > 0 && m.rail == nil && !m.airborne { for _ in 0..<5 { m.step(c, dt: 1 / 60.0) }; break } }
        return (out, on, !m.airborne && m.rail == nil)
    }
    for (k, r) in one.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
        let a = slideOn(r); check(a.out.count == 1 && a.out[0].title.contains(k.name + " Slide") && a.still, "\(k.name): ridden to the end and landed: \(a.out.map { "\($0.title) +\($0.points)" })")
    }
    let step = all.map { r -> Double in let p = r.world(-Rail.wedge, 0); return abs(r.top(-Rail.wedge) - (Snow.smooth(p.x, p.z) + Snow.slope * p.z)) }.max()!
    check(step < 0.01, String(format: "every rail's ramp starts on the snow (%.3f m step)", step))
    let r = one[.rail]!
    var jolts = 0, high = 0.0; _ = slideOn(r) { m, _ in if m.rail != nil { if m.thump != nil { jolts += 1 }; let t = r.local(m.x, m.z).t; if t > 0 { high = max(high, r.kind.height(t)) } } }
    check(jolts == r.kind.bumps.count && jolts == 2 && high > 0.72, String(format: "every bump is felt: %d, up to %.2f m high", jolts, high))
    check(slideOn(r, aside: 3).on == 0, "skiing past a rail does nothing")
    // Only the middle of the ramp leads onto the rail, and there is time to steer there or away.
    func enter(_ r: Rail, _ side: Double, _ a: Double, steer: ((SkiMotion) -> Double)? = nil) -> (on: Bool, climbed: Bool, missed: Bool, still: Bool) {
        let m = SkiMotion(), e = TrickEngine(), p = r.world(-7 * cos(a), side - 7 * sin(a)); var c = SkiControl(), o = (on: false, climbed: false, missed: false, still: false); c.down = [true, true]; c.session = 1; m.place(p, heading: r.bearing + a, speed: 11)
        for _ in 0..<150 { c.steer = steer?(m) ?? 0; m.step(c, dt: 1 / 60.0); e.step(c, m, dt: 1 / 60.0); if m.rail != nil { if m.onRamp { o.climbed = true } else { o.on = true } }; if m.missed { o.missed = true } }
        o.still = !m.airborne && m.rail == nil && m.crash == 0; return o
    }
    for small in [true, false] {
        let q = all.first { $0.small == small }!, mid = enter(q, 0, 0), wide = [-1.4, -1.1, 1.1, 1.4].map { enter(q, $0, 0) }
        check(mid.on && !mid.missed && wide.allSatisfy { $0.climbed && $0.missed && !$0.on && $0.still }, "\(small ? "small" : "big") rail: the middle of the ramp gets on, its sides go past")
        check([-0.3, -0.15, 0.15, 0.3].allSatisfy { enter(q, 0, $0).on }, "and it can be met at an angle, aimed at the middle")
    }
    check(enter(r, 0, 0) { $0.onRamp ? 1 : 0 }.climbed, "steering works on the ramp")
    // Off the side, the skis roll on instead of snapping straight.
    do {
        let m = SkiMotion(); var c = SkiControl(), on = false, roll = 0.0, last = 0.0, back = false; c.down = [true, true]; let p = r.world(-7, 0); m.place(p, heading: r.bearing, speed: 11)
        for _ in 0..<240 { c.steer = m.rail != nil && !m.onRamp ? 1 : 0; m.step(c, dt: 1 / 60.0); if m.rail != nil && !m.onRamp { on = true }; if m.rolling > 0 { if m.rolled < last { back = true }; last = m.rolled; roll += 1 / 60.0 } }
        check(on && !back && last > 0.95 && abs(roll - SkiMotion.rollTime) < 0.05 && m.crash == 0 && m.speed > 3 && !m.airborne, String(format: "falling off the side rolls for %.2f s, then skis on at %.0f m/s", roll, m.speed))
    }
    let gaps = (0..<6).map { k -> (Double, Double) in let q = Snow.rails(near: Snow.lip(Double(k)) - 60).first { $0.id == k }!; return (Snow.lip(Double(k)) - q.z, q.z - q.kind.length - (Snow.lip(Double(k + 1)) + Snow.rampLength)) }
    check(gaps.allSatisfy { $0.0 > 85 && $0.1 > 60 }, "room before every rail and after it: \(gaps.map { "\(Int($0.0))/\(Int($0.1))" })")
    let twist = slideOn(one[.kinked]!) { m, c in let t = m.rail == nil ? 0 : min((c.offset[0].y + 1.0), 16); c.offset = [.init(0, t), .init(0, -t)] }
    check(twist.out.count == 1 && twist.out[0].title.contains("Slide"), "twisting the fingers stays on: \(twist.out.map { $0.title })")
    let hop = slideOn(r) { m, c in if m.rail != nil, m.clearance > 0.4 { c.jump = 0.8 } }
    check(hop.on > 0 && hop.on < 0.6 && hop.still && hop.out.allSatisfy { !$0.wipeout }, "a throw pops off early")
    var slip = [true: 9.0, false: 9.0]
    for small in [true, false] {
        let q = all.first { $0.kind == .kinked && $0.small == small }!, a = slideOn(q), b = slideOn(q, balanced: false); slip[small] = b.on
        check(a.out.count == 1 && a.out[0].title.contains("24 m") && b.still && b.out.allSatisfy { !$0.wipeout }, String(format: "%@: balanced to the end for +%d, or off after %.1f s", q.name, a.out.first?.points ?? 0, b.on))
    }
    check(slip[true]! < 1.7 && slip[false]! > slip[true]! + 0.2 && slip[false]! < 2.2, "small rails are harder to balance on than big ones")
    let off = slideOn(r) { m, c in c.steer = m.rail != nil ? 1 : 0 }; check(off.on < 1.2 && off.still, "leaning hard drops off the side")
    Snow.ramp = 0; Snow.curve = 1; Snow.slope = 0.38
}
print("Straight ahead")
do {
    // Resting anywhere on the pad must never steer.
    var worst = 0.0
    for x in stride(from: 6.0, through: 92, by: 6) {
        let t = SkiTracker(); var now = 0.0; func hold(_ f: [Finger], _ s: Double) { for _ in 0..<Int(s * 60) { now += 1 / 60.0; t.update(f, at: now); worst = max(worst, abs(t.advance(to: now).steer)) } }
        let a = Finger(id: 1, pos: .init(x, 30)), b = Finger(id: 2, pos: .init(x + 24, 34)); hold([a, b], 1); hold([a], 0.4); hold([a, Finger(id: 3, pos: .init(x + 15, 50))], 1)
    }
    check(worst < 0.01, String(format: "resting anywhere, or putting one finger back somewhere else, goes straight (%.3f)", worst))
    let t = SkiTracker(); var now = 0.0; func at(_ x: Double) -> Double { now += 1 / 60.0; t.update([Finger(id: 1, pos: .init(x, 37)), Finger(id: 2, pos: .init(x + 26, 37))], at: now); return t.advance(to: now).steer }
    for i in 0..<300 { _ = at(40 - Double(i) * 0.01) }; check(abs(at(37)) < 0.08, String(format: "a hand that creeps 3 mm still goes straight (%.3f)", at(37)))
    var held = 0.0; for _ in 0..<180 { held = at(27) }; check(held < -0.3, String(format: "but a held turn stays a turn (%.2f)", held))
}
print("Poles")
do {
    let t = SkiTracker(); var now = 0.0, fired = 0
    func hold(_ f: [Finger], _ s: Double) { for _ in 0..<Int(s * 60) { now += 1 / 60.0; t.update(f, at: now); if t.advance(to: now).poles { fired += 1 } } }
    func pair(_ id: Int) -> [Finger] { [Finger(id: id, pos: .init(46, 37)), Finger(id: id + 1, pos: .init(76, 37))] }
    hold(pair(1), 0.1); hold([], 0.15); hold(pair(3), 0.1); hold([], 0.3); check(fired == 1, "a two-finger double tap takes them out")
    hold(pair(5), 0.1); hold([], 0.8); hold(pair(7), 0.1); hold([], 0.8); check(fired == 1, "two slow taps do not")
    hold(pair(9), 1); hold([], 0.1); hold(pair(11), 1); hold([], 0.2); check(fired == 1, "nor does resting and lifting")
    hold([Finger(id: 21, pos: .init(46, 37))], 0.1); hold([], 0.1); hold([Finger(id: 22, pos: .init(46, 37))], 0.1); hold([], 0.2); check(fired == 1, "nor one finger")
    Snow.slope = 0.2
    let m = SkiMotion(); m.poles.toggle(); var c = SkiControl(); c.down = [true, true]; c.session = 1
    for _ in 0..<300 { m.step(c, dt: 1 / 60.0) }; let slow = m.speed
    check(slow < 4 && slow > 2, String(format: "fingers resting: held to %.1f m/s", slow))
    for n in 0..<4 { c.session = 2 + n; c.down = [true, true]; for i in 0..<15 { c.offset = [.init(0, 15 - Double(i) * 2.2), .init(0, 15 - Double(i) * 2.2)]; m.step(c, dt: 1 / 60.0) }; c.down = [false, false]; for _ in 0..<10 { m.step(c, dt: 1 / 60.0) } }
    check(m.speed > slow + 3 && m.speed < 11, String(format: "four pushes: up to %.1f m/s", m.speed))
    Snow.slope = 0.0; let flat = SkiMotion(); for _ in 0..<1200 { flat.step(SkiControl(), dt: 1 / 60.0) }
    let stopped = flat.speed; flat.poles.toggle(); c.session = 50; c.down = [true, true]; for i in 0..<15 { c.offset = [.init(0, 15 - Double(i) * 2.2), .init(0, 15 - Double(i) * 2.2)]; flat.step(c, dt: 1 / 60.0) }
    check(stopped < 0.5 && flat.speed > 1.2 && flat.speed < 2.5, String(format: "from standing on the flat, one push gives %.1f m/s", flat.speed))
    /// Pushing hard for 25 s, straight down. Returns the dial after 1 s and at the end.
    func race(_ slope: Double) -> (Double, Double) {
        Snow.slope = slope; let m = SkiMotion(); m.poles.toggle(); var c = SkiControl(), early = 0.0
        c.down = [true, true]; c.session = 1; for _ in 0..<300 { m.step(c, dt: 1 / 60.0) }       // held nearly still first
        for i in 0..<1500 {
            let k = i % 43; if k == 0 { c.session = 100 + i }; c.down = [k < 15, k < 15]; c.offset = [.init(0, 15 - Double(k) * 2.2), .init(0, 15 - Double(k) * 2.2)]
            m.step(c, dt: 1 / 60.0); if i == 60 { early = m.shownKPH }
        }
        return (early, m.shownKPH)
    }
    let easy = race(0.28), medium = race(0.40), hard = race(0.50), steep = race(0.61)
    check(easy.0 < 90, String(format: "poles start gently: %.0f km/h shown after a second", easy.0))
    check(easy.1 > 140 && medium.1 > easy.1 && medium.1 > 160 && medium.1 < 185, String(format: "poles help up to about 180: %.0f on an easy slope, %.0f on a medium one", easy.1, medium.1))
    check(hard.1 < 198, String(format: "a hard slope stops short of 200: %.0f", hard.1))
    check(steep.1 > 196, String(format: "only steep hills reach 200: %.0f", steep.1)); Snow.slope = 0.38
}
print("Restart")
do {
    let s = Sim(); s.jump(); s.move(9, A, B, 6); for _ in 0..<15 { s.frame([]) }
    let mid = s.m.airborne && s.e.flip != 0
    s.t.releaseAll(); s.m.restart(); s.e.restart(); let before = s.results.count
    check(mid && !s.m.airborne && s.m.heading == 0 && s.m.z == 0 && s.e.flip == 0 && s.e.cue == nil, "restarting mid-flip puts the skis straight on the snow at the start")
    for _ in 0..<60 { s.frame([]) }
    check(s.results.count == before && s.m.crash == 0, "the abandoned flip does not count as a wipeout")
    s.jump(); s.rotate(A, B); s.rest(21, tap); check(s.results.last?.title == "Backflip", "a trick works normally afterwards")
}

print("Guided test")
do {
    let r = Rig(), g = GuidedTest()
    func go(_ f: [(Int, Double, Double)], _ n: Int = 40) {
        r.t.update(f.map { Finger(id: $0.0, pos: .init($0.1, $0.2)) })
        for _ in 0..<n { r.now += 1 / 60.0; r.t.advance(to: r.now); g.step(r.t, dt: 1 / 60.0) }
    }
    go([], 60); check(g.index == 0, "does not pass with no fingers")
    let home = [(1, 45.0, 37.0), (2, 75.0, 37.0)]
    go(home); go([(1, 20, 37), (2, 50, 37)]); go([(1, 70, 37), (2, 100, 37)]); go([(1, 30, 37), (2, 90, 37)])
    go([(1, 45, 50), (2, 75, 24)]); go([(1, 45, 24), (2, 75, 50)]); go(home, 5)
    go([home[1]]); go([(3, 45, 37), home[1]]); go([(3, 45, 37)]); go([(3, 45, 37), (4, 75, 37)], 200)
    check(g.done && g.passed == 9, "full routine passes \(g.passed)/9")
    check((g.jitterMM ?? 1) < 0.001, "jitter is measured")
}
print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
