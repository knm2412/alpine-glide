import Foundation
import simd

// The rest of the designs, from pattern 23 up. Must match morePaint in Shaders.metal, line for line. `--paints` compares the two.
private func fract(_ v: Float) -> Float { v - v.rounded(.down) }
private func step(_ a: Float, _ v: Float) -> Float { v < a ? 0 : 1 }
private func smooth(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(max((v - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
private func clamp(_ v: Float, _ a: Float, _ b: Float) -> Float { min(max(v, a), b) }
/// A random number for a pair of whole numbers.
private func noise(_ a: Float, _ b: Float) -> Float {
    var h = UInt32(bitPattern: Int32(a)) &* 374761393 &+ UInt32(bitPattern: Int32(b)) &* 668265263
    h = (h ^ (h >> 13)) &* 1274126177; return Float((h ^ (h >> 16)) & 65535) / 65536
}
private func len(_ a: Float, _ b: Float) -> Float { (a * a + b * b).squareRoot() }
private func oval(_ x: Float, _ y: Float, _ a: Float, _ b: Float) -> Float { smooth(1.08, 0.95, len(x / a, y / b)) }
private func rgb(_ r: Float, _ g: Float, _ b: Float) -> F3 { F3(r, g, b) }
private func blend(_ a: F3, _ b: F3, _ t: Float) -> F3 { a + (b - a) * t }
private func hue(_ h: Float) -> F3 { let a = h * 6.28318, r = F3(cos(a), cos(a + 2.094), cos(a + 4.189)) * 0.5 + 0.5; return r * r }
/// Uneven cells: distance to the middle, distance to the edge, and a number for each cell.
private func cells(_ x: Float, _ y: Float) -> F3 {
    var a: Float = 9, b: Float = 9, id: Float = 0
    for m in -1...1 { for n in -1...1 {
        let i = floor(x) + Float(m), j = floor(y) + Float(n), h = noise(i, j), k = noise(j + 3, i + 7)
        let d = len(i + 0.5 + 0.8 * (h - 0.5) - x, j + 0.5 + 0.8 * (k - 0.5) - y)
        if d < a { b = a; a = d; id = h } else if d < b { b = d }
    } }
    return F3(a, b - a, id)
}
extension Skin {
    static func more(_ pattern: Int, _ x: Float, _ z: Float, _ color: F3) -> (g: Float, c: F3) {
        var g: Float = 0, c = color
        switch pattern {
        case 23:        // leopard
            let row: Float = floor(z / 0.030); let u: Float = x / 0.030 + fract(row * 0.5); let h: Float = noise(row, floor(u)); let k: Float = noise(floor(u) + 7.0, row + 3.0)
            let px: Float = fract(u) - 0.5 + (h - 0.5) * 0.24; let pz: Float = fract(z / 0.030) - 0.5 + (k - 0.5) * 0.24; let d: Float = len(px * 1.1, pz)
            let gap: Float = abs(fract(atan2(px, pz) / 6.28318 + h) - 0.5); g = 1.0 - smooth(0.11, 0.05, abs(d - 0.27)) * smooth(0.05, 0.11, gap)
            c = blend(c, c * rgb(0.55, 0.40, 0.30), smooth(0.27, 0.22, d))
        case 24:        // snakeskin
            let p: Float = abs(fract(x * 13.0 + 0.5) - 0.5) + abs(fract(z * 9.0) - 0.5); g = smooth(0.02, 0.06, abs(p - 0.5)); c = c * (p > 0.5 ? 0.40 : 1.0)
            c = blend(c, rgb(0.90, 0.86, 0.70), smooth(0.20, 0.15, p))
        case 25:        // giraffe
            let v: F3 = cells(x / 0.034, z / 0.034); g = 1.0; c = blend(rgb(0.90, 0.76, 0.46), c * (0.75 + 0.25 * v.z), smooth(0.08, 0.14, v.y))
        case 26:        // cracked ice
            let v: F3 = cells(x / 0.042, z / 0.042); g = 1.0; c = blend(rgb(0.92, 0.96, 1.0), c * (0.30 + 0.70 * v.z), smooth(0.02, 0.08, v.y))
        case 27:        // stained glass
            let v: F3 = cells(x / 0.030, z / 0.030); g = smooth(0.05, 0.11, v.y); c = blend(hue(v.z), c, 0.25)
        case 28:        // penguins
            let v: Float = (0.5 - fract(z * 8.0)) / 8.0; let ax: Float = abs(x); g = 1.0; c = blend(c, rgb(1.0, 0.42, 0.01), oval(ax - 0.009, v + 0.047, 0.0075, 0.0045))
            c = blend(c, rgb(0.012, 0.014, 0.02), max(oval(x, v + 0.008, 0.022, 0.038), oval(x, v - 0.027, 0.0155, 0.018)))
            c = blend(c, rgb(0.90, 0.90, 0.90), max(oval(x, v + 0.014, 0.0145, 0.028), oval(ax - 0.0062, v - 0.028, 0.0058, 0.0075)))
            c = blend(c, rgb(0.012, 0.014, 0.02), oval(ax - 0.0055, v - 0.029, 0.0022, 0.0028)); c = blend(c, rgb(1.0, 0.42, 0.01), smooth(1.1, 0.9, ax / 0.0055 + abs(v - 0.020) / 0.0050))
        case 29:        // paw prints
            let n: Float = floor(z * 10.0); let v: Float = (0.5 - fract(z * 10.0)) / 10.0; let ax: Float = abs(x + (fract(n * 0.5) > 0.2 ? 0.013 : -0.013))
            let toes: Float = max(oval(ax - 0.0052, v - 0.0135, 0.0042, 0.0062), oval(ax - 0.0142, v - 0.0050, 0.0038, 0.0056)); g = max(toes, oval(ax, v + 0.0085, 0.0125, 0.0105))
        case 30:        // shark teeth
            let t: Float = abs(fract(z * 17.0) - 0.5) * 2.0; let e: Float = abs(x); g = 1.0; let gum: F3 = c; c = blend(c * 0.10, rgb(0.90, 0.90, 0.88), smooth(0.0, 0.0016, e - 0.010 - 0.021 * t))
            c = blend(c, gum, smooth(0.0300, 0.0312, e))
        case 31:        // peacock
            let row: Float = floor(z / 0.046); let u: Float = fract(x / 0.044 + 0.5 + fract(row * 0.5)) - 0.5; let d: Float = len(u * 1.15, fract(z / 0.046) - 0.55)
            g = 0.35 + 0.65 * smooth(0.46, 0.42, d); c = blend(c, rgb(0.95, 0.58, 0.05), smooth(0.36, 0.33, d)); c = blend(c, rgb(0.02, 0.62, 0.62), smooth(0.27, 0.24, d))
            c = blend(c, rgb(0.02, 0.03, 0.40), smooth(0.15, 0.12, d))
        case 32:        // melon slice
            let e: Float = abs(x); let row: Float = floor(z / 0.032); let u: Float = (fract(x / 0.022 + fract(row * 0.5)) - 0.5) * 0.022; let w: Float = (fract(z / 0.032) - 0.5) * 0.032
            g = 1.0 - oval(u, w, 0.0027, 0.0052) * step(e, 0.021); c = blend(c, rgb(0.85, 0.92, 0.70), smooth(0.0240, 0.0255, e)); c = blend(c, rgb(0.02, 0.36, 0.06), smooth(0.0285, 0.0300, e))
        case 33:        // sprinkles
            let i: Float = floor(x / 0.017); let j: Float = floor(z / 0.017); let a: Float = noise(i, j) * 6.28318; let px: Float = (fract(x / 0.017) - 0.5) * 0.017
            let pz: Float = (fract(z / 0.017) - 0.5) * 0.017; let along: Float = max(abs(px * cos(a) + pz * sin(a)) - 0.0038, 0.0); let d: Float = len(along, pz * cos(a) - px * sin(a)); g = 1.0
            c = blend(c, hue(noise(j + 5.0, i + 9.0)), smooth(0.0023, 0.0015, d))
        case 34:        // pizza
            let row: Float = floor(z / 0.044); let u: Float = x / 0.044 + fract(row * 0.5) + 0.25; let px: Float = (fract(u) - 0.5) * 0.044 + (noise(row, floor(u)) - 0.5) * 0.010
            let pz: Float = (fract(z / 0.044) - 0.5) * 0.044 + (noise(floor(u) + 4.0, row) - 0.5) * 0.010; let i: Float = floor(x / 0.019); let j: Float = floor(z / 0.019)
            let bit: Float = step(0.55, noise(i + 2.0, j)) * oval((fract(x / 0.019) - 0.5) * 0.019, (fract(z / 0.019) - 0.5) * 0.019, 0.0065, 0.0032); g = 1.0
            c = c * (0.86 + 0.14 * sin(x * 190.0 + 2.0 * sin(z * 120.0))); c = blend(c, rgb(0.05, 0.30, 0.03), bit); c = blend(c, rgb(0.42, 0.03, 0.01), oval(px, pz, 0.0155, 0.0155))
            c = blend(c, rgb(0.78, 0.07, 0.02), oval(px, pz, 0.0132, 0.0132))
        case 35:        // snowflakes
            let q: Float = (fract(z * 14.0) - 0.5) / 14.0; let r: Float = len(x, q); let a: Float = abs(fract(atan2(x, q) * 0.95493 + 0.5) - 0.5) / 0.95493; let p: Float = r * cos(a)
            let t: Float = r * sin(a); let arm: Float = smooth(0.0024, 0.0014, t) * smooth(0.0290, 0.0278, p)
            let twig: Float = smooth(0.0022, 0.0012, abs(p - 0.0105 - t * 0.9)) * smooth(0.0090, 0.0080, t); let tip: Float = smooth(0.0020, 0.0010, abs(p - 0.0185 - t * 0.9)) * smooth(0.0066, 0.0056, t)
            g = 1.0; c = blend(c, rgb(0.93, 0.96, 1.0), max(arm, max(twig, tip)))
        case 36:        // pines
            let y: Float = fract(z * 9.0) / 9.0 - 0.010; let tier: Float = floor(y / 0.026); let k: Float = fract(y / 0.026); let wide: Float = 0.004 + k * (0.011 + 0.005 * tier)
            let tree: Float = smooth(0.0010, -0.0010, abs(x) - wide) * step(0.0, y) * step(y, 0.078); g = 1.0; c = blend(c, rgb(0.10, 0.05, 0.02), step(abs(x), 0.0035) * step(0.077, y) * step(y, 0.090))
            c = blend(c, rgb(0.01, 0.22, 0.08), tree); c = blend(c, rgb(0.92, 0.95, 1.0), tree * smooth(0.42, 0.34, k + 0.10 * sin(x * 700.0)))
        case 37:        // mountain peaks
            let y: Float = fract(z * 6.5); let ridge: Float = y - 0.12 - abs(x) * 15.0; let rock: Float = smooth(0.0, 0.02, ridge); let jag: Float = 0.24 * abs(fract(x * 75.0 + 0.5) - 0.5); g = 1.0
            let stone: F3 = c * (x > 0.0 ? 0.45 : 1.0); c = blend(c * 0.12, stone, rock)
            c = blend(c, rgb(0.92, 0.95, 1.0) * (x > 0.0 ? 0.62 : 1.0), rock * smooth(0.02, 0.0, y - 0.32 - jag - abs(x) * 5.0))
        case 38:        // waves
            let v: Float = z * 13.0 + 0.32 * sin(x * 88.0); let f: Float = fract(v); let foam: Float = smooth(0.16, 0.12, f) + 0.6 * smooth(0.03, 0.01, abs(f - 0.26)); g = 1.0
            c = blend(c * (0.22 + 0.78 * f), rgb(0.90, 0.96, 1.0), min(foam, 1.0))
        case 39:        // northern lights
            let a: Float = sin(z * 7.0 + 1.6 * sin(x * 42.0 + z * 9.0)); let b: Float = 0.5 + 0.5 * sin(z * 5.0 + x * 38.0 + 2.0); g = 0.08 + 0.92 * (0.5 + 0.5 * a) * (0.5 + 0.5 * a)
            c = blend(c, rgb(c.y, c.x, c.z) * 0.4 + rgb(0.35, 0.02, 0.60) * 0.8, b)
        case 40:        // ringed planets
            let n: Float = floor(z * 6.5); let v: Float = (0.5 - fract(z * 6.5)) / 6.5; let px: Float = x + (fract(n * 0.5) > 0.2 ? 0.005 : -0.005); let ru: Float = px * 0.94 + v * 0.34
            let rv: Float = v * 0.94 - px * 0.34; let ring: Float = len(ru / 0.032, rv / 0.010); let ball: Float = oval(px, v, 0.0185, 0.0185)
            let band: Float = smooth(1.04, 0.98, ring) * smooth(0.66, 0.72, ring) * (1.0 - ball * step(0.0, rv)); let i: Float = floor(x * 95.0); let j: Float = floor(z * 95.0)
            let star: Float = step(0.90, noise(i, j)) * smooth(0.0040, 0.0016, len(x - (i + 0.5) / 95.0, z - (j + 0.5) / 95.0)); g = max(max(ball, band), star)
            c = blend(c * (0.72 + 0.28 * sin(rv * 420.0)), rgb(0.95, 0.80, 0.50), band); c = blend(c, rgb(0.95, 0.95, 0.95), star * (1.0 - max(ball, band)))
        case 41:        // maze
            let i: Float = floor(x / 0.022); let j: Float = floor(z / 0.022); let px: Float = (fract(x / 0.022) - 0.5) * (noise(i, j) > 0.5 ? 1.0 : -1.0); let pz: Float = fract(z / 0.022) - 0.5
            let d: Float = min(abs(len(px - 0.5, pz - 0.5) - 0.5), abs(len(px + 0.5, pz + 0.5) - 0.5)); g = smooth(0.19, 0.13, d)
        case 42:        // digital camo
            let i: Float = floor(x / 0.0105); let j: Float = floor(z / 0.0105); let w: Float = sin(i * 0.9 + 2.0 * sin(j * 0.5)) + sin(j * 0.7 + 1.5 * sin(i * 1.1)) + (noise(i, j) - 0.5) * 1.5
            g = w < -0.5 ? 0.12 : (w < 0.5 ? 0.45 : 1.0)
        case 43:        // honeycomb
            let sx: Float = x / 0.021; let sz: Float = z / 0.021; let ax: Float = fract(sx) - 0.5; let az: Float = (fract(sz / 1.73205) - 0.5) * 1.73205; let bx: Float = fract(sx + 0.5) - 0.5
            let bz: Float = (fract(sz / 1.73205 + 0.5) - 0.5) * 1.73205; let near: Float = step(len(ax, az), len(bx, bz)); let hx: Float = bx + (ax - bx) * near; let hz: Float = bz + (az - bz) * near
            let d: Float = max(abs(hx) * 0.5 + abs(hz) * 0.86603, abs(hx)); let h: Float = noise(floor((sx - hx) * 2.0 + 0.5), floor((sz - hz) * 1.1547 + 0.5))
            g = smooth(0.46, 0.41, d) * (0.45 + 0.55 * h)
        case 44:        // argyle
            let q: Float = abs(fract(z * 10.0) - 0.5) / 10.0; let d: Float = abs(x) / 0.030 + q / 0.050; let s: Float = abs(x) / 0.030 + (0.050 - q) / 0.050; g = 1.0
            c = blend(c * 0.22, c, smooth(1.02, 0.98, d)); c = blend(c, rgb(0.90, 0.90, 0.90), smooth(0.05, 0.03, abs(s - 1.0)))
        case 45:        // spider web
            let q: Float = (fract(z * 8.0) - 0.5) / 8.0; let r: Float = len(x, q); let a: Float = abs(fract(atan2(x, q) * 1.27324 + 0.5) - 0.5) / 1.27324; let rr: Float = r * (0.80 + 0.5 * a)
            g = max(smooth(0.0016, 0.0008, r * sin(a)), smooth(0.0014, 0.0007, abs(fract(rr * 95.0) - 0.5) / 95.0))
        case 46:        // skulls
            let v: Float = (0.5 - fract(z * 11.0)) / 11.0; let ax: Float = abs(x); let jaw: Float = smooth(0.0010, -0.0010, ax - 0.0125) * smooth(-0.0280, -0.0265, v) * step(v, 0.0)
            let eyes: Float = max(oval(ax - 0.0090, v - 0.0050, 0.0064, 0.0070), oval(x, v + 0.0085, 0.0026, 0.0042)); let teeth: Float = step(v, -0.0165) * smooth(0.18, 0.10, abs(fract(x * 160.0) - 0.5))
            g = max(oval(x, v - 0.008, 0.0225, 0.0205), jaw) * (1.0 - max(eyes, teeth))
        case 47:        // smileys
            let v: Float = (0.5 - fract(z * 15.0)) / 15.0; let mouth: Float = smooth(0.0022, 0.0013, abs(len(x, v - 0.001) - 0.0145)) * step(v, -0.0035)
            g = oval(x, v, 0.0250, 0.0250) * (1.0 - max(mouth, oval(abs(x) - 0.0082, v - 0.0070, 0.0030, 0.0054)))
        case 48:        // paint splatter
            let row: Float = floor(z / 0.036); let u: Float = x / 0.036 + fract(row * 0.5); let h: Float = noise(row, floor(u)); let px: Float = fract(u) - 0.5; let pz: Float = fract(z / 0.036) - 0.5
            let a: Float = atan2(px, pz); let r: Float = 0.30 + 0.09 * sin(a * 5.0 + h * 20.0) + 0.06 * sin(a * 8.0 + h * 40.0); g = 1.0
            c = blend(c, hue(noise(floor(u) + 3.0, row + 8.0)), smooth(0.03, -0.03, len(px, pz) - r))
        case 49:        // marble
            let w: Float = sin(z * 14.0 + x * 30.0 + 2.2 * sin(z * 6.0 + x * 22.0 + 1.5 * sin(x * 55.0 + z * 17.0))); g = 1.0
            c = blend(c * (0.82 + 0.18 * w), rgb(0.95, 0.56, 0.10), smooth(0.15, 0.03, abs(w)))
        case 50:        // equalizer
            let j: Float = floor(z / 0.015); let e: Float = abs(x) / 0.042
            let lit: Float = step(e, 0.25 + 0.75 * noise(j, 3.0)) * step(abs(fract(e * 7.0) - 0.5), 0.36) * step(abs(fract(z / 0.015) - 0.5), 0.36); g = 0.05 + 0.95 * lit
            c = blend(c, rgb(1.0, 0.75, 0.02), smooth(0.35, 0.50, e)); c = blend(c, rgb(1.0, 0.04, 0.02), smooth(0.62, 0.76, e))
        case 51:        // spirals
            let n: Float = floor(z * 8.0); let q: Float = (fract(z * 8.0) - 0.5) / 8.0 * (fract(n * 0.5) > 0.2 ? -1.0 : 1.0); let s: Float = abs(fract(len(x, q) * 42.0 - atan2(x, q) / 6.28318) - 0.5)
            g = 1.0; c = blend(rgb(0.90, 0.90, 0.90), c, smooth(0.22, 0.28, s))
        case 52:        // flowers
            let n: Float = floor(z * 14.0); let q: Float = (fract(z * 14.0) - 0.5) / 14.0; let px: Float = x + (fract(n * 0.5) > 0.2 ? 0.009 : -0.009); let r: Float = len(px, q)
            let k: Float = 0.5 + 0.5 * cos(atan2(px, q) * 5.0 + n); g = smooth(0.0010, -0.0010, r - 0.0125 - 0.0125 * sqrt(k))
            c = blend(c * (0.45 + 22.0 * r), rgb(1.0, 0.62, 0.02), smooth(0.0068, 0.0056, r))
        case 53:        // cherries
            let v: Float = (0.5 - fract(z * 11.0)) / 11.0; let ax: Float = abs(x); let stem: Float = smooth(0.0019, 0.0010, abs(ax - 0.012 * (0.030 - v) / 0.036)) * step(-0.006, v) * step(v, 0.030)
            g = 1.0; c = blend(c, rgb(0.05, 0.36, 0.04), max(stem, oval(x - 0.010, v - 0.030, 0.0105, 0.0048))); c = blend(c, rgb(0.80, 0.01, 0.04), oval(ax - 0.0125, v + 0.0160, 0.0110, 0.0110))
            c = blend(c, rgb(1.0, 0.75, 0.75), oval(ax - 0.0155, v + 0.0120, 0.0022, 0.0030))
        case 54:        // meteors
            let i: Float = floor(x / 0.019 + 0.5); let px: Float = x - i * 0.019; let y: Float = fract(z * 5.0 + noise(i, 1.0)) - 0.12; let t: Float = clamp(y / 0.75, 0.0, 1.0)
            let tail: Float = smooth(0.0010, -0.0010, abs(px) - 0.0042 * (1.0 - t)) * (1.0 - t) * step(0.0, y); let head: Float = oval(px, y / 5.0, 0.0058, 0.0070); g = max(tail, head)
            c = blend(c, rgb(1.0, 0.95, 0.85), max(head, tail * smooth(0.30, 0.0, t)))
        case 55:        // tie-dye
            let q: Float = (fract(z * 3.2) - 0.5) / 3.2; let a: Float = atan2(x * 1.6, q); let t: Float = len(x * 1.6, q) * 9.0 + 0.10 * sin(a * 8.0) + 0.05 * sin(a * 14.0); g = 1.0
            c = blend(hue(t), c, 0.25); c = blend(c, rgb(0.95, 0.93, 0.90), 0.55 * smooth(0.12, 0.02, abs(fract(t * 2.0) - 0.5)))
        case 56:        // party lights
            let zc: Float = (floor(z / 0.038) + 0.5) * 0.038; let px: Float = x - 0.017 * sin(zc * 40.0); let bulb: Float = oval(px, z - zc, 0.0085, 0.0115)
            let glow: Float = exp(-len(px, z - zc) * 90.0) * 0.55; let wire: Float = smooth(0.0018, 0.0010, abs(x - 0.017 * sin(z * 40.0))); g = max(bulb, max(glow, wire * 0.6))
            c = blend(c, blend(hue(zc * 6.0), c, 0.15), max(bulb, 1.0 - wire))
        case 57:        // ladybird
            let row: Float = floor(z / 0.040); let u: Float = (fract(x / 0.034 + fract(row * 0.5) + 0.25) - 0.5) * 0.034; let w: Float = (fract(z / 0.040) - 0.5) * 0.040
            g = 1.0 - max(oval(u, w, 0.0088, 0.0098), smooth(0.0018, 0.0010, abs(x)))
        case 58:        // carbon fibre
            let i: Float = floor(x / 0.008); let j: Float = floor(z / 0.008); let over: Float = step(fract((i + j) * 0.25), 0.4)
            let s: Float = abs((over > 0.5 ? fract(x / 0.008) : fract(z / 0.008)) - 0.5); g = over * 0.20 + 0.10 - 0.12 * s; g = max(g, step(abs(x), 0.0045))
        case 93:        // carbon fibre with a rainbow running through the weave
            let i: Float = floor(x / 0.008); let j: Float = floor(z / 0.008); let over: Float = step(fract((i + j) * 0.25), 0.4)
            let s: Float = abs((over > 0.5 ? fract(x / 0.008) : fract(z / 0.008)) - 0.5); g = over * 0.62 + 0.10 - 0.16 * s; g = max(g, step(abs(x), 0.0045)); c = hue(z * 1.5 + x * 2.0)
        case 59:        // two-tone
            g = 1.0; c = blend(c, rgb(c.z, c.x, c.y), smooth(-0.70, 0.55, z))
        case 60:        // butterflies
            let v: Float = (0.5 - fract(z * 12.0)) / 12.0; let ax: Float = abs(x); let wings: Float = max(oval(ax - 0.0135, v - 0.0080, 0.0130, 0.0115), oval(ax - 0.0100, v + 0.0100, 0.0090, 0.0095))
            let body: Float = oval(x, v, 0.0026, 0.0170); g = max(wings, body); c = blend(c, c * 0.35, max(oval(ax - 0.0150, v - 0.0090, 0.0068, 0.0060), oval(ax - 0.0105, v + 0.0105, 0.0045, 0.0048)))
            c = blend(c, rgb(0.95, 0.95, 0.92), max(oval(ax - 0.0155, v - 0.0095, 0.0034, 0.0030), body))
        case 61:        // fish
            let v: Float = (0.5 - fract(z * 10.0)) / 10.0; let ax: Float = abs(x); let body: Float = oval(x, v - 0.0080, 0.0165, 0.0250)
            let tail: Float = smooth(0.0010, -0.0010, ax + (v + 0.0100) * 0.62) * step(-0.0370, v); g = 1.0; c = blend(c, rgb(1.0, 0.36, 0.01), max(body, tail))
            c = blend(c, rgb(0.95, 0.95, 0.95), body * smooth(0.0040, 0.0028, abs(v - 0.0060))); c = blend(c, rgb(0.95, 0.95, 0.95), tail * smooth(0.0034, 0.0022, abs(v + 0.0220)))
            c = blend(c, rgb(0.01, 0.01, 0.02), oval(ax - 0.0085, v - 0.0185, 0.0026, 0.0030))
        case 62:        // rubber ducks
            let v: Float = (0.5 - fract(z * 12.0)) / 12.0; g = 1.0; c = blend(c, rgb(1.0, 0.36, 0.01), oval(x - 0.0190, v - 0.0095, 0.0068, 0.0036))
            c = blend(c, rgb(1.0, 0.74, 0.02), max(oval(x + 0.0030, v + 0.0110, 0.0210, 0.0130), oval(x - 0.0070, v - 0.0110, 0.0115, 0.0115)))
            c = blend(c, rgb(0.95, 0.55, 0.01), oval(x + 0.0060, v + 0.0100, 0.0095, 0.0050)); c = blend(c, rgb(0.01, 0.01, 0.02), oval(x - 0.0100, v - 0.0140, 0.0022, 0.0026))
        case 63:        // cats
            let v: Float = (0.5 - fract(z * 12.5)) / 12.5; let ax: Float = abs(x); let ears: Float = smooth(0.0010, -0.0010, abs(ax - 0.0125) - (0.0255 - v) * 0.42) * step(0.0020, v)
            let eyes: Float = oval(ax - 0.0082, v + 0.0005, 0.0038, 0.0052); let hair: Float = step(0.0110, ax) * smooth(0.0014, 0.0007, abs(abs(v + 0.0085) - 0.0024))
            g = max(oval(x, v + 0.0040, 0.0215, 0.0175), ears) * (1.0 - max(eyes, hair)); c = blend(c, rgb(1.0, 0.20, 0.32), oval(x, v + 0.0085, 0.0030, 0.0022))
        case 64:        // bats
            let v: Float = (0.5 - fract(z * 14.0)) / 14.0; let ax: Float = abs(x); let top: Float = smooth(0.0010, -0.0010, v - 0.0125 + ax * 0.10)
            let low: Float = smooth(0.0010, -0.0010, ax * 0.22 - 0.0090 + 0.0060 * abs(sin(ax * 210.0)) - v)
            let ears: Float = smooth(0.0008, -0.0008, abs(ax - 0.0038) - (0.0190 - v) * 0.35) * step(0.0050, v); g = 1.0
            c = blend(c, rgb(0.012, 0.010, 0.020), max(max(top * low * step(ax, 0.0315), ears), oval(x, v, 0.0068, 0.0125)))
            c = blend(c, rgb(1.0, 0.85, 0.10), oval(ax - 0.0027, v - 0.0060, 0.0014, 0.0016))
        case 65:        // bones
            let v: Float = (0.5 - fract(z * 10.0)) / 10.0; let ax: Float = abs(x); let shaft: Float = smooth(0.0008, -0.0008, ax - 0.0055) * step(abs(v), 0.0260)
            g = max(shaft, oval(ax - 0.0068, abs(v) - 0.0280, 0.0082, 0.0086))
        case 66:        // leaves
            let v: Float = (0.5 - fract(z * 12.0)) / 12.0; let ax: Float = abs(x); let t: Float = clamp((v + 0.0370) / 0.0720, 0.0, 1.0)
            let vein: Float = max(smooth(0.0014, 0.0006, ax), smooth(0.16, 0.08, abs(fract((v - ax * 0.9) * 105.0) - 0.5)))
            g = smooth(0.0010, -0.0010, ax - 0.0230 * sin(3.14159 * t) * (1.15 - 0.45 * t)) * step(0.001, t) * step(t, 0.999); c = c * (1.0 - 0.62 * vein)
        case 67:        // sunrays
            let q: Float = (fract(z * 4.0) - 0.5) / 4.0; let r: Float = len(x, q); let s: Float = abs(fract(atan2(x, q) * 2.54648) - 0.5); g = 1.0
            c = blend(c, rgb(1.0, 0.90, 0.66), smooth(0.22, 0.28, s)); c = blend(c, rgb(1.0, 0.80, 0.10), smooth(0.0215, 0.0200, r))
        case 68:        // raindrops
            let n: Float = floor(z * 16.0); let v: Float = (0.5 - fract(z * 16.0)) / 16.0; let px: Float = abs(x + (fract(n * 0.5) > 0.2 ? 0.0120 : -0.0120))
            let tip: Float = smooth(0.0010, -0.0010, px - (0.0250 - v) * 0.31) * step(-0.0040, v); g = max(oval(px, v + 0.0075, 0.0105, 0.0105), tip)
            c = blend(c, rgb(0.95, 0.98, 1.0), oval(px - 0.0045, v + 0.0085, 0.0018, 0.0042))
        case 69:        // moon and stars
            let v: Float = (0.5 - fract(z * 11.0)) / 11.0; let moon: Float = oval(x, v, 0.0240, 0.0240) * (1.0 - oval(x - 0.0105, v - 0.0050, 0.0200, 0.0200))
            let s: Float = sqrt(abs(x - 0.0130)) + sqrt(abs(v - 0.0050)); let k: Float = sqrt(abs(x + 0.0190)) + sqrt(abs(abs(v) - 0.0340))
            g = max(moon, max(smooth(0.114, 0.104, s), smooth(0.078, 0.070, k)))
        case 70:        // toadstools
            let v: Float = (0.5 - fract(z * 13.0)) / 13.0; let ax: Float = abs(x); let cap: Float = oval(x, v + 0.0010, 0.0245, 0.0250) * step(-0.0010, v)
            let stem: Float = smooth(0.0008, -0.0008, ax - 0.0095 + v * 0.10) * step(-0.0240, v) * step(v, 0.0); g = max(cap, stem)
            c = blend(c, rgb(0.92, 0.88, 0.76), max(stem, cap * max(oval(x, v - 0.0140, 0.0056, 0.0048), oval(ax - 0.0145, v - 0.0065, 0.0044, 0.0040))))
        case 71:        // doughnuts
            let v: Float = (0.5 - fract(z * 13.0)) / 13.0; let r: Float = len(x, v); let wavy: Float = 0.0012 * sin(atan2(x, v) * 7.0); let i: Float = floor(x / 0.0068); let j: Float = floor(z / 0.0068)
            let icing: Float = smooth(0.0008, -0.0008, abs(r - 0.0165) - 0.0072 - wavy)
            let bit: Float = oval((fract(x / 0.0068) - 0.5) * 0.0068, (fract(z / 0.0068) - 0.5) * 0.0068, 0.0013, 0.0026) * step(0.35, noise(i, j)); g = smooth(0.0010, -0.0010, abs(r - 0.0165) - 0.0102)
            c = blend(rgb(0.82, 0.48, 0.17), c, icing); c = blend(c, hue(noise(j + 2.0, i + 6.0)), bit * icing)
        case 72:        // ice cream
            let v: Float = (0.5 - fract(z * 9.5)) / 9.5; let ax: Float = abs(x); let cone: Float = smooth(0.0008, -0.0008, ax - (v + 0.0440) * 0.40) * step(v, 0.0020)
            let grid: Float = max(smooth(0.16, 0.08, abs(fract((x + v) * 130.0) - 0.5)), smooth(0.16, 0.08, abs(fract((x - v) * 130.0) - 0.5)))
            let drip: Float = smooth(0.0010, -0.0010, ax - 0.0200) * step(-0.0035 - 0.0030 * sin(x * 420.0), v) * step(v, 0.0120); let scoop: Float = max(oval(x, v - 0.0130, 0.0210, 0.0190), drip)
            let top: Float = oval(x, v - 0.0350, 0.0064, 0.0064); g = max(cone, max(scoop, top)); c = blend(c, rgb(0.86, 0.52, 0.18) * (1.0 - 0.45 * grid), cone * (1.0 - scoop))
            c = blend(c, rgb(0.85, 0.01, 0.05), top)
        case 73:        // strawberries
            let v: Float = (0.5 - fract(z * 12.5)) / 12.5; let ax: Float = abs(x); let t: Float = clamp((0.0100 - v) / 0.0400, 0.0, 1.0); let u: Float = clamp((v - 0.0100) / 0.0110, 0.0, 1.0)
            let berry: Float = smooth(0.0010, -0.0010, ax - 0.0225 * (1.0 - t * t) * sqrt(1.0 - u * u)) * step(-0.0295, v) * step(v, 0.0205); let row: Float = floor(v / 0.0085)
            let seed: Float = oval((fract(x / 0.0095 + fract(row * 0.5)) - 0.5) * 0.0095, (fract(v / 0.0085) - 0.5) * 0.0085, 0.0013, 0.0021)
            let leaf: Float = max(oval(ax - 0.0085, v - 0.0190, 0.0105, 0.0042), oval(x, v - 0.0240, 0.0026, 0.0070)); g = max(berry, leaf); c = blend(c, rgb(1.0, 0.78, 0.25), seed)
            c = blend(c, rgb(0.05, 0.42, 0.05), leaf)
        case 74:        // bricks
            let row: Float = floor(z / 0.0200); let u: Float = x / 0.0420 + fract(row * 0.5); let ex: Float = (0.5 - abs(fract(u) - 0.5)) * 0.0420
            let ez: Float = (0.5 - abs(fract(z / 0.0200) - 0.5)) * 0.0200; g = 1.0; c = blend(rgb(0.55, 0.52, 0.48), c * (0.62 + 0.38 * noise(floor(u), row)), smooth(0.0010, 0.0020, min(ex, ez)))
        case 75:        // houndstooth
            let p: Float = fract(x / 0.0240); let q: Float = fract(z / 0.0240); let a: Float = step(0.5, p); let b: Float = step(0.5, q); let d: Float = step(0.5, fract((p + q) * 2.0))
            g = abs(a - b) < 0.5 ? a : d
        case 76:        // bubbles
            let row: Float = floor(z / 0.0380); let u: Float = x / 0.0380 + fract(row * 0.5) + 0.25; let h: Float = noise(row, floor(u)); let px: Float = (fract(u) - 0.5) * 0.0380
            let pz: Float = (fract(z / 0.0380) - 0.5) * 0.0380; let r: Float = 0.0085 + 0.0085 * h; let d: Float = len(px, pz); let shine: Float = oval(px - r * 0.40, pz + r * 0.40, r * 0.26, r * 0.20)
            g = max(max(smooth(0.0022, 0.0012, abs(d - r)), 0.30 * smooth(r, r - 0.001, d)), shine); c = blend(c, rgb(0.95, 0.98, 1.0), shine)
        case 77:        // music notes
            let n: Float = floor(z * 13.0); let v: Float = (0.5 - fract(z * 13.0)) / 13.0; let px: Float = x + (fract(n * 0.5) > 0.2 ? 0.0080 : -0.0060); let ox: Float = px + 0.0065
            let oy: Float = v + 0.0170; let head: Float = oval(ox * 0.92 + oy * 0.38, oy * 0.92 - ox * 0.38, 0.0100, 0.0070)
            let stem: Float = smooth(0.0024, 0.0015, abs(px - 0.0010)) * step(-0.0170, v) * step(v, 0.0270)
            let flag: Float = smooth(0.0048, 0.0036, abs(v - 0.0230 + (px - 0.0010) * 0.85)) * step(0.0010, px) * step(px, 0.0150); g = 1.0 - max(head, max(stem, flag))
        case 78:        // ghosts
            let v: Float = (0.5 - fract(z * 13.0)) / 13.0; let ax: Float = abs(x); let dome: Float = oval(x, v - 0.0050, 0.0195, 0.0215) * step(0.0050, v)
            let sheet: Float = smooth(0.0008, -0.0008, ax - 0.0190) * step(-0.0260 + 0.0058 * abs(sin(x * 248.0)), v) * step(v, 0.0052)
            let face: Float = max(oval(ax - 0.0072, v - 0.0070, 0.0036, 0.0056), oval(x, v + 0.0045, 0.0034, 0.0044)); g = max(dome, sheet) * (1.0 - face)
        case 79:        // rockets
            let v: Float = (0.5 - fract(z * 8.5)) / 8.5; let ax: Float = abs(x); let t: Float = clamp((v + 0.0060) / 0.0480, -1.0, 1.0)
            let hull: Float = smooth(0.0010, -0.0010, ax - 0.0135 * (1.0 - t * t)) * step(-0.0260, v)
            let fins: Float = smooth(0.0010, -0.0010, ax - 0.0100 + (v + 0.0060) * 0.55) * step(-0.0300, v) * step(v, -0.0060)
            let fire: Float = smooth(0.0010, -0.0010, ax - (v + 0.0540) * 0.36) * step(v, -0.0260) * step(-0.0510, v); g = 1.0
            c = blend(c, blend(rgb(1.0, 0.80, 0.08), rgb(1.0, 0.18, 0.01), smooth(-0.0280, -0.0480, v)), fire); c = blend(c, rgb(0.85, 0.03, 0.03), fins); c = blend(c, rgb(0.92, 0.92, 0.94), hull)
            c = blend(c, rgb(0.85, 0.03, 0.03), hull * step(0.0220, v)); c = blend(c, rgb(0.03, 0.30, 0.75), oval(x, v - 0.0080, 0.0062, 0.0062))
        case 80:        // flying saucers
            let v: Float = (0.5 - fract(z * 11.0)) / 11.0; let ax: Float = abs(x); let dish: Float = oval(x, v - 0.0060, 0.0285, 0.0082)
            let dome: Float = oval(x, v - 0.0120, 0.0135, 0.0140) * step(0.0100, v); let beam: Float = smooth(0.0010, -0.0010, ax - 0.0060 + (v - 0.0020) * 0.45) * step(v, 0.0020) * step(-0.0400, v)
            let lamp: Float = max(oval(x, v - 0.0050, 0.0026, 0.0026), max(oval(ax - 0.0100, v - 0.0055, 0.0026, 0.0026), oval(ax - 0.0195, v - 0.0065, 0.0022, 0.0022)))
            g = max(max(dish, dome), 0.45 * beam); c = blend(blend(c, rgb(0.45, 1.0, 0.35), beam * (1.0 - dish)), rgb(0.35, 0.85, 1.0), dome * (1.0 - dish)); c = blend(c, rgb(1.0, 0.90, 0.20), lamp)
        case 81:        // space bugs
            let v: Float = (0.5 - fract(z * 14.0)) / 14.0; let j: Float = floor((0.0232 - v) / 0.0058); let k: Float = floor(abs(x) / 0.0058 + 0.5)
            let a: Float = j < 1.0 ? 8.0 : (j < 2.0 ? 4.0 : (j < 3.0 ? 15.0 : 27.0)); let b: Float = j < 5.0 ? 63.0 : (j < 6.0 ? 47.0 : (j < 7.0 ? 40.0 : 6.0)); let m: Float = j < 4.0 ? a : b
            let lo: Float = k < 1.0 ? 1.0 : (k < 2.0 ? 2.0 : 4.0); let hi: Float = k < 4.0 ? 8.0 : (k < 5.0 ? 16.0 : 32.0); let bit: Float = floor(m / (k < 3.0 ? lo : hi))
            g = step(0.25, fract(bit * 0.5)) * step(0.0, j) * step(j, 7.5) * step(k, 5.5)
        case 82:        // dice
            let v: Float = (0.5 - fract(z * 15.0)) / 15.0; let ax: Float = abs(x); let av: Float = abs(v); let d: Float = len(max(ax - 0.0175, 0.0), max(av - 0.0175, 0.0))
            let pips: Float = max(oval(ax - 0.0120, av - 0.0120, 0.0044, 0.0044), oval(x, v, 0.0044, 0.0044)); g = smooth(0.0060, 0.0045, d) * (1.0 - pips)
        case 83:        // pumpkins
            let v: Float = (0.5 - fract(z * 13.0)) / 13.0; let ax: Float = abs(x); let body: Float = max(oval(ax - 0.0105, v + 0.0030, 0.0140, 0.0185), oval(x, v + 0.0030, 0.0110, 0.0195))
            let eyes: Float = smooth(0.0008, -0.0008, abs(ax - 0.0085) - (0.0085 - v) * 0.62) * step(0.0005, v)
            let grin: Float = smooth(0.0006, -0.0006, abs(v + 0.0095 - ax * 0.28) - 0.0036) * step(ax, 0.0155) * (1.0 - step(abs(ax - 0.0060), 0.0018) * step(-0.0085, v))
            let stalk: Float = smooth(0.0008, -0.0008, abs(x - (v - 0.0150) * 0.3) - 0.0032) * step(0.0140, v) * step(v, 0.0260); g = max(body * (1.0 - max(eyes, grin)), stalk)
            c = c * (0.72 + 0.28 * smooth(0.0002, 0.0022, abs(ax - 0.0085))); c = blend(c, rgb(0.08, 0.38, 0.05), stalk)
        case 84:        // footballs
            let v: Float = (0.5 - fract(z * 14.0)) / 14.0; let r: Float = len(x, v); let a: Float = abs(fract(atan2(x, v) * 0.79577 + 0.5) - 0.5) / 0.79577; let b: Float = 0.62832 - a
            let ball: Float = oval(x, v, 0.0255, 0.0255); let mid: Float = smooth(0.0088, 0.0076, r * cos(b)); let rim: Float = smooth(0.0190, 0.0202, r * cos(a))
            let seam: Float = smooth(0.0014, 0.0007, r * sin(a)) * step(0.0080, r); g = 1.0; c = blend(c, rgb(0.93, 0.93, 0.93), ball)
            c = blend(c, rgb(0.015, 0.015, 0.02), ball * max(mid, max(rim, seam)))
        case 85:        // basketballs
            let v: Float = (0.5 - fract(z * 14.0)) / 14.0; let ax: Float = abs(x); let line: Float = min(min(ax, abs(v)), abs(len(ax - 0.0310, v) - 0.0190))
            g = oval(x, v, 0.0255, 0.0255) * smooth(0.0007, 0.0016, line)
        case 86:        // wood
            let w: Float = x * 170.0 + 3.0 * sin(z * 6.0) + 1.6 * sin(z * 17.0 + x * 30.0); let f: Float = 0.5 + 0.5 * sin(w + 1.2 * sin(w * 0.37)); g = 1.0; c = c * (0.42 + 0.58 * f)
        case 87:        // circuit board
            let i: Float = floor(x / 0.0200); let j: Float = floor(z / 0.0200); let px: Float = (fract(x / 0.0200) - 0.5) * (noise(i, j) > 0.5 ? 1.0 : -1.0); let pz: Float = fract(z / 0.0200) - 0.5
            let d: Float = abs(abs(px + pz) - 0.5) * 0.7071; let nx: Float = 0.5 - abs(px); let nz: Float = 0.5 - abs(pz); let node: Float = min(len(nx, pz), len(px, nz))
            g = max(smooth(0.10, 0.06, d) * step(0.13, node), smooth(0.05, 0.02, abs(node - 0.15))); g = max(g, 0.10)
        case 88:        // low poly
            let i: Float = floor(x / 0.0340 + 0.5); let j: Float = floor(z / 0.0340); let p: Float = fract(x / 0.0340 + 0.5); let q: Float = fract(z / 0.0340)
            let flip: Float = fract((i + j) * 0.5) > 0.2 ? 1.0 : 0.0; let s: Float = step(1.0, (flip > 0.5 ? 1.0 - p : p) + q); g = 0.16 + 0.84 * noise(i * 2.0 + s, j)
        case 89:        // diagonal stripes
            g = 1.0; c = blend(rgb(0.92, 0.92, 0.92), c, smooth(0.23, 0.27, abs(fract((z + x) * 13.0) - 0.5)))
        case 90:        // bands
            let n: Float = floor(z * 24.0); let k: Float = n - 3.0 * floor(n / 3.0); g = 1.0; c = k < 1.0 ? c : (k < 2.0 ? c * 0.40 : blend(c, rgb(0.95, 0.95, 0.95), 0.72))
        case 91:        // cubes
            let sx: Float = x / 0.0300; let sz: Float = z / 0.0300; let ax: Float = fract(sx) - 0.5; let az: Float = (fract(sz / 1.73205) - 0.5) * 1.73205; let bx: Float = fract(sx + 0.5) - 0.5
            let bz: Float = (fract(sz / 1.73205 + 0.5) - 0.5) * 1.73205; let near: Float = step(len(ax, az), len(bx, bz)); let hx: Float = bx + (ax - bx) * near; let hz: Float = bz + (az - bz) * near
            let a: Float = fract(atan2(hx, hz) / 6.28318 + 0.16667) * 3.0; g = 1.0; c = a < 1.0 ? c * 0.22 : (a < 2.0 ? c * 0.55 : blend(c, rgb(1.0, 1.0, 1.0), 0.15))
        case 92:        // tartan
            let a: Float = step(abs(fract(x * 18.0 + 0.25) - 0.5), 0.24); let b: Float = step(abs(fract(z * 10.0) - 0.5), 0.24); g = 0.16 + 0.42 * a + 0.42 * b
            c = blend(c, rgb(1.0, 0.78, 0.10), smooth(0.0018, 0.0010, abs(fract(z * 10.0 + 0.5) - 0.5) / 10.0)); c = blend(c, rgb(0.92, 0.92, 0.92), smooth(0.0016, 0.0009, abs(abs(x) - 0.0140)))
            g = max(g, max(smooth(0.0018, 0.0010, abs(fract(z * 10.0 + 0.5) - 0.5) / 10.0), smooth(0.0016, 0.0009, abs(abs(x) - 0.0140))))
        default: break
        }
        return (g, c)
    }

    // Added after the first 34. New ones go at the end, because saved games remember designs by their place.
    static let extra: [Skin] = [
        Skin(name: "Cobalt", left: F3(0.01, 0.14, 0.85), right: F3(0.01, 0.14, 0.85), pattern: 13, price: 600),
        Skin(name: "Ruby", left: F3(0.8, 0.01, 0.06), right: F3(0.8, 0.01, 0.06), pattern: 13, price: 600),
        Skin(name: "Slalom", left: F3(0.95, 0.02, 0.03), right: F3(0.02, 0.2, 0.95), pattern: 5, price: 1100),
        Skin(name: "Peach Fizz", left: F3(1.0, 0.25, 0.12), right: F3(1.0, 0.5, 0.2), pattern: 59, price: 1600),
        Skin(name: "Voltage", left: F3(0.95, 0.85, 0.02), right: F3(0.95, 0.85, 0.02), pattern: 3, price: 1900),
        Skin(name: "Clubhouse", left: F3(0.02, 0.38, 0.12), right: F3(0.04, 0.1, 0.45), pattern: 44, price: 2400),
        Skin(name: "Cotton Candy", left: F3(0.98, 0.25, 0.6), right: F3(0.25, 0.6, 0.98), pattern: 59, price: 2700),
        Skin(name: "Argyle", left: F3(0.85, 0.04, 0.1), right: F3(0.3, 0.06, 0.7), pattern: 44, price: 3200),
        Skin(name: "Carbon", left: F3(0.75, 0.78, 0.82), right: F3(0.75, 0.78, 0.82), pattern: 58, price: 5200),
        Skin(name: "Red Carbon", left: F3(0.95, 0.02, 0.02), right: F3(0.95, 0.02, 0.02), pattern: 58, price: 6800),
        Skin(name: "Paw Prints", left: F3(0.98, 0.45, 0.05), right: F3(0.98, 0.45, 0.05), pattern: 29, price: 900),
        Skin(name: "Husky", left: F3(0.8, 0.86, 0.92), right: F3(0.4, 0.6, 0.85), pattern: 29, price: 1300),
        Skin(name: "Ladybug", left: F3(0.88, 0.02, 0.02), right: F3(0.88, 0.02, 0.02), pattern: 57, price: 1700),
        Skin(name: "Goldfish", left: F3(1.0, 0.32, 0.01), right: F3(1.0, 0.6, 0.03), pattern: 17, price: 2100),
        Skin(name: "Beetle", left: F3(0.03, 0.5, 0.45), right: F3(0.25, 0.1, 0.75), pattern: 57, price: 2300),
        Skin(name: "Penguins", left: F3(0.1, 0.55, 0.9), right: F3(0.1, 0.55, 0.9), pattern: 28, price: 2500),
        Skin(name: "Penguin Party", left: F3(0.95, 0.2, 0.5), right: F3(1.0, 0.62, 0.05), pattern: 28, price: 3000),
        Skin(name: "Giraffe", left: F3(0.6, 0.22, 0.04), right: F3(0.6, 0.22, 0.04), pattern: 25, price: 3600),
        Skin(name: "Shark", left: F3(0.03, 0.3, 0.6), right: F3(0.03, 0.3, 0.6), pattern: 30, price: 4200),
        Skin(name: "Piranha", left: F3(0.85, 0.03, 0.05), right: F3(0.1, 0.55, 0.1), pattern: 30, price: 4600),
        Skin(name: "Leopard", left: F3(0.95, 0.52, 0.12), right: F3(0.95, 0.52, 0.12), pattern: 23, price: 5800),
        Skin(name: "Python", left: F3(0.55, 0.42, 0.1), right: F3(0.55, 0.42, 0.1), pattern: 24, price: 6200),
        Skin(name: "Snow Leopard", left: F3(0.8, 0.82, 0.85), right: F3(0.8, 0.82, 0.85), pattern: 23, price: 7200),
        Skin(name: "Mermaid", left: F3(0.02, 0.65, 0.6), right: F3(0.55, 0.12, 0.8), pattern: 17, price: 7600),
        Skin(name: "Viper", left: F3(0.12, 0.75, 0.05), right: F3(0.12, 0.75, 0.05), pattern: 24, price: 9500),
        Skin(name: "Peacock", left: F3(0.03, 0.4, 0.2), right: F3(0.1, 0.12, 0.6), pattern: 31, price: 12500),
        Skin(name: "Pink Leopard", left: F3(0.98, 0.12, 0.5), right: F3(0.98, 0.12, 0.5), pattern: 23, price: 14000),
        Skin(name: "Daisy", left: F3(0.92, 0.92, 0.9), right: F3(0.92, 0.92, 0.9), pattern: 52, price: 800),
        Skin(name: "Snowfall", left: F3(0.05, 0.35, 0.85), right: F3(0.05, 0.35, 0.85), pattern: 35, price: 1400),
        Skin(name: "Cherry Blossom", left: F3(0.98, 0.42, 0.6), right: F3(0.98, 0.62, 0.74), pattern: 52, price: 2000),
        Skin(name: "Pines", left: F3(0.3, 0.62, 0.9), right: F3(0.3, 0.62, 0.9), pattern: 36, price: 2600),
        Skin(name: "Honeycomb", left: F3(1.0, 0.58, 0.02), right: F3(1.0, 0.58, 0.02), pattern: 43, price: 3400),
        Skin(name: "Hibiscus", left: F3(0.9, 0.03, 0.12), right: F3(1.0, 0.3, 0.02), pattern: 52, price: 3800),
        Skin(name: "Night Snow", left: F3(0.03, 0.04, 0.22), right: F3(0.16, 0.04, 0.36), pattern: 35, price: 4400),
        Skin(name: "Ocean", left: F3(0.01, 0.24, 0.75), right: F3(0.01, 0.24, 0.75), pattern: 38, price: 5400),
        Skin(name: "Winter Dusk", left: F3(0.9, 0.3, 0.28), right: F3(0.45, 0.14, 0.6), pattern: 36, price: 5600),
        Skin(name: "Lagoon", left: F3(0.02, 0.62, 0.55), right: F3(0.02, 0.42, 0.7), pattern: 38, price: 6600),
        Skin(name: "Summit", left: F3(0.22, 0.38, 0.7), right: F3(0.5, 0.3, 0.62), pattern: 37, price: 8200),
        Skin(name: "Cracked Ice", left: F3(0.1, 0.48, 0.85), right: F3(0.1, 0.62, 0.8), pattern: 26, price: 10500),
        Skin(name: "Marble", left: F3(0.88, 0.88, 0.88), right: F3(0.88, 0.88, 0.88), pattern: 49, price: 16000),
        Skin(name: "Gumdrops", left: F3(0.3, 0.85, 0.1), right: F3(0.98, 0.5, 0.02), pattern: 4, price: 700),
        Skin(name: "Smiley", left: F3(1.0, 0.72, 0.02), right: F3(1.0, 0.72, 0.02), pattern: 47, price: 1000),
        Skin(name: "Cherries", left: F3(0.92, 0.88, 0.84), right: F3(0.95, 0.6, 0.68), pattern: 53, price: 1500),
        Skin(name: "Watermelon", left: F3(0.92, 0.06, 0.12), right: F3(0.92, 0.06, 0.12), pattern: 32, price: 2200),
        Skin(name: "Sprinkles", left: F3(0.95, 0.35, 0.55), right: F3(0.95, 0.35, 0.55), pattern: 33, price: 2400),
        Skin(name: "Cheer Up", left: F3(0.98, 0.25, 0.55), right: F3(0.1, 0.7, 0.95), pattern: 47, price: 3100),
        Skin(name: "Pizza", left: F3(1.0, 0.62, 0.16), right: F3(1.0, 0.62, 0.16), pattern: 34, price: 3700),
        Skin(name: "Lollipop", left: F3(0.92, 0.02, 0.1), right: F3(0.05, 0.45, 0.9), pattern: 51, price: 4300),
        Skin(name: "Dragonfruit", left: F3(0.92, 0.88, 0.9), right: F3(0.9, 0.06, 0.45), pattern: 32, price: 4900),
        Skin(name: "Birthday Cake", left: F3(0.92, 0.88, 0.8), right: F3(0.35, 0.2, 0.12), pattern: 33, price: 5300),
        Skin(name: "Skulls", left: F3(0.88, 0.88, 0.84), right: F3(0.88, 0.88, 0.84), pattern: 46, price: 7800),
        Skin(name: "Party Lights", left: F3(0.1, 0.7, 0.15), right: F3(0.1, 0.7, 0.15), pattern: 56, price: 8800),
        Skin(name: "Paint Splat", left: F3(0.9, 0.9, 0.9), right: F3(0.03, 0.03, 0.05), pattern: 48, price: 11500),
        Skin(name: "Candy Skulls", left: F3(0.98, 0.15, 0.55), right: F3(0.05, 0.75, 0.8), pattern: 46, price: 13500),
        Skin(name: "Digital Camo", left: F3(0.32, 0.42, 0.12), right: F3(0.32, 0.42, 0.12), pattern: 42, price: 3300),
        Skin(name: "Pink Camo", left: F3(0.98, 0.2, 0.5), right: F3(0.98, 0.2, 0.5), pattern: 42, price: 3900),
        Skin(name: "Spider Web", left: F3(0.85, 0.88, 0.92), right: F3(0.85, 0.04, 0.04), pattern: 45, price: 4700),
        Skin(name: "Maze", left: F3(0.02, 0.65, 0.95), right: F3(0.98, 0.4, 0.02), pattern: 41, price: 5700),
        Skin(name: "Saturn", left: F3(0.95, 0.45, 0.12), right: F3(0.2, 0.45, 0.95), pattern: 40, price: 7400),
        Skin(name: "Neon Maze", left: F3(0.35, 0.98, 0.03), right: F3(0.98, 0.03, 0.6), pattern: 41, price: 8400),
        Skin(name: "Hypno", left: F3(0.02, 0.02, 0.03), right: F3(0.02, 0.02, 0.03), pattern: 51, price: 9200),
        Skin(name: "Equalizer", left: F3(0.05, 0.9, 0.12), right: F3(0.05, 0.9, 0.12), pattern: 50, price: 9800),
        Skin(name: "Meteor", left: F3(1.0, 0.28, 0.02), right: F3(0.1, 0.45, 1.0), pattern: 54, price: 10800),
        Skin(name: "Tie-Dye", left: F3(0.95, 0.3, 0.1), right: F3(0.95, 0.3, 0.1), pattern: 55, price: 12200),
        Skin(name: "Groovy", left: F3(0.55, 0.1, 0.9), right: F3(0.02, 0.7, 0.6), pattern: 55, price: 14500),
        Skin(name: "Stained Glass", left: F3(0.9, 0.6, 0.1), right: F3(0.1, 0.4, 0.9), pattern: 27, price: 16500),
        Skin(name: "Starfall", left: F3(0.6, 0.15, 1.0), right: F3(0.98, 0.2, 0.65), pattern: 54, price: 17000),
        Skin(name: "Solar Storm", left: F3(1.0, 0.2, 0.02), right: F3(1.0, 0.1, 0.25), pattern: 39, price: 19000),
        Skin(name: "Northern Lights", left: F3(0.05, 0.95, 0.4), right: F3(0.05, 0.8, 0.6), pattern: 39, price: 22000),
        Skin(name: "Black Gold", left: F3(0.03, 0.03, 0.035), right: F3(0.03, 0.03, 0.035), pattern: 49, price: 28000),
        Skin(name: "Ghost Fire", left: F3(0.05, 0.8, 0.1), right: F3(0.05, 0.8, 0.1), pattern: 22, price: 30000),
        Skin(name: "Emerald", left: F3(0.02, 0.52, 0.12), right: F3(0.02, 0.52, 0.12), pattern: 13, price: 500),
        Skin(name: "Sunshine", left: F3(1.0, 0.74, 0.02), right: F3(1.0, 0.74, 0.02), pattern: 13, price: 500),
        Skin(name: "Snow White", left: F3(0.9, 0.9, 0.9), right: F3(0.9, 0.9, 0.9), pattern: 13, price: 600),
        Skin(name: "Grape", left: F3(0.32, 0.05, 0.82), right: F3(0.32, 0.05, 0.82), pattern: 13, price: 600),
        Skin(name: "Tangerine", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.3, 0.01), pattern: 1, price: 700),
        Skin(name: "Blueberry", left: F3(0.02, 0.18, 0.92), right: F3(0.03, 0.05, 0.32), pattern: 1, price: 700),
        Skin(name: "Rose", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.06, 0.45), pattern: 1, price: 800),
        Skin(name: "Forest", left: F3(0.02, 0.26, 0.09), right: F3(0.02, 0.52, 0.12), pattern: 0, price: 900),
        Skin(name: "Ocean Stripe", left: F3(0.02, 0.52, 0.55), right: F3(0.1, 0.62, 0.95), pattern: 0, price: 900),
        Skin(name: "Rainbow Carbon", left: F3(0.90, 0.10, 0.60), right: F3(0.05, 0.60, 0.80), pattern: 93, price: 9500),
        Skin(name: "Mono", left: F3(0.9, 0.9, 0.9), right: F3(0.28, 0.31, 0.36), pattern: 0, price: 1100),
        Skin(name: "Red Check", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.02, 0.03), pattern: 2, price: 1200),
        Skin(name: "Blue Check", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 2, price: 1200),
        Skin(name: "Mint Check", left: F3(0.1, 0.8, 0.45), right: F3(0.1, 0.8, 0.45), pattern: 2, price: 1300),
        Skin(name: "Rose Zigzag", left: F3(0.98, 0.06, 0.45), right: F3(0.98, 0.38, 0.6), pattern: 3, price: 1500),
        Skin(name: "Lime Zigzag", left: F3(0.4, 0.92, 0.03), right: F3(0.4, 0.92, 0.03), pattern: 3, price: 1600),
        Skin(name: "Barber", left: F3(0.9, 0.02, 0.03), right: F3(0.02, 0.18, 0.92), pattern: 89, price: 1700),
        Skin(name: "Candy Stripe", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.06, 0.45), pattern: 89, price: 1800),
        Skin(name: "Navy Stripe", left: F3(0.03, 0.05, 0.32), right: F3(0.03, 0.05, 0.32), pattern: 89, price: 2000),
        Skin(name: "Green Stripe", left: F3(0.02, 0.52, 0.12), right: F3(0.02, 0.26, 0.09), pattern: 89, price: 2100),
        Skin(name: "Gold Arrow", left: F3(0.98, 0.56, 0.05), right: F3(0.98, 0.56, 0.05), pattern: 9, price: 2300),
        Skin(name: "Violet Arrow", left: F3(0.32, 0.05, 0.82), right: F3(0.98, 0.38, 0.6), pattern: 9, price: 2500),
        Skin(name: "Ice Arrow", left: F3(0.62, 0.86, 0.98), right: F3(0.1, 0.62, 0.95), pattern: 9, price: 2700),
        Skin(name: "Racing Green", left: F3(0.02, 0.26, 0.09), right: F3(0.02, 0.26, 0.09), pattern: 5, price: 2900),
        Skin(name: "Racing Blue", left: F3(0.02, 0.18, 0.92), right: F3(0.1, 0.62, 0.95), pattern: 5, price: 3100),
        Skin(name: "Racing Orange", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.3, 0.01), pattern: 5, price: 3300),
        Skin(name: "Blue Flannel", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 21, price: 3600),
        Skin(name: "Green Flannel", left: F3(0.02, 0.52, 0.12), right: F3(0.02, 0.52, 0.12), pattern: 21, price: 3900),
        Skin(name: "Houndstooth", left: F3(0.9, 0.9, 0.9), right: F3(0.9, 0.9, 0.9), pattern: 75, price: 4200),
        Skin(name: "Red Hound", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.02, 0.03), pattern: 75, price: 4500),
        Skin(name: "Brick", left: F3(0.42, 0.01, 0.06), right: F3(0.42, 0.01, 0.06), pattern: 74, price: 4900),
        Skin(name: "Highland", left: F3(0.9, 0.02, 0.03), right: F3(0.02, 0.26, 0.09), pattern: 92, price: 5300),
        Skin(name: "Royal Tartan", left: F3(0.02, 0.18, 0.92), right: F3(0.32, 0.05, 0.82), pattern: 92, price: 5700),
        Skin(name: "Layers", left: F3(0.1, 0.62, 0.95), right: F3(0.02, 0.18, 0.92), pattern: 90, price: 6200),
        Skin(name: "Sherbet", left: F3(1.0, 0.48, 0.26), right: F3(0.98, 0.38, 0.6), pattern: 59, price: 6600),
        Skin(name: "Blue Carbon", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 58, price: 7200),
        Skin(name: "Gold Carbon", left: F3(0.98, 0.56, 0.05), right: F3(0.98, 0.56, 0.05), pattern: 58, price: 7700),
        Skin(name: "Oak", left: F3(0.38, 0.17, 0.06), right: F3(0.38, 0.17, 0.06), pattern: 86, price: 8300),
        Skin(name: "Cubes", left: F3(0.1, 0.62, 0.95), right: F3(0.98, 0.06, 0.45), pattern: 91, price: 9000),
        Skin(name: "Duckling", left: F3(0.1, 0.62, 0.95), right: F3(0.1, 0.62, 0.95), pattern: 62, price: 800),
        Skin(name: "Duck Pond", left: F3(0.02, 0.52, 0.55), right: F3(0.02, 0.18, 0.92), pattern: 62, price: 900),
        Skin(name: "Kitty", left: F3(0.98, 0.38, 0.6), right: F3(0.9, 0.9, 0.9), pattern: 63, price: 900),
        Skin(name: "Ginger Cat", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.48, 0.26), pattern: 63, price: 1000),
        Skin(name: "Alley Cat", left: F3(0.28, 0.31, 0.36), right: F3(0.62, 0.66, 0.72), pattern: 63, price: 1100),
        Skin(name: "Clownfish", left: F3(0.02, 0.18, 0.92), right: F3(0.1, 0.62, 0.95), pattern: 61, price: 1200),
        Skin(name: "Reef", left: F3(0.02, 0.52, 0.55), right: F3(0.32, 0.05, 0.82), pattern: 61, price: 1300),
        Skin(name: "Fishbowl", left: F3(0.62, 0.86, 0.98), right: F3(0.1, 0.8, 0.45), pattern: 61, price: 1400),
        Skin(name: "Butterfly", left: F3(0.1, 0.62, 0.95), right: F3(0.32, 0.05, 0.82), pattern: 60, price: 1600),
        Skin(name: "Monarch", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.74, 0.02), pattern: 60, price: 1700),
        Skin(name: "Garden Wings", left: F3(0.98, 0.06, 0.45), right: F3(0.4, 0.92, 0.03), pattern: 60, price: 1900),
        Skin(name: "Good Dog", left: F3(0.9, 0.9, 0.9), right: F3(0.9, 0.78, 0.56), pattern: 65, price: 2000),
        Skin(name: "Chew Toy", left: F3(0.1, 0.62, 0.95), right: F3(0.98, 0.06, 0.45), pattern: 65, price: 2200),
        Skin(name: "Dino Bones", left: F3(0.9, 0.78, 0.56), right: F3(0.38, 0.17, 0.06), pattern: 65, price: 2400),
        Skin(name: "Bats", left: F3(0.32, 0.05, 0.82), right: F3(1.0, 0.3, 0.01), pattern: 64, price: 2600),
        Skin(name: "Dusk Bats", left: F3(0.62, 0.46, 0.95), right: F3(0.02, 0.18, 0.92), pattern: 64, price: 2900),
        Skin(name: "Vampire Bats", left: F3(0.9, 0.02, 0.03), right: F3(0.42, 0.01, 0.06), pattern: 64, price: 3100),
        Skin(name: "Emperor", left: F3(0.62, 0.86, 0.98), right: F3(0.9, 0.9, 0.9), pattern: 28, price: 3400),
        Skin(name: "Sunset Penguins", left: F3(1.0, 0.3, 0.01), right: F3(0.98, 0.06, 0.45), pattern: 28, price: 3700),
        Skin(name: "Purple Paws", left: F3(0.32, 0.05, 0.82), right: F3(0.98, 0.38, 0.6), pattern: 29, price: 4000),
        Skin(name: "Snow Paws", left: F3(0.9, 0.9, 0.9), right: F3(0.9, 0.9, 0.9), pattern: 29, price: 4400),
        Skin(name: "Forest Paws", left: F3(0.4, 0.92, 0.03), right: F3(0.02, 0.52, 0.12), pattern: 29, price: 4700),
        Skin(name: "Yellow Ladybug", left: F3(1.0, 0.74, 0.02), right: F3(1.0, 0.74, 0.02), pattern: 57, price: 5200),
        Skin(name: "Pink Ladybug", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.06, 0.45), pattern: 57, price: 5600),
        Skin(name: "Brown Cow", left: F3(0.38, 0.17, 0.06), right: F3(0.38, 0.17, 0.06), pattern: 15, price: 6100),
        Skin(name: "Strawberry Cow", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.38, 0.6), pattern: 15, price: 6600),
        Skin(name: "White Tiger", left: F3(0.62, 0.86, 0.98), right: F3(0.62, 0.86, 0.98), pattern: 14, price: 7200),
        Skin(name: "Pink Zebra", left: F3(0.98, 0.06, 0.45), right: F3(0.98, 0.06, 0.45), pattern: 14, price: 7900),
        Skin(name: "Blue Tiger", left: F3(0.02, 0.18, 0.92), right: F3(0.1, 0.62, 0.95), pattern: 14, price: 8600),
        Skin(name: "Blue Giraffe", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 25, price: 9300),
        Skin(name: "Rosy Giraffe", left: F3(0.98, 0.06, 0.45), right: F3(0.98, 0.06, 0.45), pattern: 25, price: 10200),
        Skin(name: "Great White", left: F3(0.28, 0.31, 0.36), right: F3(0.28, 0.31, 0.36), pattern: 30, price: 11100),
        Skin(name: "Tiger Shark", left: F3(1.0, 0.3, 0.01), right: F3(0.02, 0.52, 0.55), pattern: 30, price: 12000),
        Skin(name: "Coral Snake", left: F3(0.9, 0.02, 0.03), right: F3(1.0, 0.74, 0.02), pattern: 24, price: 13100),
        Skin(name: "Ice Snake", left: F3(0.62, 0.86, 0.98), right: F3(0.1, 0.62, 0.95), pattern: 24, price: 14300),
        Skin(name: "Blue Leopard", left: F3(0.1, 0.62, 0.95), right: F3(0.1, 0.62, 0.95), pattern: 23, price: 15500),
        Skin(name: "Koi", left: F3(0.9, 0.9, 0.9), right: F3(1.0, 0.3, 0.01), pattern: 17, price: 16900),
        Skin(name: "Shadow Dragon", left: F3(0.32, 0.05, 0.82), right: F3(0.32, 0.05, 0.82), pattern: 17, price: 18400),
        Skin(name: "Gold Dragon", left: F3(0.98, 0.56, 0.05), right: F3(0.9, 0.02, 0.03), pattern: 17, price: 20000),
        Skin(name: "Autumn", left: F3(1.0, 0.3, 0.01), right: F3(0.9, 0.02, 0.03), pattern: 66, price: 700),
        Skin(name: "Spring Leaves", left: F3(0.4, 0.92, 0.03), right: F3(0.02, 0.52, 0.12), pattern: 66, price: 800),
        Skin(name: "Eucalyptus", left: F3(0.1, 0.8, 0.45), right: F3(0.02, 0.52, 0.55), pattern: 66, price: 800),
        Skin(name: "Rain", left: F3(0.1, 0.62, 0.95), right: F3(0.02, 0.18, 0.92), pattern: 68, price: 900),
        Skin(name: "April Showers", left: F3(0.62, 0.46, 0.95), right: F3(0.98, 0.38, 0.6), pattern: 68, price: 1000),
        Skin(name: "Acid Rain", left: F3(0.4, 0.92, 0.03), right: F3(1.0, 0.74, 0.02), pattern: 68, price: 1100),
        Skin(name: "Sunburst", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.74, 0.02), pattern: 67, price: 1200),
        Skin(name: "Blue Skies", left: F3(0.1, 0.62, 0.95), right: F3(0.02, 0.18, 0.92), pattern: 67, price: 1300),
        Skin(name: "Cherry Rays", left: F3(0.98, 0.06, 0.45), right: F3(0.98, 0.06, 0.45), pattern: 67, price: 1400),
        Skin(name: "Moonlight", left: F3(0.9, 0.78, 0.56), right: F3(0.62, 0.86, 0.98), pattern: 69, price: 1600),
        Skin(name: "Blood Moon", left: F3(0.9, 0.02, 0.03), right: F3(1.0, 0.3, 0.01), pattern: 69, price: 1700),
        Skin(name: "Harvest Moon", left: F3(0.98, 0.56, 0.05), right: F3(1.0, 0.3, 0.01), pattern: 69, price: 1900),
        Skin(name: "Toadstool", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.02, 0.03), pattern: 70, price: 2000),
        Skin(name: "Fairy Ring", left: F3(0.32, 0.05, 0.82), right: F3(0.98, 0.38, 0.6), pattern: 70, price: 2200),
        Skin(name: "Forest Floor", left: F3(0.38, 0.17, 0.06), right: F3(0.02, 0.26, 0.09), pattern: 70, price: 2500),
        Skin(name: "Sunflower", left: F3(1.0, 0.74, 0.02), right: F3(1.0, 0.74, 0.02), pattern: 52, price: 2700),
        Skin(name: "Bluebell", left: F3(0.02, 0.18, 0.92), right: F3(0.32, 0.05, 0.82), pattern: 52, price: 2900),
        Skin(name: "Lavender", left: F3(0.62, 0.46, 0.95), right: F3(0.32, 0.05, 0.82), pattern: 52, price: 3200),
        Skin(name: "Poppy", left: F3(0.9, 0.02, 0.03), right: F3(1.0, 0.3, 0.01), pattern: 52, price: 3500),
        Skin(name: "Rose Snow", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.06, 0.45), pattern: 35, price: 3800),
        Skin(name: "Mint Snow", left: F3(0.1, 0.8, 0.45), right: F3(0.02, 0.52, 0.55), pattern: 35, price: 4200),
        Skin(name: "Winter Red", left: F3(0.9, 0.02, 0.03), right: F3(0.42, 0.01, 0.06), pattern: 35, price: 4600),
        Skin(name: "Midnight Pines", left: F3(0.03, 0.05, 0.32), right: F3(0.32, 0.05, 0.82), pattern: 36, price: 5000),
        Skin(name: "Golden Pines", left: F3(0.98, 0.56, 0.05), right: F3(1.0, 0.3, 0.01), pattern: 36, price: 5500),
        Skin(name: "Blue Ridge", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 37, price: 6000),
        Skin(name: "Red Rock", left: F3(0.9, 0.02, 0.03), right: F3(1.0, 0.3, 0.01), pattern: 37, price: 6600),
        Skin(name: "Alpenglow", left: F3(0.98, 0.38, 0.6), right: F3(1.0, 0.3, 0.01), pattern: 37, price: 7200),
        Skin(name: "Deep Sea", left: F3(0.03, 0.05, 0.32), right: F3(0.02, 0.52, 0.55), pattern: 38, price: 7800),
        Skin(name: "Pink Tide", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.06, 0.45), pattern: 38, price: 8600),
        Skin(name: "Sunset Surf", left: F3(1.0, 0.3, 0.01), right: F3(0.72, 0.05, 0.8), pattern: 38, price: 9400),
        Skin(name: "Wild Honey", left: F3(1.0, 0.3, 0.01), right: F3(0.38, 0.17, 0.06), pattern: 43, price: 10300),
        Skin(name: "Frosted Comb", left: F3(0.62, 0.86, 0.98), right: F3(0.1, 0.62, 0.95), pattern: 43, price: 11200),
        Skin(name: "Desert", left: F3(0.9, 0.78, 0.56), right: F3(0.38, 0.17, 0.06), pattern: 8, price: 12300),
        Skin(name: "Rose Quartz", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.38, 0.6), pattern: 49, price: 13400),
        Skin(name: "Jade", left: F3(0.02, 0.52, 0.12), right: F3(0.02, 0.52, 0.12), pattern: 49, price: 14700),
        Skin(name: "Lapis", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 49, price: 16100),
        Skin(name: "Ruby Ice", left: F3(0.9, 0.02, 0.03), right: F3(0.98, 0.06, 0.45), pattern: 26, price: 17600),
        Skin(name: "Emerald Ice", left: F3(0.02, 0.52, 0.12), right: F3(0.1, 0.8, 0.45), pattern: 26, price: 19200),
        Skin(name: "Blue Magma", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 20, price: 21000),
        Skin(name: "Donut", left: F3(0.98, 0.38, 0.6), right: F3(0.98, 0.38, 0.6), pattern: 71, price: 600),
        Skin(name: "Choc Donut", left: F3(0.38, 0.17, 0.06), right: F3(0.38, 0.17, 0.06), pattern: 71, price: 700),
        Skin(name: "Blue Glaze", left: F3(0.1, 0.62, 0.95), right: F3(0.62, 0.46, 0.95), pattern: 71, price: 700),
        Skin(name: "Ice Cream", left: F3(0.98, 0.38, 0.6), right: F3(0.9, 0.78, 0.56), pattern: 72, price: 800),
        Skin(name: "Mint Cone", left: F3(0.1, 0.8, 0.45), right: F3(0.1, 0.8, 0.45), pattern: 72, price: 900),
        Skin(name: "Grape Scoop", left: F3(0.32, 0.05, 0.82), right: F3(0.62, 0.46, 0.95), pattern: 72, price: 900),
        Skin(name: "Strawberry", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.02, 0.03), pattern: 73, price: 1000),
        Skin(name: "Pineberry", left: F3(0.98, 0.38, 0.6), right: F3(0.9, 0.9, 0.9), pattern: 73, price: 1100),
        Skin(name: "Pumpkin", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.3, 0.01), pattern: 83, price: 1200),
        Skin(name: "Spooky Pumpkin", left: F3(0.4, 0.92, 0.03), right: F3(0.32, 0.05, 0.82), pattern: 83, price: 1300),
        Skin(name: "Ghosts", left: F3(0.9, 0.9, 0.9), right: F3(0.9, 0.9, 0.9), pattern: 78, price: 1400),
        Skin(name: "Boo Crew", left: F3(0.98, 0.38, 0.6), right: F3(0.1, 0.62, 0.95), pattern: 78, price: 1600),
        Skin(name: "Slime Ghosts", left: F3(0.4, 0.92, 0.03), right: F3(0.4, 0.92, 0.03), pattern: 78, price: 1700),
        Skin(name: "Music", left: F3(0.9, 0.9, 0.9), right: F3(0.9, 0.9, 0.9), pattern: 77, price: 1900),
        Skin(name: "Pop Song", left: F3(0.98, 0.06, 0.45), right: F3(0.1, 0.62, 0.95), pattern: 77, price: 2100),
        Skin(name: "Jazz", left: F3(0.98, 0.56, 0.05), right: F3(0.32, 0.05, 0.82), pattern: 77, price: 2200),
        Skin(name: "Soccer", left: F3(0.02, 0.52, 0.12), right: F3(0.02, 0.52, 0.12), pattern: 84, price: 2500),
        Skin(name: "Street Soccer", left: F3(0.28, 0.31, 0.36), right: F3(1.0, 0.3, 0.01), pattern: 84, price: 2700),
        Skin(name: "Basketball", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.3, 0.01), pattern: 85, price: 2900),
        Skin(name: "Street Ball", left: F3(0.9, 0.02, 0.03), right: F3(0.02, 0.18, 0.92), pattern: 85, price: 3200),
        Skin(name: "Lucky Dice", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.9, 0.9), pattern: 82, price: 3500),
        Skin(name: "Casino", left: F3(0.02, 0.52, 0.12), right: F3(0.98, 0.56, 0.05), pattern: 82, price: 3800),
        Skin(name: "Kiwi", left: F3(0.4, 0.92, 0.03), right: F3(0.4, 0.92, 0.03), pattern: 32, price: 4200),
        Skin(name: "Blood Orange", left: F3(1.0, 0.3, 0.01), right: F3(0.9, 0.02, 0.03), pattern: 32, price: 4500),
        Skin(name: "Blue Raspberry", left: F3(0.1, 0.62, 0.95), right: F3(0.1, 0.62, 0.95), pattern: 32, price: 5000),
        Skin(name: "Mint Sprinkles", left: F3(0.1, 0.8, 0.45), right: F3(0.1, 0.8, 0.45), pattern: 33, price: 5400),
        Skin(name: "Fudge", left: F3(0.38, 0.17, 0.06), right: F3(0.38, 0.17, 0.06), pattern: 33, price: 5900),
        Skin(name: "Blue Frosting", left: F3(0.1, 0.62, 0.95), right: F3(0.02, 0.18, 0.92), pattern: 33, price: 6500),
        Skin(name: "Lemon Cherry", left: F3(1.0, 0.74, 0.02), right: F3(0.4, 0.92, 0.03), pattern: 53, price: 7100),
        Skin(name: "Sky Cherries", left: F3(0.62, 0.86, 0.98), right: F3(0.1, 0.62, 0.95), pattern: 53, price: 7700),
        Skin(name: "Green Smiley", left: F3(0.4, 0.92, 0.03), right: F3(0.4, 0.92, 0.03), pattern: 47, price: 8400),
        Skin(name: "Orange Smile", left: F3(1.0, 0.3, 0.01), right: F3(0.9, 0.02, 0.03), pattern: 47, price: 9200),
        Skin(name: "Grape Hearts", left: F3(0.32, 0.05, 0.82), right: F3(0.62, 0.46, 0.95), pattern: 19, price: 10000),
        Skin(name: "Gold Hearts", left: F3(0.98, 0.56, 0.05), right: F3(0.98, 0.56, 0.05), pattern: 19, price: 10900),
        Skin(name: "Mint Stars", left: F3(0.1, 0.8, 0.45), right: F3(0.02, 0.52, 0.55), pattern: 7, price: 12000),
        Skin(name: "Pink Stars", left: F3(0.98, 0.06, 0.45), right: F3(0.98, 0.38, 0.6), pattern: 7, price: 13100),
        Skin(name: "Grape Lollipop", left: F3(0.32, 0.05, 0.82), right: F3(0.72, 0.05, 0.8), pattern: 51, price: 14300),
        Skin(name: "Lime Lollipop", left: F3(0.4, 0.92, 0.03), right: F3(0.02, 0.52, 0.12), pattern: 51, price: 15600),
        Skin(name: "Gold Skulls", left: F3(0.98, 0.56, 0.05), right: F3(0.98, 0.56, 0.05), pattern: 46, price: 17000),
        Skin(name: "Bubbles", left: F3(0.1, 0.62, 0.95), right: F3(0.98, 0.38, 0.6), pattern: 76, price: 1500),
        Skin(name: "Soda Pop", left: F3(1.0, 0.3, 0.01), right: F3(0.4, 0.92, 0.03), pattern: 76, price: 1600),
        Skin(name: "Rocket", left: F3(0.03, 0.05, 0.32), right: F3(0.32, 0.05, 0.82), pattern: 79, price: 1800),
        Skin(name: "Mars Mission", left: F3(0.9, 0.02, 0.03), right: F3(1.0, 0.3, 0.01), pattern: 79, price: 1900),
        Skin(name: "Moon Landing", left: F3(0.28, 0.31, 0.36), right: F3(0.03, 0.05, 0.32), pattern: 79, price: 2000),
        Skin(name: "Flying Saucers", left: F3(0.62, 0.66, 0.72), right: F3(0.32, 0.05, 0.82), pattern: 80, price: 2200),
        Skin(name: "Abduction", left: F3(0.4, 0.92, 0.03), right: F3(0.72, 0.05, 0.8), pattern: 80, price: 2400),
        Skin(name: "Space Bugs", left: F3(0.4, 0.92, 0.03), right: F3(0.4, 0.92, 0.03), pattern: 81, price: 2600),
        Skin(name: "Arcade", left: F3(0.98, 0.06, 0.45), right: F3(0.1, 0.62, 0.95), pattern: 81, price: 2800),
        Skin(name: "High Score", left: F3(1.0, 0.74, 0.02), right: F3(0.9, 0.02, 0.03), pattern: 81, price: 3000),
        Skin(name: "Circuit", left: F3(0.02, 0.52, 0.12), right: F3(0.1, 0.8, 0.45), pattern: 87, price: 3300),
        Skin(name: "Motherboard", left: F3(0.1, 0.62, 0.95), right: F3(0.02, 0.18, 0.92), pattern: 87, price: 3500),
        Skin(name: "Overload", left: F3(0.9, 0.02, 0.03), right: F3(1.0, 0.3, 0.01), pattern: 87, price: 3800),
        Skin(name: "Low Poly", left: F3(0.1, 0.62, 0.95), right: F3(0.32, 0.05, 0.82), pattern: 88, price: 4100),
        Skin(name: "Ruby Poly", left: F3(0.9, 0.02, 0.03), right: F3(0.98, 0.06, 0.45), pattern: 88, price: 4500),
        Skin(name: "Jungle Poly", left: F3(0.02, 0.52, 0.12), right: F3(0.4, 0.92, 0.03), pattern: 88, price: 4800),
        Skin(name: "Blue Camo", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.18, 0.92), pattern: 42, price: 5200),
        Skin(name: "Arctic Camo", left: F3(0.62, 0.66, 0.72), right: F3(0.62, 0.66, 0.72), pattern: 42, price: 5600),
        Skin(name: "Red Camo", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.02, 0.03), pattern: 42, price: 6100),
        Skin(name: "Orange Camo", left: F3(1.0, 0.3, 0.01), right: F3(1.0, 0.3, 0.01), pattern: 42, price: 6600),
        Skin(name: "Toxic Web", left: F3(0.4, 0.92, 0.03), right: F3(0.4, 0.92, 0.03), pattern: 45, price: 7100),
        Skin(name: "Purple Web", left: F3(0.32, 0.05, 0.82), right: F3(0.72, 0.05, 0.8), pattern: 45, price: 7700),
        Skin(name: "Gold Web", left: F3(0.98, 0.56, 0.05), right: F3(0.98, 0.56, 0.05), pattern: 45, price: 8300),
        Skin(name: "Gold Maze", left: F3(0.98, 0.56, 0.05), right: F3(0.9, 0.02, 0.03), pattern: 41, price: 9000),
        Skin(name: "Ice Maze", left: F3(0.62, 0.86, 0.98), right: F3(0.02, 0.18, 0.92), pattern: 41, price: 9700),
        Skin(name: "Retro Sunset", left: F3(1.0, 0.3, 0.01), right: F3(0.72, 0.05, 0.8), pattern: 18, price: 10500),
        Skin(name: "Green Grid", left: F3(0.4, 0.92, 0.03), right: F3(0.02, 0.52, 0.12), pattern: 18, price: 11400),
        Skin(name: "Pink Planets", left: F3(0.98, 0.38, 0.6), right: F3(0.72, 0.05, 0.8), pattern: 40, price: 12300),
        Skin(name: "Green Planets", left: F3(0.4, 0.92, 0.03), right: F3(0.02, 0.52, 0.55), pattern: 40, price: 13300),
        Skin(name: "Purple Hypno", left: F3(0.32, 0.05, 0.82), right: F3(0.32, 0.05, 0.82), pattern: 51, price: 14400),
        Skin(name: "Red Hypno", left: F3(0.9, 0.02, 0.03), right: F3(0.9, 0.02, 0.03), pattern: 51, price: 15500),
        Skin(name: "Blue Bolt", left: F3(0.02, 0.18, 0.92), right: F3(0.1, 0.62, 0.95), pattern: 11, price: 16800),
        Skin(name: "Pink Bolt", left: F3(0.98, 0.06, 0.45), right: F3(0.72, 0.05, 0.8), pattern: 11, price: 18200),
        Skin(name: "Green Comet", left: F3(0.4, 0.92, 0.03), right: F3(0.1, 0.8, 0.45), pattern: 54, price: 19600),
        Skin(name: "Gold Rush", left: F3(0.98, 0.56, 0.05), right: F3(0.98, 0.56, 0.05), pattern: 54, price: 21200),
        Skin(name: "Violet Haze", left: F3(0.32, 0.05, 0.82), right: F3(0.98, 0.06, 0.45), pattern: 39, price: 23000),
        Skin(name: "Deep Space", left: F3(0.02, 0.18, 0.92), right: F3(0.02, 0.52, 0.55), pattern: 12, price: 24800),
        Skin(name: "Pink Nebula", left: F3(0.98, 0.06, 0.45), right: F3(1.0, 0.3, 0.01), pattern: 12, price: 26800),
        Skin(name: "Inferno", left: F3(0.98, 0.06, 0.45), right: F3(0.98, 0.06, 0.45), pattern: 6, price: 29000),
    ]
    /// The shop: everything on the first shelf, then one for each kind of design. Each is laid out from cheap to dear.
    static let shelves: [(name: String, skins: [Int])] = [("All", all.indices.sorted { all[$0].price < all[$1].price })] + kinds
    static let kinds: [(name: String, skins: [Int])] = [
        ("Classic", ["Classic", "Ember", "Mint", "Arrow", "Neon", "Checkmate", "Lumberjack", "Bumblebee", "Blackout", "Midnight", "Glacier", "Cobalt",
            "Ruby", "Slalom", "Peach Fizz", "Voltage", "Clubhouse", "Cotton Candy", "Argyle", "Carbon", "Red Carbon", "Emerald", "Sunshine", "Snow White",
            "Grape", "Tangerine", "Blueberry", "Rose", "Forest", "Ocean Stripe", "Mono", "Red Check", "Blue Check", "Mint Check", "Rose Zigzag",
            "Lime Zigzag", "Barber", "Candy Stripe", "Navy Stripe", "Green Stripe", "Gold Arrow", "Violet Arrow", "Ice Arrow", "Racing Green", "Racing Blue", "Racing Orange", "Blue Flannel",
            "Green Flannel", "Houndstooth", "Red Hound", "Brick", "Highland", "Royal Tartan", "Layers", "Sherbet", "Blue Carbon", "Gold Carbon", "Rainbow Carbon", "Oak", "Cubes"]),
        ("Animals", ["Tiger", "Zebra", "Moo", "Dragon", "Paw Prints", "Husky", "Ladybug", "Goldfish", "Beetle", "Penguins", "Penguin Party", "Giraffe",
            "Shark", "Piranha", "Leopard", "Python", "Snow Leopard", "Mermaid", "Viper", "Peacock", "Pink Leopard", "Duckling", "Duck Pond", "Kitty",
            "Ginger Cat", "Alley Cat", "Clownfish", "Reef", "Fishbowl", "Butterfly", "Monarch", "Garden Wings", "Good Dog", "Chew Toy", "Dino Bones", "Bats",
            "Dusk Bats", "Vampire Bats", "Emperor", "Sunset Penguins", "Purple Paws", "Snow Paws", "Forest Paws", "Yellow Ladybug", "Pink Ladybug", "Brown Cow", "Strawberry Cow", "White Tiger",
            "Pink Zebra", "Blue Tiger", "Blue Giraffe", "Rosy Giraffe", "Great White", "Tiger Shark", "Coral Snake", "Ice Snake", "Blue Leopard", "Koi", "Shadow Dragon", "Gold Dragon"]),
        ("Nature", ["Backcountry", "Arctic", "Sunset", "Thunder", "Frostbite", "Magma", "Toxic", "Wildfire", "Daisy", "Snowfall", "Cherry Blossom", "Pines",
            "Honeycomb", "Hibiscus", "Night Snow", "Ocean", "Winter Dusk", "Lagoon", "Summit", "Cracked Ice", "Marble", "Autumn", "Spring Leaves", "Eucalyptus",
            "Rain", "April Showers", "Acid Rain", "Sunburst", "Blue Skies", "Cherry Rays", "Moonlight", "Blood Moon", "Harvest Moon", "Toadstool", "Fairy Ring", "Forest Floor",
            "Sunflower", "Bluebell", "Lavender", "Poppy", "Rose Snow", "Mint Snow", "Winter Red", "Midnight Pines", "Golden Pines", "Blue Ridge", "Red Rock", "Alpenglow",
            "Deep Sea", "Pink Tide", "Sunset Surf", "Wild Honey", "Frosted Comb", "Desert", "Rose Quartz", "Jade", "Lapis", "Ruby Ice", "Emerald Ice", "Blue Magma"]),
        ("Fun", ["Coral Dots", "Bubblegum", "Candy Cane", "Valentine", "Superstar", "Gold Medal", "Royal", "Gumdrops", "Smiley", "Cherries", "Watermelon", "Sprinkles",
            "Cheer Up", "Pizza", "Lollipop", "Dragonfruit", "Birthday Cake", "Skulls", "Party Lights", "Paint Splat", "Candy Skulls", "Donut", "Choc Donut", "Blue Glaze",
            "Ice Cream", "Mint Cone", "Grape Scoop", "Strawberry", "Pineberry", "Pumpkin", "Spooky Pumpkin", "Ghosts", "Boo Crew", "Slime Ghosts", "Music", "Pop Song",
            "Jazz", "Soccer", "Street Soccer", "Basketball", "Street Ball", "Lucky Dice", "Casino", "Kiwi", "Blood Orange", "Blue Raspberry", "Mint Sprinkles", "Fudge",
            "Blue Frosting", "Lemon Cherry", "Sky Cherries", "Green Smiley", "Orange Smile", "Grape Hearts", "Gold Hearts", "Mint Stars", "Pink Stars", "Grape Lollipop", "Lime Lollipop", "Gold Skulls"]),
        ("Wild", ["Rainbow", "Galaxy", "Retro", "Blue Flame", "Digital Camo", "Pink Camo", "Spider Web", "Maze", "Saturn", "Neon Maze", "Hypno", "Equalizer",
            "Meteor", "Tie-Dye", "Groovy", "Stained Glass", "Starfall", "Solar Storm", "Northern Lights", "Black Gold", "Ghost Fire", "Bubbles", "Soda Pop", "Rocket",
            "Mars Mission", "Moon Landing", "Flying Saucers", "Abduction", "Space Bugs", "Arcade", "High Score", "Circuit", "Motherboard", "Overload", "Low Poly", "Ruby Poly",
            "Jungle Poly", "Blue Camo", "Arctic Camo", "Red Camo", "Orange Camo", "Toxic Web", "Purple Web", "Gold Web", "Gold Maze", "Ice Maze", "Retro Sunset", "Green Grid",
            "Pink Planets", "Green Planets", "Purple Hypno", "Red Hypno", "Blue Bolt", "Pink Bolt", "Green Comet", "Gold Rush", "Violet Haze", "Deep Space", "Pink Nebula", "Inferno"]),
    ].map { s in (s.0, s.1.compactMap { n in all.firstIndex { $0.name == n } }.sorted { all[$0].price < all[$1].price }) }
    /// The last tab, after the shelves: everything you own, and the ski maker.
    static let yours = shelves.count
}
