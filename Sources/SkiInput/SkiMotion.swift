import Foundation

/// Snow surface shared with the GPU. Must match baseH() in Shaders.metal.
public enum Snow {
    // The current hill. The app blends these, so one hill can morph into another.
    public static var slope = 0.27, curve = 1.0, bump = 1.0, mogul = 0.0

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
    /// Rows of snow mounds, each row offset from the last, so the way through swings side to side. 0 in the dips, 1 on top.
    public static func mound(_ x: Double, _ z: Double) -> Double {
        let cx = x - pathCenter(z), e = min(max((11.5 - abs(cx)) / 2, 0), 1), c = 0.5 + 0.5 * cos(.pi * cx / 2.8) * cos(.pi * z / 6)
        return c * c * (3 - 2 * c) * e * e * (3 - 2 * e)
    }
    public static func bumps(_ x: Double, _ z: Double) -> Double { smooth(x, z) + (mogul > 0 ? mogul * mound(x, z) : 0) }
    /// The surface without mounds, for the camera.
    public static func smooth(_ x: Double, _ z: Double) -> Double {
        let n = bump * (2.2 * (noise(x / 38, z / 38) - 0.5) + 0.7 * (noise(x / 11 + 17, z / 11 + 17) - 0.5))
        let d = max(abs(x - pathCenter(z)) - 13, 0)
        return n + 7 * (1 - exp(-d * d / 400)) + d * 0.1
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
    var slide = 0.0                                // 0...1, skis turned sideways and scrubbing
    public private(set) var crash = 0.0            // seconds left of a wipeout
    private var y = 0.0, vy = 0.0, buffered: (power: Double, left: Double)?

    public init() {}

    /// Seconds until touchdown if the slope below stays as it is.
    public var airLeft: Double { airborne ? (climb + (climb * climb + 2 * Self.gravity * max(Snow.mogul > 0 ? y - level : clearance, 0)).squareRoot()) / Self.gravity : 0 }
    /// Back to the top of the run: on the snow, pointing straight down, at an easy speed.
    public func restart() {
        z = 0; x = Snow.pathCenter(0); heading = 0; edge = 0; speed = 8
        airborne = false; clearance = 0; climb = 0; airTime = 0; peak = 0; crash = 0
        tookOff = nil; landed = nil; buffered = nil; y = 0; vy = 0; slide = 0
    }
    func wipeout() { speed *= 0.18; crash = 1.4 }
    /// Follows the trail when the hill changes shape underneath.
    public func hillChanged(centerShift: Double) { x += centerShift; if airborne { y = ground + clearance } }

    private var ground: Double { Snow.bumps(x, z) + Snow.slope * z }
    private var level: Double { Snow.smooth(x, z) + Snow.slope * z + Snow.mogul * 0.5 }
    /// How far up a mound the skis are, 0 to 1.
    public var crest: Double { Snow.mogul > 0 ? Snow.mound(x, z) : 0 }

    public func step(_ c: SkiControl, dt: Double) {
        guard dt > 0 else { return }
        crash = max(crash - dt, 0)
        let c = crash > 0 ? SkiControl() : c, before = level
        steer(c, dt)
        x += sin(heading) * speed * dt
        z -= cos(heading) * speed * dt
        distance += speed * dt
        jump(c.jump, groundSpeed: (level - before) / dt, dt)
    }

    private func jump(_ power: Double?, groundSpeed: Double, _ dt: Double) {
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
        } else if let b = buffered {
            buffered = nil; airborne = true; tookOff = b.power; airTime = 0; peak = 0
            climb = (Self.hop + (Self.leap - Self.hop) * b.power) * jumpScale
            y = ground; vy = groundSpeed + climb
        }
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
        if abs(off) > 10 { heading -= (off > 0 ? 1 : -1) * (abs(off) - 10) * 0.35 * dt }
        heading = clamp(heading, -1.25, 1.25)

        let pull = 9.81 * Snow.slope * cos(heading) * 0.8
        let drag = 0.0045 * speed * speed + 0.25 + abs(edge) * speed * 0.05 + crest * Snow.mogul * speed * 0.11     // riding over mounds costs speed, going around does not
        let brake = c.wedge * (3.8 + speed * 0.4) + slide * (1.2 + speed * 0.10)
        speed = clamp(speed + (pull - drag - brake) * dt, 0, 32)
    }
}
