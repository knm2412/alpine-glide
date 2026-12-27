import Foundation
import simd

/// The light and weather of a trail. Every field blends, so trails can morph into each other live.
struct Mood {
    var name: String
    var sun: F3, sunCol: F3, zenith: F3, horizon: F3, fog: F3
    var night: Float = 0, exposure: Float = 1, cloud: Float = 0.3, aurora: Float = 0
    var fogDensity: Float = 0.0003, snowfall: Float = 0, lamp: Float = 0

    static let all: [Mood] = [
        Mood(name: "Golden Hour", sun: normalize(F3(-0.55, 0.23, -0.80)), sunCol: F3(5.0, 2.55, 1.05),
             zenith: F3(0.09, 0.19, 0.48), horizon: F3(0.66, 0.44, 0.38), fog: F3(0.50, 0.38, 0.40),
             exposure: 0.50, cloud: 0.45, fogDensity: 0.00011, snowfall: 0.05),
        Mood(name: "Bluebird", sun: normalize(F3(0.60, 0.72, -0.35)), sunCol: F3(3.6, 3.35, 2.95),
             zenith: F3(0.055, 0.17, 0.52), horizon: F3(0.38, 0.58, 0.88), fog: F3(0.42, 0.58, 0.82),
             exposure: 0.36, cloud: 0.12, fogDensity: 0.00006),
        Mood(name: "Aurora Night", sun: normalize(F3(0.45, 0.50, -0.60)), sunCol: F3(0.24, 0.32, 0.50),
             zenith: F3(0.004, 0.009, 0.030), horizon: F3(0.018, 0.040, 0.075), fog: F3(0.016, 0.034, 0.060),
             night: 1, exposure: 1.9, cloud: 0.0, aurora: 0.55, fogDensity: 0.0003, snowfall: 0.04, lamp: 0.55),
        Mood(name: "Storm", sun: normalize(F3(-0.35, 0.60, -0.50)), sunCol: F3(0.55, 0.60, 0.68),
             zenith: F3(0.26, 0.31, 0.38), horizon: F3(0.42, 0.47, 0.54), fog: F3(0.40, 0.45, 0.52),
             exposure: 1.05, cloud: 1.0, fogDensity: 0.011, snowfall: 1),
        Mood(name: "Alpenglow", sun: normalize(F3(0.62, 0.20, -0.70)), sunCol: F3(4.4, 1.55, 1.25),
             zenith: F3(0.10, 0.11, 0.38), horizon: F3(0.66, 0.30, 0.46), fog: F3(0.44, 0.26, 0.42),
             exposure: 0.58, cloud: 0.55, fogDensity: 0.00014, snowfall: 0.05),
        Mood(name: "Glacier Dawn", sun: normalize(F3(-0.60, 0.34, -0.55)), sunCol: F3(3.6, 2.75, 2.05),
             zenith: F3(0.10, 0.30, 0.56), horizon: F3(0.62, 0.66, 0.72), fog: F3(0.50, 0.58, 0.68),
             exposure: 0.48, cloud: 0.30, fogDensity: 0.00025, snowfall: 0.12),
        Mood(name: "Violet Dusk", sun: normalize(F3(-0.50, 0.24, -0.75)), sunCol: F3(2.6, 1.25, 2.2),
             zenith: F3(0.10, 0.05, 0.36), horizon: F3(0.50, 0.26, 0.62), fog: F3(0.32, 0.20, 0.46),
             night: 0.25, exposure: 0.74, cloud: 0.45, fogDensity: 0.00014),
        Mood(name: "Peach Morning", sun: normalize(F3(0.55, 0.36, -0.60)), sunCol: F3(4.2, 2.7, 1.75),
             zenith: F3(0.20, 0.34, 0.56), horizon: F3(0.88, 0.56, 0.42), fog: F3(0.66, 0.48, 0.42),
             exposure: 0.46, cloud: 0.55, fogDensity: 0.00014),
        Mood(name: "Teal Twilight", sun: normalize(F3(0.40, 0.30, -0.75)), sunCol: F3(1.5, 1.45, 1.15),
             zenith: F3(0.01, 0.13, 0.24), horizon: F3(0.14, 0.50, 0.50), fog: F3(0.10, 0.32, 0.36),
             night: 0.35, exposure: 0.90, cloud: 0.35, fogDensity: 0.00016),
    ]
    static func blend(_ a: Mood, _ b: Mood, _ t: Float) -> Mood {
        func m(_ k: KeyPath<Mood, F3>) -> F3 { a[keyPath: k] + (b[keyPath: k] - a[keyPath: k]) * t }
        func f(_ k: KeyPath<Mood, Float>) -> Float { mixf(a[keyPath: k], b[keyPath: k], t) }
        return Mood(name: t < 0.5 ? a.name : b.name, sun: normalize(m(\.sun)), sunCol: m(\.sunCol), zenith: m(\.zenith),
                    horizon: m(\.horizon), fog: m(\.fog), night: f(\.night), exposure: a.exposure * pow(b.exposure / a.exposure, t * t), cloud: f(\.cloud),
                    aurora: f(\.aurora), fogDensity: f(\.fogDensity), snowfall: f(\.snowfall), lamp: f(\.lamp))
    }
}
