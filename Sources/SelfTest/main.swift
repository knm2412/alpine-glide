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

print("Finger assignment")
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
    check(!m.airborne && m.landed != nil && m.clearance == 0 && v - m.speed < 4, String(format: "power %.1f: %.2f s, %.2f m high, lands at %.1f m/s", power, m.lastAir!.time, m.lastAir!.height, m.landed!))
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
do {
    let r = Rig(), g = GuidedTest(jumps: true)
    func rest() { r.t.update([Finger(id: 1, pos: .init(45, 15)), Finger(id: 2, pos: .init(75, 15))], at: r.now); for _ in 0..<40 { r.now += 1 / 60.0; r.t.advance(to: r.now); g.step(r.t, dt: 1 / 60.0) } }
    rest(); _ = throwFingers(r, vy: 250); g.step(r.t, dt: 0.01); check(g.index == 2, "practice: jump passes"); rest()
    _ = throwFingers(r, vy: 200); g.step(r.t, dt: 0.01); check(g.index == 3, "practice: a small throw does not pass the big jump"); rest()
    _ = throwFingers(r, vy: 600); g.step(r.t, dt: 0.01); rest(); check(g.done, "practice: finishes")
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
