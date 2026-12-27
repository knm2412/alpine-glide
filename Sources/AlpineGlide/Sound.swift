import AVFoundation

/// Sounds made from scratch in code, so there are no audio files to license.
final class Sound {
    var enabled = true
    private let engine = AVAudioEngine(), player = AVAudioPlayerNode()
    private let wasted: AVAudioPCMBuffer
    private var own: AVAudioPlayer?
    /// A sound of the player's own, kept on their Mac and never part of the project: "wasted" as mp3, m4a, wav or aiff.
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Alpine Glide")

    init() {
        let f = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let s = Sound.wastedSamples(), b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = b.frameCapacity
        for i in s.indices { b.floatChannelData![0][i] = s[i].0; b.floatChannelData![1][i] = s[i].1 }
        wasted = b
        for e in ["mp3", "m4a", "wav", "aiff"] where own == nil { own = try? AVAudioPlayer(contentsOf: Sound.folder.appendingPathComponent("wasted.\(e)")) }
        own?.prepareToPlay()
        engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: f)
    }
    func playWasted() {
        guard enabled else { return }
        if let o = own { o.currentTime = 0; o.play(); return }
        if !engine.isRunning { do { try engine.start() } catch { NSLog("No sound: \(error)"); return } }
        player.stop(); player.scheduleBuffer(wasted); player.play()
    }

    /// Written from scratch: a short breath in, one soft low hit that drops in pitch, and a warm chord sinking a little as it fades.
    static func wastedSamples() -> [(Float, Float)] {
        let rate = 44100.0, length = 3.2, n = Int(rate * length), lead = 0.10
        var dry = [(Double, Double)](repeating: (0, 0), count: n), sub = 0.0, body = 0.0, air = 0.0, thud = 0.0, seed: UInt32 = 7, low = (0.0, 0.0), phase = [Double](repeating: 0, count: 6)
        let drone = [98.0, 146.8, 246.9]      // G, D and B: a plain major chord, so it sounds more like "oops" than doom
        let plate = [(196.0, 1.0), (293.7, 0.7), (392.0, 0.5), (587.3, 0.30), (784.0, 0.2)]      // a soft bell, in tune with the chord
        for i in 0..<n {
            let now = Double(i) / rate, t = now - lead
            seed = seed &* 1664525 &+ 1013904223; let white = Double(seed) / Double(UInt32.max) * 2 - 1
            air += (white - air) * 0.25; thud += (white - thud) * 0.035
            if t < 0 { let u = now / lead; dry[i] = (air * u * u * 0.30, air * u * u * 0.30); continue }
            sub += 2 * .pi * (49 + 50 * exp(-t * 6)) / rate; body += 2 * .pi * (98 + 110 * exp(-t * 16)) / rate
            let hit = sin(sub) * exp(-t * 3) * min(t / 0.008, 1) * 0.60 + sin(body) * exp(-t * 7) * 0.30 + thud * exp(-t * 11) * 1.2 + air * exp(-t * 45) * 0.15
            let sag = pow(2, -2.0 / 12 * min(t / 1.6, 1)), swell = (1 - exp(-t * 5)) * exp(-max(t - 0.4, 0) * 1.6); var l = 0.0, r = 0.0
            for (k, f) in drone.enumerated() { for side in 0..<2 {
                let j = k * 2 + side; phase[j] += f * sag * (side == 0 ? 0.9955 : 1.0045) / rate; phase[j] -= floor(phase[j]); let saw = phase[j] * 2 - 1; if side == 0 { l += saw } else { r += saw }
            } }
            let cut = 0.012 + 0.09 * exp(-t * 1.8); low.0 += (l - low.0) * cut; low.1 += (r - low.1) * cut
            let ring = plate.reduce(0.0) { $0 + sin(2 * .pi * $1.0 * sag * t) * $1.1 * exp(-t * (1.6 + $1.0 / 420)) } * 0.055
            dry[i] = (hit + ring + low.0 * swell * 0.42, hit + ring + low.1 * swell * 0.42)
        }
        // The space around it: four echoes a side, each feeding back and losing its brightness.
        var wet = [(Double, Double)](repeating: (0, 0), count: n)
        for side in 0..<2 { for ms in side == 0 ? [61.0, 83, 107, 139] : [67.0, 89, 113, 149] {
            let d = Int(ms / 1000 * rate); var line = [Double](repeating: 0, count: d), dull = 0.0
            for i in 0..<n { let o = line[i % d]; dull += (o - dull) * 0.22; line[i % d] = (side == 0 ? dry[i].0 : dry[i].1) + dull * 0.62; if side == 0 { wet[i].0 += dull * 0.25 } else { wet[i].1 += dull * 0.25 } }
        } }
        let out = (0..<n).map { i -> (Double, Double) in let end = min((length - Double(i) / rate) / 0.9, 1); return ((dry[i].0 + wet[i].0 * 0.45) * end, (dry[i].1 + wet[i].1 * 0.45) * end) }
        let peak = out.reduce(0.0) { max($0, abs($1.0), abs($1.1)) }
        return out.map { (Float($0.0 / peak * 0.5), Float($0.1 / peak * 0.5)) }
    }
}
