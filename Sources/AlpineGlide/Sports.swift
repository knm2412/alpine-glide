import Foundation
import simd
import SkiInput

enum Sport { case jump(Int), wing(Int) }

/// Jumping hills that exist, by their K point and hill size, from small to large. The slopes around them are the game's own.
struct JumpSite {
    var name: String, country: String, hill: JumpHill, terrain: Terrain
    private static func j(_ n: String, _ c: String, _ k: Double, _ hs: Double, _ mood: Int, _ trees: Float, _ height: Float, _ seed: Float) -> JumpSite {
        let h = JumpHill(k: k, size: hs)
        return JumpSite(name: n, country: c, hill: h, terrain: Terrain(mood: mood, slope: 0, curve: 0, bump: 1.2, shape: TrailShape(amp1: 0, len1: 90, amp2: 0, len2: 40, width: k > 170 ? 14 : 11, length: h.length, phase: 0), trees: trees, peak: F4(height, seed, 0, 0)))
    }
    static let all: [JumpSite] = [
        j("Practice Hill", "Start here", 50, 56, 7, 0.75, 0.60, 3), j("Ljubno", "Slovenia", 85, 94, 5, 0.95, 0.70, 9),
        j("Râșnov", "Romania", 90, 97, 0, 0.90, 0.80, 17), j("Hinterzarten", "Germany", 95, 108, 7, 0.95, 0.40, 26),
        j("Seefeld", "Austria", 99, 109, 1, 0.80, 1.20, 14), j("Lake Placid", "New York, USA", 115, 128, 4, 0.90, 0.50, 34),
        j("Lahti", "Finland", 116, 130, 8, 0.85, 0.30, 39), j("Innsbruck", "Austria", 120, 128, 1, 0.60, 1.40, 43),
        j("Oslo", "Norway", 120, 134, 6, 0.85, 0.35, 50), j("Oberstdorf", "Germany", 120, 137, 5, 0.85, 1.15, 57),
        j("Ruka", "Finland", 120, 142, 2, 0.80, 0.35, 62), j("Sapporo", "Japan", 123, 137, 5, 0.70, 0.50, 22),
        j("Lillehammer", "Norway", 123, 140, 8, 0.90, 0.45, 31), j("Trondheim", "Norway", 124, 138, 2, 0.90, 0.40, 69),
        j("Zakopane", "Poland", 125, 140, 0, 0.90, 0.90, 47), j("Engelberg", "Switzerland", 125, 140, 7, 0.70, 1.35, 74),
        j("Garmisch", "Germany", 125, 142, 0, 0.80, 1.30, 78), j("Bischofshofen", "Austria", 125, 142, 2, 0.85, 1.05, 83),
        j("Pyeongchang", "South Korea", 125, 142, 6, 0.60, 0.55, 87), j("Whistler", "Canada", 125, 142, 3, 0.95, 1.10, 92),
        j("Willingen", "Germany", 130, 147, 4, 0.95, 0.40, 53), j("Kulm", "Austria", 200, 235, 0, 0.85, 1.10, 96),
        j("Vikersund", "Norway", 200, 240, 6, 0.90, 0.50, 66), j("Planica", "Slovenia", 200, 240, 1, 0.80, 1.25, 71),
    ]
}
/// Real mountains, from gentle to steep. The courses on them are the game's own.
struct WingSite {
    var name: String, country: String, terrain: Terrain, steps: Double, line: RingLine
    var length: Int { Int(terrain.shape.length) }
    /// What the computer pilot scored in one flight.
    var target: Int { Self.targets[name] ?? 1000 }
    private static func w(_ n: String, _ c: String, _ mood: Int, _ slope: Double, _ steps: Double, _ length: Double, _ trees: Float, _ height: Float, _ seed: Float) -> WingSite {
        let k = Double(seed), shape = TrailShape(amp1: 26, len1: 120 + k * 0.4, amp2: 8, len2: 61, width: 30, length: length, phase: k)
        return WingSite(name: n, country: c, terrain: Terrain(mood: mood, slope: slope, curve: 1, bump: 2.0, shape: shape, trees: trees, peak: F4(height, seed, 0, 0)), steps: steps, line: RingLine(length: length, width: 30, seed: k))
    }
    static let all: [WingSite] = [
        w("Valfréjus", "France", 1, 0.42, 8, 1500, 0.50, 1.1, 8), w("Livigno", "Italy", 5, 0.42, 9, 1600, 0.10, 0.9, 12),
        w("La Clusaz", "France", 0, 0.43, 10, 1600, 0.60, 0.9, 23), w("Gudauri", "Georgia", 7, 0.44, 11, 1700, 0.05, 1.2, 19),
        w("Bansko", "Bulgaria", 4, 0.44, 12, 1800, 0.70, 0.8, 5), w("Les Arcs", "France", 1, 0.45, 12, 1800, 0.35, 1.2, 31),
        w("Las Leñas", "Argentina", 0, 0.46, 13, 1900, 0.00, 1.3, 27), w("Åre", "Sweden", 8, 0.46, 14, 1900, 0.45, 0.5, 41),
        w("Bariloche", "Argentina", 7, 0.47, 14, 2000, 0.55, 1.0, 50), w("Mürren", "Switzerland", 1, 0.48, 15, 2000, 0.30, 1.6, 16),
        w("Verbier", "Switzerland", 5, 0.48, 16, 2000, 0.25, 1.4, 35), w("Voss", "Norway", 3, 0.48, 17, 2100, 0.65, 0.7, 29),
        w("Tignes", "France", 0, 0.49, 17, 2100, 0.00, 1.2, 38), w("Queenstown", "New Zealand", 4, 0.50, 18, 2200, 0.10, 1.1, 44),
        w("Revelstoke", "Canada", 3, 0.50, 19, 2200, 0.80, 1.1, 55), w("Riksgränsen", "Sweden", 8, 0.50, 20, 2300, 0.00, 0.8, 58),
        w("Val d'Isère", "France", 6, 0.51, 20, 2300, 0.20, 1.3, 61), w("Stubai", "Austria", 1, 0.51, 21, 2400, 0.00, 1.3, 67),
        w("Girdwood", "Alaska, USA", 2, 0.52, 22, 2400, 0.45, 1.2, 63), w("Wanaka", "New Zealand", 4, 0.53, 22, 2500, 0.05, 1.0, 72),
        w("Courmayeur", "Italy", 7, 0.54, 23, 2500, 0.30, 1.5, 84), w("Portillo", "Chile", 1, 0.54, 24, 2600, 0.00, 1.4, 88),
        w("Chamonix", "France", 1, 0.55, 25, 2600, 0.15, 1.5, 79), w("Valdez", "Alaska, USA", 2, 0.56, 26, 3000, 0.00, 1.5, 93),
    ]
    static let targets = [
        "Valfréjus": 1403, "Livigno": 1618, "La Clusaz": 1594, "Gudauri": 1789, "Bansko": 1911, "Les Arcs": 1778,
        "Las Leñas": 2028, "Åre": 1787, "Bariloche": 2025, "Mürren": 1549, "Verbier": 1517, "Voss": 1733,
        "Tignes": 1476, "Queenstown": 1375, "Revelstoke": 1583, "Riksgränsen": 1300, "Val d'Isère": 1386, "Stubai": 1261,
        "Girdwood": 1084, "Wanaka": 962, "Courmayeur": 801, "Portillo": 917, "Chamonix": 871, "Valdez": 928,
    ]
}

extension World {
    func setJump(_ i: Int) { let s = JumpSite.all[i]; setTerrain(s.terrain); Snow.jump = s.hill; sport = .jump(i) }
    func setWing(_ i: Int) { let s = WingSite.all[i]; setTerrain(s.terrain); Snow.steps = s.steps; sport = .wing(i) }
    var jumpSite: JumpSite? { if case .jump(let i) = sport { return JumpSite.all[i] }; return nil }
    var wingSite: WingSite? { if case .wing(let i) = sport { return WingSite.all[i] }; return nil }
    /// A fresh attempt, called by restart().
    func startSport() {
        skyCycle = false; wingRoll = 0; ringNews = nil; origin = .zero
        if let s = jumpSite {
            let j = JumpRun(s.hill); j.seed = Double(Int.random(in: 1...900)) / 10; jumper = j; motion.flier = j; motion.place((0, -1.6), heading: 0, speed: 0); viewPitch = -0.60
            var r = RNG(41); crowd = (0..<26).map { n in
                let side: Double = n % 2 == 0 ? -1 : 1; return (side * (s.terrain.shape.width + 1.5 + 5 * Double(r.next())), -(s.hill.sizeAt + s.hill.k * 0.25 + Double(r.next()) * (s.hill.k * 0.6 + 20)), n)
            }
        } else if let s = wingSite { let w = WingRun(s.line); wing = w; motion.flier = w; viewPitch = -0.35; crowd = [] }
    }

    func stepSport(_ c: SkiControl, _ dt: Float, _ fingerDt: Double? = nil) {
        guard let flier = motion.flier, dt > 0 else { return }
        sportFell = false; let from = SIMD2(motion.x, motion.z), before = motion.crash
        motion.step(c, dt: Double(dt))
        if let w = wing {
            stunts(w, c, Double(dt), fingerDt); finishedNow = false; treeSafe = max(treeSafe - dt, 0)
            if !finished {
                if along > Self.startLine { trailTime += Double(dt) }
                if along >= Snow.shape.length { finished = true; finishedNow = true }
                if !w.fallen && treeSafe == 0 && hitsTree(from) { w.hit(motion); treeSafe = 4 }
            }
            if let n = w.news { ringNews = (n.text, n.points, time) }
        }
        if before == 0 && motion.crash > 0 { sportFell = true }
        if jumper != nil && (motion.landed != nil || motion.tookOff != nil) { tracker.recenter() }
        let hurt: Float = motion.crash > 0.25 ? 1 : 0; wasted += (hurt - wasted) * easing(hurt > 0 ? 9 : 5, dt)
        let o = SIMD2(floor(motion.x / Self.window), floor(motion.z / Self.window)) * Self.window
        if o != origin {
            let d = F3(Float(origin.x - o.x), Float(origin.y - o.y) * Float(Snow.slope), Float(origin.y - o.y)); for i in spray.indices { spray[i].p += d }; origin = o
        }
        _ = flier; pose(c, dt)
    }

    /// Tricks under the parachute. A jump frees the fingers for them, and steering comes back once both fingers rest on the pad.
    private func stunts(_ w: WingRun, _ c: SkiControl, _ dt: Double, _ fingerDt: Double?) {
        if w.fallen { if tricks.busy || tricks.enabled { tricks.restart() }; tricks.enabled = false; stuntRest = 0; return }
        let on = w.stunt != nil; tricks.enabled = on; tricks.step(c, motion, dt: dt, fingerDt: fingerDt)
        if let k = tricks.mark { lastMark = (k, time) }
        func pay() { if let r = tricks.result, !(r.tricks.count == 1 && r.tricks[0].isJump) { if r.wipeout { w.hit(motion); treeSafe = 4 } else { w.award(r.points, r.title) } } }
        if on { pay() }; guard on, !w.fallen else { return }
        let calm = c.down[0] && c.down[1] && !tricks.busy; stuntRest = calm ? stuntRest + (fingerDt ?? dt) : 0
        if !motion.airborne || calm && tricks.caught || stuntRest > 0.45 || !tricks.busy && w.stunt! > 2.2 { tricks.finishAir(motion); pay(); w.endStunt(); stuntRest = 0; tracker.recenter() }
    }

    /// How far to raise a ski so that all of it rests on the snow. The middle may sink in a little, but the tip and tail stay on top, however the hill bends.
    private func rest(_ p: F3, _ f: F3, _ up: F3, _ long: Float) -> Float {
        var need: Float = 0
        for k in -8...8 { let z = Float(k) / 8 * 0.86, q = p + f * (z * long) + up * Self.baseHeight(z, board), end: Float = simd_smoothstep(0.35, 0.75, abs(z)); need = max(need, height(q.x, q.z) - 0.055 * (1 - end) + 0.012 * end - q.y) }
        return min(need, 0.8)
    }
    /// The curve of the base, turned up at the tip. z runs towards the front.
    static func baseHeight(_ z: Float, _ board: Bool) -> Float { if board { return MeshBuilder.boardShape(z * 0.9).y }; let t = max((z - 0.6125) / 0.2625, 0); return 0.12 * t * t }
    /// How far the front of either ski is above the snow, for tests.
    var tipGap: Float { (0..<(board ? 1 : 2)).map { s in let z: Float = board ? 0.76 : 0.86, q = skiMat[s] * F4(0, Self.baseHeight(board ? z / 0.9 : z, board), -z, 1); return q.y - height(q.x, q.z) }.min()! }
    private func pose(_ c: SkiControl, _ dt: Float) {
        let x = Float(motion.x - origin.x), z = Float(motion.z - origin.y), yaw = Float(motion.heading), clear = Float(motion.clearance), air = motion.airborne
        let F = F3(sin(yaw), 0, -cos(yaw)), R = F3(cos(yaw), 0, sin(yaw)); focus = F3(x, height(x, z), z)
        let pitch = Float(jumper?.pitch ?? wing?.pitch ?? 0), bank = Float(jumper != nil ? (jumper!.lean.x * 0.5) : (wing?.bank ?? 0)), open = Float(jumper?.open ?? 0)
        let crash = Float(motion.crash / 1.4), wreck = crash * crash, tumble = jumper?.lost == true && air ? Float(motion.airTime) * 5 : 0
        let P = focus + F3(0, clear + 0.02, 0), long: Float = jumper != nil ? (board ? 1.12 : 1.38) : 1
        let wanted = Float(jumper != nil && (jumper!.telemark || jumper!.phase == .landed) ? clamp(c.offset[0].y - c.offset[1].y, -30, 30) * 0.012 : 0)
        telemark += (wanted - telemark) * easing(12, dt); let split = telemark
        let Y0 = F3(0, 1, 0), hub = P + Y0 * 2.6, turning = wing != nil && !wing!.fallen
        let whole = simd_quatf(angle: Float(tricks.flip) * 2 * .pi, axis: R) * simd_quatf(angle: Float(tricks.cork) * 2 * .pi, axis: normalize(F + F3(0, -1.1, 0))) * simd_quatf(angle: board ? Float(tricks.roll) * 2 * .pi : 0, axis: F)
        let rig: simd_quatf? = turning ? whole : nil; stuntTurn = rig ?? simd_quatf(angle: 0, axis: Y0)
        func grabY(_ side: Float) -> Float { board ? Float(tricks.spread) * 0.55 + Float(tricks.daffy) * 1.35 : side * (Float(tricks.spread) * 0.50 - Float(tricks.cross) * 0.62) }
        func grabP(_ side: Float) -> Float { board ? Float(tricks.cross) * 0.14 - Float(tricks.spread) * 0.42 + Float(tricks.noseGrab - tricks.tailGrab) * 0.62 : -side * Float(tricks.daffy) * 0.75 }
        func grabE(_ side: Float) -> Float { board ? Float(tricks.spread) * 0.75 - Float(tricks.cross) * 0.60 : 0 }
        func y0(_ v: Float) -> Float { v }
        var faces = F3()
        for s in 0..<(board ? 1 : 2) {
            let side: Float = board ? 0 : s == 0 ? -1 : 1, off = c.offset[s]
            let wide = jumper != nil ? 0.17 + open * 0.10 : 0.17 + (air ? 0 : Float(clamp(off.x, -30, 30)) * side * 0.003), y = yaw + (board ? open * 0.22 + wreck * 1.4 : side * (open * 0.24 + wreck * 1.4)) + (wing != nil ? bank * 0.15 : 0)
            let f0 = F3(sin(y), 0, -cos(y)), r0 = F3(cos(y), 0, sin(y)); var p = P + R * (side * (wide + wreck * 0.5)) + F * (split * -side)
            var f: F3, up: F3
            if air { f = normalize(f0 * cos(pitch + tumble) + F3(0, sin(pitch + tumble), 0)); up = normalize(cross(r0, f)) }
            else {
                let a = p + f0 * 0.65, b = p - f0 * 0.65, ha = height(a.x, a.z), hb = height(b.x, b.z); p.y = (ha + hb) / 2 - (jumper?.phase == .running || jumper?.phase == .gate ? 0.0 : 0.055)
                f = normalize(F3(f0.x, (ha - hb) / 1.3, f0.z)); up = normalize(cross(r0, f)); p.y += rest(p, f, up, long)
            }
            let e = air ? bank * 0.8 - side * open * 0.45 : bank * 0.6, r = normalize(cross(f, up)), rr = r * cos(e) - up * sin(e), uu = up * cos(e) + r * sin(e)
            if let q = rig {      // tricks: the skis turn about themselves, then everything turns together
                let own = simd_quatf(angle: -Float(tricks.shove) * 2 * .pi, axis: uu) * simd_quatf(angle: board ? 0 : Float(tricks.roll) * 2 * .pi, axis: f)
                let y = simd_quatf(angle: -Float(tricks.spin) * 2 * .pi - grabY(side), axis: up) * simd_quatf(angle: grabP(side), axis: r) * simd_quatf(angle: grabE(side), axis: f)
                let tuck: Double = tricks.cross + tricks.noseGrab + tricks.tailGrab, pulled: Float = Float(tricks.spread) * 0.34 + Float(tuck) * 0.26
                let over: Float = s == 1 ? abs(sin(Float(tricks.shove) * .pi)) * 0.26 : 0
                p.y += pulled * (board ? 1 : 0.3) + over
                p = P + simd_quatf(angle: -Float(tricks.spin) * 2 * .pi, axis: Y0).act(p - P); p = hub + q.act(p - hub)
                let t = q * y * own; faces += (q * y).act(uu); skiMat[s] = basis(t.act(rr), t.act(uu), t.act(-f), p); skiGPU[s] = F4(p.x, p.z, y0(yaw), e); skiDown[s] = clear < 0.03 ? 1 : 0; continue
            }
            faces += uu; skiMat[s] = basis(rr, uu, -f * long, p); skiGPU[s] = F4(p.x, p.z, y, e); skiDown[s] = clear < 0.03 && (jumper?.phase == .landed || jumper?.phase == .done || wing != nil) ? 1 : 0
        }
        keepApart(up: faces, flying: air, dt); oneBoard()
        if let p = motion.tookOff, jumper != nil { burst(60 + Int(80 * p), 1.4, F, R) }
        if let v = motion.landed { burst(140 + Int(v * 70), 1.4 + Float(v) * 0.5, F, R); dipV -= Float(v) * 0.42 }
        if motion.crash > 1.3 { burst(260, 3.4, F, R) }
        updateSpray(edge: air ? 0 : bank, wedge: jumper?.phase == .landed && jumper!.hill.slope(Snow.start - motion.z) < 0.12 ? 0.8 : 0, R: R, F: F, dt: dt)
        poleMat = []; props(P, F, R, dt); sportCamera(P, F, R, pitch, dt)
    }

    /// The wing overhead, the rings ahead, and the people watching a jump.
    private func props(_ P: F3, _ F: F3, _ R: F3, _ dt: Float) {
        sportParts = [[], []]
        if let w = wing, let s = wingSite {
            wingRoll += (Float(w.bank) - wingRoll) * easing(9, dt)
            let down = w.fallen ? Float(1 - motion.crash / 1.4) * 1.1 : 0, tip = -0.05 + Float(w.pitch) * 0.55 + 0.10 * Float(w.brake) - down      // it surges ahead in a dive and hangs back under brake
            let q = simd_quatf(angle: -wingRoll, axis: -F) * simd_quatf(angle: tip, axis: R), sway = 0.02 * sin(time * 2.1)
            let u = simd_quatf(angle: sway, axis: F).act(q.act(F3(0, 1, 0))), f = q.act(F), r = normalize(cross(f, u)), hue = [F3(0.86, 0.10, 0.04), F3(0.02, 0.32, 0.78), F3(0.90, 0.42, 0.01), F3(0.42, 0.05, 0.55)][Int(s.terrain.peak.y) % 4]
            sportParts[0] = [Inst(m: basis(stuntTurn.act(r), stuntTurn.act(u), stuntTurn.act(-f), P + F3(0, 2.6, 0) - stuntTurn.act(F3(0, 2.6, 0))), color: F4(hue, 1))]
            for (i, g) in s.line.rings.enumerated() {
                let Z = Snow.start - g.s; guard Z < motion.z + 12, Z > motion.z - 460 else { continue }
                let X = Snow.pathCenter(Z) + g.x, px = Float(X - origin.x), pz = Float(Z - origin.y), b = Float(Snow.bearing(Z)), k = Float(RingLine.radius)
                let tint = w.marks[i] == .hit ? F3(0.05, 0.75, 0.22) : w.marks[i] == .missed ? F3(0.45, 0.05, 0.05) : F3(1.0, 0.50, 0.02)
                sportParts[1].append(Inst(m: basis(F3(cos(b), 0, sin(b)) * k, F3(0, k, 0), F3(-sin(b), 0, cos(b)) * k, F3(px, height(px, pz) + Float(g.up), pz)), color: F4(tint, 1)))
            }
        } else if let j = jumper {
            chairs[14] = []; chairs[5] = []; let cheer: Float = j.phase == .flying || j.phase == .landed ? 1 : 0.15
            let coats: [F3] = [F3(0.02, 0.48, 0.56), F3(0.85, 0.42, 0.02), F3(0.72, 0.04, 0.24), F3(0.80, 0.68, 0.06), F3(0.10, 0.18, 0.70), F3(0.75, 0.75, 0.78)]
            for q in crowd {
                let x = Float(q.x - origin.x), z = Float(q.z - origin.y), hop = abs(sin(time * 5.5 + Float(q.tone) * 1.9)) * 0.16 * cheer
                let f = normalize(F3(q.x > 0 ? -1 : 1, 0, 0.75)), r = normalize(cross(F3(0, 1, 0), f)), m = basis(r, F3(0, 1, 0), f, F3(x, height(x, z) + 0.955 + hop, z))
                chairs[14].append(Inst(m: m, color: F4(coats[q.tone % 6], 1)))
                chairs[5].append(Inst(m: m * basis(F3(1, 0, 0), F3(0, 1, 0), F3(0, 0, 1), F3(0, 0.66, -0.10)), color: F4(coats[(q.tone / 2 + 2) % 6], Float(q.tone * 7 % 10) / 10)))
            }
            // The judges' hut beside the landing.
            let hz = -(j.hill.lip + j.hill.k * 0.45), hx = -(Snow.shape.width + 7), x = Float(hx - origin.x), z = Float(hz - origin.y)
            chairs[16] = [Inst(m: basis(F3(0, 0, -1.5), F3(0, 1.7, 0), F3(1.5, 0, 0), F3(x, height(x, z) + 1.2, z)), color: F4(0.7, 0.03, 0.03, 1))]
        }
    }

    private func sportCamera(_ P: F3, _ F: F3, _ R: F3, _ pitch: Float, _ dt: Float) {
        view += ((firstPerson ? 1 : 0) - view) * easing(7, dt); if motion.crash == 0 { camYaw += (Float(motion.heading) * 0.9 - camYaw) * easing(5, dt) }
        dipV += (-dip * 130 - dipV * 15) * dt; dip = max(dip + dipV * dt, -0.45)
        let C = F3(sin(camYaw), 0, -cos(camYaw)), flying = motion.airborne, Y = F3(0, 1, 0); var back: Float = 3.3, high: Float = 1.7, aim: Float = pitch, wide: Float = 56
        if let j = jumper {
            // Above and behind in flight, tipped down so the K line and the landing stay in view.
            if flying { back = 4.6; high = 2.0; aim = -0.50 } else if j.phase == .gate { back = 2.6; high = 1.9; aim = -0.42 } else if j.phase == .landed || j.phase == .done { back = 4.2; high = 1.9 } else { aim = pitch * 0.92 }
            wide = 58 + min(Float(motion.speed), 30) * 0.45
        } else if let w = wing { back = 9.5; high = 4.4; aim = clamp01(Float(w.pitch) * 0.55 - 0.16, -0.62, 0.05); wide = 64 + min(Float(motion.speed), 26) * 0.35 }
        viewPitch += (aim - viewPitch) * easing(jumper != nil ? 4.5 : 3, dt)
        let D = C * cos(viewPitch) + Y * sin(viewPitch), fresh = camBack == 0
        camBack += (back - camBack) * easing(3, dt); camHigh += (high - camHigh) * easing(3, dt); if fresh { camBack = back; camHigh = high }
        var e3 = P - D * camBack + Y * (camHigh + dip * 0.6); e3.y = max(e3.y, height(e3.x, e3.z) + 0.7)
        let e1 = P + Y * (1.5 + dip) - C * 0.2, ahead: Float = jumper != nil ? 7 : 12, over: Float = jumper != nil ? 0.4 : 2.6, low: Float = jumper != nil && flying ? 0.3 : 0.9, q = viewPitch * (jumper != nil ? 1 : 0.8)
        let l3 = P + D * ahead + Y * over, d1 = C * cos(q) + Y * sin(q), l1 = e1 + d1 * 5 - Y * low
        eye = mix(e3, e1, t: view); fwd = normalize(mix(l3, l1, t: view) - eye)
        camRoll += ((wing != nil ? wingRoll * mixf(0.22, 0.6, view) : 0) - camRoll) * easing(6, dt)
        let r = normalize(cross(fwd, Y)), u = cross(r, fwd); right = r * cos(camRoll) - u * sin(camRoll); self.up = cross(right, fwd); tanY = tan(mixf(wide, 74, view) * .pi / 360)
    }
    private func clamp01(_ v: Float, _ a: Float, _ b: Float) -> Float { min(max(v, a), b) }
}

/// Moves two fingers the way a decent player would, for tests, pictures and the scores to beat.
final class SportBot {
    private var thrown = -1, id = 1, t = 0.0, seen = [SIMD2<Double>](repeating: .zero, count: 8)
    var telemark = true, late = 0.0
    func fingers(_ w: World, dt: Double = 1 / 60) -> [Finger] {
        t += dt; var o = SIMD2(0.0, 0.0), split = 0.0
        if let j = w.jumper {
            switch j.phase {
            case .gate: o.y = t > 0.6 ? min((t - 0.6) * 60, 14) : 0
            case .running:
                if thrown < 0 && j.toLip < 0.20 - late { thrown = 0; }
                if thrown >= 0 { thrown += 1; if thrown > 7 { id = 11; return [] }; o.y = Double(thrown) * 7 } else { o.y = -4 }
            case .flying:
                if w.motion.airTime < 0.35 { return [] }
                let was = last ?? j.lean, rate: SIMD2<Double> = (j.lean - was) / dt; seen.append(j.lean * -26 - rate * 8); last = j.lean; o = seen.removeFirst(); o = simd_clamp(o, SIMD2(repeating: -24), SIMD2(repeating: 24))
                if telemark && w.motion.clearance < 5 && w.motion.climb < 0 { split = 9 }
            case .landed, .done: split = 0
            }
        } else if let g = w.wing, let s = w.wingSite {
            let m = w.motion, n = g.marks.firstIndex(of: .ahead).map { s.line.rings[$0] }, Z = n.map { Snow.start - $0.s } ?? m.z - 40, X = Snow.pathCenter(Z) + (n?.x ?? 0), d = max(m.z - Z, 6)
            let H = Snow.bumps(X, Z) + Snow.slope * Z + (n?.up ?? 3) - 1.2, y = Snow.bumps(m.x, m.z) + Snow.slope * m.z + m.clearance
            let turn = atan2(X - m.x, d) - m.heading, tilt = atan2(H - y, d) - g.path
            seen.append(SIMD2(clamp(turn * 110, -22, 22), clamp(-tilt * 34, -6, 11))); o = seen.removeFirst()
        }
        return [Finger(id: id, pos: SIMD2(46, 37) + o + SIMD2(0, split)), Finger(id: id + 1, pos: SIMD2(76, 37) + o - SIMD2(0, split))]
    }
    private var last: SIMD2<Double>?

    /// Throw, one swipe, let go and catch, starting `at` seconds in. Nil when the pilot should steer.
    func stunt(_ w: World, at: Double, swipe: SIMD2<Double>) -> [Finger]? {
        let q = t - at; guard q > 0, swiped < 99 else { return nil }; t += 1 / 60
        func put(_ p: SIMD2<Double>, _ id: Int) -> [Finger] { [Finger(id: id, pos: SIMD2(46, 37) + p), Finger(id: id + 1, pos: SIMD2(76, 37) + p)] }
        if q < 0.4 { return put(SIMD2(0, -22), 500) }; if q < 0.5 { return put(SIMD2(0, -22 + (q - 0.4) * 550), 500) }
        if q < 0.7 { return [] }; if q < 0.8 { return put(swipe * ((q - 0.7) * 10 - 0.5), 510) }
        if swiped == 0 { if let c = w.tricks.cue, c.closing > 0.97 { swiped = 1; done = q } ; return swiped == 1 ? put(.zero, 520) : [] }
        if q > done + 0.8 { swiped = 99; id = 520 }; return put(.zero, 520)
    }
    private var swiped = 0, done = 0.0
}

extension MeshBuilder {
    /// A ram-air wing 7.6 m across on its lines, above a control bar. The skis are at the bottom, and -z is forward.
    static func wing() -> [Vert] {
        var m = MeshBuilder(); let cells = 26, per = 5, n = cells * per, R: Float = 4.5, half: Float = 0.94, hub: Float = 1.6
        // Around one rib: top from the nose back to the tail, then the underside forward again.
        let top: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(0.012, 0.045), SIMD2(0.05, 0.090), SIMD2(0.14, 0.130), SIMD2(0.30, 0.145), SIMD2(0.50, 0.120), SIMD2(0.72, 0.070), SIMD2(1, 0.0)]
        let low: [SIMD2<Float>] = [SIMD2(0.72, -0.012), SIMD2(0.45, -0.028), SIMD2(0.20, -0.035), SIMD2(0.05, -0.030), SIMD2(0, 0)], loop = top + low
        func at(_ i: Int, _ q: SIMD2<Float>) -> F3 {
            let u = Float(i) / Float(n) * 2 - 1, a = u * half, c = 1.95 * sqrt(max(1 - pow(abs(u), 2.6) * 0.78, 0.05)), puff = 0.55 + 0.45 * pow(abs(sin(Float(i) / Float(per) * .pi)), 0.6)
            let o = F3(sin(a), cos(a), 0); return F3(0, hub, 0) + o * (R - 0.25 * u * u + q.y * c * puff) + F3(0, 0, (q.x - 0.34) * c + 0.16 * u * u)
        }
        for i in 0..<n { for k in 0..<loop.count - 1 {
            func v(_ i: Int, _ k: Int) -> Vert {
                let a = at(max(i - 1, 0), loop[k]), b = at(min(i + 1, n), loop[k]), c = at(i, loop[max(k - 1, 0)]), d = at(i, loop[min(k + 1, loop.count - 1)])
                return Vert(pos: F4(at(i, loop[k]), 21), nrm: F4(normalize(cross(d - c, b - a)), Float(i) / Float(per)))
            }
            let q = [v(i, k), v(i + 1, k), v(i + 1, k + 1), v(i, k + 1)]; m.tri(q[0], q[1], q[2]); m.tri(q[0], q[2], q[3])
        } }
        // Lines gather twice on the way down to the ends of the bar.
        for side: Float in [-1, 1] {
            let hand = F3(side * 0.30, 1.25, -0.30)
            for g in 0..<3 {
                let mid = at(n / 2 + Int(side * (Float(g) * 0.30 + 0.20) * Float(n / 2)), SIMD2(0.4, -0.03)), knot = mix(hand, mid, t: 0.62); m.tube(hand, knot, 0.009, 5, sides: 5)
                for k in 0..<2 { for c: Float in [0.10, 0.55] {
                    let i = n / 2 + Int(side * (Float(g) * 0.30 + 0.12 + Float(k) * 0.15) * Float(n / 2)); m.tube(knot, at(i, SIMD2(c, -0.03)), 0.006, 5, sides: 4)
                } }
            }
        }
        m.tube(F3(-0.33, 1.25, -0.30), F3(0.33, 1.25, -0.30), 0.018, 5); m.tube(F3(-0.33, 1.25, -0.30), F3(-0.16, 1.25, -0.30), 0.024, 10); m.tube(F3(0.33, 1.25, -0.30), F3(0.16, 1.25, -0.30), 0.024, 10)
        return m.v
    }
    /// A hoop one unit in radius, facing up the hill.
    static func ring() -> [Vert] {
        var m = MeshBuilder(); let n = 56, k = 10, r: Float = 0.078
        func v(_ i: Int, _ j: Int) -> Vert { let a = Float(i) / Float(n) * 2 * .pi, b = Float(j) / Float(k) * 2 * .pi, o = F3(cos(a), sin(a), 0), d = o * cos(b) + F3(0, 0, sin(b)); return Vert(pos: F4(o + d * r, i % 14 < 11 ? 10 : 8), nrm: F4(d, 0)) }
        for i in 0..<n { for j in 0..<k {
            let q = [v(i, j), v(i + 1, j), v(i + 1, j + 1), v(i, j + 1)].map { w -> Vert in var w = w; w.pos.w = i % 14 < 11 ? 10 : 8; return w }; m.tri(q[0], q[1], q[2]); m.tri(q[0], q[2], q[3])
        } }
        return m.v
    }
}
