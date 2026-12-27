import Foundation

/// Snow surface shared with the GPU. Must match baseH() in Shaders.metal.
public enum Snow {
    // The current hill. The app blends these, so one hill can morph into another.
    public static var slope = 0.27, curve = 1.0, bump = 1.0, mogul = 0.0, ramp = 0.0       // ramp: height of the ski jumps, 0 for none
    public static var patches = false      // mounds only in stretches between the jumps, instead of everywhere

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
    public static func pathCenter(_ z: Double) -> Double { curve * (10 * sin(z / 90) + 5 * sin(z / 37)) }
    /// How much of the mound height applies here. Stretches sit well past every other jump, clear of the landing.
    public static func moguls(_ z: Double) -> Double {
        guard mogul > 0, patches else { return mogul }
        let (k, s) = rampAt(z); guard k >= 0, k.truncatingRemainder(dividingBy: 2) == 0 else { return 0 }
        let e = clamp((s - 65) / 6, 0, 1) * clamp((118 - s) / 6, 0, 1); return mogul * e * e * (3 - 2 * e)
    }
    /// Rows of snow mounds, each row offset from the last, so the way through swings side to side. 0 in the dips, 1 on top.
    public static func mound(_ x: Double, _ z: Double) -> Double {
        let cx = x - pathCenter(z), e = min(max((11.5 - abs(cx)) / 2, 0), 1), c = 0.5 + 0.5 * cos(.pi * cx / 2.8) * cos(.pi * z / 6)
        return c * c * (3 - 2 * c) * e * e * (3 - 2 * e)
    }
    /// Ski jumps: one every 130 m, each a little left or right of the middle so they can be ridden or skipped.
    public static let rampEvery = 130.0, rampFirst = 80.0, rampLength = 9.0
    /// Which jump this is, and how far along it, in metres. The lip is at `rampLength`.
    public static func rampAt(_ z: Double) -> (k: Double, s: Double) { let t = -z - rampFirst, k = floor(t / rampEvery); return (k, t - k * rampEvery) }
    public static func rampSide(_ k: Double) -> Double { 5 * sin(2.4 * k + 0.7) }
    /// Height added by a jump. `held` carries the slope on past the lip, for skis that hang over it.
    public static func kicker(_ x: Double, _ z: Double, held: Bool = false) -> Double {
        guard ramp > 0 else { return 0 }
        let (k, s) = rampAt(z); guard k >= 0, s < rampLength + (held ? 2 : 0.9) else { return 0 }
        let e = clamp(3.6 - abs(x - pathCenter(z) - rampSide(k)), 0, 1), u = s / rampLength
        return ramp * e * e * (3 - 2 * e) * (held || u < 1 ? u * u : 1 - (s - rampLength) / 0.9)
    }
    public static func bumps(_ x: Double, _ z: Double) -> Double { smooth(x, z) + (mogul > 0 ? moguls(z) * mound(x, z) : 0) + kicker(x, z) }
    /// The surface without mounds or jumps, for the camera.
    public static func smooth(_ x: Double, _ z: Double) -> Double {
        let n = bump * (2.2 * (noise(x / 38, z / 38) - 0.5) + 0.7 * (noise(x / 11 + 17, z / 11 + 17) - 0.5))
        let d = max(abs(x - pathCenter(z)) - 13, 0)
        return n + 7 * (1 - exp(-d * d / 400)) + d * 0.1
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
    public private(set) var x = 0.0, z = 0.0       // downhill is -z
    public private(set) var speed = 6.0            // m/s
    public private(set) var heading = 0.0          // radians, + is right
    public private(set) var edge = 0.0             // smoothed lean, -1...1
    public private(set) var distance = 0.0

    // Jumping
    public static let gravity = 6.4, hop = 2.6, leap = 6.6     // m/s², and take-off speed for the smallest and biggest throw
    public private(set) var airborne = false
    public private(set) var clearance = 0.0        // m above the snow
    public private(set) var climb = 0.0            // m/s relative to the snow below
    public private(set) var airTime = 0.0, peak = 0.0
    public private(set) var tookOff: Double?       // jump power, on the frame of take-off
    public private(set) var landed: Double?        // impact speed, on the frame of landing
    public private(set) var lastAir: (time: Double, height: Double)?
    public var jumpScale = 1.0
    public private(set) var offRamp = false        // this jump came from a ramp
    private var boost: Double?                     // a throw made on the ramp, saved for the lip
    var slide = 0.0                                // 0...1, skis turned sideways and scrubbing
    public private(set) var crash = 0.0            // seconds left of a wipeout
    private var y = 0.0, vy = 0.0, buffered: (power: Double, left: Double)?

    public init() {}

    /// Seconds until touchdown if the slope below stays as it is.
    public var airLeft: Double { airborne ? (climb + (climb * climb + 2 * Self.gravity * max(Snow.moguls(z) > 0 ? y - level : clearance, 0)).squareRoot()) / Self.gravity : 0 }
    /// Back to the top of the run: on the snow, pointing straight down, at an easy speed.
    public func restart() {
        z = 0; x = Snow.pathCenter(0); heading = 0; edge = 0; speed = 8
        airborne = false; clearance = 0; climb = 0; airTime = 0; peak = 0; crash = 0
        tookOff = nil; landed = nil; buffered = nil; y = 0; vy = 0; slide = 0; offRamp = false; boost = nil; returning = false
    }
    /// Lets hard steering leave the trail and go in among the trees.
    public var roam = false
    /// After hitting a tree, the skis make their own way back to the trail before steering returns.
    public private(set) var returning = false
    /// Knocked back towards the trail. In the air, the skis drop.
    func hitTree() { wipeout(); returning = true; heading = x > Snow.pathCenter(z) ? -0.8 : 0.8; edge = 0; vy = min(vy, 0); boost = nil; buffered = nil }
    func wipeout() { speed *= 0.18; crash = 1.4 }
    /// Follows the trail when the hill changes shape underneath.
    public func hillChanged(centerShift: Double) { x += centerShift; if airborne { y = ground + clearance } }

    private var ground: Double { Snow.bumps(x, z) + Snow.slope * z }
    private var level: Double { Snow.smooth(x, z) + Snow.slope * z + Snow.moguls(z) * 0.5 }
    /// How far up a mound the skis are, 0 to 1.
    public var crest: Double { Snow.moguls(z) > 0 ? Snow.mound(x, z) : 0 }

    public func step(_ c: SkiControl, dt: Double) {
        guard dt > 0 else { return }
        crash = max(crash - dt, 0)
        let c = crash > 0 || returning ? SkiControl() : c, before = level, from = (x: x, z: z)
        steer(c, dt)
        x += sin(heading) * speed * dt
        z -= cos(heading) * speed * dt
        distance += speed * dt
        jump(c.jump, groundSpeed: (level - before) / dt, from, dt)
    }

    private func jump(_ power: Double?, groundSpeed: Double, _ from: (x: Double, z: Double), _ dt: Double) {
        tookOff = nil; landed = nil
        // A throw made just before touching down still counts.
        if let power { buffered = (power, 0.15) } else if let b = buffered { buffered = b.left > dt ? (b.power, b.left - dt) : nil }
        if airborne {
            vy -= Self.gravity * dt; y += vy * dt
            clearance = y - ground; climb = vy - groundSpeed; airTime += dt; peak = max(peak, clearance)
            if clearance <= 0 {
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
        guard a.k == b.k, a.s < L, b.s >= L, high > Snow.ramp * 0.25 else { return false }
        let rise = min(2 * Snow.ramp / L * speed * cos(heading), 7.5)
        climb = rise + (throwPower.map { (Self.hop + (Self.leap - Self.hop) * $0) * 0.5 * jumpScale } ?? 0)
        y = Snow.smooth(x, z) + Snow.slope * z + high; vy = groundSpeed + climb
        airborne = true; offRamp = true; airTime = 0; clearance = max(y - ground, 0.01); peak = clearance
        tookOff = clamp((climb - Self.hop) / (Self.leap - Self.hop), 0, 1)
        return true
    }

    private func steer(_ c: SkiControl, _ dt: Double) {
        // In the air the fingers do tricks, so they stop steering.
        edge += ((airborne ? 0 : c.steer) - edge) * (1 - exp(-dt * 14))
        if airborne {   // no snow to push on, only wind
            speed = max(speed - 0.0045 * speed * speed * dt, 0)
            return
        }
        // Carve: more lean, tighter turn. A gentle pull points the skis back downhill.
        heading += (edge * (0.75 + 6 / (speed + 6)) - heading * 0.55) * dt
        let off = x - Snow.pathCenter(z)
        if returning {
            if abs(off) < 8 { returning = false } else { heading += ((off > 0 ? -0.9 : 0.9) - heading) * 4 * dt; speed = max(speed, 4) }
        } else if abs(off) > 10 {      // the trail edge turns the skis back, unless you really lean into leaving
            let side = off > 0 ? 1.0 : -1.0, leaving = roam && abs(off) < 45 ? clamp((edge * side - 0.25) / 0.4, 0, 1) : 0
            heading -= side * min(abs(off) - 10, roam ? 4 : .infinity) * 0.35 * (1 - leaving) * dt
        }
        heading = clamp(heading, -1.25, 1.25)

        let pull = 9.81 * Snow.slope * cos(heading) * 0.8
        let drag = 0.0045 * speed * speed + 0.25 + abs(edge) * speed * 0.05 + crest * Snow.moguls(z) * speed * 0.11     // riding over mounds costs speed, going around does not
        let brake = c.wedge * (3.8 + speed * 0.4) + slide * (1.2 + speed * 0.10)
        speed = clamp(speed + (pull - drag - brake) * dt, 0, 32)
    }
}
