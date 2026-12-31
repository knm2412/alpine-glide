import AppKit
import MetalKit
import SkiInput

/// Receives raw fingers and keys. Sits above the 3D view and draws the panels.
final class TrackpadView: NSView {
    unowned var app: App
    init(_ a: App) {
        app = a; super.init(frame: .zero)
        allowedTouchTypes = [.indirect]; wantsRestingTouches = true
        wantsLayer = true; layerContentsRedrawPolicy = .onSetNeedsDisplay
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func draw(_ r: NSRect) { app.hud.inset = window?.screen.map { $0.safeAreaInsets.top > 0 && window!.frame.maxY > $0.frame.maxY - 1 ? $0.safeAreaInsets.top + 14 : 0 } ?? 0
        app.hud.draw(bounds.size, app.world, app.state, app.metrics) }

    private func send(_ e: NSEvent) {
        let on = e.touches(matching: .touching, in: self)
        // deviceSize is in points, 72 to the inch.
        if let s = on.first?.deviceSize, s.width > 0 { app.world.tracker.padSize = SIMD2(s.width, s.height) * 25.4 / 72 }
        let pad = app.world.tracker.padSize
        guard !app.isAutoplaying else { return }      // real fingers would mix with the scripted ones
        app.touched(on.map { t in
            Finger(id: app.fingerID(t.identity), pos: SIMD2(t.normalizedPosition.x, t.normalizedPosition.y) * pad)
        }, at: e.timestamp)
    }
    override func touchesBegan(with e: NSEvent) { send(e) }
    override func touchesMoved(with e: NSEvent) { send(e) }
    override func touchesEnded(with e: NSEvent) { send(e) }
    override func touchesCancelled(with e: NSEvent) { send(e) }
    // Swallow ordinary gestures so two-finger moves never scroll or zoom anything. Only the shop scrolls.
    override func scrollWheel(with e: NSEvent) { if !app.state.running { app.hud.scroll = min(max(app.hud.scroll - e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 1 : 14), 0), app.hud.scrollEnd) } }
    override func magnify(with e: NSEvent) {}
    override func rotate(with e: NSEvent) {}
    override func swipe(with e: NSEvent) {}
    override func smartMagnify(with e: NSEvent) {}
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { app.hud.mouse = convert(e.locationInWindow, from: nil) }
    override func mouseDown(with e: NSEvent) { app.click(convert(e.locationInWindow, from: nil)) }
    override func rightMouseDown(with e: NSEvent) { if e.clickCount == 2 && app.state.running { app.world.tracker.doubleClicked() } }      // a two-finger double click
    override func keyDown(with e: NSEvent) { if !e.isARepeat { app.key(e) } }
}

/// Fills the screen without macOS full screen, which would put the game on a Space that swipes can slide away.
final class GameWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
}

/// Finger offset that steers for the right-hand flag of jump `k`.
/// Small corrections against the lean, to stay on a rail.
func railSteer(_ m: SkiMotion) -> Double { min(max(-(m.balance * 26 + m.tipping * 9), -20), 20) }
func flagSteer(_ m: SkiMotion, _ k: Double) -> Double {
    let lip = Snow.lip(k), to = max(m.z - lip, 3) < 14 ? lip : m.z - 14
    let off = Snow.pathCenter(to) + Snow.rampSide(k) + 3.7 - m.x
    return min(max((atan2(off, max(m.z - to, 3)) - m.heading) * 70, -26), 26)
}

/// Two fingers for the training park, riding a jump and a rail in the lanes asked for. They keep still in the air, or they would do tricks.
final class ParkBot {
    var dodge = true, chosen = (k: -1, side: 1.0)       // which side of which penguins
    private var hand = 0.0, id = 700, settled: Float = 0
    func fingers(_ w: World, jump: Int, rail: Int) -> [Finger] {
        let m = w.motion; if m.landed != nil { id += 10; hand = 0; settled = w.time + 0.45 }        // the game takes wherever the fingers come to rest as straight ahead
        if !m.airborne && w.time > settled { hand += min(max(steer(w, m, jump, rail) - hand, -3), 3) }
        return [Finger(id: id, pos: .init(46 + hand, 37)), Finger(id: id + 1, pos: .init(76 + hand, 37))]
    }
    private func steer(_ w: World, _ m: SkiMotion, _ jump: Int, _ rail: Int) -> Double {
        if m.rail != nil && !m.onRamp { return railSteer(m) }
        let r = Snow.rampAt(m.z), s = r.k < 0 ? -20 : r.s, toRail = s > Snow.rampLength && s < Snow.railAt, look = m.z - 11; var x = Snow.pathCenter(look) + (toRail ? Double(rail) * Snow.railGap : Double(jump) * Snow.laneGap)
        let next = Int(max((Snow.start - m.z - Snow.rampFirst - Penguins.at) / Snow.rampEvery, -1).rounded(.down)) + 1
        if dodge, m.z - Penguins.line(next) < 40, let p = w.penguins.strip(next) {      // around the penguins, clear of everywhere they waddle
            if next != chosen.k { chosen = (next, m.x + sin(m.heading) * 8 > (p.from + p.to) / 2 ? 1 : -1) }; let edge = chosen.side > 0 ? p.to : p.from
            if (m.x - edge) * chosen.side < 0.8 && m.heading * chosen.side < 0.40 { return 18 * chosen.side }; if (x - edge) * chosen.side < 1.4 { x = edge + 1.4 * chosen.side }
        }
        return min(max((atan2(x - m.x, 11) - m.heading) * 90, -26), 26)
    }
}

/// Finger offset that follows the middle of the trail.
/// Weaves between the mounds in time with the rows.
func moundSteer(_ m: SkiMotion, wide: Double = 0.8) -> Double {
    let d = max(m.speed * 0.42, 2); return min(max((atan2(Snow.swing(m.z - d, wide: wide) - m.x, d) - m.heading) * 100, -26), 26)
}
func trailSteer(_ m: SkiMotion) -> Double { if m.rail != nil { return railSteer(m) }; if !m.airborne && Snow.moguls(m.z - 6) > 0 { return moundSteer(m) }; let look = max(8, m.speed * 0.5); return min(max((atan2(Snow.pathCenter(m.z - look) - m.x, look) - m.heading) * 120, -26), 26) }

/// Plays the live game by itself (--autoplay): every hill, every lesson, then combos and a wipeout in Free Ski.
/// Fingers enter exactly where real ones do.
final class Autoplay {
    private unowned let app: App
    private var stop = 0, i = -1, player: School?, clock = 0.0, slowest = 999.0, passed = 0, failed = 0, free = -1, phase = 0, seen: Float = 0
    private typealias Pair = (Double, Double, Double, Double)
    private let combos: [(want: String, hold: Pair?, from: Pair, to: Pair, turns: Int)] = [
        ("720 Spin", nil, (16, 37, 46, 37), (78, 37, 108, 37), 2), ("Backflip", nil, (46, 56, 76, 56), (46, 26, 76, 26), 1),
        ("Spread Eagle + Backflip", (46, 58, 76, 58), (32, 58, 90, 58), (32, 24, 90, 24), 1), ("Wipeout", nil, (46, 56, 76, 56), (46, 26, 76, 26), 9),
    ]
    private var trails: [Int] { [2, 12, 13, 24, 30] }
    init(_ a: App) {
        app = a; app.state.title = false; app.state.page = .trails
        if let n = opt("--from").flatMap({ Int($0) }) { stop = 99; i = n - 1 }     // skip to a lesson
        if opt("--ride") != nil { stop = -1 }        // ski one whole trail, then carry on into the next
    }
    private func say(_ ok: Bool, _ s: String) { if ok { passed += 1 } else { failed += 1 }; print((ok ? "ok    " : "FAIL  ") + s + String(format: "  (lowest %.0f fps)", slowest)); fflush(stdout) }
    private func reset() { clock = 0; slowest = 999; phase = 0 }

    private var clicked = false, bot = SportBot(), sportStep = 0, mark0 = 0
    /// Both sports from the menu, played by the computer: a jump, a pause, then the start of a flight, and back to the menu.
    private func sports(_ now: Double, _ dt: Double) {
        let w = app.world
        switch sportStep {
        case 0 where !clicked:
            if app.state.title { if clock > 1 { app.choose(.enter); clock = 0 } } else if clock > 0.4 {      // click the real buttons, where they are drawn
                func press(_ id: String) -> Bool { guard let h = app.hud.hits.first(where: { $0.id == id }) else { return false }; app.click(CGPoint(x: h.rect.midX, y: h.rect.midY), testing: true); return true }
                let a = press("gear1") && w.board && app.state.profile.ride == 1, b = press("gear0") && !w.board && app.state.profile.ride == 0
                say(a && b, "Clicking Snowboard and Skis switches between them"); if CommandLine.arguments.contains("--board") { _ = press("gear1") }; clicked = true; reset()
            }
        case 0: if clock > 1 { app.choose(.enter); app.choose(.page(.jumping)); mark0 = app.state.profile.spare + app.state.profile.coins * 25; app.choose(.jump(JumpSite.all.firstIndex { $0.name == "Seefeld" }!)); say(w.jumper != nil && app.state.running, "Jumping page opens a hill"); reset(); sportStep = 1 }
        case 1:
            app.touched(bot.fingers(w, dt: dt), at: now)
            if w.jumper?.phase == .done { let r = w.jumper!.result!; say(!r.fell && r.metres > 70 && app.state.profile.jumps["Seefeld"] != nil && app.state.profile.spare + app.state.profile.coins * 25 > mark0, String(format: "Jumped %.1f m for %.1f points, saved and paid", r.metres, r.points)); reset(); bot = SportBot(); app.choose(.wing(WingSite.all.firstIndex { $0.name == "Las Leñas" }!)); sportStep = 2 }
            else if clock > 40 { say(false, "Jump never ended"); finish() }
        case 2:
            app.touched(bot.stunt(w, at: 4, swipe: SIMD2(0, -26)) ?? bot.fingers(w, dt: dt), at: now)
            if clock > 18 { say(w.wing!.tricked > 0, "Did a trick under the parachute: +\(w.wing!.tricked)"); say(w.wing != nil && w.along > 200 && w.wing!.score > 0 && w.motion.crash == 0, String(format: "Flew %.0f m, %d rings", w.along, w.wing?.hits ?? 0)); reset(); app.pause(); mark0 = Int(w.along * 100); sportStep = 3 }
        case 3: if clock > 1 { say(app.state.paused && Int(w.along * 100) == mark0, "Pause holds the flight still"); app.choose(.resume); app.choose(.leave); say(w.sport == nil && Snow.jump == nil && Snow.steps == 0 && !app.state.running, "Back in the menu"); app.choose(.trail(12)); w.restart(); reset(); sportStep = 4 }
        default: if clock > 2 { say(w.motion.flier == nil && w.tricks.enabled && w.motion.distance > 5, "Trails still work afterwards"); finish() }
        }
    }
    private lazy var flow = OnlineFlow(app)
    func step(now: Double, dt: Double) {
        if CommandLine.arguments.contains("--online") { flow.step(now); return }
        clock += dt; if CommandLine.arguments.contains("--sport") { if clock > 0.7 { slowest = min(slowest, app.metrics.fps) }; sports(now, dt); return }
        if clock > 0.7 { slowest = min(slowest, app.metrics.fps) }
        if stop == -1 { ride(now); return }
        if CommandLine.arguments.contains("--training") { park(now); return }
        if stop == 0 { if clock > 1.6 && !CommandLine.arguments.contains("--shop") { say(slowest > 50, "Start screen"); stop = 1; reset(); app.choose(.trail(trails[0])) }; return }
        if stop <= trails.count {
            if clock > 1.6 { say(slowest > 50 && app.world.runDistance > 5, "Trail: \(Mountain.all[trails[stop - 1]].name)"); stop += 1; reset(); app.choose(stop <= trails.count ? .trail(trails[stop - 1]) : .page(.ski)) }
            return
        }
        if stop == trails.count + 1 {       // Free Ski until the sky has changed
            let x = trailSteer(app.world.motion)
            app.touched([Finger(id: 700, pos: .init(46 + x, 37)), Finger(id: 701, pos: .init(76 + x, 37))], at: now)
            if app.world.skies >= 1 || clock > 40 { say(app.world.skies >= 1, String(format: "Free Ski: sky changed at %.0f m", app.world.runDistance)); stop += 1; reset(); app.choose(.trail(12)) }
            return
        }
        if stop == trails.count + 2 { ramp(now); return }
        if stop == trails.count + 3 { tree(now); return }
        if stop == trails.count + 4 { flags(now); return }
        if free >= 0 { if free < combos.count { freeSki(now, dt) }; return }
        guard let s = app.state.school, i >= 0 else { return next() }
        if s.phase == .demo {       // on every other lesson, cut in halfway through the move
            if i % 2 == 1 && clock > 1 && (app.world.tricks.cue != nil || !s.lesson.trick.inAir && clock > 1.6 || s.lesson.trick.isJump && app.world.motion.airborne) {
                app.myTurn(s); let w = app.world
                if w.motion.airborne || w.motion.heading != 0 || w.motion.z != 0 || w.tricks.cue != nil || w.tricks.flip != 0 || !s.showThrow && s.lesson.trick.inAir { say(false, "\(s.lesson.trick.name): Space did not reset cleanly") }
            }
            return
        }
        if player == nil { player = School(s.lesson) }
        player!.step(app.world.motion, app.world.tricks.cue, dt: dt)
        app.touched(player!.phase == .demo ? player!.demoFingers : [], at: now)
        if s.wins >= 1 { say(true, "\(s.lesson.trick.name): demo played, then performed"); next() }
        else if clock > 20 { say(false, "\(s.lesson.trick.name): \(app.world.lastTrick?.result.title ?? "nothing") \(s.message)"); next() }
    }
    private var first = 0, turned = 0.0, parkJumps = 0, parkRails = 0, parkFalls = 0, parkAt = 0.0, parkBot = ParkBot()
    /// --autoplay --training: a minute in the training park, taking a different jump and rail each round.
    private func park(_ now: Double) {
        let w = app.world, m = w.motion
        if phase == 0 { if clock > 1 { app.choose(.enter); app.choose(.page(.training)); reset(); phase = 1 }; return }
        let q = Snow.rampAt(m.z), k = Int(max(q.k, 0)) + (q.k >= 0 && q.s > Snow.railAt + 10 ? 1 : 0); app.touched(parkBot.fingers(w, jump: k % 3 - 1, rail: (k + 1) % 3 - 1), at: now)
        if m.tookOff != nil && m.offRamp { parkJumps += 1 }; if m.railed != nil { parkRails += 1 }; if w.tricks.result?.wipeout == true { parkFalls += 1; print(String(format: "fell at %.0f m, %.0f m from the middle: %@", w.runDistance, m.x - Snow.pathCenter(m.z), w.lastTrick?.result.title ?? "")) }
        if phase == 1 && clock > 60 { say(parkJumps >= 4 && parkRails >= 3 && parkFalls == 0 && slowest > 50, String(format: "Training: %d jumps, %d rails, %d falls in %.0f m, score %d", parkJumps, parkRails, parkFalls, w.runDistance, w.tricks.score + w.tricks.stack))
            parkAt = w.runDistance; w.tricks.hitTree(m); reset(); phase = 2
        } else if phase == 2 && clock > 5 {
            say(w.finished && abs(w.reached - parkAt) < 2 && app.state.profile.bestTraining >= Int(w.reached), String(format: "Training: a crash ends the run at %.0f m, best %d m", w.reached, app.state.profile.bestTraining))
            app.key(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!, testing: true); reset(); phase = 3
        } else if phase == 3 && clock > 2 { say(!w.finished && w.reached > 1 && w.reached < 60, String(format: "Training: Space goes again, %.0f m after 2 s", w.reached)); finish() }
    }
    /// Real scroll events through every design, a click on the last one, and the arrow keys down the page.
    private func scrolling() {
        let s = app.state, hud = app.hud, pad = app.pad!, was = s.profile, frame = pad.frame; pad.frame = CGRect(x: 0, y: 0, width: 1470, height: 956); app.choose(.enter); app.choose(.page(.skis)); s.profile.owned = Set(Skin.all.indices); s.profile.made = []; hud.mouse = nil; hud.focus = nil
        var slow = 0.0, seen = Set<String>(), steps = 0, inside = true
        func draw() { let t = CACurrentMediaTime(), b = pad.bitmapImageRepForCachingDisplay(in: pad.bounds)!; pad.cacheDisplay(in: pad.bounds, to: b); slow = max(slow, CACurrentMediaTime() - t); for h in hud.hits where h.id.hasPrefix("skin") { seen.insert(h.id); if h.rect.minY < 40 || h.rect.maxY > pad.bounds.height - 200 { inside = false } } }
        func wheel(_ d: Int32) { pad.scrollWheel(with: NSEvent(cgEvent: CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: d, wheel2: 0, wheel3: 0)!)!) }
        draw(); wheel(50); let top = hud.scroll == 0
        slow = 0; while hud.scroll < hud.scrollEnd && steps < 500 { wheel(-60); draw(); steps += 1 }
        let most = slow, far = steps > 5 && hud.scroll == hud.scrollEnd, last = Skin.shelves[0].skins.last!
        if let h = hud.hits.first(where: { $0.id == "skin\(last)" }) { app.click(CGPoint(x: h.rect.midX, y: h.rect.midY), testing: true) }
        let worn = s.profile.skin == last; app.choose(.shelf(0)); draw(); hud.focus = "skin\(Skin.shelves[0].skins[0])"; for _ in 0..<Skin.all.count / 7 { draw(); hud.moveFocus(0, -1) }; draw()
        let keys = hud.scroll == hud.scrollEnd && hud.focus == "skin\(Skin.shelves[0].skins[Skin.all.count / 7 * 7])"
        app.choose(.shelf(Skin.yours)); draw(); slow = 0; for _ in 0..<5 { draw() }; let still = hud.scrollEnd == 0
        say(top && far && worn && keys && still && inside && seen.count == Skin.all.count + 1, "Shop: scrolled through \(seen.count) in \(steps) steps, slowest picture \(Int(most * 1000)) ms against \(Int(slow * 1000)) on another tab (\(top) \(far) \(worn) \(keys) \(still) \(inside) \(hud.focus ?? "-"))")
        pad.frame = frame; s.profile = was; hud.leaveScreen(); app.choose(.home)
    }
    /// The school's reset button: asks first, forgets the question when something else is clicked, and leaves the other school alone.
    private func schoolReset() {
        let s = app.state, hud = app.hud, pad = app.pad!, was = s.profile; app.choose(.enter); hud.mouse = nil
        func press(_ id: String) -> Bool { let b = pad.bitmapImageRepForCachingDisplay(in: pad.bounds)!; pad.cacheDisplay(in: pad.bounds, to: b); guard let h = hud.hits.first(where: { $0.id == id }) else { return false }; app.click(CGPoint(x: h.rect.midX, y: h.rect.midY), testing: true); return true }
        for ride in 0...1 {
            s.profile.ride = ride; let mine = Set(s.profile.lessons.map(\.key)); s.profile.ride = 1 - ride; let other = Set(s.profile.lessons.map(\.key)); s.profile.ride = ride; s.profile.learned = mine.union(other)
            app.choose(.page(.stats)); app.choose(.page(.school)); let once = press("resetSchool") && s.resetAsk && s.profile.learned.isSuperset(of: mine); app.choose(.page(.stats)); app.choose(.page(.school)); let forgot = !s.resetAsk
            let twice = press("resetSchool") && press("resetSchool") && s.profile.learned == other && !s.resetAsk
            say(once && forgot && twice, "\(ride == 0 ? "Ski" : "Board") School: reset asks first, then clears only its own lessons (\(once) \(forgot) \(twice))")
        }
        s.profile = was; hud.leaveScreen(); app.choose(.home)
    }
    /// The code box: wrong codes are refused, and the right one (given with -testCode, never kept here) shows the shop at once.
    private func codeLock() {
        let s = app.state, hud = app.hud, pad = app.pad!, was = Page.coinShop, stored = UserDefaults.standard.bool(forKey: "coinShop"); app.choose(.enter); hud.mouse = nil; Page.coinShop = false
        func draw() { let b = pad.bitmapImageRepForCachingDisplay(in: pad.bounds)!; pad.cacheDisplay(in: pad.bounds, to: b) }
        func press(_ id: String) -> Bool { draw(); guard let h = hud.hits.first(where: { $0.id == id }) else { return false }; app.click(CGPoint(x: h.rect.midX, y: h.rect.midY), testing: true); draw(); return true }
        func type(_ c: String, _ k: UInt16 = 0) { app.key(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: k)!, testing: true) }
        let opened = press("lock") && s.code == "" && hud.hits.count == 2, sky = app.world.moodTo
        for c in "t c@9" { type(String(c)) }; let typed = s.code == "tc@9" && app.world.moodTo == sky; type("", 51); let back = s.code == "tc@"; type("\r", 36)
        let refused = s.codeWrong && s.code == "" && !Page.coinShop; type("x"); let again = !s.codeWrong && press("codeEnter") && s.codeWrong; type("\u{1b}", 53)
        say(opened && typed && back && refused && again && s.code == nil && !Page.coinShop && !Page.shown.contains(.coins), "Lock: wrong codes refused (\(opened) \(typed) \(back) \(refused) \(again))")
        if let right = UserDefaults.standard.string(forKey: "testCode") {
            _ = press("lock"); for c in right { type(String(c)) }; let t = CACurrentMediaTime(); type("\r", 36); let took = CACurrentMediaTime() - t
            draw(); let on = Page.coinShop && s.page == .coins && s.code == nil && hud.hits.contains { $0.id == "pack0" }
            _ = press("lock"); type("\r", 36); let kept = Page.coinShop && s.code == nil; _ = press("lock"); let off = press("codeEnter") && !Page.coinShop && s.page == nil
            say(on && kept && off, "Lock: the right code shows the shop in \(Int(took * 1000)) ms, and it can be turned off again (\(on) \(kept) \(off))")
        }
        say(UserDefaults.standard.bool(forKey: "coinShop") == stored, "Lock: this Mac's own setting left alone")
        Page.coinShop = was; hud.leaveScreen(); app.choose(.home)
    }
    /// Every coin pack, a full purse, and both sports pages from top to bottom, by clicking and scrolling.
    private func coinShop() {
        let s = app.state, hud = app.hud, pad = app.pad!, was = s.profile, frame = pad.frame; pad.frame = CGRect(x: 0, y: 0, width: 1470, height: 956); app.choose(.enter); s.profile.coins = 0; hud.mouse = nil; hud.focus = nil
        func draw() { let b = pad.bitmapImageRepForCachingDisplay(in: pad.bounds)!; pad.cacheDisplay(in: pad.bounds, to: b) }
        func press(_ id: String) -> Bool { draw(); guard let h = hud.hits.first(where: { $0.id == id }) else { return false }; app.click(CGPoint(x: h.rect.midX, y: h.rect.midY), testing: true); return true }
        if !Page.coinShop {
            let clicked = press("purse") || press("page\(Page.coins.rawValue)"); app.choose(.page(.coins)); app.choose(.pack(5)); say(!clicked && s.page != .coins && s.profile.coins == 0, "No coin shop here, and no way into it")
        } else {
        let opened = press("purse") && s.page == .coins; var sum = 0, right = true
        for i in Profile.packs.indices { right = press("pack\(i)") && right; sum += Profile.packs[i].coins; right = right && s.profile.coins == sum }
        s.profile.coins = Profile.mostCoins - 5; right = press("pack5") && right && s.profile.coins == Profile.mostCoins; draw()
        say(opened && right, "Coin shop: \(Profile.packs.count) packs, \(sum.formatted()) coins, and a full purse stays full")
        }
        for (p, n) in [(Page.jumping, JumpSite.all.count), (.flying, WingSite.all.count)] {
            app.choose(.page(p)); var seen = Set<String>(), steps = 0; draw(); let top = hud.scroll == 0 && hud.scrollEnd > 0
            while steps < 200 { for h in hud.hits where h.id.hasPrefix("sport") { seen.insert(h.id) }; if hud.scroll >= hud.scrollEnd { break }; pad.scrollWheel(with: NSEvent(cgEvent: CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -60, wheel2: 0, wheel3: 0)!)!); draw(); steps += 1 }
            hud.scroll = 0; draw(); hud.focus = "sport0"; for _ in 0..<((n - 1) / 4) { draw(); hud.moveFocus(0, -1) }; draw()
            say(top && seen.count == n && hud.focus == "sport\(n - 4)" && hud.scroll == hud.scrollEnd, "\(p.title): scrolled through \(seen.count) in \(steps) steps, arrow keys reach \(hud.focus ?? "-")")
        }
        pad.frame = frame; s.profile = was; hud.leaveScreen(); app.choose(.home)
    }
    /// The shop, the ski maker and the way back to the title. Nothing is saved while a test runs.
    func shop() {
        scrolling(); codeLock(); coinShop(); schoolReset()
        let s = app.state, was = s.profile; app.choose(.enter); app.choose(.page(.skis)); s.profile.coins = 700; s.profile.owned = [0]
        app.choose(.skin(8)); let bought = s.profile.skin == 8 && s.profile.coins == 0; app.choose(.skin(18)); let refused = s.profile.skin == 8 && s.short == 25000
        app.choose(.make(true)); app.choose(.mine(0, 4)); app.choose(.mine(2, 7)); s.profile.made = []; s.profile.coins = 9999; app.choose(.save)
        let poor = s.editing && s.short == 1 && s.profile.made.isEmpty; s.profile.coins = 20500; app.choose(.save)
        let k = s.profile.design(s.profile.skin); app.choose(.make(true)); app.choose(.mine(0, 5)); app.choose(.save); let two = s.profile.skin == Skin.custom + 1 && s.profile.coins == 500
        app.choose(.make(true)); app.choose(.save); app.choose(.skin(Skin.custom))
        let own = poor && two && s.profile.coins == 500 && s.profile.made.count == 2 && s.profile.skin == Skin.custom && k.left == Skin.paints[4] && k.pattern == 13
        app.choose(.make(true)); app.choose(.make(false)); let back = !s.editing && s.page == .skis && s.shelf == Skin.yours; app.choose(.shelf(2)); app.choose(.skin(Skin.shelves[2].skins[20])); let shelf = s.shelf == 2 && s.short > 0; app.choose(.home)
        say(bought && refused && own && back && shelf && s.title && s.page == nil, "Shop: buying, too few coins, own skis, close button"); s.profile = was; app.choose(.enter)
    }
    private func ride(_ now: Double) {
        let w = app.world, m = w.motion
        if phase == 0 { if clock > 1 { shop(); first = Int(opt("--ride")!)!; app.choose(.trail(first)); reset(); phase = 1 }; return }
        if let t = w.ride {      // one finger, sliding right, turns the view
            rode = true; clock = 0; app.touched([Finger(id: 650, pos: .init(40 + min(t * 6, 40), 37))], at: now); turned = max(turned, Double(w.gaze.x)); return
        }
        if w.offAt != nil { offSeen = true; clock = 0; return }
        if turned >= 0 && rode {
            say(offSeen && abs(m.x - Snow.pathCenter(m.z)) < 1 && m.z > -3 && m.speed > 7, String(format: "Getting off: slid to the start, %.1f m from the middle", abs(m.x - Snow.pathCenter(m.z)))); offSeen = false
        }
        if turned >= 0 && rode { say(turned > 1, String(format: "Lift: one finger turns the view by %.1f radians", turned)); turned = -1 }
        // Pauses once partway down: nothing may move until it carries on.
        if app.state.paused {
            if now - pausedAt > 1 { say(m.z == pausedZ.0 && w.trailTime == pausedZ.1 && !app.state.running, "Pause: everything held still for a second"); app.choose(.resume); slowest = 999; clock = 0.1; pauseDone = app.state.running && !app.state.paused }; return
        }
        if phase == 1 && !pauseDone && w.along > 60 && !m.airborne { pausedAt = now; pausedZ = (m.z, w.trailTime); app.pause(); return }
        // Slides one rail with focus on. It must go off, at full speed, as soon as the rail ends.
        var x = clock > 0.5 ? trailSteer(m) : 0
        if m.rail != nil && focusStep == 0 { w.toggleFocus(); focusStep = w.focusing ? 1 : 0 }
        if focusStep == 1 && m.rail == nil { focusStep = 2; railEnd = now }
        if focusStep == 2 && now - railEnd > 0.35 { say(!w.focusing && w.focusGlow < 0.05 && app.pace > 0.9, String(format: "Rail: focus over %.2f s after it ends", now - railEnd)); focusStep = 3 }
        if focusStep == 0 && !m.airborne, let g = Snow.rails(near: m.z).map({ ($0, $0.local(m.x, m.z)) }).first(where: { $0.1.t > -60 && $0.1.t < -1 }) { x = min(max((atan2(-g.1.side, 9) + g.0.bearing - m.heading) * 110, -26), 26) }
        app.touched([Finger(id: 700, pos: .init(46 + x, 37)), Finger(id: 701, pos: .init(76 + x, 37))], at: now)
        if phase == 1 && w.finished && m.speed < 1 {
            let q = Mountain.all[first]
            say(slowest > 50 && app.state.profile.times[q.name] != nil, String(format: "Trail: %@ (%@), %d m finished in %.1f s", q.name, q.name, q.length, w.trailTime))
            var p = app.state.profile; let s = w.tricks.score, kept = p.points[q.name] ?? 0; p.finished(q.name, time: 9999, points: kept + 5); p.finished(q.name, time: 9998, points: 1)
            say(kept == s && p.points[q.name] == kept + 5 && p.times[q.name] == app.state.profile.times[q.name], "Trail: \(s) points kept for \(q.name), and only a better score replaces them")
            app.keepGoing(); reset(); phase = 2; rode = false
        } else if phase == 1 && clock > 420 { say(false, String(format: "Trail: not finished, %.0f m down at %.0f m/s", w.along, m.speed)); finish() }
        if phase == 2 && clock > 12 {
            say(rode && w.trail == World.after(first) && !w.finished && w.along > 60 && slowest > 50, String(format: "Took the lift up %@: %.0f m down after 12 s", Mountain.all[w.trail ?? 0].name, w.along)); finish()
        }
    }
    private var offSeen = false
    private var pausedAt = 0.0, pausedZ = (0.0, 0.0), pauseDone = false, focusStep = 0, railEnd = 0.0
    private var rode = false, before = 0, flattest = 0.0
    /// Skis over the flag beside a ski jump. It must go flat, then stand up again.
    private func flags(_ now: Double) {
        let w = app.world, m = w.motion, r = Snow.rampAt(m.z), k = max(r.s > Snow.rampLength ? r.k + 1 : r.k, 0)
        if phase == 0 { before = w.flagHits; flattest = 0; phase = 1 }
        let x = phase == 1 && clock > 0.5 ? flagSteer(m, k) : 0      // land centred first, so neutral is straight ahead
        app.touched([Finger(id: 880, pos: .init(46 + x, 37)), Finger(id: 881, pos: .init(76 + x, 37))], at: now)
        flattest = max(flattest, w.flagBend)
        if w.flagHits > before { before = w.flagHits; phase = 2; clock = 0 }        // brushing another starts the wait again
        if phase == 2 && clock > 3.3 || clock > 40 {
            say(phase == 2 && flattest > 1.4 && w.flagBend < 0.01, String(format: "Flags: bent %.0f degrees, then %@", flattest * 180 / .pi, w.flagBend < 0.01 ? "stood back up" : "stayed down")); stop = 99; reset()
        }
    }
    /// Leans off the trail until a tree gets in the way, then checks the skis carry on back to the trail.
    private func tree(_ now: Double) {
        let w = app.world, m = w.motion, off = abs(m.x - Snow.pathCenter(m.z))
        let x: Double = phase == 0 ? 26 : 0
        app.touched([Finger(id: 850 + phase * 10, pos: .init(46 + x * min(clock, 1), 37)), Finger(id: 851 + phase * 10, pos: .init(76 + x * min(clock, 1), 37))], at: now)
        if phase == 0, let t = w.lastTrick, t.result.title == "Hit a tree" { phase = 1; clock = 0 }
        if phase == 1 && clock > 9 || clock > 30 {
            say(phase == 1 && m.crash == 0 && m.speed > 3 && off < 15, String(format: "Trees: %@, then back on the trail %.0f m from the middle at %.0f m/s", phase == 1 ? "crashed" : "never hit one", off, m.speed)); stop += 1; reset(); app.choose(.trail(12))
        }
    }
    /// Steers onto a ski jump, throws on it, does a backflip and catches it.
    private func ramp(_ now: Double) {
        let w = app.world, m = w.motion
        func put(_ x: Double, _ y: Double, _ id: Int) { app.touched([Finger(id: id, pos: .init(46 + x, y)), Finger(id: id + 1, pos: .init(76 + x, y))], at: now) }
        func turn() { phase += 1; clock = 0 }
        let r = Snow.rampAt(m.z), k = max(r.s > Snow.rampLength ? r.k + 1 : r.k, 0)
        switch phase {
        case 0:
            if clock < 0.5 { put(0, 12, 800); return }
            let ahead = m.z - 12, off = Snow.pathCenter(ahead) + Snow.rampSide(k) - m.x
            put(min(max((atan2(off, 12) - m.heading) * 60, -26), 26), 12, 800)
            if r.k == k && r.s > 3 && r.s < Snow.rampLength { turn() }
            if clock > 40 { say(false, "Ski jump: never reached a ramp"); stop = 99; reset() }
        case 1: put(0, 12 + 62 * min(clock / 0.1, 1), 810); if clock > 0.1 { app.touched([], at: now); turn() }
        case 2: if m.airborne && m.airTime > 0.15 { turn() } else if clock > 3 { say(false, "Ski jump: did not launch"); stop = 99; reset() }
        case 3: put(0, 56 - 30 * min(max(clock - 0.03, 0) / 0.09, 1), 820); if clock > 0.15 { app.touched([], at: now); turn() }
        case 4: if let q = w.tricks.cue, q.closing > 0.97 { put(0, 37, 830); turn() } else if !m.airborne { turn() }
        default:
            put(0, 37, 830); guard !m.airborne, let t = w.lastTrick else { return }
            say(t.result.title == "Backflip" && m.offRamp, String(format: "Ski jump: %@ +%d, %.1f s in the air, %.1f m high", t.result.title, t.result.points, m.lastAir?.time ?? 0, m.lastAir?.height ?? 0)); stop += 1; reset(); app.choose(.trail(4))
        }
    }
    private func next() {
        i += 1; player = nil; reset()
        if let n = opt("--to").flatMap({ Int($0) }), i > n { finish(); return }
        guard i < app.state.profile.lessons.count else { free = 0; app.world.firstPerson = false; app.choose(.page(.ski)); Snow.ramp = 0; return }
        app.openLesson(i); app.world.firstPerson = i % 4 == 3
    }
    private func freeSki(_ now: Double, _ dt: Double) {
        let c = combos[free], w = app.world, id = 900 + free * 10
        func put(_ q: Pair, _ id: Int) { app.touched([Finger(id: id, pos: .init(q.0, q.1)), Finger(id: id + 1, pos: .init(q.2, q.3))], at: now) }
        func go(_ a: Pair, _ b: Pair, _ k: Double, _ id: Int) { let e = min(max(k, 0), 1); put((a.0 + (b.0 - a.0) * e, a.1 + (b.1 - a.1) * e, a.2 + (b.2 - a.2) * e, a.3 + (b.3 - a.3) * e), id) }
        func turn() { phase += 1; clock = 0 }
        switch phase {
        case 0: put((46, 12, 76, 12), id); seen = w.time; if clock > 1.6 && w.motion.crash == 0 && !w.motion.airborne { turn() }
        case 1: go((46, 12, 76, 12), (46, 74, 76, 74), clock / 0.1, id); if clock > 0.1 { app.touched([], at: now); turn() }
        case 2: if clock > 0.2 { turn() }
        case 3: if let h = c.hold { go(h, c.from, clock / 0.1, id + 2); if clock > 0.5 { turn() } } else { turn() }
        case 4: go(c.from, c.to, (clock - 0.03) / 0.09, id + 2); if clock > 0.15 { app.touched([], at: now); turn() }
        case 5: if let q = w.tricks.cue, q.turns == c.turns, q.closing > 0.97 { put((46, 37, 76, 37), id + 4); turn() } else if !w.motion.airborne { turn() }
        default: put((46, 37, 76, 37), id + 4)
        }
        guard phase >= 5, !w.motion.airborne, let t = w.lastTrick, t.time > seen else { return }
        say(t.result.title == c.want, "Free Ski: wanted \(c.want), got \(t.result.title) +\(t.result.points)" + (t.result.perfect ? " perfect" : ""))
        free += 1; reset()
        if free == combos.count { finish() }
    }
    private func finish() { print("\(passed) passed, \(failed) failed"); fflush(stdout); exit(failed == 0 ? 0 : 1) }
}

final class App: NSObject, NSApplicationDelegate, MTKViewDelegate, NSWindowDelegate {
    private let sound = Sound()
    let world = World(), hud = HUD(), state = GameState(); var metrics = Metrics()
    private var autoplay: Autoplay?
    var isAutoplaying: Bool { autoplay != nil }
    private var demoClock = 0.0, timeScale = 1.0
    private var renderer: Renderer!, window: NSWindow!, view: MTKView!
    private(set) var pad: TrackpadView!
    private var scaleCheck = CACurrentMediaTime() + 2, last = CACurrentMediaTime(), locked = false, saved = false
    private var idMap: [NSObject: Int] = [:], nextID = 1
    private var eventTimes: [Double] = [], pending: Double?, latencies: [Double] = [], allLatencies: [Double] = [], rates: [Double] = []
    private var log = "time,finger,x_mm,y_mm\n", logRows = 0

    func applicationDidFinishLaunching(_ n: Notification) {
        hud.paintAhead()
        let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu(); menu.addItem(item); item.submenu = sub
        sub.addItem(withTitle: "Quit Alpine Glide", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); NSApp.mainMenu = menu
        do { renderer = try Renderer() } catch {
            let a = NSAlert(); a.messageText = "Alpine Glide could not start its graphics"; a.informativeText = "\(error)"; a.runModal(); NSApp.terminate(nil); return
        }
        state.profile = Profile.load(); if CommandLine.arguments.contains("--board") { state.profile.ride = 1 } else if CommandLine.arguments.contains("--autoplay") { state.profile.ride = 0 }; applyProfile(); world.setTerrain(.school); world.menuPage = false
        world.setMood(Int.random(in: 0..<2) == 0 ? 0 : 4)
        NSEvent.isMouseCoalescingEnabled = false          // deliver every trackpad sample
        // The self-playing test uses a small corner window and never takes the pointer, keyboard or focus.
        let auto = CommandLine.arguments.contains("--autoplay"), windowed = auto || CommandLine.arguments.contains("--windowed"), slot = opt("--from").flatMap { Double($0) }.map { $0 > 9 ? 2.0 : 1.0 } ?? 0.0
        window = GameWindow(contentRect: auto ? NSRect(x: 20 + slot * 470, y: 60, width: 460, height: 300) : windowed ? Self.screen.visibleFrame : Self.screen.frame,
                            styleMask: windowed ? [.titled, .closable, .miniaturizable, .resizable] : [.borderless], backing: .buffered, defer: false)
        window.title = "Alpine Glide"; window.delegate = self; window.isReleasedWhenClosed = false
        view = MTKView(frame: .zero, device: renderer.device); view.colorPixelFormat = .bgra8Unorm; view.preferredFramesPerSecond = Self.screenRate
        if let p = opt("--pixels")?.split(separator: "x").compactMap({ Double($0) }), p.count == 2 { view.autoResizeDrawable = false; view.drawableSize = CGSize(width: p[0], height: p[1]) }      // test the full-screen load in a small window
        (view.layer as? CAMetalLayer)?.maximumDrawableCount = 3
        pad = TrackpadView(self); window.contentView = NSView()
        for v in [view!, pad!] as [NSView] { v.frame = window.contentView!.bounds; v.autoresizingMask = [.width, .height]; window.contentView!.addSubview(v) }
        view.delegate = self; hud.openTitle()
        if let n = opt("--stuck").flatMap({ Int($0) }) { deaf = n; view.isPaused = true }      // test: drawing that never starts, and ignores the first n tries to start it
        let watch = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.keepDrawing() }; RunLoop.main.add(watch, forMode: .common)
        if auto { window.ignoresMouseEvents = true; if !CommandLine.arguments.contains("--show") { window.alphaValue = 0.01 }        // tests stay out of sight
            window.level = .floating; window.orderFrontRegardless() } else { window.makeKeyAndOrderFront(nil); window.makeFirstResponder(pad); NSApp.activate(ignoringOtherApps: true) }
        // --autoplay --shop: only the shop. Works behind a locked screen too, where windows get no frames.
        if CommandLine.arguments.contains("--autoplay") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if CommandLine.arguments.contains("--online") { self.pad.isHidden = true; self.view.isPaused = true; self.pulse = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.view.draw() }; RunLoop.main.add(self.pulse!, forMode: .common) }      // runs behind a locked screen too
            self.autoplay = Autoplay(self); if CommandLine.arguments.contains("--shop") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.autoplay!.shop(); fflush(stdout); exit(0) } }
        } }
        if CommandLine.arguments.contains("--autostart") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if let l = opt("--lesson"), let t = Trick(rawValue: l) { self.openLesson(Lesson.all.firstIndex { $0.trick == t }!) } else { self.choose(.page(.ski)) } } }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { setLock(false); if isAutoplaying { print("closed"); fflush(stdout) }; if renderer != nil { saveProfile() } }
    func applicationWillResignActive(_ n: Notification) {
        if isAutoplaying { return }
        if state.online.racing { setLock(false) }      // a race goes on without you
        pause()
    }
    func applicationDidBecomeActive(_ n: Notification) { if state.online.racing && state.running { setLock(true) } }

    func setLock(_ on: Bool) {
        guard on != locked, !isAutoplaying else { return }; locked = on
        shieldGestures(on)
        if on {
            // Touches go to whatever is under the pointer, so park it in the middle and freeze it.
            let f = window.frame, h = NSScreen.screens[0].frame.height
            CGWarpMouseCursorPosition(CGPoint(x: f.midX, y: h - f.midY)); CGAssociateMouseAndMouseCursorPosition(0); NSCursor.hide()
        } else { CGAssociateMouseAndMouseCursorPosition(1); NSCursor.unhide() }
    }
    /// Keeps system swipes (switch screens, Mission Control, Notification Center) from interrupting play.
    /// This belongs to the running app, so macOS undoes it by itself if the game quits or crashes.
    private func shieldGestures(_ on: Bool) {
        NSApp.presentationOptions = on ? [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication] : []
        // Stationary and on every Space: even if a swipe gets through, the game stays put on top.
        window.collectionBehavior = on ? [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle] : [.managed]
        window.level = on ? .screenSaver : .normal
        if on { window.makeKeyAndOrderFront(nil); window.makeFirstResponder(pad) }
    }
    func start(_ m: GameState.Mode) {
        guard NSApp.isActive || isAutoplaying else { return }
        state.mode = m; state.running = true; state.paused = false; state.title = false; world.menuPage = nil; world.tracker.releaseAll(); demoClock = CACurrentMediaTime()
        world.tricks.resetScore(); world.tricks.enabled = true; world.firstPerson = state.profile.view == 1
        world.tracker.frontBack = world.board
        if case .test = m { world.tracker.frontBack = false; state.guided = GuidedTest(); saved = false; allLatencies = []; rates = []; log = "time,finger,x_mm,y_mm\n"; logRows = 0; world.tricks.enabled = false }
        if case .free = m {} else { world.setTerrain(.school); world.skyCycle = false }
        setLock(true)
    }
    /// Free Ski, Training or a mountain, always from the top.
    func ski(_ r: GameState.Run, lift: Bool = true) {
        state.run = r
        switch r {
        case .free: world.setTerrain(.freeSki)
        case .training: world.setTerrain(.training)
        case .trail(let i): world.setTrail(i); state.grade = Mountain.all[i].grade
        case .jump(let i): world.setJump(i)
        case .wing(let i): world.setWing(i)
        }
        start(.free); if state.running { world.skyCycle = world.sport == nil; restart(); if world.sport != nil { world.tricks.enabled = false } }
        if state.running, case .trail = r, lift, !isAutoplaying || opt("--ride") != nil { world.startLift() }
    }
    /// From the finish of one trail, up the lift to the next.
    func keepGoing() {
        world.tricks.bank(); tally(); guard let i = world.trail.map(World.after) else { return }
        state.profile.trail = i; saveProfile(); ski(.trail(i))
    }
    /// Esc while skiing: everything holds still until you carry on. Lessons and the trackpad test go straight to the menu.
    func pause() {
        guard state.running, !state.online.racing else { return }
        guard case .free = state.mode, !world.finished, world.jumper?.phase != .done else { leave(); return }
        state.running = false; state.paused = true; hud.leaveScreen(); hud.mouse = nil; setLock(false); world.tracker.releaseAll(); saveProfile()
    }
    private func resume() { guard state.paused else { return }; state.paused = false; state.pauseSettings = false; state.running = true; hud.leaveScreen(); world.tracker.releaseAll(); setLock(true) }
    /// Back to the menu, for good.
    func leave() {
        state.paused = false; state.pauseSettings = false; hud.leaveScreen()
        if world.sport != nil { world.setTerrain(.school); restart() } else if world.motion.crash == 0 { world.tricks.bank(); tally() }       // leaving on your feet keeps what you earned
        if world.ride != nil || world.offAt != nil { restart() }
        state.running = false; world.menuPage = state.page != nil; hud.mouse = nil; setLock(false); world.tracker.releaseAll(); saveThrows(); saveProfile()
    }
    func saveProfile() { if autoplay == nil { state.profile.save() } }
    /// Time eases off for the take-off and the balancing on a jumping hill, and for tricks under the parachute.
    private var sportPace: Double {
        if let j = world.jumper { return j.phase == .running && j.toLip < 0.9 ? 0.5 : j.phase == .flying ? 0.8 : 1 }
        return world.wing?.stunt != nil ? max(state.profile.airTime, 0.6) : 1
    }
    private(set) var pace = 1.0         // how fast time is meant to run
    private var quality = -1
    func applyProfile() {
        let p = state.profile, w = world
        w.board = p.ride == 1; w.setSkin(p.design(state.editing ? Skin.draft : p.skin)); w.flag = Flag.all[p.flag]; w.tracker.steerScale = p.steerScale; w.motion.jumpScale = p.jumpScale; w.tricks.window = p.window; sound.enabled = p.sound == 1
        if p.quality != quality { quality = p.quality; renderer.renderScale = min(p.maxScale, 0.65) }      // it finds its own level from here
    }
    private func restart() { world.restart(); demoClock = CACurrentMediaTime(); lastDistance = world.motion.distance }
    /// Ends the demo and hands over with a fresh start.
    func myTurn(_ s: School) { s.skipDemo(); restart() }
    func openLesson(_ i: Int) { state.lesson = i; state.page = .school; start(.lesson(School(state.profile.lessons[i]))); if state.running { restart() } }
    private func nextLesson() { openLesson((state.lesson + 1) % state.profile.lessons.count) }
    func click(_ p: CGPoint, testing: Bool = false) {
        guard !isAutoplaying || testing, !state.running, let h = hud.hits.last(where: { $0.rect.contains(p) }) else { return }
        choose(h.hit)
    }
    /// Back to the title screen, from the menu or any of its pages.
    private func goHome() { state.page = nil; state.editing = false; state.title = true; world.menuPage = false; hud.openTitle(); saveProfile() }
    func choose(_ h: MenuHit) {
        let asked = state.resetAsk; state.resetAsk = false
        switch h {
        case .online(let o): online(o); return
        case .resetSchool:      // only the lessons for what you are riding now, skis or snowboard
            if asked { state.profile.learned.subtract(state.profile.lessons.map(\.key)); state.lesson = 0; saveProfile() } else { state.resetAsk = true }
            return
        case .lock: state.code = ""; state.codeWrong = false; hud.leaveScreen(); return
        case .codeCancel: state.code = nil; state.codeWrong = false; hud.leaveScreen(); return
        case .codeEnter: enterCode(); return
        case .resume: resume(); return
        case .again: resume(); restart(); return
        case .leave: leave(); return
        case .pauseSettings(let on): state.pauseSettings = on; hud.leaveScreen(); return
        case .enter: state.title = false; hud.leaveScreen()
        case .page(.ski): state.page = nil; ski(.free); return
        case .page(.training): state.page = nil; ski(.training); return
        case .page(.coins) where !Page.coinShop, .pack where !Page.coinShop: return
        case .page(.quit): saveProfile(); NSApp.terminate(nil); return
        case .home: goHome(); return
        case .page(let p): state.page = state.page == p ? nil : p; state.editing = false; state.short = 0; state.shelf = 0; hud.scroll = 0
        case .lesson(let i): openLesson(i); return
        case .test: start(.test); return
        case .jump(let i): ski(.jump(i)); return
        case .wing(let i): ski(.wing(i)); return
        case .trail(let i): state.profile.trail = i; saveProfile(); ski(.trail(i)); return
        case .grade(let q): state.grade = q
        case .skin(let i): state.short = state.profile.choose(skin: i); state.shortSkin = i
        case .pack(let i):       // quick clicks add up in the number shown
            let now = CACurrentMediaTime(), n = state.profile.take(pack: i); hud.paid = ((hud.paid.map { now - $0.at < 1.1 ? $0.coins : 0 } ?? 0) + n, now)
        case .shelf(let i): state.shelf = i; state.short = 0; hud.scroll = 0
        case .make(let on): state.editing = on; state.short = 0; hud.leaveScreen()
        case .gear(let i): state.profile.ride = i
        case .save: state.short = state.profile.saveDesign(); if state.short == 0 { state.editing = false; state.shelf = Skin.yours; hud.leaveScreen() }
        case .mine(let part, let v): state.profile.mine[part] = v; state.short = 0
        case .flag(let i): state.profile.flag = i
        case .setting(let i, let k): state.profile[keyPath: Profile.settings[i].key] = k
            if state.paused { world.firstPerson = state.profile.view == 1; applyProfile(); saveProfile(); return }
        }
        if !state.running { world.menuPage = state.page != nil }
        applyProfile(); saveProfile(); wearOnline()
    }

    func fingerID(_ o: NSObjectProtocol & NSCopying) -> Int {
        let k = o as! NSObject; if let i = idMap[k] { return i }
        if idMap.count > 500 { idMap.removeAll() }
        nextID += 1; idMap[k] = nextID; return nextID
    }
    func touched(_ f: [Finger], at time: Double) {
        guard state.running, state.school?.phase != .demo else { return }
        world.tracker.update(f, at: time); eventTimes.append(time); if pending == nil { pending = time }
        if logRows < 60000 { for x in f { log += String(format: "%.4f,%d,%.3f,%.3f\n", time, x.id, x.pos.x, x.pos.y); logRows += 1 } }
    }
    func key(_ e: NSEvent, testing: Bool = false) {
        if isAutoplaying && !testing { return }
        if state.code != nil { typeCode(e); return }
        if state.online.typing != nil { typeOnline(e); return }
        if state.online.racing && state.running { raceKey(e); return }
        if e.keyCode == 53 { if state.pauseSettings { choose(.pauseSettings(false)) } else if state.paused { resume() } else if state.running { pause() } else if state.editing { choose(.make(false)) } else if state.page != nil { state.page = nil; world.menuPage = false } else if !state.title { goHome() }; return }
        let k = e.charactersIgnoringModifiers?.lowercased(), go = k == " " || e.keyCode == 36
        if k == "t" { world.nextSky(); return }
        guard state.running else {
            switch e.keyCode {
            case 123: hud.moveFocus(-1, 0)
            case 124: hud.moveFocus(1, 0)
            case 125: hud.moveFocus(0, -1)
            case 126: hud.moveFocus(0, 1)
            case 48 where state.title || state.paused: hud.moveFocus(0, -1)
            case 48: hud.mouse = nil; let p = Page.open[((state.page.flatMap { Page.open.firstIndex(of: $0) } ?? -1) + 1) % Page.open.count]; state.page = p; world.menuPage = true; hud.focus = "page\(p.rawValue)"
            default: if go { if let f = hud.focus, let h = hud.hits.first(where: { $0.id == f }) { choose(h.hit) } else { choose(state.paused ? .resume : state.title ? .enter : .page(.ski)) } }
            }
            return
        }
        if k == "c" { world.firstPerson.toggle(); return }
        if world.sport != nil {
            if k == "h" { state.showPanels.toggle() } else if k == "n" { nextSport() } else if k == "p" { restart() }
            else if go { if world.jumper?.phase == .gate { world.jumper?.go() } else if world.jumper?.phase == .done || world.finished { restart() } }
            return
        }
        if k == "r", !world.board, case .free = state.mode { world.tracker.doubleClicked(); return }      // poles
        if k == "e", case .free = state.mode { world.toggleFocus(); return }
        if k == "h" { state.showPanels.toggle() }
        switch state.mode {
        case .free:
            if world.ride != nil || world.offAt != nil { if go || k == "p" { restart() } } else if (world.trail != nil || Snow.lanes) && k == "p" { restart() } else if world.finished && go { if world.trail == nil { restart() } else { keepGoing() } }
        case .test: if k == "n" { state.guided.skip() } else if k == "r" { start(.test) }
        case .lesson(let s):
            if k == "n" || (go && s.phase == .done) { nextLesson() }
            else if go { if s.phase == .demo { myTurn(s) } else { s.replay(); restart() } }
        }
    }

    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
    private static var screen: NSScreen { NSScreen.main ?? NSScreen.screens[0] }
    /// macOS can say 0 when the Mac is locked.
    private static var screenRate: Int { let n = screen.maximumFramesPerSecond; return n > 0 ? n : 60 }
    private var stuck = 0, deaf = 0, pulse: Timer?
    /// A game started while the Mac is locked can end up with a window that never draws. If it is in view and nothing has been drawn for a second, start it again, trying harder each time.
    private func keepDrawing() {
        guard window.occlusionState.contains(.visible), CACurrentMediaTime() - last > 1 else { if stuck > 0 { print("Drawing again after \(stuck) tries"); fflush(stdout) }; stuck = 0; return }
        stuck += 1; view.preferredFramesPerSecond = Self.screenRate
        if stuck <= deaf && stuck < 3 { return }
        switch stuck {
        case 1: view.isPaused = true; view.isPaused = false
        case 2: view.removeFromSuperview(); view.frame = window.contentView!.bounds; window.contentView!.addSubview(view, positioned: .below, relativeTo: pad); view.isPaused = true; view.isPaused = false
        default:
            if pulse != nil { return }; view.isPaused = true
            pulse = Timer(timeInterval: 1 / Double(view.preferredFramesPerSecond), repeats: true) { [weak self] _ in self?.view.draw() }; RunLoop.main.add(pulse!, forMode: .common)
        }
    }
    func draw(in v: MTKView) {
        let now = CACurrentMediaTime(), dt = min(now - last, 0.05); last = now
        if dt > 0 { metrics.fps += (1 / dt - metrics.fps) * 0.05 }
        metrics.gpu = renderer.gpuMS
        // Trade a little sharpness for a steady frame rate, checked every second.
        if now - scaleCheck > 1 {
            scaleCheck = now
            if CommandLine.arguments.contains("--log") { print(String(format: "%.0f fps, GPU %.1f ms, scale %.2f, drawable %.0fx%.0f, learning %@, playing %d, active %d, shield %lu, level %d, covers screen %d", metrics.fps, metrics.gpu, renderer.renderScale, view.drawableSize.width, view.drawableSize.height, state.school.map { "\($0.phase)" } ?? "-",
                state.running ? 1 : 0, NSApp.isActive ? 1 : 0, NSApp.currentSystemPresentationOptions.rawValue, window.level.rawValue, window.frame == window.screen?.frame ? 1 : 0)); fflush(stdout) }
            let budget = 1000 / Double(view.preferredFramesPerSecond)
            // Act on missed frames, or on frames long enough to queue up and add touch lag. Lighter GPU load
            // than that is ignored, because the GPU just lowers its clock and the timing misleads.
            if metrics.fps < Double(view.preferredFramesPerSecond) * 0.94 || metrics.gpu > budget * 1.1 { renderer.renderScale = max(0.45, renderer.renderScale - (metrics.fps < Double(view.preferredFramesPerSecond) * 0.8 ? 0.12 : 0.05)) }
            else if metrics.gpu < budget * 0.6 { renderer.renderScale = min(state.profile.maxScale, renderer.renderScale + 0.05) }
        }
        eventTimes.removeAll { $0 < now - 1 }
        // Rate while fingers are moving; the trackpad goes quiet when they are still.
        if eventTimes.count > 20, let a = eventTimes.first, let b = eventTimes.last, b - a > 0.3 { metrics.hz = Double(eventTimes.count - 1) / (b - a); rates.append(metrics.hz) }
        autoplay?.step(now: now, dt: dt)
        if raceStep(now) { if let d = v.currentDrawable, v.drawableSize.width > 0 { renderer.draw(world, to: d.texture, prepare: { $0.present(d) }) }; pad.needsDisplay = true; return }
        if state.paused { if !isAutoplaying { sound.ride(world, running: false, pace: 1) }; if let d = v.currentDrawable, v.drawableSize.width > 0 { renderer.draw(world, to: d.texture, prepare: { $0.present(d) }) }; pad.needsDisplay = true; return }
        // Time slows in the air, more so in Ski School, so there is room to do the trick and catch it. Never over mounds, where the rhythm matters.
        let slow = world.motion.crash == 0 && state.running && world.sport != nil ? sportPace : world.motion.crash > 0 ? 0.68 : !state.running || !world.motion.airborne || world.skyCycle && Snow.moguls(world.motion.z) > 0 ? world.motion.rail != nil ? 0.88 : 1 : world.offRail || world.sport != nil ? 1 : state.school != nil ? 0.5 : state.profile.airTime
        let racing = state.online.racing && state.running       // everyone gets the same slow motion in a race, whatever their settings
        if state.running && !racing { world.runFocus(dt) }
        let wanted = racing ? Online.pace(world) : world.focusing ? min(slow, 0.4) : slow
        pace = wanted; timeScale += (pace - timeScale) * (1 - exp(-dt * 10))
        let gdt = dt * timeScale
        let c: SkiControl, demoing = state.school?.phase == .demo
        if state.running, let s = state.school {
            let demo = s.phase == .demo; s.step(world.motion, world.tricks.cue, dt: gdt)
            if s.phase == .demo { demoClock += gdt; world.tracker.update(s.demoFingers, at: demoClock); c = world.tracker.advance(to: demoClock) }
            else { if demo { restart() }; c = world.tracker.advance(to: now) }
        } else { c = world.tracker.advance(to: now) }
        world.step(c, dt: Float(gdt), fingerDt: demoing ? gdt : dt)
        if state.running { if world.sport != nil { sportTally() } else { tally() } }
        if !isAutoplaying { sound.ride(world, running: state.running, pace: timeScale) }
        if world.motion.rail == nil, state.running, !isAutoplaying { if let q = world.motion.thump { sound.playThud(0.45 + 0.55 * q) } else if world.motion.brushed { sound.playThud(0.25) } }
        if world.sportFell, state.running, !isAutoplaying { sound.playWasted() }
        if racing { raceAfter(now) }
        if state.running, !racing, world.finishedNow, let i = world.trail {
            let n = Mountain.all[i].name; state.lastBest = state.profile.times[n]; state.lastPoints = state.profile.points[n]
            state.profile.finished(n, time: world.trailTime, points: world.tricks.score); saveProfile()
        }
        if state.running, world.tricks.result?.wipeout == true, !isAutoplaying { sound.playWasted() }
        if state.running {
            if let s = state.school {
                s.saw(world.tricks.result)
                if s.phase == .done && autoplay == nil && state.profile.learned.insert(s.lesson.key).inserted { saveProfile() }
            }
            if case .test = state.mode { state.guided.step(world.tracker, dt: dt); if state.guided.done && !saved { saved = true; save() } }
        }
        if world.motion.landed != nil || world.flagHit || world.motion.thump != nil || world.motion.brushed { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        guard v.drawableSize.width > 0, let d = v.currentDrawable else { return }
        if let p = pending {
            pending = nil
            d.addPresentedHandler { [weak self] x in
                let t = x.presentedTime; guard t > 0 else { return }
                DispatchQueue.main.async { self?.record(t - p) }
            }
        }
        renderer.draw(world, to: d.texture, prepare: { $0.present(d) })
        pad.needsDisplay = true
    }
    private var jumpDone = false
    private func nextSport() {
        switch world.sport { case .jump(let i): ski(.jump((i + 1) % JumpSite.all.count)); case .wing(let i): ski(.wing((i + 1) % WingSite.all.count)); case nil: break }
    }
    /// Keeps records and pays coins once a jump or a flight is over.
    private func sportTally() {
        let m = world.motion, moved = m.distance - lastDistance; lastDistance = m.distance; if moved < 5 { state.profile.distance += moved }
        state.profile.topSpeed = max(state.profile.topSpeed, m.shownKPH / 3.6)
        if world.sportFell { state.profile.wipeouts += 1 }
        if let r = world.jumper?.result, let n = world.jumpSite?.name {
            guard !jumpDone else { return }; jumpDone = true; let old = state.profile.jumps[n]; state.lastJump = old
            if !r.fell { state.profile.jumps[n] = [max(old?[0] ?? 0, r.metres), max(old?[1] ?? 0, r.points)] }; state.profile.earn(Int(r.points) * 4); saveProfile()
        } else { jumpDone = false }
        if world.finishedNow, let w = world.wing, let n = world.wingSite?.name {
            state.lastWing = state.profile.wings[n]; state.profile.wings[n] = max(state.lastWing ?? 0, w.score); state.profile.earn(w.score / 2); saveProfile()
        }
    }
    private var lastDistance = 0.0, lastScore = 0
    private func tally() {
        let m = world.motion, moved = m.distance - lastDistance; lastDistance = m.distance
        guard state.school?.phase != .demo else { return }
        if moved < 5 { state.profile.distance += moved }
        state.profile.topSpeed = max(state.profile.topSpeed, m.shownKPH / 3.6)
        if m.landed != nil, let a = m.lastAir { state.profile.longestAir = max(state.profile.longestAir, a.time) }
        let score = world.tricks.score; if score > lastScore { state.profile.earn(score - lastScore) }; lastScore = score
        if let r = world.tricks.result { if r.wipeout { state.profile.wipeouts += 1 } else { state.profile.caught += r.tricks.filter { !$0.isJump }.count } }
        if case .free = state.mode {
            if world.training {
                if world.reached < 5 { state.lastMetres = state.profile.bestTraining }      // the record this run has to beat
                state.profile.bestTraining = max(state.profile.bestTraining, Int(world.reached)); if world.finishedNow { saveProfile() }
            }
            state.profile.best = max(state.profile.best, world.tricks.score)
        }
    }
    private func record(_ s: Double) {
        latencies.append(s); if latencies.count > 180 { latencies.removeFirst() }
        if allLatencies.count < 100000 { allLatencies.append(s) }
        let a = latencies.sorted(); metrics.latency = a[a.count / 2]; metrics.p95 = a[min(a.count - 1, a.count * 95 / 100)]
    }

    // The app lives in <project>/build, so results land next to the source.
    static let results = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("TestResults")
    /// Keeps the speed of real throws, for tuning jumps.
    private func saveThrows() {
        guard autoplay == nil else { return }
        let r = world.tracker.releases.filter { $0.forward > 0 }; guard !r.isEmpty, let d = try? JSONEncoder().encode(r) else { return }
        try? FileManager.default.createDirectory(at: App.results, withIntermediateDirectories: true)
        try? d.write(to: App.results.appendingPathComponent("throws.json"))
    }

    private struct Report: Codable {
        var date: Date, passed: Int, total: Int, steps: [GuidedTest.Step], jitterMM: Double?
        var touchHz: Double?, latencyMedianMS: Double?, latencyP95MS: Double?, fps: Double, gpuMS: Double, padWidthMM: Double, padHeightMM: Double
    }
    private func save() {
        let l = allLatencies.sorted(), r = rates.sorted(), n = l.count
        let rep = Report(date: Date(), passed: state.guided.passed, total: state.guided.steps.count, steps: state.guided.steps, jitterMM: state.guided.jitterMM,
                         touchHz: r.isEmpty ? nil : r[r.count / 2], latencyMedianMS: n > 0 ? l[n / 2] * 1000 : nil, latencyP95MS: n > 0 ? l[min(n - 1, n * 95 / 100)] * 1000 : nil,
                         fps: metrics.fps, gpuMS: metrics.gpu, padWidthMM: world.tracker.padSize.x, padHeightMM: world.tracker.padSize.y)
        let dir = App.results
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]; enc.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try enc.encode(rep).write(to: dir.appendingPathComponent("latest.json")); try log.write(to: dir.appendingPathComponent("touches.csv"), atomically: true, encoding: .utf8)
        } catch { NSLog("Could not save results: \(error)") }
    }
}
