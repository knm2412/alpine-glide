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
    r.set([(1, 45.2, 37), (2, 75.2, 37)]); check(r.c.steer > 0.004, "a 0.2 mm move is not swallowed")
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
    let cruise = m.speed; check(cruise > 12 && cruise < 32, String(format: "gravity cruise speed %.1f m/s", cruise))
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
for l in Lesson.all {
    let s = Sim(), school = School(l); var n = 0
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
    let q = Sim(); q.jump(); q.move(9, A, B, 6); for _ in 0..<12 { q.frame([]) }; q.rest(21, tap, 130)
    check(q.results.last?.wipeout == true, "catching far too early does not work")
    let r = Sim(); r.jump(); r.move(9, A, B, 6); for _ in 0..<8 { r.frame([]) }; r.rest(21, tap, 3); r.rotate([], [], swipe: -1); r.rest(31, tap)
    check(r.results.last?.title == "Backflip", "after an early try you can let go and catch again")
    for _ in 0..<200 { n.frame([]) }; check(n.m.crash == 0 && n.m.speed > 4, "you get going again after a wipeout")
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
    Snow.mogul = 0.85; Snow.slope = 0.18; Snow.curve = 0.45
    func ride(_ weave: Double) -> (SkiMotion, MogulRun) {
        let m = SkiMotion(), g = MogulRun(); var c = SkiControl()
        for i in 0..<900 { c.steer = weave * sin(Double(i) / 60 * 2 * .pi / 1.7); m.step(c, dt: 1 / 60.0); g.step(m, dt: 1 / 60.0) }
        return (m, g)
    }
    let a = ride(0.9), b = ride(0)
    check(a.1.streak >= 12, "weaving links turns: \(a.1.streak) in 15 s"); check(b.1.streak == 0, "going straight links none")
    check(a.0.speed > 4 && a.0.speed < 18 && b.0.speed > 4, String(format: "mounds keep speeds sensible: weaving %.0f, straight %.0f m/s", a.0.speed, b.0.speed))
    let s = Sim(); s.jump(); s.rotate(A, B); s.rest(21, tap); check(s.results.last?.title == "Backflip", "tricks can be caught over mounds")
    Snow.mogul = 0; Snow.slope = 0.27; Snow.curve = 1
}
print("Ski jumps")
do {
    Snow.ramp = 1.4; Snow.curve = 0; Snow.bump = 0
    // Rides straight at the first jump, `aside` metres from its middle.
    func ride(_ aside: Double, speed slope: Double = 0.27, thrown: Bool = false, _ fingers: ((SkiMotion, inout SkiControl) -> Void)? = nil) -> (air: Double, height: Double, out: [TrickResult], ramp: Bool) {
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
    for (when, want) in [(1.0, "Backflip"), (0.6, "Wipeout")] {    // a flick, let go, then a catch on time or too early
        let m = SkiMotion(), e = TrickEngine(); var c = SkiControl(), title = ""; Snow.slope = 0.27; m.restart(); c.down = [true, true]; c.session = 1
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
    Snow.ramp = 0; Snow.curve = 1; Snow.bump = 1; Snow.slope = 0.27
}
print("Moguls on trails, and trees")
do {
    Snow.ramp = 1.3; Snow.mogul = 0.6; Snow.patches = true
    let z = stride(from: 0.0, to: -800, by: -0.5).map { $0 }
    let on = z.filter { Snow.moguls($0) > 0 }
    check(on.count > 200 && on.count < z.count / 2, String(format: "mounds come in stretches: %.0f m of every 800 m", Double(on.count) / 2))
    check(on.allSatisfy { let s = Snow.rampAt($0).s; return s > 60 && s < 120 }, "and never on a jump or right where one lands")
    var worst = 0.0
    for curve in [0.4, 1.0, 1.7] {
        Snow.curve = curve; let m = SkiMotion(); m.roam = true; m.restart()
        for _ in 0..<5400 { m.step(SkiControl(), dt: 1 / 60.0); worst = max(worst, abs(m.x - Snow.pathCenter(m.z))) }
    }
    check(worst < 15, String(format: "hands off, the skis stay out of the trees (%.1f m from the middle)", worst))
    func lean(_ roam: Bool) -> Double {
        Snow.curve = 1; let m = SkiMotion(); m.roam = roam; m.restart(); var c = SkiControl(), far = 0.0; c.steer = 0.95
        for _ in 0..<600 { m.step(c, dt: 1 / 60.0); far = max(far, m.x - Snow.pathCenter(m.z)) }; return far
    }
    check(lean(true) > 18 && lean(true) < 60 && lean(false) < 20, String(format: "leaning hard leaves the trail: %.0f m, but %.0f m in lessons", lean(true), lean(false)))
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
