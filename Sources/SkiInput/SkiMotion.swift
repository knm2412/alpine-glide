import Foundation

/// The course of a run: how it winds, how wide it is and where it ends.
public struct TrailShape {
    public var amp1 = 10.0, len1 = 90.0, amp2 = 5.0, len2 = 37.0, width = 13.0, length = 1e9, phase = 0.0     // width is from the middle to the trees
    public init() {}
    public init(amp1: Double, len1: Double, amp2: Double, len2: Double, width: Double, length: Double, phase: Double) {
        self.amp1 = amp1; self.len1 = len1; self.amp2 = amp2; self.len2 = len2; self.width = width; self.length = length; self.phase = phase
    }
    public static let open = TrailShape()       // endless
    public var isOpen: Bool { length > 1e8 }
}

/// Snow surface shared with the GPU. Must match baseH() in Shaders.metal.
public enum Snow {
    // The current hill. The app blends these, so one hill can morph into another.
    public static var slope = 0.27, curve = 1.0, bump = 1.0, mogul = 0.0, ramp = 0.0       // ramp: height of the ski jumps, 0 for none
    public static var patches = false      // mounds only in stretches between the jumps, instead of everywhere

    /// A ski jumping hill in place of the usual slope, or cliffs this many metres high for speed flying.
    public static var jump: JumpHill?, steps = 0.0
    public static let stepEvery = 260.0

    static func hash(_ x: Int32, _ y: Int32) -> Double {
        var h = UInt32(bitPattern: x) &* 374761393 &+ UInt32(bitPattern: y) &* 668265263
        h = (h ^ (h >> 13)) &* 1274126177
        return Double((h ^ (h >> 16)) & 0xffffff) / 16777215
    }
    static func noise(_ x: Double, _ y: Double) -> Double {
        let ix = floor(x), iy = floor(y), fx = x - ix, fy = y - iy
        let u = fx * fx * fx * (fx * (fx * 6 - 15) + 10), v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
        let i = Int32(ix), j = Int32(iy)
        let a = hash(i, j), b = hash(i + 1, j), c = hash(i, j + 1), d = hash(i + 1, j + 1)
        return (a + (b - a) * u) + ((c + (d - c) * u) - (a + (b - a) * u)) * v
    }
    /// The trail being skied, where it starts, and the one that begins after its finish area.
    public static var shape = TrailShape.open, next: TrailShape?, start = 0.0
    public static let runout = 90.0
    /// Which trail this is, and metres from its start.
    static func place(_ z: Double) -> (t: TrailShape, s: Double) {
        let s = start - z, total = shape.length + runout
        if s > total, let n = next { return (n, s - total) }
        return (shape, s)
    }
    /// 0 in the straight, wide start and finish areas, 1 on the trail between them.
    private static func inTrail(_ t: TrailShape, _ s: Double) -> Double {
        if t.isOpen { return 0 }
        let a = clamp((s - 20) / 90, 0, 1), b = clamp((t.length - s) / 90, 0, 1); return a * a * (3 - 2 * a) * b * b * (3 - 2 * b)
    }
    public static func inTrail(_ z: Double) -> Double { let (t, s) = place(z); return inTrail(t, s) }
    public static func pathCenter(_ z: Double) -> Double {
        let (t, s) = place(z)
        if t.isOpen { return curve * (t.amp1 * sin(z / t.len1) + t.amp2 * sin(z / t.len2)) }
        return inTrail(t, s) * (t.amp1 * sin(s / t.len1 + t.phase) + t.amp2 * sin(s / t.len2 + 2 * t.phase))
    }
    /// Which way the trail heads here, in radians.
    public static func bearing(_ z: Double) -> Double { atan2(pathCenter(z - 1) - pathCenter(z + 1), 2) }
    /// From the middle of the trail to its edge.
    public static func edge(_ z: Double) -> Double { let (t, s) = place(z); if let j = jump { return 4 + (t.width - 4) * ease((s - j.lip + 2) / 17) }; return 13 + (t.width - 13) * inTrail(t, s) }
    /// How much of the mound height applies here. Stretches sit well past every other jump, clear of the landing.
    public static func moguls(_ z: Double) -> Double {
        guard mogul > 0, patches else { return mogul }
        let (k, s) = rampAt(z); guard k >= 0, k.truncatingRemainder(dividingBy: 2) == 0 else { return 0 }
        let e = clamp((s - 65) / 6, 0, 1) * clamp((118 - s) / 6, 0, 1); return mogul * e * e * (3 - 2 * e)
    }
    /// Rows of snow mounds. Each row blocks the gaps in the row before, so no straight line gets through. 0 between them, 1 on top.
    public static let moundRow = 6.0
    public static func mound(_ x: Double, _ z: Double) -> Double {
        let cx = x - pathCenter(z), e = min(max((edge(z) - 1.5 - abs(cx)) / 2, 0), 1)
        let n = (z / moundRow).rounded(), odd = n - 2 * (n / 2).rounded(.down), a = cx - odd * 2.0, u = (a - 4 * (a / 4).rounded()) / 1.6, v = (z - n * moundRow) / 2.75
        let c = clamp(1 - u * u - (v > 0 ? pow(v * 1.15, 3) : v * v), 0, 1), h = c * c * (3 - 2 * c), top = clamp((h - 0.6) / 0.4, 0, 1)      // blunt towards whoever comes down the hill, round behind, and shaved off a little on top
        return (h - 0.14 * top * top * (3 - 2 * top)) * e * e * (3 - 2 * e)
    }
    /// How far right of the middle of the nearest mound this is, -2 to 2.
    static func moundOff(_ x: Double, _ z: Double) -> Double {
        let n = (z / moundRow).rounded(), a = x - pathCenter(z) - (n - 2 * (n / 2).rounded(.down)) * 2; return a - 4 * (a / 4).rounded()
    }
    /// A line that swings left and right in time with the rows, through the gaps.
    public static func swing(_ z: Double, wide: Double = 1.1) -> Double { pathCenter(z) + 1 + wide * cos(.pi * z / moundRow) }
    /// Ski jumps: one every 190 m, each a little left or right of the middle so they can be ridden or skipped. The narrowest trails leave no way round.
    public static var rampEvery: Double { lanes ? 162 : 190 }
    public static let rampFirst = 80.0, rampLength = 9.0
    /// The training park: small, medium and big jumps side by side, then three rails side by side, over and over.
    public static var lanes = false
    public static let laneGap = 8.5, railGap = 7.0, railAt = 102.0, laneSizes = [0.5, 1.0, 1.5]
    /// Which jumps have a flag on which side. Side by side, each has just one, on its left, so every gap holds one flag and every colour shows once.
    public static var flagList: [(lane: Int, side: Double)] { lanes ? [(-1, -1), (0, -1), (1, -1)] : [(0, -1), (0, 1)] }
    public static var laneList: [Int] { lanes ? [-1, 0, 1] : [0] }
    /// Metres from the middle of the nearest jump, and how tall that one is.
    static func rampAcross(_ x: Double, _ z: Double) -> (off: Double, tall: Double) {
        let c = x - pathCenter(z) - rampSide(rampAt(z).k, place(z).t); guard lanes else { return (c, ramp) }
        let l = clamp((c / laneGap).rounded(), -1, 1); return (c - l * laneGap, ramp * laneSizes[Int(l) + 1])
    }
    /// How steeply a jump throws you up at its lip.
    public static func rampPitch(_ x: Double, _ z: Double) -> Double { 2 * rampAcross(x, z).tall / rampLength }
    /// Which jump this is, and how far along it, in metres. The lip is at `rampLength`.
    public static func rampAt(_ z: Double) -> (k: Double, s: Double) { 
        let (q, s) = place(z), t = s - rampFirst, k = floor(t / rampEvery)
        return (rampFirst + k * rampEvery + 135 < q.length ? k : -1, t - k * rampEvery)       // none near a finish
    }
    /// Where the lip of jump `k` is on this trail.
    public static func lip(_ k: Double) -> Double { start - rampFirst - k * rampEvery - rampLength }
    public static func rampSide(_ k: Double, _ t: TrailShape = shape) -> Double { lanes ? 0 : min(5, max(t.width - 5, 0)) * sin(2.4 * k + 0.7) }
    /// Height added by a jump. `held` carries the slope on past the lip, for skis that hang over it.
    public static func kicker(_ x: Double, _ z: Double, held: Bool = false) -> Double {
        guard ramp > 0 else { return 0 }
        let (k, s) = rampAt(z); guard k >= 0, s < rampLength + (held ? 2 : 0.9) else { return 0 }
        let q = rampAcross(x, z), e = clamp(3.6 - abs(q.off), 0, 1), u = s / rampLength
        return q.tall * e * e * (3 - 2 * e) * (held || u < 1 ? u * u : 1 - (s - rampLength) / 0.9)
    }
    public static func bumps(_ x: Double, _ z: Double) -> Double { smooth(x, z) + (mogul > 0 ? moguls(z) * mound(x, z) : 0) + kicker(x, z) }
    /// The surface without mounds or jumps, for the camera.
    public static func smooth(_ x: Double, _ z: Double) -> Double {
        let n = bump * (2.2 * (noise(x / 38, z / 38) - 0.5) + 0.7 * (noise(x / 11 + 17, z / 11 + 17) - 0.5))
        let d = max(abs(x - pathCenter(z)) - edge(z), 0)       // cut trails have steeper banks
        if let j = jump {      // smooth where they ski; the in-run stands proud of the hill, and the landing lies in a hollow
            let s = start - z, side = -1.6 + 2.6 * ease((s - j.lip + 5) / 45)
            return n * ease(d / 12) + side * (7 * (1 - exp(-d * d / 250)) + d * 0.1) - j.drop(s)
        }
        if steps > 0 { let u = (start - z) / stepEvery, k = u - floor(u); return n + steps * (k - ease((k - 0.80) / 0.12)) * inTrail(z) + 7 * (1 - exp(-d * d / (400 - 250 * inTrail(z)))) + d * 0.1 }
        return n + 7 * (1 - exp(-d * d / (400 - 250 * inTrail(z)))) + d * 0.1
    }
}

/// Trail flags are on bendy poles: knocked flat by the skis, held down as they pass, then they whip back up and wobble.
public enum BendyPole {
    public static let flat = 1.5, rest = 3.0        // radians when flat, and seconds until still again
    public static func angle(_ age: Double) -> Double {
        if age < 0 || age > rest { return 0 }
        if age < 0.07 { return flat * age / 0.07 }
        let t = age - 0.40; return t < 0 ? flat : flat * exp(-3.6 * t) * cos(12 * t)
    }
}

/// Deliberately simple skiing, enough to feel each finger. Real tuning is milestone 2.
public final class SkiMotion {
    public internal(set) var x = 0.0, z = 0.0       // downhill is -z
    public internal(set) var speed = 6.0            // m/s
    /// Skis move at a pace you can steer, while the speedometer climbs quicker, as a real 150 km/h would feel.
    public var shownKPH: Double { flier != nil ? speed * 3.6 : speed * 3.6 * (1 + 2.2 * min(speed / 11, 1)) }
    /// The number on screen reads half of that. Only the number: nothing about how you move depends on it.
    public static let dial = 0.5
    public var dialKPH: Double { shownKPH * Self.dial }
    static let topSpeed = 18.0
    /// Less wind is more speed. Outside Multiplayer a board, which has no poles to help it along, meets a little less.
    public static var wind = 0.018, boardWind = 0.95
    private var air: Double { Self.wind * (harder ? Self.boardWind : 1) / (feel?.speed ?? 1) }
    public internal(set) var heading = 0.0          // radians, + is right
    public internal(set) var edge = 0.0             // smoothed lean, -1...1
    public internal(set) var distance = 0.0

    // Jumping
    public static let gravity = 6.4, hop = 2.6, leap = 6.6     // m/s², and take-off speed for the smallest and biggest throw
    public internal(set) var airborne = false
    public internal(set) var clearance = 0.0        // m above the snow
    public internal(set) var climb = 0.0            // m/s relative to the snow below
    public internal(set) var airTime = 0.0, peak = 0.0
    public internal(set) var tookOff: Double?       // jump power, on the frame of take-off
    public internal(set) var landed: Double?        // impact speed, on the frame of landing
    public internal(set) var lastAir: (time: Double, height: Double)?
    public var jumpScale = 1.0
    public internal(set) var offRamp = false        // this jump came from a ramp
    private var boost: Double?                     // a throw made on the ramp, saved for the lip
    /// Set in multiplayer, where skis and boards start out equal and only the chosen type makes a difference. 1 is normal.
    public struct Feel { public var speed = 1.0, turn = 1.0, brake = 1.0; public init(speed: Double = 1, turn: Double = 1, brake: Double = 1) { self.speed = speed; self.turn = turn; self.brake = brake } }
    public var feel: Feel?
    private var harder: Bool { board && feel == nil }
    var board = false                              // a snowboard brakes by going sideways, a little less hard than a snowplow, and tips off rails a little sooner
    var slide = 0.0                                // 0...1, skis turned sideways and scrubbing
    public let poles = Poles()
    // Rails
    public internal(set) var rail: Rail?
    public internal(set) var railed: (rail: Rail, metres: Double)?     // set on the frame a rail ends
    /// Lean on a rail: 0 is steady, and at -1 or 1 the skis slip off that side. Sliding the fingers leans the other way.
    public internal(set) var balance = 0.0, tipping = 0.0
    /// On the snow ramp in front of a rail, still steering. Only the middle of it leads onto the rail.
    public var onRamp: Bool { rail.map { $0.local(x, z).t < 0 } ?? false }
    /// Set for one step when the skis go off the top of the ramp beside the rail.
    public internal(set) var missed = false
    private var slipped: Int?         // the rail just fallen off, which cannot be landed on again
    private var railStats = (metres: 0.0, time: 0.0)
    public internal(set) var crash = 0.0            // seconds left of a wipeout
    private var y = 0.0, vy = 0.0, buffered: (power: Double, left: Double)?

    /// Set while ski jumping or speed flying, which have their own physics.
    public var flier: Flier?
    /// Seconds left of a roll after slipping off the side of a rail, and which way: the skis are still sideways, so they roll on over the snow.
    public internal(set) var rolling = 0.0, rollSide = 1.0
    public static let rollTime = 1.25
    /// 0 to 1 through the roll.
    public var rolled: Double { rolling > 0 ? 1 - rolling / Self.rollTime : 0 }
    public init() {}

    /// Seconds until touchdown if the slope below stays as it is.
    public var airLeft: Double { airborne ? (climb + (climb * climb + 2 * Self.gravity * max(Snow.moguls(z) > 0 ? y - level : clearance, 0)).squareRoot()) / Self.gravity : 0 }
    /// A little pop upwards, so that there are at least `t` seconds left before the snow.
    func lift(_ t: Double) {
        guard airborne, airLeft < t else { return }
        if let w = flier as? WingRun { w.lift(t, self); return }
        let h = max(Snow.moguls(z) > 0 ? y - level : clearance, 0), up = Self.gravity * t / 2 - h / t; vy += up - climb; climb = up
    }
    /// Back to the top of the run: on the snow, pointing straight down, at an easy speed.
    public func restart() {
        z = 0; x = Snow.pathCenter(0); heading = 0; edge = 0; speed = 8
        airborne = false; clearance = 0; climb = 0; airTime = 0; peak = 0; crash = 0
        tookOff = nil; landed = nil; buffered = nil; y = 0; vy = 0; slide = 0; offRamp = false; boost = nil; returning = false; rail = nil; railed = nil; slipped = nil; poles.out = false; rolling = 0
    }
    /// Puts the skis somewhere, for tests.
    public func place(_ p: (x: Double, z: Double), heading h: Double, speed v: Double) { x = p.x; z = p.z; heading = h; speed = v }
    /// Lets hard steering leave the trail and go in among the trees.
    public var roam = false
    /// After hitting a tree, the skis make their own way back to the trail before steering returns.
    public internal(set) var returning = false
    /// Knocked back towards the trail. In the air, the skis drop.
    func hitTree() { wipeout(); returning = true; heading = x > Snow.pathCenter(z) ? -0.8 : 0.8; edge = 0; vy = min(vy, 0); boost = nil; buffered = nil }
    /// Stopped dead by something in the way.
    func knock() { wipeout(); vy = min(vy, 0); boost = nil; buffered = nil }
    func wipeout() { speed *= 0.18; crash = 1.4; if rail != nil { rail = nil; clearance = 0 } }
    /// Follows the trail when the hill changes shape underneath.
    public func hillChanged(centerShift: Double) { x += centerShift; if airborne { y = ground + clearance } }

    private var ground: Double { Snow.bumps(x, z) + Snow.slope * z }
    private var level: Double { Snow.smooth(x, z) + Snow.slope * z + Snow.moguls(z) * 0.35 }
    /// Set for one step when the skis thump into a mound: how hard, 0 to 1.
    public internal(set) var thump: Double?
    /// Set for one step when the skis ride over the shoulder of a mound without hitting it squarely.
    public internal(set) var brushed = false
    private var onMound = false, shoulder = 0.0
    /// Metres still to slide sideways after a hit, + is right.
    public private(set) var shove = 0.0
    /// How far up a mound the skis are, 0 to 1.
    public var crest: Double { Snow.moguls(z) > 0 ? Snow.mound(x, z) : 0 }

    public func step(_ c: SkiControl, dt: Double) {
        guard dt > 0 else { return }
        if let f = flier { f.step(c, self, dt: dt); return }
        crash = max(crash - dt, 0); rolling = crash > 0 || rail != nil ? 0 : max(rolling - dt, 0)
        let c = crash > 0 || returning || rolling > 0 ? SkiControl() : c, before = level, from = (x: x, z: z)
        railed = nil; missed = false
        if let r = rail { ride(r, c, dt); return }
        steer(c, dt)
        x += sin(heading) * speed * dt
        z -= cos(heading) * speed * dt
        distance += speed * dt
        if airborne && !Snow.shape.isOpen { heading = clamp(heading + Snow.bearing(z) - Snow.bearing(from.z), -1.25, 1.25) }     // flights bend with a cut trail, not into its trees
        jump(c.jump, groundSpeed: (level - before) / dt, from, dt)
        if crash == 0 && !returning && rolling == 0 { mount() }
        thump = nil; brushed = false; let up = crest
        if !airborne && up > 0.4 && !onMound {      // knocked off whichever side is nearer, and on you go
            onMound = true; if speed > 5 {
                thump = clamp(speed / 11, 0.45, 1); speed *= 0.97; let off = Snow.moundOff(x, z), across = x - Snow.pathCenter(z)
                let side: Double = abs(across) > Snow.edge(z) - 4 ? (across > 0 ? -1 : 1) : abs(off) > 0.05 ? (off > 0 ? 1 : -1) : heading >= 0 ? 1 : -1      // never out into the trees
                shove = side * 1.75 - off
            }
        } else if up < 0.25 { onMound = false }
        if airborne || crash > 0 || rail != nil || Snow.moguls(z) == 0 { shove = 0 } else { let s = shove * (1 - exp(-8 * dt)); x += s; shove -= s }
        if up < 0.08 { shoulder = 0 } else if airborne || onMound { shoulder = -1 } else if shoulder >= 0 { if up > shoulder { shoulder = up } else if up < shoulder - 0.02 && shoulder > 0.22 { brushed = speed > 5; shoulder = -1 } }
    }

    // MARK: rails
    /// How far below the rail's line the skis still are after getting on. It eases away, so there is no snap.
    public internal(set) var settle = 0.0
    private func mount() {
        var drop: Double?
        for r in Snow.rails(near: z) {
            let (t, side) = r.local(x, z); guard r.id != slipped, abs(side) < (airborne ? Rail.width(r.kind, small: r.small) + 0.6 : Rail.mouth + 0.5), abs(heading - r.bearing) < 1.25 else { continue }
            if !airborne { guard t > -Rail.wedge, t < 0.4 else { continue }      // from the front or the side, anywhere on its ramp
                } else {
                guard t > 0, t < r.kind.length - 1, climb < 0, y < r.top(t) + 0.03, y > r.top(t) - 0.7 else { continue }
                drop = y; landed = max(-climb, 0); lastAir = (airTime, peak); airborne = false; climb = 0
            }
            settle = r.top(t) - (drop ?? ground)
            rail = r; railStats = (0, 0); balance = clamp(side * 0.35, -0.3, 0.3); tipping = (r.small ? 0.6 : 0.35) * (r.id % 2 == 0 ? 1 : -1); slipped = nil; clearance = max(r.top(t) - settle - ground, 0); buffered = nil; return
        }
    }
    private func ride(_ r: Rail, _ c: SkiControl, _ dt: Double) {
        tookOff = nil; landed = nil; thump = nil; brushed = false
        if r.local(x, z).t < 0 && c.jump == nil { climbRamp(r, c, dt); return }
        // Like standing on a beam: the further over you are, the faster you tip, so small corrections win.
        if r.local(x, z).t > 0 {        // the ramp up is steady
            railStats.time += dt; let sway = r.sway * sin(railStats.time * 2.6 + Double(r.id) * 1.7)
            let ease = Snow.lanes ? 0.55 : 1, settled = Snow.lanes ? clamp(railStats.time / 0.6, 0, 1) : 1       // training: slower to tip, and time to straighten up after steering onto it
            tipping += ((r.topple * (harder ? 1.12 : 1) * balance + sway) * ease + 11 * c.steer * settled - 1.6 * tipping) * dt; balance = clamp(balance + tipping * dt, -1, 1)
        }
        edge += (balance * 0.45 - edge) * (1 - exp(-dt * 12)); heading += (r.bearing - heading) * (1 - exp(-dt * 12))
        speed = clamp(speed + (9.81 * Snow.slope * 0.9 - 0.2 - air * speed * speed) * dt, 3, Self.topSpeed)
        var (t, side) = r.local(x, z); let before = r.top(t)
        // Each bump jolts you to one side, so be ready to lean back.
        if let n = r.kind.bumps.firstIndex(where: { t < $0 && t + speed * dt >= $0 }) { thump = 0.45; tipping += r.jolt * ((n + r.id) % 2 == 0 ? 1 : -1) }
        t += speed * dt; side *= exp(-6 * dt); (x, z) = r.world(t, side); distance += speed * dt
        if t > 0 { railStats.metres += speed * dt }
        settle *= exp(-10 * dt); clearance = max(r.top(t) - settle - ground, 0)
        let rate = (r.top(t) - before) / dt
        if let p = c.jump { hopOff(r, t, rate, climb: (Self.hop + (Self.leap - Self.hop) * p) * jumpScale, power: p) }
        else if abs(balance) >= 1 { slipped = r.id; let s = balance > 0 ? 0.8 : -0.8; (x, z) = r.world(t, s); heading += s * 0.3; hopOff(r, t, rate, climb: 0.9, power: 0); rolling = Self.rollTime; rollSide = s > 0 ? 1 : -1 }      // lost it: off the side
        else if t >= r.kind.length { hopOff(r, t, rate, climb: 1.0, power: 0) }
    }
    private func climbRamp(_ r: Rail, _ c: SkiControl, _ dt: Double) {
        edge += (c.steer - edge) * (1 - exp(-dt * 24)); heading = clamp(heading + (edge * 1.6 - (heading - r.bearing) * 0.5) * dt, -1.25, 1.25)
        speed = clamp(speed + (9.81 * Snow.slope * 0.9 - 0.2 - air * speed * speed) * dt, 3, Self.topSpeed)
        let before = r.top(r.local(x, z).t); x += sin(heading) * speed * dt; z -= cos(heading) * speed * dt; distance += speed * dt
        if Snow.lanes { let q = r.local(x, z); (x, z) = r.world(q.t, q.side * exp(-3.5 * dt)) }       // training is forgiving: the ramp guides you to the middle
        let (t, side) = r.local(x, z), rate = (r.top(min(t, 0)) - before) / dt
        settle *= exp(-10 * dt); clearance = max(r.top(t) - settle - ground, 0)
        balance = clamp(side * 0.7, -1, 1); tipping = (heading - r.bearing) * 4
        if abs(side) > Rail.mouth + 0.5 || t >= 0 && abs(side) > r.reach {       // off the side of the ramp, or over the top of it and past the rail
            missed = t >= 0; slipped = r.id; rail = nil; balance = 0; tipping = 0
            y = r.top(min(t, 0)) - settle; climb = 0.2; vy = max(rate, 0) * 0.5 + climb; clearance = max(y - ground, 0)
            if clearance > 0.03 { airborne = true; offRamp = false; airTime = 0; peak = clearance } else { clearance = 0; climb = 0 }
        } else if t >= 0 { balance = clamp(side * 0.35, -0.3, 0.3); tipping = (r.small ? 0.6 : 0.35) * (r.id % 2 == 0 ? 1 : -1) }
    }
    private func hopOff(_ r: Rail, _ t: Double, _ rate: Double, climb up: Double, power: Double) {
        rail = nil; railed = (r, railStats.metres)
        y = r.top(min(t, r.kind.length)); vy = rate + up; climb = up; airborne = true; offRamp = false; airTime = 0
        clearance = max(y - ground, 0.01); peak = clearance; tookOff = power
    }

    private func jump(_ power: Double?, groundSpeed: Double, _ from: (x: Double, z: Double), _ dt: Double) {
        tookOff = nil; landed = nil
        // A throw made just before touching down still counts.
        if let power { buffered = (power, 0.15) } else if let b = buffered { buffered = b.left > dt ? (b.power, b.left - dt) : nil }
        if airborne {
            vy -= Self.gravity * dt; y += vy * dt
            clearance = y - ground; climb = vy - groundSpeed; airTime += dt; peak = max(peak, clearance)
            if clearance <= 0 && climb > 0 { y = ground; clearance = 0 }      // still on the way up: the front of a mound lifts you, it does not end the jump
            else if clearance <= 0 {
                landed = max(-climb, 0); lastAir = (airTime, peak)
                airborne = false; clearance = 0; climb = 0
            }
        } else if Snow.kicker(x, z, held: true) > 0.05 || boost != nil, launch(groundSpeed, from) {
        } else if let b = buffered {
            offRamp = false; buffered = nil; airborne = true; tookOff = b.power; airTime = 0; peak = 0
            climb = (Self.hop + (Self.leap - Self.hop) * b.power) * jumpScale
            y = ground; vy = groundSpeed + climb
        }
    }

    /// On a ramp: saves any throw, then sends the skis off the lip. False when the skis are not on one.
    private func launch(_ groundSpeed: Double, _ from: (x: Double, z: Double)) -> Bool {
        let a = Snow.rampAt(from.z), b = Snow.rampAt(z), L = Snow.rampLength, high = Snow.kicker(from.x, from.z)
        if b.k == a.k && b.s < L && b.k >= 0 {
            if let t = buffered { boost = t.power; buffered = nil }
            return true
        }
        let throwPower = boost; boost = nil
        guard a.k == b.k, a.s < L, b.s >= L, high > Snow.rampAcross(from.x, from.z).tall * 0.25 else { return false }
        let rise = min(Snow.rampPitch(from.x, from.z) * speed * 1.4 * cos(heading), Snow.lanes ? 9 : 7.5)
        climb = rise + (throwPower.map { (Self.hop + (Self.leap - Self.hop) * $0) * 0.5 * jumpScale } ?? 0)
        y = Snow.smooth(x, z) + Snow.slope * z + high; vy = groundSpeed + climb
        airborne = true; offRamp = true; airTime = 0; clearance = max(y - ground, 0.01); peak = clearance
        tookOff = clamp((climb - Self.hop) / (Self.leap - Self.hop), 0, 1)
        return true
    }

    private func steer(_ c: SkiControl, _ dt: Double) {
        // In the air the fingers do tricks, so they stop steering.
        edge += ((airborne ? 0 : c.steer) - edge) * (1 - exp(-dt * (harder ? 14 : 24)))      // a board takes a moment longer to roll from edge to edge
        if airborne {   // no snow to push on, only wind
            speed = max(speed - 0.003 * speed * speed * dt, 0)
            return
        }
        // Carve: more lean, tighter turn. A gentle pull points the skis back down the trail, so hands held still follow it.
        let along = Snow.shape.isOpen ? 0 : Snow.bearing(z - speed * 0.7)
        heading += (edge * (feel?.turn ?? 1) * (1.0 + 6 / (speed + 6)) * (Snow.moguls(z) > 0 ? 1.5 : 1)      // quicker feet among mounds
                    - (heading - along) * (Snow.shape.isOpen ? 0.55 : 0.80)) * dt
        let off = x - Snow.pathCenter(z), edge0 = Snow.edge(z), rim = edge0 - 3
        if returning {
            if abs(off) < max(edge0 - 5, edge0 * 0.6) { returning = false } else { heading += ((off > 0 ? -0.9 : 0.9) - heading) * 4 * dt; speed = max(speed, 4) }
        } else if abs(off) > rim {      // the trail edge turns the skis back, unless you really lean into leaving
            let side = off > 0 ? 1.0 : -1.0, leaving = roam && abs(off) < 45 ? clamp((edge * side - 0.25) / 0.4, 0, 1) : 0
            heading -= side * min(abs(off) - rim, roam ? 4 : .infinity) * 0.35 * (1 - leaving) * dt
        }
        heading = clamp(heading, -1.25, 1.25)

        // Past a gentle slope only part of the extra steepness turns into speed, so steep trails stay within reach of the turns.
        let steep = min(Snow.slope, 0.27) + max(Snow.slope - 0.27, 0) * 0.6, pull = 9.81 * steep * cos(heading) * 1.3
        let drag = (air + (Snow.moguls(z) > 0 ? 0.032 : 0)) * speed * speed + 0.25 + abs(edge) * speed * 0.05 + crest * Snow.moguls(z) * speed * 0.03     // riding over mounds costs speed, going around does not
        let deep = Snow.shape.isOpen ? 0 : clamp(abs(off) - edge0, 0, 3) * speed * 0.05      // loose snow off a groomed trail
        let brake = deep + (rolling > 0 ? 2.2 : 0) + (c.wedge * (6.5 + speed * 0.4) + slide * (harder ? 5.2 + speed * 0.34 : board ? 6.5 + speed * 0.4 : 1.2 + speed * 0.10)) * (feel?.brake ?? 1)
        speed = clamp(poles.step(c, speed: speed + (pull - drag - brake) * dt, pull: pull - drag, dt: dt), 0, Self.topSpeed)
    }
}
