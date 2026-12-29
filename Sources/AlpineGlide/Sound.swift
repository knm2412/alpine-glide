import AppKit
import AVFoundation

/// Sounds made from scratch in code, so there are no audio files to license.
final class Sound {
    var enabled = true
    /// How loud the whole K.O. moment is, voice, punches and chords alike.
    static let koLevel = 0.85
    private let engine = AVAudioEngine(), player = AVAudioPlayerNode(), knocks = AVAudioPlayerNode()
    private let thuds: [AVAudioPCMBuffer], riding: RideSound
    private var idle = 0.0, tried = -10.0
    private var wasted: AVAudioPCMBuffer
    private let announcer = AVSpeechSynthesizer()
    private var own: AVAudioPlayer?
    /// A sound of the player's own, kept on their Mac and never part of the project: "wasted" as mp3, m4a, wav or aiff.
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Alpine Glide")

    init() {
        let f = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        wasted = Sound.buffer(Sound.knockout([], 22050), f); thuds = (0..<4).map { Sound.buffer(Sound.thud($0), f) }; riding = RideSound(f)
        for e in ["mp3", "m4a", "wav", "aiff"] where own == nil { own = try? AVAudioPlayer(contentsOf: Sound.folder.appendingPathComponent("wasted.\(e)")) }
        own?.volume = Float(Sound.koLevel); own?.prepareToPlay()
        engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: f)
        engine.attach(riding.node); engine.connect(riding.node, to: engine.mainMixerNode, format: f)
        engine.attach(knocks); engine.connect(knocks, to: engine.mainMixerNode, format: f)
        // The player's own voice saying "K.O.", if they have put a recording in the folder. It stays on their Mac.
        for e in ["m4a", "mp3", "wav", "aiff", "caf"] { if let (voice, rate) = Sound.recording(Sound.folder.appendingPathComponent("ko.\(e)")) { wasted = Sound.buffer(Sound.knockout(voice, rate, slow: 0.91), f); return } }
        Sound.sayKO(announcer) { [weak self] voice, rate in self?.wasted = Sound.buffer(Sound.knockout(voice, rate), f) }      // until it is ready the rest plays without the voice
    }
    /// The sound of riding and of the mountain around you, called every frame. It never goes silent while the game is in front, and sleeps when you switch to another app.
    func ride(_ w: World, running: Bool, pace: Double) {
        let on = enabled && NSApp.isActive, now = CACurrentMediaTime(); riding.update(w, running: running, pace: pace, on: on)
        if on { idle = now; if !engine.isRunning && now - tried > 2 { tried = now; do { try engine.start() } catch { NSLog("No sound: \(error)") } } }
        else if engine.isRunning && now - idle > 4 { engine.pause() }
    }
    func playWasted() {
        guard enabled else { return }
        if let o = own { o.currentTime = 0; o.play(); return }
        if !engine.isRunning { do { try engine.start() } catch { NSLog("No sound: \(error)"); return } }
        player.stop(); player.scheduleBuffer(wasted); player.play()
    }
    /// Skis hitting a mound of snow. `size` is how hard, 0 to 1.
    func playThud(_ size: Double) {
        guard enabled else { return }
        if !engine.isRunning { do { try engine.start() } catch { NSLog("No sound: \(error)"); return } }
        knocks.volume = Float(min(max(size, 0), 1)) * 0.7; knocks.stop(); knocks.scheduleBuffer(thuds.randomElement()!); knocks.play()
    }
    /// A soft, packed-snow thud: a short low knock under a puff of crunch. Each number sounds slightly different.
    static func thud(_ k: Int) -> [(Float, Float)] {
        let R = 44100.0, n = Int(0.32 * R), deep = 1 + 0.07 * Double(k - 1); var seed = UInt32(91 + k * 37), turn = 0.0, a = 0.0, b = 0.0, out: [(Double, Double)] = []
        for i in 0..<n {
            let t = Double(i) / R; seed = seed &* 1664525 &+ 1013904223; let white = Double(seed) / Double(UInt32.max) * 2 - 1
            a += (white - a) * 0.22; b += (a - b) * 0.03; turn += 2 * .pi * (95 + 170 * exp(-t * 45)) * deep / R
            let x = (sin(turn) * exp(-t * 20) * 0.9 + (a - b) * (exp(-t * 32) * 1.6 + exp(-t * 11) * 0.45)) * min(t / 0.002, 1) * min((0.32 - t) / 0.05, 1); out.append((x, x))
        }
        let top = max(out.reduce(0.0) { max($0, abs($1.0)) }, 0.001); return out.map { (Float($0.0 / top * 0.8), Float($0.1 / top * 0.8)) }
    }
    /// A recording as one channel, at most four seconds of it from the first loud moment.
    static func recording(_ url: URL) -> ([Float], Double)? {
        guard let a = try? AVAudioFile(forReading: url), a.length > 0, let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: AVAudioFrameCount(min(a.length, 5_000_000))), (try? a.read(into: b)) != nil, let d = b.floatChannelData else { return nil }
        let c = Int(b.format.channelCount), rate = b.format.sampleRate, all = (0..<Int(b.frameLength)).map { i in (0..<c).reduce(Float(0)) { $0 + d[$1][i] } / Float(c) }
        // Short blocks, so one click does not count as the start, and quiet room noise is cut off both ends.
        let w = max(Int(rate / 50), 1), loud = stride(from: 0, to: all.count, by: w).map { s in let q = all[s..<min(s + w, all.count)]; return (q.reduce(0) { $0 + $1 * $1 } / Float(q.count)).squareRoot() }
        guard let top = loud.max(), top > 0.002, let first = loud.firstIndex(where: { $0 > top * 0.12 }), let last = loud.lastIndex(where: { $0 > top * 0.08 }) else { return nil }
        let from = max(first - 1, 0) * w, to = min((last + 3) * w, all.count, from + Int(rate * 4)); return (Array(all[from..<to]), rate)
    }
    private static func buffer(_ s: [(Float, Float)], _ f: AVAudioFormat) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(s.count))!; b.frameLength = b.frameCapacity
        for i in s.indices { b.floatChannelData![0][i] = s[i].0; b.floatChannelData![1][i] = s[i].1 }
        return b
    }

    /// The Mac's own voice says "K.O." into memory, once, when the game opens.
    static func sayKO(_ who: AVSpeechSynthesizer, _ done: @escaping ([Float], Double) -> Void) {
        let u = AVSpeechUtterance(string: "Kay, Oh!"); u.rate = 0.40; u.pitchMultiplier = 0.9
        u.voice = ["com.apple.eloquence.en-US.Rocko", "com.apple.voice.super-compact.en-GB.Daniel"].lazy.compactMap { AVSpeechSynthesisVoice(identifier: $0) }.first ?? AVSpeechSynthesisVoice(language: "en-US")
        var all: [Float] = [], rate = 22050.0, ended = false
        who.write(u) { b in
            guard let p = b as? AVAudioPCMBuffer else { return }
            var part: [Float] = []; let n = Int(p.frameLength), step = p.format.isInterleaved ? Int(p.format.channelCount) : 1
            if let d = p.floatChannelData { part = (0..<n).map { d[0][$0 * step] } } else if let d = p.int16ChannelData { part = (0..<n).map { Float(d[0][$0 * step]) / 32768 } } else if let d = p.int32ChannelData { part = (0..<n).map { Float(d[0][$0 * step]) / 2147483648 } }
            let r = p.format.sampleRate
            DispatchQueue.main.async {
                if n > 0 { all += part; rate = r } else if !ended { ended = true; if all.contains(where: { abs($0) > 0.01 }) { done(all, rate) } }
            }
        }
    }
    /// Written from scratch, like the end of a round in an arcade: a punch on "K", then a bigger one with a bright synth chord on "O".
    /// `voice` may be empty, and then the punches and chords play alone.
    static func knockout(_ voice: [Float], _ rate: Double, slow: Double = 0.88) -> [(Float, Float)] {
        let R = 44100.0, start = 0.05; var said: [Float] = [], second = 0.62
        let top = voice.map { abs($0) }.max() ?? 0
        if top > 0, let a = voice.firstIndex(where: { abs($0) > top * 0.04 }), let z = voice.lastIndex(where: { abs($0) > top * 0.02 }), z > a + 100 {
            let v = Array(voice[a...z]), step = rate / R * slow      // slowed a little, so it is deeper
            said = (0..<Int(Double(v.count - 1) / step)).map { let q = Double($0) * step, k = Int(q), f = Float(q - Double(k)); return (v[k] * (1 - f) + v[k + 1] * f) / top }
            // The quietest moment in the middle is the gap between the two letters.
            let w = 1764, blocks = (0..<said.count / w).map { b in said[b * w..<(b + 1) * w].reduce(0) { $0 + $1 * $1 } }
            let mid = Int(Double(blocks.count) * 0.25)..<max(Int(Double(blocks.count) * 0.65), Int(Double(blocks.count) * 0.25) + 1)
            if let g = mid.min(by: { blocks[$0] < blocks[$1] }) {
                let loudest = blocks[g...].max()!, on = blocks[g...].firstIndex { $0 > loudest * 0.10 } ?? g + 1; second = Double(on * w) / R      // where the "O" really starts
            }
        }
        let lead = 0.09; if !said.isEmpty { second += lead - 0.08 }      // each punch lands just before its letter, or the voice hides it
        let n = Int((start + max(second + 1.7, Double(said.count) / R + lead + 0.4)) * R); var out = [(Double, Double)](repeating: (0, 0), count: n), seed: UInt32 = 7
        func punch(_ at: Double, _ size: Double) {
            // A deep thump, a knock and a slap. Laptop speakers cannot play the thump, so the other two carry it there.
            var turn = 0.0, knock = 0.0, crack = 0.0, slow = 0.0; for i in 0..<Int(0.6 * R) {
                let t = Double(i) / R, j = Int(at * R) + i; guard j < n else { break }
                seed = seed &* 1664525 &+ 1013904223; let white = Double(seed) / Double(UInt32.max) * 2 - 1; crack += (white - crack) * 0.45; slow += (crack - slow) * 0.10
                knock += 2 * .pi * (190 + 420 * exp(-t * 40)) / R
                turn += 2 * .pi * (62 + 150 * exp(-t * 28)) / R
                let slap = (crack - slow) * (exp(-t * 26) * 1.5 + exp(-t * 9) * 0.18), x = tanh(sin(turn) * exp(-t * 9) * 0.55 + sin(knock) * exp(-t * 17) * 1.1 + slap) * min(t / 0.001, 1) * size; out[j].0 += x; out[j].1 += x
            }
        }
        func chord(_ at: Double, _ notes: [Double], _ hold: Double, _ size: Double) {
            var ph = [Double](repeating: 0.3, count: notes.count * 2), lo = (0.0, 0.0), lo2 = (0.0, 0.0)
            for i in 0..<Int((hold + 1.3) * R) {
                let t = Double(i) / R, j = Int(at * R) + i; guard j < n else { break }; var l = 0.0, r = 0.0
                let scoop = pow(2, -0.6 / 12 * exp(-t * 30))
                for (k, f) in notes.enumerated() { for side in 0..<2 { let q = k * 2 + side; ph[q] += f * scoop * (side == 0 ? 0.997 : 1.003) / R; ph[q] -= floor(ph[q]); if side == 0 { l += ph[q] * 2 - 1 } else { r += ph[q] * 2 - 1 } } }
                let open = 0.06 + 0.30 * exp(-t * 4); lo.0 += (l - lo.0) * open; lo.1 += (r - lo.1) * open; lo2.0 += (lo.0 - lo2.0) * open; lo2.1 += (lo.1 - lo2.1) * open
                let loud = min(t / 0.006, 1) * (t < hold ? exp(-t * 1.2) : exp(-hold * 1.2) * exp(-(t - hold) * 9)) * size / Double(notes.count)
                out[j].0 += lo2.0 * loud; out[j].1 += lo2.1 * loud
            }
        }
        // Runs under everything: a pulsing synth that climbs from the first letter to the second, then holds and fades.
        var ph = [Double](repeating: 0, count: 6), lo = (0.0, 0.0), rush = 0.0, rush2 = 0.0
        for i in 0..<n {
            let t = Double(i) / R - start; guard t > 0 else { continue }
            let up = min(t / second, 1), after = max(t - second, 0), bend = pow(2, -2.0 / 12 * (1 - up * up)); var l = 0.0, r = 0.0      // B flat sliding up to C
            for (k, f) in [130.8, 196.0, 261.6].enumerated() { for side in 0..<2 { let q = k * 2 + side; ph[q] += f * bend * (side == 0 ? 0.996 : 1.004) / R; ph[q] -= floor(ph[q]); if side == 0 { l += ph[q] * 2 - 1 } else { r += ph[q] * 2 - 1 } } }
            let open = 0.05 + 0.16 * up * up * exp(-after * 2); lo.0 += (l - lo.0) * open; lo.1 += (r - lo.1) * open
            seed = seed &* 1664525 &+ 1013904223; let white = Double(seed) / Double(UInt32.max) * 2 - 1; rush += (white - rush) * (0.05 + 0.35 * up); rush2 += (rush - rush2) * 0.05
            let pulse = 0.75 + 0.25 * cos(2 * .pi * 12 * t), loud = min(t / 0.03, 1) * (0.11 + 0.10 * up) * exp(-after * 1.7) * pulse, air = (rush - rush2) * 0.16 * up * up * exp(-after * 14)
            out[i].0 += lo.0 * loud + air; out[i].1 += lo.1 * loud + air
        }
        punch(start, 1.45); chord(start, [116.5, 233.1, 293.7, 349.2], 0.16, 0.36)                         // B flat, short
        punch(start + second, 1.95); chord(start + second, [130.8, 261.6, 329.6, 392.0, 523.3], 0.75, 0.46)      // up to C, held
        var dull = 0.0; for (i, x) in said.enumerated() {
            let j = Int((start + lead) * R) + i, fade = min(Double(said.count - i) / 5000, 1); guard j < n else { break }
            dull += (tanh(Double(x) * 1.8) - dull) * 0.6; out[j].0 += dull * fade * 1.05; out[j].1 += dull * fade * 1.05
        }
        // Two quick echoes that cross from side to side, then a clean fade.
        for (late, amount) in [(0.11, 0.22), (0.23, 0.13)] { let d = Int(late * R); let dry = out; for i in d..<n { out[i].0 += dry[i - d].1 * amount; out[i].1 += dry[i - d].0 * amount } }
        let peak = max(out.reduce(0.0) { max($0, abs($1.0), abs($1.1)) }, 0.001)
        return out.enumerated().map { i, x in let end = min(Double(n - i) / R / 0.35, 1) * 0.75 * koLevel / tanh(1.8); return (Float(tanh(x.0 / peak * 1.8) * end), Float(tanh(x.1 / peak * 1.8) * end)) }      // rounds off the punches, so the voice stays loud too
    }
}
