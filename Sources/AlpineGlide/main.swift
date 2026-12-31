import simd
import AppKit
import Metal
import SkiInput

let args = CommandLine.arguments
func opt(_ n: String) -> String? { args.firstIndex(of: n).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

/// Renders without a window: --snapshot out.png [--trail 0-35 | --moguls] [--mood 0-8] [--page 1-7] [--hover id --heat 0-1] [--pose carve|wedge|stagger|lift|glide] [--fp] [--nohud] [--seconds s]
func snapshot(_ path: String) throws {
    let r = try Renderer(), w = World(), g = GameState(), hud = HUD(), W = 2560, H = 1600, dt: Float = 1 / 60
    if let n = opt("--trail").flatMap({ Int($0) }) { g.run = .trail(n); w.setTrail(n); g.grade = Mountain.all[n].grade }
    else if let n = opt("--jump").flatMap({ Int($0) }) { g.run = .jump(n); w.setJump(n); w.restart() }
    else if let n = opt("--wing").flatMap({ Int($0) }) { g.run = .wing(n); w.setWing(n); w.restart() }
    else if args.contains("--training") { g.run = .training; w.setTerrain(.training); w.restart() }
    else if args.contains("--moguls") { w.setTerrain(.hills) } else { w.setTerrain(.freeSki) }
    if let m = opt("--mood") { w.setMood(Int(m)!) }
    w.skyCycle = opt("--lesson") == nil && w.sport == nil; let bot = SportBot(), parkBot = ParkBot()
    w.flag = Flag.all[Int(opt("--flag") ?? "0")!]; w.firstPerson = args.contains("--fp")
    g.profile.coins = 420; g.profile.owned = [0, 1]; g.profile.learned = ["jump", "oneSki", "board-ollie", "board-tailPress"]; g.profile.skin = Int(opt("--skin") ?? "0")!; g.profile.flag = Int(opt("--flag") ?? "0")!
    if args.contains("--best") { g.profile.points = ["La Plagne": 1480, "Whistler Blackcomb": 12960, "Levi": 85]; g.profile.times = ["La Plagne": 98.4, "Levi": 101.2]; g.lastPoints = opt("--best").flatMap { Int($0) }; g.lastBest = g.lastPoints == nil ? nil : 60 }
    if let v = opt("--mine") { g.profile.mine = v.split(separator: ",").map { Int($0)! } }; g.editing = args.contains("--edit"); if args.contains("--numbers") { g.profile.numbers = 1 }; g.profile.ride = args.contains("--board") ? 1 : 0; w.board = g.profile.ride == 1; if let v = opt("--coins") { g.profile.coins = Int(v)! }; if args.contains("--made") { g.profile.made = [[9, 3, 6], [2, 13, 3], [11, 8, 5]] }; w.setSkin(g.profile.design(g.editing ? Skin.draft : g.profile.skin)); if args.contains("--notch") { hud.inset = 46 }
    if let v = opt("--code") { g.code = v == "wrong" ? "" : v; g.codeWrong = v == "wrong" }; g.title = args.contains("--title"); hud.forceTitle = opt("--at").flatMap { Double($0) }
    if g.title || args.contains("--start") || opt("--page") != nil { g.running = false; g.page = Int(opt("--page") ?? "").flatMap { Page(rawValue: $0) }; w.menuPage = g.page != nil } else { g.running = true }
    g.shelf = Int(opt("--shelf") ?? "0")!; hud.scroll = CGFloat(Double(opt("--scroll") ?? "0")!); hud.forceHover = opt("--hover"); hud.forceHeat = CGFloat(Double(opt("--heat") ?? "1")!)
    if args.contains("--lift") { w.startLift(); w.buddy = opt("--buddy").flatMap { Int($0) } }
    let school = opt("--lesson").map { School(Lesson.of(Trick(rawValue: $0)!, board: w.board)) }; if let s = school { g.mode = .lesson(s); if args.contains("--practice") { s.skipDemo() } }
    if args.contains("--paused") { g.running = false; g.paused = true; g.pauseSettings = args.contains("--settings") }
    r.renderScale = Double(opt("--scale") ?? "0.75")!
    let x = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false); x.usage = [.renderTarget, .shaderRead]; x.storageMode = .shared
    let tex = r.device.makeTexture(descriptor: x)!, frames = Int(Double(opt("--seconds") ?? "6")! * 60), pose = opt("--pose") ?? "carve"
    var gpu = 0.0, handAt = 0.0
    var noseLow = 9 as Float, noseIn = 0
    let online = opt("--online").map { OnlineDemo($0, g) }; if g.online.racing { w.restart(); w.motion.feel = .init() }
    for i in 0..<frames {
        let t = Double(i) / 60, s = sin(t * 1.5) * 17
        var f = [Finger(id: 1, pos: .init(46, 37)), Finger(id: 2, pos: .init(76, 37))]
        if i > 10 {
            switch pose {
            case "carve": f[0].pos.x += s; f[1].pos.x += s; f[0].pos.y += s * 0.25; f[1].pos.y -= s * 0.25
            case "tree": let v = min(max(t - 1.5, 0), 1) * 26; f[0].pos.x += v; f[1].pos.x += v
            case "flag": let r = Snow.rampAt(w.motion.z), v = flagSteer(w.motion, max(r.s > Snow.rampLength ? r.k + 1 : r.k, 0)); f[0].pos.x += v; f[1].pos.x += v
            case "trail": let v = i > 30 ? trailSteer(w.motion) : 0; f[0].pos.x += v; f[1].pos.x += v
            case "poles": if i == 30 { w.tracker.doubleClicked() }; let v = trailSteer(w.motion) * 0.6, q = Double(i % 50) / 50; if i > 60 { for n in 0..<2 { f[n].pos += .init(v, q < 0.6 ? 20 - q * 70 : 0) }; if q > 0.7 { f = [] } else { f = f.map { Finger(id: $0.id + i / 50 * 10, pos: $0.pos) } } }
            case "park": f = parkBot.fingers(w, jump: Int(opt("--jumplane") ?? "0")!, rail: Int(opt("--raillane") ?? "0")!)
            case "penguins": if i > frames - 110, let d = w.penguins.trio(0).dropFirst().first { w.motion.place((i == frames - 109 ? d.x - 1.2 : w.motion.x, d.z + Double(opt("--off") ?? "4.5")!), heading: 0.2, speed: 0.01) }
            case "rail":
                let g = Snow.rails(near: w.motion.z).first { $0.local(w.motion.x, w.motion.z).t < 2 }.map { ($0, $0.local(w.motion.x, w.motion.z)) }
                let v = w.motion.rail != nil ? railSteer(w.motion) : w.motion.airborne ? 0 : g.map { $0.1.t > -45 ? min(max((atan2(-$0.1.side, 9) + $0.0.bearing - w.motion.heading) * 110, -26), 26) : trailSteer(w.motion) } ?? trailSteer(w.motion)
                handAt += min(max(v - handAt, -1.8), 1.8); f[0].pos.x += handAt; f[1].pos.x += handAt
            case "ramp":   // steer for the nearest jump
                let m = w.motion, r = Snow.rampAt(m.z), k = max(r.s > Snow.rampLength ? r.k + 1 : r.k, 0), off = Snow.pathCenter(m.z - 12) + Snow.rampSide(k) - m.x
                let v = min(max((atan2(off, 12) - m.heading) * 60, -26), 26); f[0].pos.x += v; f[1].pos.x += v
            case "look": let v = Double(opt("--turn") ?? "0")! * min(t / 1.5, 1), u = Double(opt("--tilt") ?? "0")! * min(t / 1.5, 1); for n in 0..<2 { f[n].pos += .init(v, u) }; if args.contains("--one") { f.removeLast() }
            case "brakeR": let k = min(t, 1); f[0].pos.x += 12 * k - 11 * min(max(t - 1, 0), 1); f[1].pos.x += 12 * k + 11 * min(max(t - 1, 0), 1)
            case "wedge": f[0].pos.x -= 11; f[1].pos.x += 11
            case "stagger": f[0].pos.y += 14; f[1].pos.y -= 14
            case "jump":   // throw 0.12 s long, --ago seconds before the picture is taken
                let k = i - (frames - Int(Double(opt("--ago") ?? "0.6")! * 60) - 7)
                if k >= 7 { f = [] } else if k > 0 { f[0].pos.y += Double(k) * 7; f[1].pos.y += Double(k) * 7 }
            case "wreck": let k = i - (frames - 110); if k > 30 && k < 38 { f = f.map { Finger(id: $0.id + 10, pos: $0.pos - .init(0, Double(k - 30) * 3)) } } else if k > 6 { f = [] } else if k > 0 { f[0].pos.y += Double(k) * 7; f[1].pos.y += Double(k) * 7 }
            case "lift": if i > frames - 60 { f.removeFirst() }
            default: break
            }
        }
        if w.sport != nil { f = opt("--stunt").flatMap { n in let q = n.split(separator: ",").map { Double($0)! }; return bot.stunt(w, at: 3, swipe: SIMD2(q[0], q[1])) } ?? bot.fingers(w); if let r = w.tricks.result { print("trick:", r.title, r.points, r.wipeout) }; if i == frames - 1, let g = w.wing { print("wing: tricks \(g.tricked), crash \(w.motion.crash), stunt \(g.stunt as Any), flip \(w.tricks.flip)") } }
        if let s = school { s.step(w.motion, w.tricks.cue, dt: Double(dt)); if !args.contains("--practice") { f = s.demoFingers } }
        if args.contains("--end"), i == 40, w.trail != nil { let z = -(Snow.shape.length - 12); w.motion.place((Snow.pathCenter(z), z), heading: 0, speed: 15); w.tricks.addScore(1240) }      // just above the finish
        if let q = opt("--hop").flatMap({ Double($0) }), i == Int(q * 60) { w.restart() }      // gets off the lift early
        if args.contains("--focus") && i == frames - 60 { w.toggleFocus() }; w.runFocus(1 / 60)
        if let q = opt("--crash").flatMap({ Double($0) }), i == Int(q * 60) { w.tricks.hitTree(w.motion) }
        w.tracker.update(f, at: t); w.step(w.tracker.advance(to: t), dt: dt); school?.saw(w.tricks.result)
        online?.step(w, Double(dt))
        if args.contains("--nose"), i > 60, w.motion.rail == nil, w.motion.crash == 0 { noseLow = min(noseLow, w.noseGap); if w.noseGap < 0 { noseIn += 1 }; if i == frames - 1 { print(String(format: "nose: lowest %.3f m, in the snow for %d of %d frames", noseLow, noseIn, frames)) } }
        if let q = opt("--watch") { let o = (opt("--from") ?? "9,2,-9").split(separator: ",").map { Float($0)! }; w.watchLift(top: q == "top", from: F3(o[0], o[1], o[2])) }
        if i > frames - 130 {
            let a = CACurrentMediaTime(); r.draw(w, to: tex, wait: true)
            if i > frames - 60 { gpu += CACurrentMediaTime() - a }
        }
    }
    // --bench: frames sent back to back, as fast as the Mac can draw them.
    if args.contains("--bench") {
        for q in ["none", "snow", "near", "wide", "trees", "patch", "mount", "ao", "light", "ssr", "none"] where args.contains("--parts") {
            r.skip = [q]; for _ in 0..<30 { r.draw(w, to: tex) }; r.draw(w, to: tex, wait: true)
            let a = CACurrentMediaTime(); for _ in 0..<49 { r.draw(w, to: tex) }; r.draw(w, to: tex, wait: true)
            print(String(format: "without %@: %.1f ms", q, (CACurrentMediaTime() - a) / 50 * 1000))
        }
        r.skip = []; for _ in 0..<60 { r.draw(w, to: tex) }; r.draw(w, to: tex, wait: true)
        let a = CACurrentMediaTime(); for _ in 0..<239 { r.draw(w, to: tex) }; r.draw(w, to: tex, wait: true)
        let s = (CACurrentMediaTime() - a) / 240; print(String(format: "best %.1f ms on the GPU,", r.best), terminator: " "); print(String(format: "bench %.1f ms a frame, %.0f fps at %.2fx", s * 1000, 1 / s, r.renderScale)); return
    }
    if let p = online?.placing, !p.isEmpty { print(p) }
    print(String(format: "trail time %.1f, finished %d", w.trailTime, w.finished ? 1 : 0))
    print("rail", w.motion.rail.map { "\($0.kind)" } ?? "-", "poles", w.motion.poles.out, "clear", w.motion.clearance)
    print(String(format: "z %.1f, off trail %.1f, flags hit %d, bend %.2f, crash %.2f, last %@", w.motion.z, w.motion.x - Snow.pathCenter(w.motion.z), w.flagHits, w.flagBend, w.motion.crash, w.lastTrick?.result.title ?? "-"))
    print(String(format: "CPU+GPU %.1f ms/frame at %.2fx, speed %.1f m/s", gpu / 59 * 1000, r.renderScale, w.motion.speed))
    var px = [UInt8](repeating: 0, count: W * H * 4)
    tex.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    if !args.contains("--nohud") {
        ctx.scaleBy(x: 2, y: 2); NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        if args.contains("--notch") { NSColor.black.setFill(); CGRect(x: W / 4 - 90, y: H / 2 - 32, width: 180, height: 32).fill() }
        hud.draw(CGSize(width: W / 2, height: H / 2), w, g, Metrics())
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!); try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

/// --targets: a decent but imperfect computer skier takes one run down every mountain, on the real physics. These become the times to beat.
/// It sees the trail a fifth of a second late, wanders a little, and pushes with its poles only to get going.
func targets() {
    let part = opt("--part").flatMap { Int($0) }      // one of four, to share the work
    for (n, q) in Mountain.all.enumerated() where part.map({ n % 4 == $0 }) ?? true {
        let w = World(); w.setTrail(n); w.skyCycle = true; w.restart(); let m = w.motion
        var t = 0.0, seen = [Double](repeating: 0, count: 12), falls = 0, down = false, hand = 0.0; w.tracker.doubleClicked(); let dt = 1 / 60.0
        while !w.finished && t < 600 {
            t += dt; seen.append(trailSteer(m)); let want = min(max(seen.removeFirst() * 0.9 + 2.2 * sin(t * 1.9 + Double(n)) + 1.4 * sin(t * 4.3), -28), 28)
            hand += min(max(want - hand, -3), 3); let v = hand      // no faster than a hand can slide, or it reads as a flick
            var f = [Finger(id: 1, pos: .init(46 + v, 37)), Finger(id: 2, pos: .init(76 + v, 37))]
            if t < 7 {
                let i = Int(t * 60), p = Double(i % 50) / 50
                f = p > 0.7 ? [] : f.map { Finger(id: $0.id + i / 50 * 10, pos: $0.pos + .init(-v * 0.4, p < 0.6 ? 20 - p * 70 : -22)) }
            } else if m.poles.out { w.tracker.doubleClicked() }
            w.tracker.update(f, at: t); w.step(w.tracker.advance(to: t), dt: Float(dt)); w.runFocus(dt)
            if m.crash > 0 && !down { falls += 1 }; down = m.crash > 0
        }
        print(String(format: "\"%@\": %.1f,   // %@, %d m, %.0f m/s, %d falls%@", q.name, w.trailTime, q.grade.rawValue, q.length, Double(q.length) / w.trailTime, falls, w.finished ? "" : " NOT FINISHED")); fflush(stdout)
    }
}

/// --sports: the computer player takes three jumps on every hill and one flight down every course.
func sports() {
    for (n, s) in JumpSite.all.enumerated() where !args.contains("--wings") {
        var line = "\(s.name) K\(Int(s.hill.k)):"
        for a in 0..<4 {
            let w = World(), b = SportBot(); w.setJump(n); w.restart(); w.jumper!.seed = Double(a) * 7.3 + 1; b.late = [0, 0.04, -0.06, 0.1][a]; var t = 0.0, top = 0.0
            while w.jumper!.phase != .done && t < 60 { t += 1 / 60.0; w.tracker.update(b.fingers(w), at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60); if w.jumper!.phase == .running { top = w.motion.speed } }
            let r = w.jumper!.result; line += String(format: "  %.1f m q%.2f %.0f km/h %.1f s %.1f pts%@%@", r?.metres ?? -1, w.jumper!.takeoff?.quality ?? -1, top * 3.6, w.motion.lastAir?.time ?? 0, r?.points ?? 0, r?.telemark == true ? " T" : "", r?.fell == true ? " FELL" : "")
        }
        print(line); fflush(stdout)
    }
    for (n, s) in WingSite.all.enumerated() where opt("--only").map({ Int($0)! == n }) ?? true {
        let w = World(), b = SportBot(); w.setWing(n); w.restart(); var t = 0.0, falls = 0, air = 0.0, high = 0.0
        while !w.finished && t < 400 { t += 1 / 60.0; w.tracker.update(b.fingers(w), at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60); if args.contains("--trace"), Int(t * 60) % 20 == 0, t < 22 { let g = w.wing!, i = g.marks.firstIndex(of: .ahead).map { s.line.rings[$0] }; print(String(format: "%5.1f s%6.1f v%5.1f path%6.2f brake%5.2f steer%5.2f head%5.2f x%6.1f up%5.1f  ring s%5.0f x%6.1f up%4.1f hits %d", t, w.along, w.motion.speed, g.path, g.brake, w.tracker.control.steer, w.motion.heading, w.motion.x - Snow.pathCenter(w.motion.z), w.motion.clearance, i?.s ?? 0, i?.x ?? 0, i?.up ?? 0, g.hits)) }; if w.sportFell { falls += 1 }; if w.motion.airborne { air += 1 / 60 }; high = max(high, w.motion.clearance) }
        print(String(format: "\"%@\": %d,   // %d of %d rings, %.0f s, %.0f%% in the air, up to %.0f m, %.0f s skimming, %d falls", s.name, w.wing!.score, w.wing!.hits, s.line.rings.count, w.trailTime, air / t * 100, high, w.wing!.skimmed, falls)); fflush(stdout)
    }
}
/// --apart: every ski trick there is, and hard steering, measuring how deep the skis get inside each other, first as posed and then kept apart.
func skisApart() {
    let v = MeshBuilder.ski().map { $0.pos.xyz }; print("a ski is", v.reduce(v[0]) { simd_min($0, $1) }, "to", v.reduce(v[0]) { simd_max($0, $1) })
    var bad = 0; let dt = 1 / 60.0
    func run(_ name: String, _ frames: Int, _ setup: (World) -> Void, _ fingers: @escaping (World, Int) -> [Finger]) {
        var worst: [Float] = [0, 0], jump: [Float] = [0, 0]
        for (k, on) in [false, true].enumerated() {
            World.apart = on; let w = World(); w.setTerrain(.freeSki); w.restart(); setup(w); var last: F3?
            for i in 0..<frames {
                w.tracker.update(fingers(w, i), at: Double(i) * dt); w.step(w.tracker.advance(to: Double(i) * dt), dt: Float(dt)); if w.ride != nil { continue }
                worst[k] = max(worst[k], Apart.depth(w.skiMat[0], w.skiMat[1])); let q = w.skiMat[1].columns.3.xyz - w.skiMat[0].columns.3.xyz; if let l = last { jump[k] = max(jump[k], length(q - l)) }; last = q
            }
        }
        let ok = worst[1] < 0.004 && jump[1] < jump[0] + 0.09; if !ok { bad += 1 }
        print(String(format: "%@ %@: %.1f cm inside each other before, %.1f cm now, most movement in a frame %.1f cm before, %.1f now", ok ? "ok  " : "FAIL", name, worst[0] * 100, max(worst[1], 0) * 100, jump[0] * 100, jump[1] * 100))
    }
    for l in Lesson.all { var s = School(l); run(l.trick.name, 700, { _ in s = School(l) }) { w, i in s.step(w.motion, w.tricks.cue, dt: dt); return s.phase == .demo ? s.demoFingers : [Finger(id: 900, pos: .init(46, 37)), Finger(id: 901, pos: .init(76, 37))] } }
    func pair(_ l: SIMD2<Double>, _ r: SIMD2<Double>) -> [Finger] { [Finger(id: 1, pos: l), Finger(id: 2, pos: r)] }
    let two = { pair(.init(46, 37), .init(76, 37)) }
    run("Full snowplow", 300, { _ in }) { _, i in let k = min(Double(i) / 60, 1) * 14; return i < 20 ? two() : pair(.init(46 - k, 37), .init(76 + k, 37)) }
    run("Fingers squeezed together", 300, { _ in }) { _, i in let k = min(Double(i) / 60, 1) * 12; return i < 20 ? two() : pair(.init(46 + k, 37), .init(76 - k, 37)) }
    run("Hard turns", 600, { _ in }) { _, i in let k = sin(Double(i) / 25) * 28; return i < 20 ? two() : pair(.init(46 + k, 37 + k / 2), .init(76 + k, 37 - k / 2)) }
    for (n, q) in [SIMD2(40.0, 0), .init(0, -40), .init(30, 30), .init(-30, 30), .init(30, -30)].enumerated() { var b = SportBot(); run("Parachute trick \(n + 1)", 700, { b = SportBot(); $0.setWing(2); $0.restart() }) { w, _ in b.stunt(w, at: 3, swipe: q) ?? b.fingers(w) } }
    for h in [0, 18] { var b = SportBot(); run("Ski jump at \(JumpSite.all[h].name)", 900, { b = SportBot(); $0.setJump(h); $0.restart(); $0.jumper!.seed = 8.3 }) { w, _ in b.fingers(w) } }
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED")
}
/// --parks: the computer player rides 1.7 km of the training park for every pair of lanes. Add --board for the snowboard.
func parks() {
    for board in [args.contains("--board")] { for jump in -1...1 { for rail in -1...1 {
        let w = World(), b = ParkBot(), m = w.motion; w.board = board; w.setTerrain(.training); w.skyCycle = true; w.restart()
        var t = 0.0, jumps = 0, onto = 0, slid = 0, falls = 0, missed = 0, far = 0.0, was = false, met: [Int] = [0, 0, 0]; b.dodge = !args.contains("--blind")
        var trace: [String] = []
        while w.runDistance < 1700 && t < 300 && !w.finished {
            t += 1 / 60.0; w.tracker.update(b.fingers(w, jump: jump, rail: rail), at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60)
            if m.tookOff != nil && m.offRamp { jumps += 1 }; let on = m.rail != nil && !m.onRamp; if on && !was { onto += 1 }; was = on
            if let r = m.railed, r.metres > r.rail.kind.length - 1.5 { slid += 1 }; if args.contains("--trace"), Int(t * 60) % 8 == 0 { let d = w.penguins.near(m.z, 1).first { $0.z < m.z + 3 }; trace.append(String(format: "%.1f to go %.1f, x %.1f head %.2f steer %.2f air %d roll %.1f | penguin %.1f facing %.2f", t, m.z - (d?.z ?? 0), m.x - Snow.pathCenter(m.z), m.heading, w.tracker.control.steer, m.airborne ? 1 : 0, m.rolling, (d?.x ?? 0) - Snow.pathCenter(d?.z ?? 0), d?.facing ?? 0)); if trace.count > 20 { trace.removeFirst() } }
            if m.missed { missed += 1 }; if w.penguins.news == .hit { print(trace.joined(separator: "\n")) }; if let n = w.penguins.news { met[n == .hit ? 0 : n == .over ? 1 : 2] += 1 }; if w.tricks.result?.wipeout == true { falls += 1 }; far = max(far, abs(m.x - Snow.pathCenter(m.z)))
        }
        print(String(format: "%@ jump %2d rail %2d: %d jumps, on %d rails, %d to the end, %d missed, %d falls, %.0f s, %.0f m from the middle at most, penguins hit %d, jumped %d, close %d", board ? "board" : "skis ", jump, rail, jumps, onto, slid, missed, falls, t, far, met[0], met[1], met[2]))
    } } }
}
/// --edges: a snowboard leaning over in a turn, lying down in a eurocarve or braking sideways never cuts its edge deep into the snow.
func edges() {
    var bad = 0
    for (name, move) in [("Turning", { (t: Double) in (sin(t * 1.5) * 26, 0.0, 0.0) }), ("Hard left", { t in (-26 * min(t * 2, 1), 0, 0) }), ("Hard right", { t in (26 * min(t * 2, 1), 0, 0) }), ("Eurocarve", { t in (sin(t) * 20, -24, 0) }), ("Braking", { t in (0, 0, 13 * min(t, 1)) })] as [(String, (Double) -> (Double, Double, Double))] {
        let w = World(); w.board = true; w.setTerrain(.freeSki); w.skyCycle = false; w.restart(); var worst: Float = -1, most: Float = 0
        for i in 0..<900 {
            let t = Double(i) / 60, m = move(max(t - 0.5, 0)); w.tracker.update([Finger(id: 1, pos: .init(61 + m.0 + m.2, 52 + m.1)), Finger(id: 2, pos: .init(61 + m.0 - m.2, 24 + m.1))], at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60)
            if !w.motion.airborne && w.motion.rail == nil && w.motion.crash == 0 && i > 40 { let lean = abs(sin(w.skiGPU[0].w)); most = max(most, lean); if lean > 0.25 { worst = max(worst, w.dug(w.skiMat[0])) } }
        }
        let ok = worst < 0.02 && most > 0.25; if !ok { bad += 1 }; print(ok ? "  ok   " : "  FAIL ", String(format: "%@: edge at most %.1f cm into the snow, leaning up to %.0f degrees", name, worst * 100, asin(min(most, 1)) * 57.3))
    }
    // Ski jumping: from the landing to the stop, the tips stay on top of the snow on every hill.
    var low: Float = 9, at = "", landings = 0
    for n in JumpSite.all.indices {
        let w = World(), b = SportBot(); w.setJump(n); w.restart()
        for i in 0..<2400 { let t = Double(i) / 60; w.tracker.update(b.fingers(w), at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60); guard let j = w.jumper else { break }; if w.motion.landed != nil { landings += 1 }
            if j.phase == .landed && w.motion.crash == 0 && w.tipGap < low { low = w.tipGap; at = JumpSite.all[n].name }; if j.phase == .done { break } }
    }
    let up = low > 0 && landings == JumpSite.all.count; if !up { bad += 1 }; print(up ? "  ok   " : "  FAIL ", String(format: "Ski Jumping: %d landings, tips at least %.1f cm above the snow (lowest at %@)", landings, low * 100, at))
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED")
}
/// --ends: a crash ends a run in Training, keeps its metres and stops the skis. Starting again clears it, and crashes elsewhere end nothing.
func ends() {
    var bad = 0; func say(_ ok: Bool, _ s: String) { if !ok { bad += 1 }; print(ok ? "  ok   " : "  FAIL ", s) }
    for (name, t) in [("Training", Terrain.training), ("Free Ski", .freeSki)] {
        let w = World(), b = ParkBot(), m = w.motion; w.setTerrain(t); w.skyCycle = true; w.restart(); var t = 0.0, ended = 0
        func go(_ s: Double) { for _ in 0..<Int(s * 60) { t += 1 / 60.0; w.tracker.update(name == "Training" ? b.fingers(w, jump: 0, rail: 0) : [], at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60); if w.finishedNow { ended += 1 } } }
        go(5); say(!w.finished, "\(name): still going after 5 s"); let at = w.runDistance; w.tricks.hitTree(m); go(6)
        if name == "Training" {
            say(w.finished && ended == 1, "Training: one crash ends it, once"); say(abs(w.reached - at) < 2, String(format: "Training: %.0f m kept, crashed at %.0f m", w.reached, at)); say(m.speed < 0.5 && w.wasted < 0.3, String(format: "Training: skis stopped, %.1f m/s, and the card is showing", m.speed))
            w.restart(); go(2); say(!w.finished && w.reached > 3 && w.reached < at, String(format: "Training: starting again counts from zero, %.0f m after 2 s", w.reached))
        } else { say(!w.finished && ended == 0, "\(name): a crash does not end it") }
    }
    // Drifting off the side of a rail's ramp while still steering is not a trick.
    var turned = 0, flown = 0; for i in 0..<24 {
        let w = World(), m = w.motion; w.setTerrain(.freeSki); w.skyCycle = true; w.restart(); var t = 0.0, hand = 0.0, was = false
        while t < 24 { t += 1 / 60.0; hand += min(max((m.rail != nil || m.airborne ? 24 * sin(t * 2 + Double(i)) : trailSteer(m)) - hand, -2), 2)
            w.tracker.update([Finger(id: 1, pos: .init(46 + hand, 37)), Finger(id: 2, pos: .init(76 + hand, 37))], at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60); if m.airborne && !was { flown += 1 }; was = m.airborne; if w.tricks.busy { turned += 1; break } }
    }
    say(turned == 0 && flown > 24, "Rails: steering never turns into a trick by itself, \(turned) of 24 runs, \(flown) times in the air")
    // Penguins: only touching one counts.
    func pass(_ off: Double) -> Bool? {
        let w = World(), b = ParkBot(), m = w.motion; w.setTerrain(.training); w.skyCycle = true; w.restart(); var t = 0.0, met = false
        while t < 20 {
            t += 1 / 60.0; w.tracker.update(b.fingers(w, jump: 0, rail: 0), at: t)
            if let q = w.penguins.trio(0).last, m.z - q.z < 1.5, m.z > q.z { if m.airborne { return nil }; met = true; m.hillChanged(centerShift: q.x + off - m.x) }
            w.step(w.tracker.advance(to: t), dt: 1 / 60); if w.tricks.result?.title == "Hit the penguins" { return true }; if met, m.z < Penguins.line(0) - 2 { return false }
        }
        return nil
    }
    let near = ([0.0, 0.3, 0.55, 0.62, 0.8] as [Double]).map { ($0, pass($0)) }; for (d, hit) in near { say(hit == (d < 0.4), String(format: "Penguins: passing %.2f m from the middle of one: ", d) + (hit.map { $0 ? "hit" : "missed it" } ?? "never got there")) }
    // Mounds: straight down must not work from any line, and weaving must.
    func hills(_ x: Double, weave: Double?) -> (falls: Int, hits: Int, brushes: Int, metres: Double, turns: Int) {
        let w = World(), m = w.motion; w.setTerrain(.hills); w.skyCycle = true; w.restart(); m.hillChanged(centerShift: x); var t = 0.0, falls = 0, hits = 0, brushes = 0, hand = 0.0
        for _ in 0..<1800 {
            t += 1 / 60.0; let line = (atan2(x + Snow.pathCenter(m.z - 8) - m.x, 8) - m.heading) * 80; let want: Double; if let q = weave { want = moundSteer(m, wide: q) } else { want = min(max(line, -26), 26) }; hand += min(max(want - hand, -4), 4)
            w.tracker.update([Finger(id: 1, pos: .init(46 + hand, 37)), Finger(id: 2, pos: .init(76 + hand, 37))], at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60)
            if m.thump != nil { hits += 1 }; if m.brushed { brushes += 1 }; if w.tricks.result?.wipeout == true { falls += 1 }
        }
        return (falls, hits, brushes, w.runDistance, w.moguls.best)
    }
    for x in stride(from: -2.0, through: 2.0, by: 0.5) { let r = hills(x, weave: nil); say(r.falls == 0 && r.hits > 10, String(format: "Hills: straight down %.1f m from the middle: %d falls, %d hits, %.0f m in 30 s", x, r.falls, r.hits, r.metres)) }
    let tries = ([0.6, 0.7, 0.8, 1.0] as [Double]).map { ($0, hills(0, weave: $0)) }; for (a, r) in tries { print(String(format: "        weaving %.1f of the way over: %d falls, %d hits, %d bumps, %.0f m, %d turns linked", a, r.falls, r.hits, r.brushes, r.metres, r.turns)) }
    say(tries.allSatisfy { $0.1.falls == 0 && ($0.0 < 0.75 || $0.1.hits < 5) }, "Hills: weaving gets through")
    // A jump thrown anywhere among the mounds must really get into the air.
    var short = 0; for i in 0..<40 {
        let w = World(), m = w.motion; w.setTerrain(.hills); w.skyCycle = true; w.restart(); var c = SkiControl(); c.down = [true, true]; for _ in 0..<(150 + i * 2) { w.step(c, dt: 1 / 60) }
        c.jump = 0.5; w.step(c, dt: 1 / 60); c.jump = nil; var up = 0; while m.airborne && up < 300 { w.step(c, dt: 1 / 60); up += 1 }; if up < 30 { short += 1 }
    }
    say(short == 0, "Hills: a jump works from anywhere, \(short) of 40 cut short")
    // Jumping over mounds while still swinging left and right: nothing should turn or tip. A real flick must still spin.
    for board in [false, true] { for flick in [false, true] {
        var jumps = 0, spins = 0, tip: Float = 0, turn: Float = 0
        for at in stride(from: 3.0, through: 5.0, by: 0.125) {
            let w = World(), m = w.motion; w.board = board; w.setTerrain(.hills); w.skyCycle = true; w.restart(); var first: (F3, F3)?, air = false, spun = false
            for i in 0..<Int((at + 1.6) * 60) {
                let t = Double(i) / 60, since = t - at, x = (since < 0 ? moundSteer(m) : sin(since * 2 * .pi / 1.3 + 1) * 22) + (flick && since > 0.34 ? min((since - 0.34) * 420, 34) : 0), up = since > 0 ? min(since * 700, 60) : 0
                let id = since > 0.12 ? 10 : 1; var f = [Finger(id: id, pos: .init(46 + x, since > 0.12 ? 37 : 37 + up)), Finger(id: id + 1, pos: .init(76 + x, since > 0.12 ? 37 : 37 + up))]
                if board { f[0].pos = .init(60 + x, f[0].pos.y + 14); f[1].pos = .init(60 + x, f[1].pos.y - 14) }
                if since > 0.12 && since < 0.24 { f = [] }
                w.tracker.update(f, at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60)
                if m.airborne && since > 0 && m.crash == 0 {
                    let q = w.skiMat[0], fwd = -normalize(q.columns.2.xyz), top = normalize(q.columns.1.xyz); if m.airTime > 0.12 && first == nil { first = (fwd, top) }
                    if let g = first, m.airTime < 0.75 { tip = max(tip, acos(min(dot(top, g.1), 1))); turn = max(turn, acos(min(dot(normalize(F3(fwd.x, 0, fwd.z)), normalize(F3(g.0.x, 0, g.0.z))), 1))) }
                    air = true; if abs(w.tricks.spin) > 0.1 { spun = true }
                }
            }
            if air { jumps += 1 }; if spun { spins += 1 }
        }
        let what = (board ? "board" : "skis") + (flick ? ", flicked" : ", only weaving")
        if flick { say(jumps > 10 && spins * 10 > jumps * 7, "Over mounds, \(what): \(spins) spins in \(jumps) jumps") }
        else { say(jumps > 10 && spins == 0 && tip < 0.30 && turn < 0.12, String(format: "Over mounds, %@: %d spins in %d jumps, turned %.0f degrees, tipped %.0f degrees at most", what, spins, jumps, turn * 57.3, tip * 57.3)) }
    } }
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED")
}
/// Every ski design, worked out by the graphics chip and by the menu, must come out the same. --paints
func paints() throws {
    let d = MTLCreateSystemDefaultDevice()!, url = Bundle.main.url(forResource: "Shaders", withExtension: "metal") ?? Bundle.module.url(forResource: "Shaders", withExtension: "metal")!
    let extra = """

    kernel void paintTest(device float4 *out [[buffer(0)]], constant float4 *c [[buffer(1)]], constant int2 &k [[buffer(2)]], uint i [[thread_position_in_grid]]) {
        float u = (float(i % 61) + 0.37) / 61 - 0.5, v = (float(i / 61) + 0.41) / 701 - 0.5;
        out[i] = k.y == 1 ? boardPaint(k.x, u * 0.29, v * 1.56, c[0].rgb, c[1].rgb) : skiPaint(k.x, u * 0.12, v * 1.74, c[0].rgb);
    }
    """
    let lib = try d.makeLibrary(source: String(contentsOf: url, encoding: .utf8) + extra, options: nil), pipe = try d.makeComputePipelineState(function: lib.makeFunction(name: "paintTest")!), queue = d.makeCommandQueue()!, count = 61 * 701, out = d.makeBuffer(length: count * 16)!
    var bad = 0
    func check(_ ok: Bool, _ t: String) { if !ok { bad += 1 }; print(ok ? "  ok   " : "  FAIL ", t) }
    let names = Set(Skin.all.map(\.name)), shelved = Skin.kinds.flatMap(\.skins)
    check(names.count == Skin.all.count && Set(shelved).count == Skin.all.count && shelved.count == Skin.all.count && Skin.shelves[0].skins.count == Skin.all.count, "\(Skin.all.count) designs, each on one shelf, no name twice")
    check(Set(Skin.all.map { "\($0.left) \($0.right) \($0.pattern)" }).count == Skin.all.count, "no two look the same")
    for s in Skin.all { for board in [0, 1] {
        var c = [F4(s.left, 1), F4(s.right, 1)], k = SIMD2<Int32>(Int32(s.pattern), Int32(board)); let b = queue.makeCommandBuffer()!, e = b.makeComputeCommandEncoder()!
        e.setComputePipelineState(pipe); e.setBuffer(out, offset: 0, index: 0); e.setBytes(&c, length: 32, index: 1); e.setBytes(&k, length: 8, index: 2)
        e.dispatchThreads(MTLSize(width: count, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1)); e.endEncoding(); b.commit(); b.waitUntilCompleted()
        let px = out.contents().bindMemory(to: F4.self, capacity: count); var off = 0, shown: Float = 0, odd = 0
        for i in 0..<count {
            let u = (Float(i % 61) + 0.37) / 61 - 0.5, v = (Float(i / 61) + 0.41) / 701 - 0.5, m = board == 1 ? s.boardPaint(u * 0.29, v * 1.56) : Skin.paint(s.pattern, u * 0.12, v * 1.74, s.left)
            let a = px[i].xyz * min(max(px[i].w, 0), 1), b = m.c * min(max(m.g, 0), 1); if length(a - b) > 0.05 { off += 1 }; shown += min(max(m.g, 0), 1); if !(length(b) < 4) { odd += 1 }
        }
        let share = Double(off) / Double(count), lit = shown / Float(count)
        if share > 0.01 || odd > 0 || lit < 0.05 { check(false, String(format: "%@ on %@: %.2f%% differ, %.0f%% coloured, %d odd", s.name, board == 1 ? "snowboard" : "skis", share * 100, lit * 100, odd)) }
    } }
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
}
if args.contains("--paints") { try paints() }
if args.contains("--parks") { parks(); exit(0) }
if args.contains("--apart") { skisApart(); exit(0) }
if args.contains("--sports") { sports(); exit(0) }
if args.contains("--targets") { targets(); exit(0) }
if args.contains("--sounds") { rideSounds(); exit(0) }
if args.contains("--edges") { edges(); exit(0) }
if args.contains("--ends") { ends(); exit(0) }
if args.contains("--types") { rideTypes(); exit(0) }
if args.contains("--rivals") { rivals(); exit(0) }
if args.contains("--speeds") { speeds(); exit(0) }
if args.contains("--boost") { boostTest(); exit(0) }
if args.contains("--bots") { bots() }
if let p = opt("--snapshot") {
    do { try snapshot(p) } catch { print("FAILED:", error); exit(1) }
} else {
    let app = NSApplication.shared, delegate = App()
    app.setActivationPolicy(args.contains("--autoplay") ? .accessory : .regular); app.delegate = delegate; app.run()
}
