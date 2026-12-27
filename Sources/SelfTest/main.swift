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
