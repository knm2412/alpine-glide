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
        case 59:        // two-tone
            g = 1.0; c = blend(c, rgb(c.z, c.x, c.y), smooth(-0.70, 0.55, z))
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
    ]
    /// The shop: everything on the first shelf, then one for each kind of design. Each is laid out from cheap to dear.
    static let shelves: [(name: String, skins: [Int])] = [("All", all.indices.sorted { all[$0].price < all[$1].price })] + kinds
    static let kinds: [(name: String, skins: [Int])] = [
        ("Classic", ["Classic", "Ember", "Mint", "Arrow", "Neon", "Checkmate", "Lumberjack", "Bumblebee", "Blackout", "Midnight", "Glacier", "Cobalt", "Ruby", "Slalom", "Peach Fizz", "Voltage", "Clubhouse", "Cotton Candy", "Argyle", "Carbon", "Red Carbon"]),
        ("Animals", ["Tiger", "Zebra", "Moo", "Dragon", "Paw Prints", "Husky", "Ladybug", "Goldfish", "Beetle", "Penguins", "Penguin Party", "Giraffe", "Shark", "Piranha", "Leopard", "Python", "Snow Leopard", "Mermaid", "Viper", "Peacock", "Pink Leopard"]),
        ("Nature", ["Backcountry", "Arctic", "Sunset", "Thunder", "Frostbite", "Magma", "Toxic", "Wildfire", "Daisy", "Snowfall", "Cherry Blossom", "Pines", "Honeycomb", "Hibiscus", "Night Snow", "Ocean", "Winter Dusk", "Lagoon", "Summit", "Cracked Ice", "Marble"]),
        ("Fun", ["Coral Dots", "Bubblegum", "Candy Cane", "Valentine", "Superstar", "Gold Medal", "Royal", "Gumdrops", "Smiley", "Cherries", "Watermelon", "Sprinkles", "Cheer Up", "Pizza", "Lollipop", "Dragonfruit", "Birthday Cake", "Skulls", "Party Lights", "Paint Splat", "Candy Skulls"]),
        ("Wild", ["Rainbow", "Galaxy", "Retro", "Blue Flame", "Digital Camo", "Pink Camo", "Spider Web", "Maze", "Saturn", "Neon Maze", "Hypno", "Equalizer", "Meteor", "Tie-Dye", "Groovy", "Stained Glass", "Starfall", "Solar Storm", "Northern Lights", "Black Gold", "Ghost Fire"]),
    ].map { s in (s.0, s.1.compactMap { n in all.firstIndex { $0.name == n } }.sorted { all[$0].price < all[$1].price }) }
    /// The last tab, after the shelves: everything you own, and the ski maker.
    static let yours = shelves.count
}
