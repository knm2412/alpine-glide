import AVFoundation
import simd
import SkiInput

/// What the skis or the board are doing right now, as far as the ears care. Levels run from 0 to 1.
struct RideNow {
    var level: Float = 0                                    // everything, 0 when nobody is riding
    var glide: Float = 0, carve: Float = 0, scrub: Float = 0      // sliding along, on an edge, and sideways or in a snowplow
    var wind: Float = 0, metal: Float = 0, wood: Float = 0
    var speed: Float = 0, turn: Float = 0, pace: Float = 1        // turn: -1 left to 1 right. pace: slow motion sounds deeper
    var board: Float = 0
    // Around you. These carry on when nobody is riding, so it is never silent.
    var air: Float = 0, lift: Float = 0, crowd: Float = 0, cheer: Float = 0, flap: Float = 0
    // Single sounds. Each plays once when its count goes up.
    var lands: Int32 = 0, landSize: Float = 0, pops: Int32 = 0, popSize: Float = 0, clinks: Int32 = 0, taps: Int32 = 0, tapPitch: Float = 1
    // Tricks: suspense from 0 to 1 while one waits to be caught, whether catching now would work, and how the last one was caught.
    var waiting: Float = 0, tension: Float = 0, ready: Float = 0, chimes: Int32 = 0, perfect = false, step: Int32 = 0
}

/// Follows the world and works out what should be heard.
struct RideEar {
    private(set) var now = RideNow()
    private var onRail = false, planted = [false, false], tower: Int?, caughtNow: Int32 = 0, cheer: Float = 1
    static let towers = 28.0      // metres between them, the last one at -20
    mutating func listen(_ w: World, running: Bool, pace: Double) {
        let m = w.motion, v = Float(max(m.speed, 0)), flying = w.wing != nil, wasOn = onRail
        now.air = running ? 0.6 : 0.9; now.lift = 0; now.crowd = 0; now.cheer = 0; now.flap = 0
        now.waiting = 0; now.ready = 0
        guard running else { now.level = 0; now.pace = 1; return }
        now.level = 1 - 0.6 * min(w.wasted, 1)               // makes room for the K.O.
        now.board = w.board && w.sport == nil ? 1 : 0; now.pace = Float(pace)
        let fast = min(v / 16, 1.3), riding = w.ride != nil || w.offAt != nil
        let rail = m.rail != nil && !m.onRamp; onRail = rail
        let snow = !m.airborne && !rail && !riding, edge = min(abs(Float(m.edge)), 1)
        now.speed = fast
        now.glide = snow ? min(fast, 1) : 0
        now.carve = snow ? min(edge * 1.15, 1) * min(fast * 1.1, 1) : 0
        now.scrub = snow ? min(max(w.sport == nil ? w.scrub : 0, m.crash > 0 || m.rolling > 0 ? 0.9 : 0), 1) * min(v / 9, 1) : 0
        now.wind = riding ? 0.16 : min(v / (flying ? 26 : 19), 1.2) * (m.airborne ? 1 : 0.62)
        now.turn = m.airborne ? 0 : max(-1, min(1, Float(m.edge)))
        let hard = m.rail.map { $0.kind == .box || $0.kind == .log } ?? false, grind = rail ? 0.45 + 0.55 * min(v / 12, 1) : 0
        now.metal = hard ? 0 : grind; now.wood = hard ? grind : 0
        if let r = w.ride {
            now.lift = Float(min(r / 0.8, 1)); let past = Int(floor((w.liftAt + 20) / Self.towers)); if let t = tower, past != t { now.taps += 1; now.tapPitch = 0.22 }; tower = past
        } else { tower = nil; now.lift = riding ? 0.5 : 0 }
        if let j = w.jumper {      // people wait by the landing, hold their breath, then cheer for a good one
            now.crowd = j.phase == .flying ? 0.85 : 0.5
            if let q = j.result, !q.fell { cheer = max(cheer - 1 / 240, 0) } else { cheer = 1 }
            if j.phase == .landed || j.phase == .done { now.cheer = j.result?.fell == true || j.lost ? 0 : cheer }
        }
        if let g = w.wing { now.flap = g.fallen || g.grounded ? 0.15 : min(0.35 + v / 45 + abs(Float(g.brake)) * 0.4, 1) }
        guard !riding else { return }
        if m.tookOff != nil || !m.airborne && w.tricks.mark == nil { now.step = 0; caughtNow = 0 }
        if let q = w.tricks.cue, !q.doomed { now.waiting = 1; now.tension = Float(min(max(q.closing, 0), 1)); now.ready = q.ready ? 1 : 0; now.step = min(caughtNow, 4) }
        if let k = w.tricks.mark, k != .early { now.chimes += 1; now.perfect = k == .perfect; now.step = min(caughtNow, 4); caughtNow += 1 }      // each one in the same jump sounds a step higher
        if rail && !wasOn { now.clinks += 1 }
        if let hit = m.landed, !rail { now.lands += 1; now.landSize = min(0.25 + Float(hit) / 5, 1) }
        if let p = m.tookOff { now.pops += 1; now.popSize = 0.45 + 0.55 * min(max(Float(p), 0), 1) }
        if w.flagHit { now.taps += 1; now.tapPitch = 0.55 }
        for s in 0..<2 { let p = m.poles.out && !m.airborne && m.poles.planted[s]; if p && !planted[s] { now.taps += 1; now.tapPitch = 1.4 }; planted[s] = p }
    }
}

/// Snow, wind and rails, made from filtered noise as it is needed. Runs on the audio thread, so it never allocates or waits.
struct RideSynth {
    typealias P2 = SIMD2<Float>      // left and right
    static let rate: Float = 44100
    /// A filter that keeps a band of noise and lets go of the rest.
    private struct Band {
        var low = P2.zero, band = P2.zero
        mutating func step(_ x: P2, _ f: Float, _ q: Float) -> P2 { low += f * band; let high = x - low - q * band; band += f * high; return band }
    }
    private var seed: UInt32 = 2463534242
    private var level: Float = 0, e = SIMD8<Float>.zero, a = SIMD8<Float>.zero      // glide, carve, scrub, wind, metal, wood, turn, board
    private var dark = P2.zero, dull = P2.zero, pale = P2.zero, deep = P2.zero, edgeBand = Band(), scrubBand = Band(), windBand = Band(), woodBand = Band(), tapBand = Band(), landBand = Band(), airBand = Band(), crowdBand = Band(), flapBand = Band(), motorBand = Band()
    private var squash: Float = 0, squash1: Float = 0, squashTo: Float = 0, flutter: Float = 0, flutterTo: Float = 0, gust: Float = 0, gustTo: Float = 0, chatter: Float = 0
    private var y1 = SIMD8<Float>.zero, y2 = SIMD8<Float>.zero
    private var landEnv: Float = 0, landTurn: Float = 0, landTone: Float = 0, popEnv: Float = 0, popTurn: Float = 0, tapEnv: Float = 0, tapF: Float = 0.1, ring: Float = 0, motor: Float = 0, flapTurn: Float = 0, talk = P2.zero, talkTo = P2.zero
    private var landSoft: Float = 0, popSoft: Float = 0, tapSoft: Float = 0, ringSoft: Float = 0, snowBand = Band()
    private var tense: Float = 0, open: Float = 0, pad = SIMD4<Float>.zero, throb: Float = 0
    private var note = SIMD8<Float>.zero, noteHz = SIMD8<Float>(repeating: 440), noteEnv = SIMD8<Float>.zero, noteSoft = SIMD8<Float>.zero, noteWait = SIMD8<Float>.zero, noteSize = SIMD8<Float>.zero, noteFall: Float = 0.9999
    private var seen = (chimes: Int32(0), lands: Int32(0), pops: Int32(0), clinks: Int32(0), taps: Int32(0))

    @inline(__always) private mutating func white() -> Float { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return Float(seed) * (2 / 4294967296) - 1 }
    @inline(__always) private static func f(_ hz: Float) -> Float { 2 * sin(.pi * min(max(hz, 20), 6500) / rate) }

    mutating func render(_ n: RideNow, _ count: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        var at = 0
        while at < count { let k = min(64, count - at); block(n, k, left + at, right + at); at += k }
    }
    private mutating func block(_ n: RideNow, _ count: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        let R = Self.rate
        if n.lands != seen.lands { seen.lands = n.lands; landEnv = n.landSize; landTone = n.landSize; landTurn = 0 }
        if n.pops != seen.pops { seen.pops = n.pops; popEnv = n.popSize; popTurn = 0 }
        if n.taps != seen.taps { seen.taps = n.taps; tapEnv = 0.8; tapF = Self.f(1500 * n.tapPitch) }
        if n.chimes != seen.chimes {
            seen.chimes = n.chimes; let up = pow(2, Float(n.step) * 2 / 12), C: Float = 523.25 * up
            if n.perfect {      // a quick run up the whole chord, with a sparkle on top
                noteHz = SIMD8<Float>(0.5, 1, 1.26, 1.4983, 2, 2.52, 2.9966, 4) * C; noteWait = SIMD8<Float>(0, 0, 0.055, 0.11, 0.165, 0.22, 0.275, 0.33) * R; noteSize = SIMD8<Float>(0.60, 0.62, 0.58, 0.58, 0.55, 0.36, 0.26, 0.18); noteFall = exp(-1 / (0.55 * R))
            } else {            // two soft notes that settle
                noteHz = SIMD8<Float>(0.5, 0.7492, 1, 1.26, 1, 1, 1, 1) * C; noteWait = SIMD8<Float>(0, 0, 0, 0.09, 0, 0, 0, 0) * R; noteSize = SIMD8<Float>(0.48, 0.56, 0.42, 0.50, 0, 0, 0, 0); noteFall = exp(-1 / (0.22 * R))
            }
        }
        if n.clinks != seen.clinks { seen.clinks = n.clinks; ring = 1 }
        // Everything drifts to its new level over a few hundredths of a second, so nothing clicks.
        let want = SIMD8<Float>(n.glide, n.carve, n.scrub, n.wind, n.metal, n.wood, n.turn, n.board), ease: Float = 1 - exp(-1 / (0.030 * R)), hush: Float = 1 - exp(-1 / (0.060 * R))
        let b = a[7], bend = 0.55 + 0.45 * n.pace, fast = min(n.speed, 1.2)
        let glideF = 1 - exp(-2 * .pi * (520 + 1300 * fast) * (1 - 0.35 * b) * bend / R), deepF: Float = 1 - exp(-2 * .pi * (170 - 60 * b) / R)
        let edgeF = Self.f((1050 + 650 * a[1] + 120 * flutter) * (1 - 0.40 * b) * bend), scrubF = Self.f((700 + 260 * fast + 90 * flutter) * (1 - 0.36 * b) * bend)
        let windF = Self.f((260 + 560 * min(a[3], 1.2) + 130 * gust) * bend), woodF = Self.f(430 * (1 - 0.15 * b) * bend), landF = Self.f(430 - 110 * b), snowF = Self.f((430 + 260 * fast + 110 * flutter) * (1 - 0.32 * b) * bend)
        // The notes a steel rail rings with. They do not line up, which is what makes it sound like metal.
        let hz = SIMD8<Float>(613, 1187, 1911, 2743, 3697, 4811, 5903, 7121) * ((1 - 0.22 * b) * bend), hold = SIMD8<Float>(0.9984, 0.9982, 0.9979, 0.9975, 0.997, 0.9962, 0.995, 0.994)
        var c1 = SIMD8<Float>.zero, drive = c1; for i in 0..<8 { c1[i] = 2 * hold[i] * cos(2 * .pi * hz[i] / R); drive[i] = sin(2 * .pi * hz[i] / R) }
        let c2 = hold * hold, loud = SIMD8<Float>(0.45, 0.8, 1.0, 0.95, 0.75, 0.55, 0.40, 0.25)
        let soften: Float = 1 - exp(-1 / (0.012 * R)), quick: Float = 1 - exp(-1 / (0.004 * R)), crumple: Float = 1 - exp(-1 / ((0.020 - 0.007 * min(fast, 1)) * R)), landFall = exp(-1 / (0.13 * R)), toneFall = exp(-1 / (0.075 * R)), popFall = exp(-1 / (0.070 * R)), tapFall = exp(-1 / (0.014 * R)), ringFall = exp(-1 / (0.010 * R))
        if abs(white()) < 0.05 { flutterTo = white() }; if abs(white()) < 0.004 { gustTo = white() }
        if abs(white()) < 0.012 { talkTo.x = abs(white()) }; if abs(white()) < 0.012 { talkTo.y = abs(white()) }
        if abs(white()) < 0.05 + 0.05 * min(fast, 1) { let g = abs(white()); squashTo = g * g }      // how hard the snow is being pressed together, never twice the same
        let step = pow(2, Float(n.step) * 2 / 12), rise = pow(2, 2 * n.tension / 12), chordHz = SIMD4<Float>(261.63, 349.23, 392.0, 523.25) * (step * rise) / R      // a chord that wants to be finished, creeping upwards
        let wantTense = n.waiting * (0.30 + 0.70 * n.tension * n.tension), around = SIMD8<Float>(n.air, n.lift, n.crowd, n.cheer, n.flap, 0, 0, 0), slowly: Float = 1 - exp(-1 / (0.18 * R))
        let airF = Self.f(330 + 170 * gust), crowdF = Self.f(620 + 420 * e[3] + 60 * flutter), flapF = Self.f((420 + 380 * e[4]) * bend), motorF = Self.f(900)
        for i in 0..<count {
            a += (want - a) * ease; level += (n.level - level) * hush
            let w = P2(white(), white()), one = (w.x + w.y) * 0.5
            flutter += (flutterTo - flutter) * 0.0011; gust += (gustTo - gust) * 0.00006; chatter += (abs(one) - chatter) * 0.004
            // Snow under the base: a soft hiss, with small crystals breaking in it.
            dark += (w - dark) * glideF; dull += (dark - dull) * glideF; pale += (w - pale) * 0.16; deep += (dull - deep) * deepF
            squash1 += (squashTo - squash1) * crumple; squash += (squash1 - squash) * crumple
            let soft: P2 = (dull - deep) * 1.7
            let glide: Float = a[0], carve: Float = a[1], scrub: Float = a[2], blow: Float = a[3], metal: Float = a[4], wood: Float = a[5], lean: Float = a[6]
            let hiss: Float = glide * glide * (0.17 + 0.07 * b) + glide * 0.05
            let press: Float = 0.30 + 1.9 * squash
            var out: P2 = soft * hiss
            // Snow packing down underneath: low, soft and uneven, with no sharp edges anywhere.
            let packed: Float = glide * 0.10 + carve * 0.26 + scrub * 0.24, pressing: Float = press * packed, airy: P2 = pale * 2.4
            let squeezed: P2 = snowBand.step(airy, snowF, 0.75)
            out += squeezed * pressing
            // The edge cutting in, louder on the outside of the turn.
            let heavy: Float = 1 + 0.25 * b, side = P2(1 + 0.30 * lean, 1 - 0.30 * lean)
            let cut: Float = carve * (0.16 + 0.30 * squash) * heavy
            out += edgeBand.step(dark, edgeF, 0.75) * side * cut
            // Sideways: rougher, and it judders.
            let judder: Float = 0.20 + 0.42 * squash, rough: Float = scrub * judder * heavy
            out += scrubBand.step(dark, scrubF, 1.05) * rough
            let gale: Float = blow * blow * (0.30 + 0.12 * gust)
            out += windBand.step(pale * 2.4, windF, 0.9) * gale
            // Rails and boxes.
            ringSoft += (ring - ringSoft) * quick; let hit: Float = one * ringSoft; ring *= ringFall
            let steel = metal > wood, knock: Float = hit * (steel ? 0.55 : 0.05), push: Float = one * metal * (0.055 + 0.10 * chatter) + knock
            let y: SIMD8<Float> = c1 * y1 - c2 * y2 + drive * push; y2 = y1; y1 = y
            let bell: Float = (y * loud).sum() * 0.16, scrape: P2 = (w - dark) * (metal * 0.030)
            out += P2(bell * 0.96, bell * 1.04); out += scrape
            let bang: Float = hit * (steel ? 0.6 : 3.0), drum: P2 = pale * (wood * 1.9) + bang
            out += woodBand.step(drum, woodF, 0.32) * 0.42; out += soft * (wood * 0.10)
            // Landing: the snow gives way under you, a soft low push and a long crumple. Take-off: only a puff.
            landSoft += (landEnv - landSoft) * soften; landEnv *= landFall
            if landTone > 0.0005 { landTurn += (58 + 34 * landTone) / R; let t: Float = sin(2 * .pi * landTurn) * landTone * min(landSoft * 2, 1) * 0.42; out += P2(t, t); landTone *= toneFall }
            let give: Float = landSoft * (0.45 + 1.1 * squash), sunk: P2 = landBand.step(airy, landF, 0.8)
            out += sunk * give
            popSoft += (popEnv - popSoft) * soften; popEnv *= popFall; out += soft * (popSoft * 0.42)
            tapSoft += (tapEnv - tapSoft) * quick; tapEnv *= tapFall
            let tapping: P2 = pale * (tapSoft * 2), tapped: P2 = tapBand.step(tapping, tapF, 0.7)
            out += tapped * 0.40
            out *= level
            // The mountain itself: a breeze that comes and goes, the lift, people, and the cloth of the parachute.
            e += (around - e) * slowly
            let breeze: Float = e[0] * (0.085 + 0.045 * gust)
            out += airBand.step(pale * 2.4, airF, 0.7) * breeze
            if e[1] > 0.001 {
                motor += 58 / R; if motor >= 1 { motor -= 1 }
                let buzz: Float = (motor * 2 - 1) * (0.8 + 0.2 * flutter), hum = motorBand.step(P2(buzz, buzz) + w * 0.35, motorF, 0.9)
                out += hum * (e[1] * 0.050)
            }
            if e[2] + e[3] > 0.001 {
                talk += (talkTo - talk) * 0.0006
                let many: P2 = crowdBand.step(pale * 2.6, crowdF, 0.40), loudly: P2 = talk * (e[2] * 0.075) + (talk * 0.3 + 0.7) * (e[3] * 0.20)
                out += many * loudly
            }
            if e[4] > 0.001 {
                flapTurn += (7 + 9 * e[4] + 2 * flutter) / R; if flapTurn >= 1 { flapTurn -= 1 }
                let snap: Float = exp(-flapTurn * 7), cloth: Float = e[4] * (0.05 + 0.20 * snap)
                out += flapBand.step(pale * 2.4, flapF, 0.6) * cloth
            }
            // Suspense while a trick waits, and the end of the phrase when it is caught.
            tense += (wantTense - tense) * hush; open += (n.ready - open) * hush
            if tense > 0.0005 {
                pad += chordHz; pad -= pad.rounded(.down); throb += (4 + 7 * n.tension) / R; if throb >= 1 { throb -= 1 }
                let s: SIMD4<Float> = sin(pad * (2 * .pi)), warm: Float = 0.82 + 0.18 * sin(2 * .pi * throb)
                let low: Float = s.x + s.y * 0.8 + s.z * 0.9, high: Float = s.w * (0.25 + 0.75 * open), loudness: Float = tense * warm * 0.085
                out += P2(low + high * 0.8, low * 0.92 + high) * loudness
            }
            if noteEnv.max() + noteSize.max() > 0.0005 {
                for k in 0..<8 where noteSize[k] > 0 { noteWait[k] -= 1; if noteWait[k] <= 0 { noteEnv[k] = noteSize[k]; noteSize[k] = 0 } }
                noteSoft += (noteEnv - noteSoft) * quick; noteEnv *= noteFall; note += noteHz / R; note -= note.rounded(.down)
                let base: SIMD8<Float> = sin(note * (2 * .pi)), over: SIMD8<Float> = sin(note * (4 * .pi)) * 0.16
                let ringing: SIMD8<Float> = (base + over) * noteSoft
                let l: Float = (ringing * SIMD8<Float>(1, 1, 0.75, 1.1, 0.7, 1.15, 0.6, 1.2)).sum(), rr: Float = (ringing * SIMD8<Float>(1, 1, 1.1, 0.75, 1.15, 0.7, 1.2, 0.6)).sum()
                out += P2(l, rr) * 0.20
            }
            out *= 0.68
            left[i] = tanh(out.x); right[i] = tanh(out.y)
        }
    }
}

/// Plays the ride. The game writes what is happening, and the audio thread reads the latest.
final class RideSound {
    private let now = UnsafeMutablePointer<RideNow>.allocate(capacity: 1), synth = UnsafeMutablePointer<RideSynth>.allocate(capacity: 1)
    private var ear = RideEar()
    let node: AVAudioSourceNode
    init(_ f: AVAudioFormat) {
        now.initialize(to: RideNow()); synth.initialize(to: RideSynth()); let now = now, synth = synth
        node = AVAudioSourceNode(format: f) { _, _, count, list in
            let b = UnsafeMutableAudioBufferListPointer(list); guard b.count > 1, let l = b[0].mData, let r = b[1].mData else { return noErr }
            synth.pointee.render(now.pointee, Int(count), l.assumingMemoryBound(to: Float.self), r.assumingMemoryBound(to: Float.self)); return noErr
        }
    }
    func update(_ w: World, running: Bool, pace: Double, on: Bool) { ear.listen(w, running: running, pace: pace); var n = ear.now; if !on { n.level = 0; n.air = 0; n.lift = 0; n.crowd = 0; n.cheer = 0; n.flap = 0 }; now.pointee = n }
}

/// Checks the sounds without playing them: --sounds [folder for wav files]
func rideSounds() {
    var bad = 0; func check(_ ok: Bool, _ t: String) { if !ok { bad += 1 }; print(ok ? "  ok   " : "  FAIL ", t) }
    let folder = opt("--sounds").flatMap { $0.hasPrefix("-") ? nil : $0 }, R = Double(RideSynth.rate)
    func save(_ name: String, _ l: [Float], _ r: [Float]) {
        guard let d = folder else { return }; let f = AVAudioFormat(standardFormatWithSampleRate: R, channels: 2)!, b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(l.count))!; b.frameLength = b.frameCapacity
        for i in l.indices { b.floatChannelData![0][i] = l[i]; b.floatChannelData![1][i] = r[i] }
        do { try AVAudioFile(forWriting: URL(fileURLWithPath: d).appendingPathComponent(name + ".wav"), settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: R, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]).write(from: b) } catch { print("not saved:", error) }
    }
    /// Loudness in dB below full, the loudest moment, and how bright it is (about the middle pitch, in Hz).
    func measure(_ l: ArraySlice<Float>) -> (db: Float, peak: Float, hz: Float) {
        var e: Float = 0, d: Float = 0, p: Float = 0, was: Float = 0; for x in l { e += x * x; d += (x - was) * (x - was); was = x; p = max(p, abs(x)) }
        let n = Float(l.count); return (10 * log10(max(e / n, 1e-12)), p, sqrt(d / max(e, 1e-9)) * RideSynth.rate / (2 * .pi))
    }
    func hold(_ name: String, _ board: Bool, _ n: RideNow) -> (db: Float, peak: Float, hz: Float) {
        var s = RideSynth(), k = n, l = [Float](repeating: 0, count: 88200), r = l; k.board = board ? 1 : 0; s.render(k, l.count, &l, &r); save((board ? "board " : "ski ") + name, l, r)
        let m = measure(l[22050...]); print(String(format: "         %@ %@: %.1f dB, peak %.2f, %.0f Hz", board ? "board" : "ski  ", name, m.db, m.peak, m.hz)); return m
    }
    for board in [false, true] {
        let v: Float = 0.8, still = hold("still", board, RideNow(level: 1)), slow = hold("slow", board, RideNow(level: 1, glide: 0.3, wind: 0.15, speed: 0.3)), run = hold("glide", board, RideNow(level: 1, glide: v, wind: 0.42, speed: v))
        let turn = hold("carve", board, RideNow(level: 1, glide: v, carve: 0.8, wind: 0.42, speed: v, turn: 0.8)), stop = hold("brake", board, RideNow(level: 1, glide: v, scrub: 0.8, wind: 0.42, speed: v)), air = hold("air", board, RideNow(level: 1, wind: 0.75, speed: v))
        let rail = hold("rail", board, RideNow(level: 1, wind: 0.42, metal: 0.9, speed: v, clinks: 1)), box = hold("box", board, RideNow(level: 1, wind: 0.42, wood: 0.9, speed: v, clinks: 1))
        let land = hold("landing", board, RideNow(level: 1, lands: 1, landSize: 0.9)), who = board ? "Board" : "Skis"
        check(still.db < -90 && land.db < -60, "\(who): silent when standing still, and a landing dies away"); check(run.db > slow.db + 5, "\(who): faster is louder")
        check(turn.db > run.db + 2 && stop.db > run.db + 2, "\(who): turning and braking stand out"); check(air.db < run.db + 3, "\(who): the wind in the air is no louder than the snow")
        check(rail.hz > box.hz * 1.5, "\(who): steel rings brighter than a box or a log"); check([slow, run, turn, stop, air, rail, box].allSatisfy { $0.peak < 0.9 && $0.db > -48 && $0.db < -12 }, "\(who): nothing too loud or too quiet")
    }
    // Soft means no clicks: the steps from one sample to the next are spread like plain noise (3), with no sudden spikes.
    func clicks(_ n: RideNow, from: Int = 22050) -> Float {
        var s = RideSynth(), l = [Float](repeating: 0, count: 88200), r = l; s.render(n, l.count, &l, &r); var a: Float = 0, b: Float = 0; for i in from + 1..<l.count { let d = l[i] - l[i - 1], q = d * d; a += q; b += q * q }; let k = Float(l.count - from - 1), mean: Float = a / k, fourth: Float = b / k, square: Float = mean * mean; return fourth / max(square, 1e-20)
    }
    let soft = [RideNow(level: 1, glide: 0.8, speed: 0.8), RideNow(level: 1, glide: 0.8, carve: 0.8, speed: 0.8), RideNow(level: 1, glide: 0.8, scrub: 0.8, speed: 0.8)].map { clicks($0) }
    check(soft.allSatisfy { $0 < 8 }, "Snow is soft, with no clicks (\(soft.map { String(format: "%.1f", $0) }.joined(separator: ", ")))")
    // A trick: suspense that grows, then a gentle ending, or a bigger one for a perfect catch.
    func trick(_ perfect: Bool, _ name: String) -> (early: Float, late: Float, end: Float, after: Float, peak: Float) {
        var s = RideSynth(), n = RideNow(), l: [Float] = [], r: [Float] = [], a = [Float](repeating: 0, count: 735), b = a
        for i in 0..<180 { if i < 72 { n.waiting = 1; n.tension = Float(i) / 72; n.ready = i > 60 ? 1 : 0 } else { n.waiting = 0; if i == 72 { n.chimes = 1; n.perfect = perfect } }; s.render(n, 735, &a, &b); l += a; r += b }
        save(name, l, r); func at(_ x: Double, _ y: Double) -> Float { measure(l[Int(x * R)..<Int(y * R)]).db }; return (at(0.2, 0.4), at(0.95, 1.2), at(1.25, 1.6), at(1.7, 2.1), l.map { abs($0) }.max()!)
    }
    let good = trick(false, "catch good"), best = trick(true, "catch perfect")
    check(good.late > good.early + 4, String(format: "Suspense grows until the catch (%.1f to %.1f dB)", good.early, good.late)); check(best.end > good.end + 2 && best.after > good.after + 6 && best.peak < 0.8, String(format: "A perfect catch is bigger (%.1f against %.1f dB) and rings longer (%.1f against %.1f)", best.end, good.end, best.after, good.after))
    let ski = hold("carve", false, RideNow(level: 1, carve: 0.8, speed: 0.8)), snowboard = hold("carve", true, RideNow(level: 1, carve: 0.8, speed: 0.8)); check(snowboard.hz < ski.hz * 0.8, "A board sounds deeper than skis")
    // Real runs by the computer skier, heard through the same ears as the game.
    for board in [false, true] {
        let w = World(), bot = ParkBot(); w.board = board; w.setTerrain(.training); w.skyCycle = true; w.restart()
        var ear = RideEar(), s = RideSynth(), l: [Float] = [], r: [Float] = [], a = [Float](repeating: 0, count: 735), b = a, wrong = 0, rails = 0, airs = 0, lands = 0, spent = 0.0, was = Int32(0), railed: Float = 0
        for i in 0..<60 * 60 {
            let t = Double(i) / 60; w.tracker.update(bot.fingers(w, jump: 0, rail: 0), at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60, fingerDt: 1 / 60); ear.listen(w, running: true, pace: 1); let n = ear.now, m = w.motion
            if m.airborne { airs += 1; if n.glide + n.carve + n.scrub + n.metal + n.wood > 0 { wrong += 1 } }
            if m.rail != nil && !m.onRamp { rails += 1; railed += n.metal + n.wood; if n.metal + n.wood <= 0 || n.glide > 0 { wrong += 1 } } else if n.metal + n.wood > 0 { wrong += 1 }
            if m.landed != nil && m.rail == nil { lands += 1; if n.lands == was { wrong += 1 } }; was = n.lands
            let c = CACurrentMediaTime(); s.render(n, 735, &a, &b); spent += CACurrentMediaTime() - c; l += a; r += b
        }
        save(board ? "board run" : "ski run", l, r); let m = measure(l[...]), cost = spent / 60 * 100
        check(wrong == 0 && rails > 0 && airs > 0 && lands > 0, "\(board ? "Board" : "Ski") run: sounds match the riding (\(rails / 60) s on rails, \(airs / 60) s in the air, \(lands) landings, \(wrong) wrong)")
        check(m.peak < 0.97 && l.allSatisfy { $0.isFinite } && cost < 5, String(format: "       %.1f dB, peak %.2f, uses %.1f%% of one core", m.db, m.peak, cost))
    }
    // Every mode, from the menu to the finish: no second of it may be silent.
    func mode(_ name: String, _ seconds: Int, running: Bool = true, _ set: (World) -> Void, _ hands: (World, Double) -> [Finger]) {
        let w = World(); set(w); var ear = RideEar(), s = RideSynth(), a = [Float](repeating: 0, count: 735), b = a, l: [Float] = [], r: [Float] = [], quiet: Float = 0, top: Float = 0
        for i in 0..<seconds * 60 { let t = Double(i) / 60; w.tracker.update(hands(w, t), at: t); w.step(w.tracker.advance(to: t), dt: 1 / 60, fingerDt: 1 / 60); ear.listen(w, running: running, pace: 1); s.render(ear.now, 735, &a, &b); l += a; r += b }
        for k in 1..<seconds { let m = measure(l[k * 44100..<(k + 1) * 44100]); quiet = min(quiet, m.db); top = max(top, m.peak) }
        save("mode " + name, l, r); check(quiet > -52 && top < 0.97, String(format: "%@: never silent (quietest second %.1f dB, loudest moment %.2f)", name, quiet, top))
    }
    let park = ParkBot(), sport = SportBot(), still: (World, Double) -> [Finger] = { _, _ in [Finger(id: 1, pos: .init(46, 37)), Finger(id: 2, pos: .init(76, 37))] }
    mode("Menu", 8, running: false, { $0.setTerrain(.school); $0.menuPage = true }, still)
    mode("Ski School", 10, { $0.setTerrain(.school); $0.restart() }, still)
    mode("Training", 20, { $0.setTerrain(.training); $0.skyCycle = true; $0.restart() }, still)
    mode("Free Ski", 20, { $0.setTerrain(.freeSki); $0.skyCycle = true; $0.restart() }) { w, _ in park.fingers(w, jump: 0, rail: 0) }
    for (name, i) in [("Trails, chairlift", Mountain.all.indices.first { let w = World(); w.setTrail($0); return !w.gondola }!), ("Trails, gondola", Mountain.all.indices.first { let w = World(); w.setTrail($0); return w.gondola }!)] {
        let bot = ParkBot(); mode(name, 25, { $0.setTrail(i); $0.skyCycle = true; $0.restart(); $0.startLift() }) { w, _ in bot.fingers(w, jump: 0, rail: 0) }
    }
    mode("Ski Jumping", 25, { $0.setJump(3); $0.restart() }) { w, t in if w.jumper?.phase == .gate && t > 3 { w.jumper?.go() }; return sport.fingers(w) }
    let pilot = SportBot(); mode("Speed Flying", 25, { $0.setWing(2); $0.restart() }) { w, _ in pilot.fingers(w) }
    print(bad == 0 ? "ALL PASSED" : "\(bad) FAILED")
}
