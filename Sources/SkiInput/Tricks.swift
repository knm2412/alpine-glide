import Foundation

public enum Trick: String, Codable, CaseIterable {
    case oneSki, tailPress, nosePress, butter, powerslide                          // on the snow
    case jump, spin, backflip, frontflip, spread, cross, daffy         // in the air
    case kickflip, heelflip, shoveIt, treFlip                          // in the air, borrowed from skateboarding
    case eurocarve, method, indy, shifty, misty, barrel, rodeo, cork   // only on a snowboard
    case ollie, frontside, backside, wildcat, tamedog, noseGrab, tailGrab
    public enum Group: String, CaseIterable { case snow = "On the snow", air = "In the air", grab = "Grabs", skate = "Skateboard tricks", offAxis = "Off-axis tricks" }
    public var isJump: Bool { self == .jump || self == .ollie }
    var isSpin: Bool { self == .spin || self == .frontside || self == .backside }
    public var group: Group {
        switch self {
        case .oneSki, .tailPress, .nosePress, .butter, .powerslide, .eurocarve: .snow
        case .kickflip, .heelflip, .shoveIt, .treFlip: .skate
        case .misty, .barrel, .rodeo, .cork: .offAxis
        case .noseGrab, .tailGrab, .method, .indy, .shifty: .grab
        default: .air
        }
    }

    public var name: String {
        switch self {
        case .oneSki: "One-Ski Glide"; case .tailPress: "Tail Press"; case .nosePress: "Nose Press"; case .butter: "Butter 360"
        case .jump: "Jump"; case .spin: "360 Spin"; case .backflip: "Backflip"; case .frontflip: "Front Flip"
        case .spread: "Spread Eagle"; case .cross: "Iron Cross"; case .daffy: "Daffy"
        case .powerslide: "Powerslide"; case .kickflip: "Kickflip"; case .heelflip: "Heelflip"; case .shoveIt: "Shove-It"; case .treFlip: "Tre Flip"
        case .eurocarve: "Eurocarve"; case .method: "Method Grab"; case .indy: "Indy Grab"; case .shifty: "Shifty"
        case .misty: "Misty Flip"; case .barrel: "Barrel Roll"; case .rodeo: "Rodeo Flip"; case .cork: "Cork"
        case .ollie: "Ollie"; case .frontside: "Frontside 360"; case .backside: "Backside 360"; case .wildcat: "Wildcat"; case .tamedog: "Tamedog"; case .noseGrab: "Nose Grab"; case .tailGrab: "Tail Grab"
        }
    }
    public var inAir: Bool { group != .snow }
    var points: Int {
        switch self {
        case .oneSki, .tailPress, .nosePress, .powerslide, .eurocarve: 100; case .butter, .shoveIt: 300; case .kickflip, .heelflip: 350; case .treFlip: 600; case .jump: 50; case .spin: 300
        case .backflip, .frontflip: 500; case .spread, .indy: 200; case .cross, .daffy, .method, .shifty: 250; case .barrel: 350; case .cork: 500; case .misty, .rodeo: 600
        case .ollie: 50; case .frontside, .backside: 300; case .wildcat, .tamedog: 500; case .noseGrab, .tailGrab: 200
        }
    }
}

/// Something worth telling the player about.
public struct TrickResult {
    public var tricks: [Trick], title: String, points: Int, wipeout = false, perfect = false
    /// Points for something other than a trick.
    public static func bonus(_ title: String, _ points: Int) -> TrickResult { TrickResult(tricks: [], title: title, points: points) }
}

/// What to draw while a trick is waiting to be caught.
public struct CatchCue {
    public enum Kind { case rotation, pose }
    public var kind: Kind
    public var closing: Double      // 0 just started ... 1 the moment to catch
    public var ready: Bool          // catching now would work
    public var loose: Bool          // fingers are off, so putting them down is a catch
    public var turns: Int           // turns you would get by catching at the next chance
    public var doomed: Bool         // too low to finish: the ground comes first
    public var airLeft: Double
}
public enum CatchMark { case perfect, good, early }

/// Reads finger movement as tricks and says how the skis should be posed.
/// In the air: swipe to start a flip or spin, let go, then put both fingers down to catch it.
/// Poses follow the fingers and are caught by bringing the fingers back. Landing with anything uncaught is a wipeout.
public final class TrickEngine {
    // Pose, for drawing
    public private(set) var spin = 0.0          // total turns to the right; never wraps, so grooves stay continuous
    public private(set) var flip = 0.0          // turns, + is a backflip
    public private(set) var spread = 0.0, cross = 0.0   // 0...1
    public private(set) var daffy = 0.0         // -1 right ski forward ... +1 left ski forward
    public private(set) var press = 0.0         // -1 nose ... +1 tail
    public private(set) var roll = 0.0, shove = 0.0     // turns of each ski about its own length, and flat about its own middle
    public private(set) var noseGrab = 0.0, tailGrab = 0.0, laid = 0.0      // snowboard: 0...1, and -1 left ... +1 right for a eurocarve
    private var lean = 1.0
    public private(set) var cork = 0.0          // turns about an axis halfway between a spin and a roll
    public private(set) var slide = 0.0         // powerslide: -1 skis left ... +1 skis right

    public private(set) var result: TrickResult?        // set for one step
    public private(set) var mark: CatchMark?            // set for one step
    public private(set) var cue: CatchCue?
    public private(set) var score = 0           // banked for good
    /// Points stack up here, and are banked after `patience` seconds without a trick. A wipeout loses them.
    public private(set) var stack = 0, stacked = 0, idle = 0.0
    public private(set) var banked: Int?, lost: Int?    // set for one step
    public static let patience = 5.0
    public var enabled = true
    /// A snowboard has tricks of its own, read from what the front and back fingers do.
    public var board = false
    public var bonus = 1.0          // points for air tricks are multiplied by this
    public var window = 0.15                    // seconds either side of the perfect moment

    static let swipe = 13.0, minAir = 0.55, poseTime = 0.22
    /// A trick started with less air than `room` left gets a little pop up to finish it, `pops` times in one jump.
    static let room = 0.90, pops = 3
    private var popped = 0
    private func roomy(_ m: SkiMotion) -> Bool {
        if m.airLeft < Self.room && popped < Self.pops { popped += 1; m.lift(Self.room) }
        return m.airLeft > Self.minAir
    }

    private struct Rotation { var trick: Trick, dir: Double, rate: Double, done = 0.0, loose = false, held = false }
    private struct Caught { var trick: Trick, turns = 1, perfect = false }
    private var rot: Rotation?, base: [SIMD2<Double>]?, session = -1
    private var air: [Caught] = [], pose: (trick: Trick, time: Double)?
    private var lastMean = SIMD2(0.0, 0.0), swipeSpeed = 0.0
    private var twist: [(t: Double, d: Double)] = [], twistReady = true, clock = 0.0
    private var hold: (trick: Trick, time: Double)?, settle = 0.0

    public init() {}
    public func resetScore() { score = 0; dropStack() }
    public func addScore(_ n: Int) { guard n > 0 else { return }; stack += n; stacked += 1; idle = 0 }
    /// Makes the stacked points safe now.
    public func bank() { if stack > 0 { score += stack; banked = stack }; dropStack() }
    private func dropStack() { stack = 0; stacked = 0; idle = 0 }
    private func loseStack() { if stack > 0 { lost = stack }; dropStack() }
    /// The wait only runs between tricks, never in the middle of one.
    private func wait(_ m: SkiMotion, _ dt: Double) {
        if m.crash > 0 { loseStack(); return }
        guard stack > 0, !m.airborne, m.rail == nil, rot == nil, hold == nil else { return }
        idle += dt; if idle >= Self.patience { bank() }
    }
    private var carried = false     // the fingers have been down, steering, since before the skis left the snow
    private var quiet = false       // dropping off a rail is not a jump of its own
    private var fell = false        // already wiped out in the air, so the landing scores nothing
    /// Skied into something solid.
    public func hitTree(_ m: SkiMotion) { crash(m, "Hit a tree") { m.hitTree() } }
    public func hitPenguins(_ m: SkiMotion) { crash(m, "Hit the penguins") { m.knock() } }
    private func crash(_ m: SkiMotion, _ title: String, _ stop: () -> Void) {
        if let q = rot { unwind(q, to: q.done.rounded()) }
        rot = nil; pose = nil; hold = nil; air = []; cue = nil; fell = m.airborne; stop()
        score(TrickResult(tricks: [], title: title, points: 0, wipeout: true))
    }
    /// Drops whatever trick is under way and straightens the skis.
    public func restart() {
        dropStack(); banked = nil; lost = nil
        fell = false; rot = nil; pose = nil; hold = nil; air = []; twist = []; twistReady = true; base = nil; session = -1
        spin = 0; flip = 0; roll = 0; shove = 0; cork = 0; slide = 0; settle = 0; noseGrab = 0; tailGrab = 0; laid = 0; spread = 0; cross = 0; daffy = 0; press = 0; swipeSpeed = 0
        result = nil; mark = nil; cue = nil
    }

    /// `fingerDt` is real time, which differs from game time while the game is slowed down.
    public func step(_ c: SkiControl, _ m: SkiMotion, dt: Double, fingerDt: Double? = nil) {
        clock += dt; m.board = board; result = nil; mark = nil; cue = nil; banked = nil; lost = nil
        defer { wait(m, dt) }
        guard enabled else { rot = nil; pose = nil; relax(dt); press *= exp(-14 * dt); slide = 0; m.slide = 0; hold = nil; let k = 1 - exp(-14 * dt); spin += settle * k; settle -= settle * k; flip -= flip * k; roll -= roll * k; shove -= shove * k; cork -= cork * k; return }
        let both = c.down[0] && c.down[1]
        if !both { carried = false } else if !m.airborne { carried = true }
        let fresh = c.session != session && both            // both fingers have just come down
        if c.session != session { session = c.session; base = nil; twist = [] }
        if both && base == nil { base = c.offset; lastMean = (c.offset[0] + c.offset[1]) / 2; swipeSpeed = 0 }

        if m.tookOff != nil || !m.airborne { popped = 0 }
        if m.tookOff != nil {
            finishHold(); air = []; pose = nil; fell = false
            if let q = rot { settle += (1 - q.done) * q.dir; rot = nil }    // a butter cut short by a jump
            base = both ? c.offset : nil
        }
        if let g = m.railed {
            quiet = true
            if g.metres > 2 {
                score(TrickResult(tricks: [], title: String(format: "%@ Slide %.0f m", g.rail.name, g.metres), points: g.rail.points + Int(g.metres * (g.rail.small ? 30 : 15))))
            }
        } else if m.tookOff != nil { quiet = false }
        if m.airborne { inAir(c, both, fresh, m, dt, fingerDt ?? dt) } else {
            if m.landed != nil { land(m) }
            if m.crash > 0 { relax(dt); press *= exp(-14 * dt); slide *= exp(-14 * dt); hold = nil } else { onSnow(c, both, m, dt) }
        }
        // Whatever is left after a catch or a crash unwinds the short way.
        let k = 1 - exp(-14 * dt)
        spin += settle * k; settle -= settle * k
        if rot == nil { flip -= flip * k; roll -= roll * k; shove -= shove * k; cork -= cork * k }
        m.slide = m.airborne ? 0 : abs(slide)
    }

    // MARK: air
    private var shape: Trick? {
        if board { return noseGrab > 0.4 ? .noseGrab : tailGrab > 0.4 ? .tailGrab : spread > 0.4 ? .method : cross > 0.4 ? .indy : abs(daffy) > 0.4 ? .shifty : nil }
        return spread > 0.4 ? .spread : cross > 0.4 ? .cross : abs(daffy) > 0.4 ? .daffy : nil
    }

    private func inAir(_ c: SkiControl, _ both: Bool, _ fresh: Bool, _ m: SkiMotion, _ dt: Double, _ fdt: Double) {
        press *= exp(-14 * dt); slide *= exp(-14 * dt); laid *= exp(-14 * dt)
        if fell { relax(dt); return }
        if var q = rot {
            relax(dt)
            q.done += q.rate * dt; pose(q, q.done * q.dir, by: q.rate * dt * q.dir)
            // Bumpy ground can come up early. The first turn always gets time to finish.
            if q.done < 1 { q.rate = min(max(q.rate, (1 - q.done) / max(m.airLeft - 0.2, 0.05)), max(q.rate, 4)) }
            if !both { q.loose = true; q.held = false }      // one finger is enough: they rarely leave at the same moment
            let window = board && m.feel == nil ? self.window * 0.9 : self.window       // a board has to be caught a touch more exactly
            reach = min(max(window, window * 1.35 * min(dt / max(fdt, 0.001), 1)), 0.42 / q.rate)      // without slow motion there is less real time to react, so allow a little more
            rot = q
            if fresh { tryCatch(q, m) } else if q.held && q.done >= q.done.rounded() && q.done.rounded() >= 1 { caught(q, .good) }
            if let q = rot { cue = rotationCue(q, m) } else { base = both ? c.offset : nil; lastMean = (c.offset[0] + c.offset[1]) / 2; swipeSpeed = 0 }
            return
        }
        // A twist that is let go straight away is a tre flip. Held longer, it is a daffy.
        if !both, let p = pose, p.trick == (board ? .shifty : .daffy), p.time < Self.poseTime, roomy(m) {
            pose = nil; rot = Rotation(trick: board ? .cork : .treFlip, dir: daffy > 0 ? 1 : -1, rate: pace(m)); return
        }
        guard both, let b = base else {     // fingers off: an open pose stays open until it is caught
            if pose == nil { relax(dt) } else { pose!.time += dt; cue = poseCue(m, loose: true) }
            return
        }
        let l = c.offset[0] - b[0], r = c.offset[1] - b[1], mean = (l + r) / 2, half = (r - l) / 2
        let now = (c.offset[0] + c.offset[1]) / 2, v = now - lastMean; lastMean = now
        swipeSpeed = max(hypot(v.x, v.y) / max(fdt, 0.004), swipeSpeed * exp(-fdt * 12))
        let together = hypot(mean.x, mean.y), apart = hypot(half.x, half.y)

        // Riding off a ramp with fingers still down: slow steering is not a trick, only a real flick is.
        if quiet && swipeSpeed < 220 {      // coming off a rail: untwisting is not a trick either
            let k = 1 - exp(-25 * dt); base = [b[0] + l * k, b[1] + r * k]; relax(dt); return
        } else if (m.offRamp || carried || Snow.moguls(m.z) > 0) && swipeSpeed < 220 {      // the same among mounds, where the fingers are still swinging from side to side
            let k = 1 - exp(-8 * dt); base = [b[0] + mean * k, b[1] + mean * k]
        } else if together > Self.swipe && together > apart * 1.3 && roomy(m) {
            closePose()
            let side = abs(mean.x) > abs(mean.y)
            if min(abs(mean.x), abs(mean.y)) > 0.55 * max(abs(mean.x), abs(mean.y)) {     // diagonal flicks are the skateboard tricks
                let right = mean.x > 0
                rot = Rotation(trick: board ? (mean.y < 0 ? .rodeo : right ? .barrel : .misty) : mean.y < 0 ? .shoveIt : right ? .heelflip : .kickflip, dir: right ? 1 : -1, rate: pace(m)); return
            }
            rot = Rotation(trick: board ? (side ? (mean.x > 0 ? .backside : .frontside) : mean.y < 0 ? .wildcat : .tamedog) : side ? .spin : mean.y < 0 ? .backflip : .frontflip, dir: side ? (mean.x > 0 ? 1 : -1) : (mean.y < 0 ? 1 : -1), rate: pace(m))
            return
        }
        if board {      // what each foot does along the board, and how far the two are twisted
            let a = c.axis, d = l - r, f = l.x * a.x + l.y * a.y, t = r.x * a.x + r.y * a.y, turned = d.x * a.y - d.y * a.x, long = f - t, k = 1 - exp(-20 * dt)
            let flat = abs(turned) > abs(long), front = !flat && f > 6 && abs(t) < 0.4 * f, back = !flat && t < -6 && abs(f) < -0.4 * t
            noseGrab += ((front ? clamp((f - 4) / 8, 0, 1) : 0) - noseGrab) * k; tailGrab += ((back ? clamp((-t - 4) / 8, 0, 1) : 0) - tailGrab) * k
            spread += ((!flat && !front && !back ? clamp((long - 6) / 9, 0, 1) : 0) - spread) * k; cross += ((!flat && !front && !back ? clamp((-long - 5) / 8, 0, 1) : 0) - cross) * k
            daffy += ((flat ? clamp(turned / 22, -1, 1) : 0) - daffy) * k
            hang(m, dt); return
        }
        let k = 1 - exp(-20 * dt), wide = abs(half.x) >= abs(half.y)
        spread += ((wide ? clamp((half.x - 4) / 8, 0, 1) : 0) - spread) * k
        cross += ((wide ? clamp((-half.x - 3) / 5, 0, 1) : 0) - cross) * k
        daffy += ((wide ? 0 : clamp(-half.y / 11, -1, 1)) - daffy) * k
        hang(m, dt)
    }
    private func hang(_ m: SkiMotion, _ dt: Double) {
        if let s = shape {
            if pose?.trick != s { closePose(); pose = (s, 0); _ = roomy(m) }
            pose!.time += dt; cue = poseCue(m, loose: false)
        } else if pose != nil { closePose() }
    }
    /// Faster swipes turn faster, and never so slowly that one turn cannot finish.
    private func pace(_ m: SkiMotion) -> Double { clamp(max(1.15 + (swipeSpeed - 200) / 420, 1 / max(m.airLeft - 0.35, 0.3)), 1.15, 2.5) }
    /// Puts the skis at `turns` for this rotation. `spin` accumulates instead, so it takes the change.
    private func pose(_ q: Rotation, _ turns: Double, by change: Double) {
        switch q.trick {
        case .spin, .frontside, .backside: spin += change
        case .kickflip, .heelflip, .barrel: roll = turns
        case .misty: flip = -turns * q.dir; shove = turns        // a flip and a flat spin together
        case .rodeo: flip = turns * q.dir; shove = turns
        case .cork: cork = turns
        case .shoveIt: shove = turns
        case .treFlip: roll = -turns; shove = turns
        default: flip = turns
        }
    }
    private func closePose() {
        guard let p = pose else { return }; pose = nil
        if p.time >= Self.poseTime { air.append(Caught(trick: p.trick)); mark = .good }
    }
    /// Seconds either side of the moment to catch, for the trick under way.
    private var reach = 0.15
    /// Past one turn already, with no time for another: any catch before the ground counts.
    private func lastChance(_ q: Rotation, _ m: SkiMotion) -> Bool { q.done >= 1 && (q.done.rounded(.down) + 1 - q.done) / q.rate - reach > m.airLeft }
    private func caught(_ q: Rotation, _ how: CatchMark) {
        let whole = max(q.done.rounded(), 1); mark = how; rot = nil
        air.append(Caught(trick: q.trick, turns: Int(whole), perfect: how == .perfect)); unwind(q, to: whole)
    }
    private func tryCatch(_ q: Rotation, _ m: SkiMotion) {
        let whole = q.done.rounded(), late = (q.done - whole) / q.rate
        if whole >= 1 && late <= max(reach, 0.35 / q.rate) && late >= -reach { caught(q, abs(late) <= 0.05 ? .perfect : .good); return }
        if lastChance(q, m) { caught(q, .good); return }
        // Early: keep the fingers down and it is caught as the turn comes round. Only good timing is perfect.
        rot!.loose = true; rot!.held = true
    }
    private func unwind(_ q: Rotation, to whole: Double) {
        if q.trick.isSpin { settle += (whole - q.done) * q.dir } else { pose(q, (q.done - whole) * q.dir, by: 0) }
    }
    private func rotationCue(_ q: Rotation, _ m: SkiMotion) -> CatchCue {
        let last = lastChance(q, m), slack = reach * q.rate, target = max(1, (q.done - slack).rounded(.up)), time = (target - q.done) / q.rate
        return CatchCue(kind: .rotation, closing: clamp(1 - time * q.rate, 0, 1), ready: abs(time) <= reach || last || q.held, loose: q.loose,
                        turns: last ? max(Int(q.done.rounded()), 1) : Int(target), doomed: !last && !q.held && time - reach > m.airLeft, airLeft: m.airLeft)
    }
    private func poseCue(_ m: SkiMotion, loose: Bool) -> CatchCue {
        let held = (pose?.time ?? 0) >= Self.poseTime
        return CatchCue(kind: .pose, closing: clamp(1 - (m.airLeft - 0.35) / 0.9, 0, 1), ready: held, loose: loose, turns: 1, doomed: false, airLeft: m.airLeft)
    }

    /// Scores whatever has been caught so far without waiting for the snow. Used under a parachute.
    public func finishAir(_ m: SkiMotion) { result = nil; closePose(); if rot == nil && !air.isEmpty { land(m) } }
    /// A flip, spin or grab is under way.
    public var busy: Bool { rot != nil || pose != nil }
    /// Something has been caught in this jump.
    public var caught: Bool { !air.isEmpty }

    private func land(_ m: SkiMotion) {
        defer { air = []; pose = nil; rot = nil; fell = false }
        if fell || quiet && air.isEmpty && rot == nil && pose == nil { return }
        if let q = rot, q.held, q.done > 0.5 { caught(q, .good) }      // the ground came just before the turn was round, with the fingers already there
        if rot != nil || pose != nil {
            if let q = rot { unwind(q, to: q.done.rounded()) }
            m.wipeout()
            score(TrickResult(tricks: [], title: "Wipeout", points: 0, wipeout: true)); return
        }
        guard !air.isEmpty else {
            if m.offRamp, let a = m.lastAir { score(TrickResult(tricks: [board ? .ollie : .jump], title: String(format: "Big Air %.1f s", a.time), points: 50 + Int(a.time * 100))); return }
            let t: Trick = board ? .ollie : .jump; score(TrickResult(tricks: [t], title: t.name, points: t.points)); return }
        let names = air.map { a -> String in
            a.trick.isSpin ? (a.trick == .spin ? "\(a.turns * 360) Spin" : (a.trick == .frontside ? "Frontside " : "Backside ") + "\(a.turns * 360)") : (a.turns == 2 ? "Double " : a.turns >= 3 ? "Triple " : "") + a.trick.name
        }
        let sum = air.reduce(0) { $0 + $1.trick.points * $1.turns * ($1.perfect ? 3 : 2) / 2 }
        score(TrickResult(tricks: air.map { $0.trick }, title: names.joined(separator: " + "), points: Int((Double(sum * air.count * (m.offRamp ? 3 : 2) / 2) * bonus).rounded()), perfect: air.contains { $0.perfect }))
    }

    // MARK: snow
    private func onSnow(_ c: SkiControl, _ both: Bool, _ m: SkiMotion, _ dt: Double) {
        relax(dt); var wantLaid = 0.0; defer { laid += (wantLaid - laid) * (1 - exp(-10 * dt)) }
        if m.poles.out { rot = nil; hold = nil; press *= exp(-12 * dt); slide *= exp(-12 * dt); return }       // hands are busy with the poles
        if var q = rot {        // butters finish on their own
            let d = min(q.rate * dt, 1 - q.done); q.done += d; spin += d * q.dir; rot = q
            if q.done > 1 - 1e-6 { rot = nil; score(TrickResult(tricks: [.butter], title: Trick.butter.name, points: Trick.butter.points)) }
        }
        var want = 0.0, wantSlide = 0.0, now: Trick?
        if both, board, var b = base {
            let a = c.axis; var d = c.offset[0] - b[0] - (c.offset[1] - b[1]), turned = d.x * a.y - d.y * a.x
            let y = (c.offset[0].y - b[0].y + c.offset[1].y - b[1].y) / 2
            // Resting fingers wander: slow drift is forgotten.
            let k = 0.6 * dt; if abs(y) < 8 { b[0].y += y * k; b[1].y += y * k }
            if abs(turned) < 8 { let q = SIMD2(a.y, -a.x) * (turned * k / 2); b[0] += q; b[1] -= q }
            base = b; d = c.offset[0] - b[0] - (c.offset[1] - b[1]); turned = d.x * a.y - d.y * a.x
            if abs(c.steer) > 0.12 { lean = c.steer > 0 ? 1 : -1 }
            if rot == nil && abs(turned) < 14 { wantLaid = clamp((-y - 9) / 8, 0, 1) * lean }        // both feet back: lie right over on the edge
            if abs(wantLaid) > 0.5 && m.speed > 2 { now = .eurocarve }
            twist.append((clock, turned)); twist.removeAll { $0.t < clock - 0.16 }
            if abs(turned) < 12 { twistReady = true }
            if twistReady, rot == nil, m.speed > 2, let first = twist.first, abs(turned) > 22, abs(turned - first.d) > 22, abs(turned) > abs(first.d), abs(c.steer) < 0.5 {
                rot = Rotation(trick: .butter, dir: turned > 0 ? 1 : -1, rate: 1.45); twistReady = false; twist = []
            }
            // The board follows the line between the fingers, and brakes the further round it is.
            if twistReady && rot == nil { wantSlide = clamp((abs(turned) - 8) / 13, 0, 1) * (turned > 0 ? 1 : -1) }
            if abs(wantSlide) > 0.6 && m.speed > 2 { now = .powerslide }
        } else if board {       // one foot light: that end of the board comes up
            if c.down[0] != c.down[1] && m.speed > 2 { want = c.down[1] ? 1 : -1; now = c.down[1] ? .tailPress : .nosePress }
        } else if both, var b = base {
            let y = (c.offset[0].y - b[0].y + c.offset[1].y - b[1].y) / 2, d = (c.offset[0].y - c.offset[1].y) - (b[0].y - b[1].y)
            // Fingers wander while skiing. Forget slow drift so it never turns into a press.
            if abs(y) < 8 { let k = 0.6 * dt; b[0].y += y * k; b[1].y += y * k; base = b }
            if rot == nil && abs(d) < 14 { want = clamp((abs(y) - 9) / 8, 0, 1) * (y < 0 ? 1 : -1) }
            if abs(want) > 0.5 && m.speed > 2 { now = want > 0 ? .tailPress : .nosePress }

            // Butter: a quick twist, one finger forward and the other back.
            twist.append((clock, d)); twist.removeAll { $0.t < clock - 0.16 }
            if abs(d) < 12 { twistReady = true }
            if twistReady, rot == nil, m.speed > 2, let first = twist.first, abs(d) > 24, abs(d - first.d) > 24, abs(d) > abs(first.d), abs(c.steer) < 0.5 {
                rot = Rotation(trick: .butter, dir: d > 0 ? 1 : -1, rate: 1.45); twistReady = false; twist = []
            }
            // The same twist done slowly and held turns the skis sideways.
            if twistReady && rot == nil { wantSlide = clamp((abs(d) - 17) / 9, 0, 1) * (d > 0 ? 1 : -1) }
            if abs(wantSlide) > 0.5 && m.speed > 2 { now = .powerslide }
        } else if c.down[0] != c.down[1] && m.speed > 2 { now = .oneSki }
        press += (want - press) * (1 - exp(-12 * dt)); slide += (wantSlide - slide) * (1 - exp(-10 * dt))

        if let n = now, rot == nil {
            if hold?.trick == n { hold!.time += dt } else { finishHold(); hold = (n, dt) }
        } else { finishHold() }
    }
    private func finishHold() {
        guard let h = hold else { return }; hold = nil
        guard h.time >= 0.7 else { return }
        score(TrickResult(tricks: [h.trick], title: String(format: "%@ %.1f s", h.trick.name, h.time), points: Int(min(h.time, 10) * Double(h.trick.points))))
    }

    private func relax(_ dt: Double) { let k = exp(-14 * dt); noseGrab *= k; tailGrab *= k; spread *= k; cross *= k; daffy *= k }
    private func score(_ r: TrickResult) { result = r; if r.wipeout { loseStack() } else { addScore(r.points) } }
}

/// Scoring for Hills: link turns left, right, left without a break.
public final class MogulRun {
    public private(set) var streak = 0, best = 0
    public private(set) var points: Int?        // set for one step when a turn is linked
    private var last = 0, since = 0.0
    public init() {}
    /// Leaving the mounds ends the chain.
    public func leave() { streak = 0; last = 0; since = 0; points = nil }
    public func step(_ m: SkiMotion, dt: Double) {
        points = nil; since += dt
        if m.crash > 0 || since > 3.2 { streak = 0; last = 0 }
        let dir = m.airborne ? 0 : m.edge > 0.20 ? 1 : m.edge < -0.20 ? -1 : 0
        guard dir != 0, dir != last else { if dir == 0 && last == 0 { since = 0 }; return }
        if last != 0 { streak += 1; best = max(best, streak); points = 25 * min(streak, 10) + (m.crest < 0.5 ? 25 : 0) }
        last = dir; since = 0
    }
}
