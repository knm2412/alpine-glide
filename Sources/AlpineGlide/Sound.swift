import AVFoundation

/// Sounds made from scratch in code, so there are no audio files to license.
final class Sound {
    var enabled = true
    private let engine = AVAudioEngine(), player = AVAudioPlayerNode()
    private let wasted: AVAudioPCMBuffer
    private var ready = false

    init() {
        let f = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let s = Sound.wastedSamples(), b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = b.frameCapacity
        for i in s.indices { b.floatChannelData![0][i] = s[i].0; b.floatChannelData![1][i] = s[i].1 }
        wasted = b
        engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: f)
    }
    func playWasted() {
        guard enabled else { return }
        if !engine.isRunning { do { try engine.start() } catch { NSLog("No sound: \(error)"); return } }
        player.stop(); player.scheduleBuffer(wasted); player.play()
    }

    /// A heavy hit, then a dark chord that sags in pitch as it dies away.
    static func wastedSamples() -> [(Float, Float)] {
        let rate = 44100.0, n = Int(rate * 3.4); var out = [(Double, Double)](); out.reserveCapacity(n)
        var boom = 0.0, noise = 0.0, seed: UInt32 = 7, low = (0.0, 0.0), phase = [Double](repeating: 0, count: 8)
        let chord = [55.0, 82.4, 98.0, 130.8]      // A, E, G, C: minor and uneasy
        let bell = [(311.0, 1.0), (467.0, 0.6), (739.0, 0.45), (1130.0, 0.25)]
        for i in 0..<n {
            let t = Double(i) / rate
            boom += 2 * .pi * (30 + 95 * exp(-t * 7)) / rate
            seed = seed &* 1664525 &+ 1013904223
            noise += ((Double(seed) / Double(UInt32.max) * 2 - 1) - noise) * 0.09
            let hit = tanh(sin(boom) * 3) * exp(-t * 1.9) * 0.62 + noise * exp(-t * 10) * 1.6
            let sag = pow(2, -3.0 / 12 * min(t / 2.6, 1)), swell = (1 - exp(-t * 7)) * exp(-max(t - 0.5, 0) * 1.35)
            var l = 0.0, r = 0.0
            for (k, f) in chord.enumerated() {
                for side in 0..<2 {
                    let j = k * 2 + side; phase[j] += f * sag * (side == 0 ? 0.996 : 1.004) / rate; phase[j] -= floor(phase[j])
                    let saw = phase[j] * 2 - 1; if side == 0 { l += saw } else { r += saw }
                }
            }
            let cut = 0.018 + 0.10 * exp(-t * 2.4)
            low.0 += (l - low.0) * cut; low.1 += (r - low.1) * cut
            let ring = bell.reduce(0.0) { $0 + sin(2 * .pi * $1.0 * sag * t) * $1.1 * exp(-t * (2.2 + $1.0 / 500)) } * 0.05
            let end = min((3.4 - t) / 0.4, 1)
            out.append(((hit + ring + low.0 * swell * 0.34) * end, (hit + ring + low.1 * swell * 0.34) * end))
        }
        let peak = out.reduce(0.0) { max($0, abs($1.0), abs($1.1)) }
        return out.map { (Float($0.0 / peak * 0.85), Float($0.1 / peak * 0.85)) }
    }
}
