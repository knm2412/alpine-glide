import AppKit
import simd
import SkiInput

/// A pretend player with its own world, skiing down by itself.
final class OnlineBot {
    let o: Online, w = World(); var hand = 0.0, clock = 0.0, lean = 0.0,      // lean: skis a little to one side, for a different line
        board: Bool, skin: Skin
    init(_ name: String, board: Bool, skin: Int) { o = Online(saves: false, name: name); self.board = board; self.skin = Skin.all[skin]; o.types = [skin % 3, skin % 3]; w.board = board }
    func start(_ slot: Int, of n: Int) { w.skyCycle = true; w.restart(); w.motion.feel = RideType.all[o.type(board ? 1 : 0)].feel; clock = 0; w.motion.place((w.motion.x + (Double(slot) - Double(n - 1) / 2) * min(1.5, 9 / Double(n)), w.motion.z), heading: 0, speed: 8); w.step(w.tracker.advance(to: 0), dt: 0) }
    func step(_ dt: Double) {
        clock += dt; let want = min(max(trailSteer(w.motion) + lean, -28), 28); hand += min(max(want - hand, -3), 3)
        let f = board ? [Finger(id: 1, pos: .init(60 + hand, 50)), Finger(id: 2, pos: .init(60 + hand, 24))] : [Finger(id: 1, pos: .init(46 + hand, 37)), Finger(id: 2, pos: .init(76 + hand, 37))]
        w.tracker.frontBack = board; w.tracker.update(f, at: clock); w.step(w.tracker.advance(to: clock), dt: Float(dt))
    }
}

/// --types: every kind of ski and board down a few mountains with the same computer skier. They must finish close together.
func middle(_ a: [Double]) -> Double { let b = a.sorted(), n = b.count; return n % 2 == 1 ? b[n / 2] : (b[n / 2 - 1] + b[n / 2]) / 2 }
func rideTypes() {
    let trails = [8, 2, 16, 21, 26, 34, 40, 42], part = opt("--part").flatMap { Int($0) }; var bad = 0, whole = [Double](repeating: 0, count: 6)
    for (n, i) in trails.enumerated() where part.map({ n % 4 == $0 }) ?? true {
        var times: [Double] = [], crashes: [Int] = []
        for k in 0..<6 {
            var each: [Double] = [], falls = 0
            for wobble in 0..<8 {      // on eight lines, and the middle one counts, so that crashes do not decide it
                let b = OnlineBot("", board: k > 2, skin: 0), w = b.w; w.setTrail(i); b.o.types = [k % 3, k % 3]; b.start(1, of: 3); var t = 0.0; b.lean = (Double(wobble) - 3.5) * 1.2; var down = false
                while !w.finished && t < 400 { b.step(Online.pace(w) / 60); t += 1 / 60; let d = w.motion.crash > 0; if d && !down { falls += 1 }; down = d }; each.append(t)
            }
            times.append(middle(each)); crashes.append(falls)
        }
        let lo = times.min()!, hi = times.max()!, ok = hi / lo < 1.08; whole = zip(whole, times).map { $0 + $1 }; if !ok { bad += 1 }
        print(ok ? "  ok   " : "  FAIL ", Mountain.all[i].name, times.map { String(format: "%.1f", $0) }.joined(separator: " "), String(format: "s, %.1f%% apart", (hi / lo - 1) * 100), "crashes", crashes); fflush(stdout)
    }
    // One trail may suit one kind, or trip up the computer skier. Over all of them together they must be close.
    let apart = whole.max()! / whole.min()! - 1; if apart > 0.05 { bad += 1 }; print(apart > 0.05 ? "  FAIL " : "  ok   ", String(format: "All of these together: %.1f%% apart", apart * 100))
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED")
}

/// --speeds [--wind 0.018] [--boardwind 0.96]: what the speedometer shows on skis and on a board, straight down and on trails.
func speeds() {
    if let v = opt("--wind").flatMap({ Double($0) }) { SkiMotion.wind = v }; if let v = opt("--boardwind").flatMap({ Double($0) }) { SkiMotion.boardWind = v }
    for i in [2, 8, 21, 40] {
        var line = Mountain.all[i].name.padding(toLength: 12, withPad: " ", startingAt: 0)
        for board in [false, true] {
            let b = OnlineBot("", board: board, skin: 0), w = b.w; w.setTrail(i); b.start(1, of: 3); w.motion.feel = nil; var t = 0.0, sum = 0.0, top = 0.0, falls = 0, down = false
            while !w.finished && t < 400 { b.step(1 / 60); t += 1 / 60; let v = w.motion.shownKPH; sum += v; top = max(top, v); let d = w.motion.crash > 0; if d && !down { falls += 1 }; down = d }
            line += String(format: "   %@ %.1f s, usually %.0f km/h, top %.0f, %d falls", board ? "board" : "skis", t, sum / t / 60, top, falls)
        }
        print(line); fflush(stdout)
    }
}

/// --rivals: how smoothly another player is drawn when messages come late, unevenly or in bursts, as they do over Wi-Fi.
func rivals() {
    var seed: UInt64 = 7; func chance() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
    var bad = 0
    for (name, lag, uneven, every, stall) in [("steady", 0.04, 0.01, 1e9, 0.0), ("Wi-Fi", 0.06, 0.06, 5.0, 0.25), ("bad Wi-Fi", 0.10, 0.12, 3.0, 0.45)] { for board in [false, true] {
        let b = OnlineBot("", board: board, skin: 0), w = b.w, o = Online(saves: false, name: ""); w.setTrail(21); b.start(1, of: 3); w.tracker.frontBack = board
        var way: [(due: Double, d: [Double])] = [], last = 0.0, sent = 0.0, stuck = every, was: [SIMD3<Double>] = [], real: [SIMD3<Double>] = [], shake: [Double] = [], own: [Double] = [], off: [Double] = [], hops = 0, true0 = 0, seconds = 0.0
        func at(_ m: [float4x4]) -> SIMD3<Double> { let q = m.reduce(F3()) { $0 + $1.columns.3.xyz } / Float(m.count); return SIMD3(Double(q.x) + w.origin.x, Double(q.y) + Snow.slope * w.origin.y, Double(q.z) + w.origin.y) }
        func jolt(_ a: [SIMD3<Double>]) -> Double { simd_length(a[2] - a[1] * 2 + a[0]) }
        b.o.goAt = 0
        for n in 1...(60 * 70) {
            let t = Double(n) / 60; if n % 420 == 0, !w.motion.airborne, w.motion.crash == 0 { var c = SkiControl(); c.jump = 0.9; w.motion.step(c, dt: 1 / 60) }
            b.step(Online.pace(w) / 60)
            if t - sent > 0.045, let d = b.o.packet(w, t) { sent = t; if t > stuck + stall { stuck = t + every }; last = max(last, t + lag + chance() * uneven, t > stuck ? stuck + stall + lag : 0); way.append((last, d)) }
            while let m = way.first, m.due <= t { way.removeFirst(); o.track(1, m.d, 0, m.due) }
            guard let p = o.pose(1, t, w) else { continue }
            was.append(at(p)); real.append(at(Array(w.skiMat.prefix(board ? 1 : 2)))); if was.count > 3 { was.removeFirst(); real.removeFirst() }
            guard was.count == 3, t > 4 else { continue }
            seconds += 1 / 60; let j = jolt(was); shake.append(j); let real1 = jolt(real); own.append(real1); if real1 > 0.15 { true0 += 1 }; off.append(simd_length(was[2] - real[2])); if j > 0.15 { hops += 1 }
        }
        shake.sort(); own.sort(); off.sort(); func part(_ a: [Double], _ k: Double) -> Double { a[Int(Double(a.count - 1) * k)] * 100 }
        let ok = part(shake, 0.95) < 4 && hops <= true0 + 6; if !ok { bad += 1 }
        print(ok ? "  ok   " : "  FAIL ", name, board ? "board:" : "skis:", String(format: "shakes %.1f cm usually, %.1f at times (they really move %.1f and %.1f), %d jumps in %.0f s (they really make %d), %.0f cm from where they are, %.0f at times", part(shake, 0.5), part(shake, 0.95), part(own, 0.5), part(own, 0.95), hops, seconds, true0, part(off, 0.5), part(off, 0.95))); fflush(stdout)
    } }
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED")
}

/// --boost [0.064]: how much sooner the same computer skier finishes with the code entered.
func boostTest() {
    if let b = opt("--boost").flatMap({ Double($0) }) { RideType.boost = b }
    var gains: [Double] = []      // single runs vary with the line taken, so the average counts
    for i in [2, 8, 21, 40] { for k in [0, 1, 3] {
        let t = [false, true].map { on -> Double in
            var each: [Double] = []
            for wobble in 0..<8 {
                let b = OnlineBot("", board: k > 2, skin: 0), w = b.w; w.setTrail(i); b.o.types = [k % 3, k % 3]; b.start(1, of: 3); w.motion.feel = RideType.all[k].feel(boost: on); b.lean = (Double(wobble) - 3.5) * 1.2; var t = 0.0
                while !w.finished && t < 400 { b.step(Online.pace(w) / 60); t += 1 / 60 }; each.append(t)
            }
            return middle(each)
        }
        let gain = (1 - t[1] / t[0]) * 100; gains.append(gain)
        print("       ", Mountain.all[i].name, RideType.all[k].name, String(format: "%.1f s, with the code %.1f s: %.1f%% sooner", t[0], t[1], gain)); fflush(stdout)
    } }
    let mean = gains.reduce(0, +) / Double(gains.count); print(String(format: "%.1f%% sooner on average", mean), mean > 1.6 && mean < 2.4 ? "ALL PASSED" : "FAILED")
}

/// --bots 3 --code ABCDE [--seconds 300]: pretend players for a real room. They ski whatever the host starts.
func bots() {
    let n = Int(opt("--bots")!)!, code = opt("--code")!, all = OnlineBot.crowd(n), end = CACurrentMediaTime() + Double(opt("--seconds") ?? "300")!
    for b in all { b.o.join(code, ride: b.board ? 1 : 0, skin: b.skin) }
    var last = CACurrentMediaTime()
    Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { _ in let now = CACurrentMediaTime(), dt = min(now - last, 0.05); last = now; for b in all { b.play(now, dt) }; if now > end { for b in all { b.o.leave() }; exit(0) } }
    RunLoop.main.run()
}
extension OnlineBot {
    static func crowd(_ n: Int) -> [OnlineBot] { ["Maya", "Leo", "Priya", "Sam", "Noor", "Kai", "Zoe", "Omar", "Ines", "Theo"].prefix(n).enumerated().map { OnlineBot($0.element, board: $0.offset % 2 == 1, skin: [3, 6, 2, 7, 1, 8, 5, 4, 3, 1][$0.offset]) } }
    /// Takes part in whatever the room is doing, in real time.
    func play(_ now: Double, _ dt: Double) {
        if o.racing && o.room?.race?.n != o.raceN { o.racing = false }
        if !o.racing, let r = o.waiting { o.begin(r, now); if w.trail != r.trail { w.setTrail(r.trail) }; start(r.runs.firstIndex { $0.id == o.me } ?? 0, of: r.runs.count) }
        guard o.racing, now >= o.goAt, o.finishedAt == nil else { return }
        step(dt * Online.pace(w)); o.tell(w, now); if w.finishedNow { o.done(now - o.goAt, w.tricks.score, now) }
    }
}

/// Fills in a room without a server, for pictures. --online lobby|name|code|room|guest|full|add|result|start|race|down
final class OnlineDemo {
    let kind: String, bots: [OnlineBot], o: Online; var t = 0.0
    init(_ kind: String, _ g: GameState) {
        self.kind = kind; o = g.online; let many = kind == "full" || opt("--many") != nil; bots = OnlineBot.crowd(many ? 9 : 4)
        o.name = "Alex"; o.me = 1; o.code = "K7MPX"; g.profile.owned = [0, 1, 2]
        if kind == "lobby" { o.note = "There is no room K7MPX. Check the code with your host."; return }
        if kind == "name" { o.typing = .name; o.typed = "Alex"; return }; if kind == "code" { o.typing = .code; o.typed = "K7M"; return }
        func c(_ v: F3) -> [Float] { [v.x, v.y, v.z] }
        let me = g.profile.design(g.profile.skin)
        var r = OnlineRoom(max: 10, host: kind == "guest" ? 2 : 1); r.players = [.init(id: 1, name: "Alex", ride: g.profile.ride, type: o.type(g.profile.ride), left: c(me.left), right: c(me.right), pattern: Int(me.pattern), ready: false, points: 17, wins: 1, races: 2)]
        for (i, b) in bots.enumerated() { b.o.me = i + 2; r.players.append(.init(id: i + 2, name: b.o.name, ride: b.board ? 1 : 0, type: b.o.type(b.board ? 1 : 0), left: c(b.skin.left), right: c(b.skin.right), pattern: Int(b.skin.pattern), ready: i % 3 != 2, points: 18 - i * 2, wins: i == 0 ? 1 : 0, races: 2)) }
        r.queue = (many ? [25, 2, 40, 13, 30, 8, 45, 17] : [25, 2, 40]).enumerated().map { .init(n: $0.offset + 1, trail: $0.element, by: r.players[$0.offset % r.players.count].name) }
        if kind == "result" { let n = r.players.count; o.card = .init(n: 1, trail: 25, winner: 1, rows: r.players.enumerated().map { i, p in .init(id: p.id, name: p.name, time: i == n - 1 ? nil : 171.42 + Double(i * i) * 2.3, score: 4200 - i * 390, timePoints: i == n - 1 ? 0 : n - i, scorePoints: n - i, total: i == n - 1 ? n - i : 2 * (n - i)) }.sorted { $0.total > $1.total }) }
        if ["start", "race", "down"].contains(kind) { r.race = .init(n: 1, trail: Int(opt("--trail") ?? "0")!, wait: 0, left: nil, runs: r.players.map { .init(id: $0.id, time: nil, score: 0, ended: false) }) }
        o.room = r; o.status = .inRoom; o.adding = kind == "add"; o.choosing = kind == "closet"; if kind == "closet" { g.profile.owned = Set(0..<(Int(opt("--own") ?? "") ?? 40)); g.profile.made = [[4, 5, 7], [1, 2, 3]] }
        if let q = r.race { o.begin(q, 0); for (i, b) in bots.enumerated() { b.w.trail = q.trail; b.w.terrain = Mountain.all[q.trail].terrain; b.start(i, of: bots.count + 1) } }
    }
    /// The others ski too, and their messages go through the same steps as real ones.
    func step(_ w: World, _ dt: Double) {
        guard o.racing else { return }; t += dt; let now = CACurrentMediaTime(); o.goAt = kind == "start" ? now + 2.4 : now - t
        for b in bots { if kind != "start" { b.step(dt) }; b.o.goAt = o.goAt; if let d = b.o.packet(b.w, now), (o.tracks[b.o.me]?.frames.last?.t ?? -1) < d[0] - 0.08 || kind == "start" { o.track(b.o.me, d, Int(b.w.along), now - o.goAt) }
            if let i = o.room?.race?.runs.firstIndex(where: { $0.id == b.o.me }) { o.room!.race!.runs[i].score = b.w.tricks.score; if kind == "down" && b === bots[0] { o.room!.race!.runs[i].time = t - 1; o.room!.race!.runs[i].ended = true } } }
        if kind == "down" { o.finishedAt = now; o.endsAt = now + 41 }
        o.placeRivals(w, now); guard kind == "race" else { return }
        // Where each one is drawn against where they really are.
        for (id, p) in o.labels { let b = bots[id - 2].w, m = b.board ? [b.skiMat[0]] : b.skiMat, q = m.reduce(F3()) { $0 + $1.columns.3.xyz } / Float(m.count)
            let d = SIMD3(Double(p.x - q.x) + w.origin.x - b.origin.x, Double(p.y - q.y) + Snow.slope * (w.origin.y - b.origin.y), Double(p.z - q.z) + w.origin.y - b.origin.y); if t > 1 { off.append(simd_length(d)); high.append(abs(d.y)) } }
    }
    private var off: [Double] = [], high: [Double] = []
    /// How well the others are placed, for the tests.
    var placing: String { let a = off.sorted(), h = high.sorted(); return a.isEmpty ? "" : String(format: "others drawn within %.2f m half the time, %.2f m nearly always, %.2f m at most; height within %.2f m nearly always, over %d pictures", a[a.count / 2], a[a.count * 95 / 100], a.last!, h[h.count * 95 / 100], a.count) }
}

/// --autoplay --online: the real app hosts a room on the server and nine pretend players come in. Clicks go through the real buttons.
final class OnlineFlow {
    private unowned let app: App
    private var at = 0, since = 0.0, bots: [OnlineBot] = [], extra: OnlineBot?, bad = 0, last = 0.0, heldZ = 0.0, moved = false, seen = 0, paces: [Bool: Set<Double>] = [:], flew = false, before = Profile(), points = 0, clicked = false, over = false, count = 0
    private let paper = NSGraphicsContext(bitmapImageRep: NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 800, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!)!
    init(_ a: App) { app = a }
    private func say(_ ok: Bool, _ s: String) { if !ok { bad += 1 }; print(ok ? "  ok   " : "  FAIL ", s); fflush(stdout) }
    private func press(_ id: String) -> Bool { guard let h = app.hud.hits.last(where: { $0.id == id }) else { return false }; app.click(CGPoint(x: h.rect.midX, y: h.rect.midY), testing: true); return true }
    private func key(_ c: String, _ code: UInt16) { app.key(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)!, testing: true) }
    private func on(_ now: Double) { at += 1; since = now; clicked = false }
    private func end() { over = true; print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED"); fflush(stdout); app.state.online.leave(); for b in bots { b.o.leave() }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { exit(self.bad == 0 ? 0 : 1) } }
    func step(_ now: Double) {
        if over { return }
        let o = app.state.online, w = app.world, r = o.room, dt = min(now - last, 0.05), t = now - since; last = now; for b in bots { b.play(now, dt) }; count += 1
        if count % 3 == 0 {      // the menu at a normal size, out of sight, so that the buttons are where a player finds them
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = paper; app.hud.draw(CGSize(width: 1280, height: 800), w, app.state, Metrics()); NSGraphicsContext.restoreGraphicsState()
        }
        if since == 0 { since = now; return }; if t > 45 { say(false, "Stuck at step \(at): \(o.note) \(o.status), list \((r?.queue ?? []).map { "\($0.trail) from \($0.by)" }), others \(bots.map { "\($0.o.status) \($0.o.note)" })"); over = true; end(); return }
        switch at {
        case 0: guard t > 1 else { return }; app.state.title = false; app.state.page = nil; app.choose(.page(.online)); o.name = ""; before = app.state.profile; on(now)
        case 1: guard t > 0.3 else { return }
            if !clicked { clicked = press("olGo0"); say(clicked && o.typing == .name, "Making a room asks for a name first"); for (c, k) in [("T", 17), ("o", 31), ("m", 46)] as [(String, UInt16)] { key(c, k) }; key("\r", 36) }
            else if o.status == .inRoom { say(o.name == "Tom" && o.code.count == 5 && o.isHost, "Room made on the server, and you are the host"); bots = OnlineBot.crowd(r!.max - 1); for b in bots { b.o.join(o.code, ride: b.board ? 1 : 0, skin: b.skin) }; on(now) }
        case 2: guard r?.players.count == r?.max else { return }
            if extra == nil { say(true, "\(r!.max) players in the room"); extra = OnlineBot("Late", board: false, skin: 1); extra!.o.join(o.code, ride: 0, skin: Skin.all[1]) }
            else if extra!.o.status == .off { say(extra!.o.note.contains("full"), "One more is told: \(extra!.o.note)"); on(now) }
        case 3: if !clicked { clicked = press("olAdd") } else if o.adding, r!.queue.isEmpty, app.hud.hits.contains(where: { $0.id == "olGrade0" }) {
                if o.grade != .easy { _ = press("olGrade0") } else if press("olTrail8") { bots[0].o.send(["t": "add", "trail": 25]); bots[1].o.send(["t": "add", "trail": 2]); on(now) } }
        case 4: guard r!.queue.count == 3, t > 0.5 else { return }
            if !clicked { bots[0].o.send(["t": "drop", "n": r!.queue[0].n]); clicked = press("olDone"); since = now } else if t > 0.8 {
                say(r!.queue.count == 3, "Players can add trails but not delete them"); let q = r!.queue[0], k = r!.queue.first { $0.trail == 25 }!; say(press("olDown\(q.n)") && press("olUp\(r!.queue[2].n)") && press("olDrop\(k.n)"), "The host has buttons to move and delete"); on(now) }
        case 5: guard r!.queue.count == 2, t > 0.5 else { return }
            if !clicked { let was = app.state.profile; app.state.profile.owned = [0, 3]; app.choose(.online(.closet(true))); let open = o.choosing; app.choose(.online(.design(3))); let wore = app.state.profile.skin == 3; app.choose(.online(.design(9))); say(open && wore && app.state.profile.skin == 3, "All your designs on one page, and only yours can be worn"); app.choose(.online(.closet(false))); app.state.profile.owned = was.owned; app.state.profile.skin = was.skin
                app.choose(.gear(1)); app.choose(.online(.type(1))); clicked = true; since = now } else if o.mine?.type == 4 { say(true, "Everyone sees the board you picked"); app.choose(.gear(0)); app.choose(.online(.type(0))); on(now) }
        case 6: guard o.mine?.type == 0, t > 0.4 else { return }; if !clicked { clicked = press("olStart") } else if o.racing { heldZ = w.motion.z; say(w.trail == r!.race!.trail && w.motion.feel != nil, "The race loads \(Mountain.all[w.trail ?? 0].name) for you"); on(now) }
        case 7: if now < o.goAt - 0.1 { if w.motion.z != heldZ { moved = true } } else if now > o.goAt + 3 { say(!moved, "Everyone is held until Go"); say(w.motion.z < heldZ - 3, String(format: "Then you ski: %.0f m in the first 3 s, at %.0f frames a second", heldZ - w.motion.z, app.metrics.fps)); app.state.profile.slowmo = 0; w.offRail = false; var c = SkiControl(); c.jump = 1; w.motion.step(c, dt: 1 / 60); on(now) }
        case 8: seen = max(seen, w.rivals.count); let fly = w.motion.airborne; if t > 0.05, fly == flew, w.motion.crash == 0, !w.offRail, w.motion.rail == nil { paces[fly, default: []].insert(app.pace) }; flew = fly; guard now > o.goAt + 11 else { return }      // the pace is from the frame before
            say(paces[true] == [Online.slow] && paces[false] == [1], "Everyone gets the same slow motion in the air, even when yours is off: \(paces)"); app.state.profile.slowmo = before.slowmo
            say(seen == bots.count, "You see \(seen) other players on the snow"); app.choose(.resume); let z = -(Snow.shape.length - 12); w.motion.place((Snow.pathCenter(z), z), heading: 0, speed: 15)
            for (i, b) in bots.enumerated() where i < bots.count - 1 { b.o.done(now - b.o.goAt + Double(i) * 0.2 - 1, 300 * i, now) }; bots.last!.o.send(["t": "quit"]); bots.last!.o.finishedAt = now; on(now)
        case 9: if o.finishedAt != nil && !clicked { clicked = true; say(true, "Crossing the line stops your clock") }
            if let c = o.card, !o.racing { let n = c.rows.count; say(!o.racing && !app.state.running && app.state.page == .online && n == r!.max && w.motion.feel == nil && w.rivals.isEmpty, "Then the result, back in the room"); let mine = c.rows.first { $0.id == o.me }!
                say(mine.time != nil && c.rows.first!.id == c.winner && c.rows.filter { $0.time == nil }.count == 1, "\(c.rows.first!.name) wins with \(c.rows.first!.total) points; you got \(mine.total)"); say(r!.players.allSatisfy { p in c.rows.first { $0.id == p.id }!.total == p.points }, "The scoreboard has the same points"); points = mine.total; on(now) }
        case 10: guard t > 0.5 else { return }; if !clicked { clicked = press("olOn") } else if o.card == nil, press("olStart") { on(now) }
        case 11: guard o.racing, now > o.goAt + 2 else { return }; key("\u{1b}", 53); say(o.racing, "One Esc only asks"); key("\u{1b}", 53); say(!o.racing && !app.state.running && app.state.page == .online, "A second Esc leaves the race"); on(now)
        case 12: guard t > 1 else { return }; if !clicked { clicked = true; say(!o.racing && r!.race != nil, "The others carry on without you"); o.send(["t": "stop"]) } else if r!.race == nil { say(r!.players.first { $0.id == o.me }!.points >= points, "Points are kept"); on(now) }
        case 13: app.choose(.online(.leave)); say(o.status == .off && o.room == nil, "Left the room"); on(now)
        default: guard t > 1 else { return }; say(bots.allSatisfy { $0.o.room?.players.count == bots.count } && bots.filter { $0.o.isHost }.count == 1, "Someone else is the host now"); var p = app.state.profile; p.distance = before.distance; say(p.times == before.times, "Your own best times are untouched"); end()
        }
    }
}
