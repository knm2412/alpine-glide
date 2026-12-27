import Metal
import simd
import SkiInput

struct Vert { var pos: F4, nrm: F4 }     // pos.w = material, nrm.w = shader parameter

struct MeshBuilder {
    var v: [Vert] = []
    mutating func tri(_ a: Vert, _ b: Vert, _ c: Vert) { v += [a, b, c] }
    mutating func quad(_ p: [F3], _ n: F3, _ mat: Float) {
        let q = p.map { Vert(pos: F4($0, mat), nrm: F4(n, 0)) }
        tri(q[0], q[1], q[2]); tri(q[0], q[2], q[3])
    }
    mutating func box(_ c: F3, _ h: F3, _ mat: Float, taper: Float = 1) {
        func p(_ x: Float, _ y: Float, _ z: Float) -> F3 {
            let k: Float = y > 0 ? taper : 1; return c + F3(x * h.x * k, y * h.y, z * h.z * k)
        }
        quad([p(-1, 1, -1), p(1, 1, -1), p(1, 1, 1), p(-1, 1, 1)], F3(0, 1, 0), mat)
        for (a, b) in [((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))] as [((Float, Float), (Float, Float))] {
            let q = [p(a.0, -1, a.1), p(b.0, -1, b.1), p(b.0, 1, b.1), p(a.0, 1, a.1)]
            quad(q, normalize(cross(q[1] - q[0], q[3] - q[0])), mat)
        }
    }
    mutating func tube(_ a: F3, _ b: F3, _ r: Float, _ mat: Float, sides: Int = 10) {
        let d = normalize(b - a), s = normalize(cross(d, abs(d.y) < 0.9 ? F3(0, 1, 0) : F3(1, 0, 0))), t = cross(d, s)
        for i in 0..<sides {
            let n = [i, i + 1].map { k -> F3 in let g = Float(k) / Float(sides) * 2 * .pi; return s * cos(g) + t * sin(g) }
            let q = [(a, n[0]), (a, n[1]), (b, n[1]), (b, n[0])].map { Vert(pos: F4($0.0 + $0.1 * r, mat), nrm: F4($0.1, 0)) }
            tri(q[0], q[1], q[2]); tri(q[0], q[2], q[3])
            quad([b, b + n[0] * r, b + n[1] * r, b], d, mat)
        }
    }

    /// A 1.75 m carving ski with sidecut, camber, upturned tip, steel edges and binding. Tip points to -z.
    static func ski() -> [Vert] {
        var m = MeshBuilder(); let n = 72, len: Float = 1.75
        struct S { var z: Float, w: Float, y: Float, th: Float }
        let st = (0...n).map { i -> S in
            let t = Float(i) / Float(n), k = (t - 0.46) / 0.54
            var w = 0.037 + 0.026 * k * k
            if t > 0.93 { let e = (t - 0.93) / 0.07; w *= sqrt(max(1 - e * e, 0.012)) }
            if t < 0.025 { w *= 0.75 + 10 * t }
            let tip = max((t - 0.85) / 0.15, 0), tail = max((0.05 - t) / 0.05, 0)
            return S(z: len * (0.5 - t), w: w, y: 0.12 * tip * tip + 0.012 * tail * tail,
                     th: 0.006 + 0.013 * max(0, 1 - pow(abs(t - 0.47) / 0.42, 2)))
        }
        func nrm(_ i: Int) -> F3 {
            let a = st[max(i - 1, 0)], b = st[min(i + 1, n)]
            return normalize(cross(F3(0, b.y + b.th - a.y - a.th, b.z - a.z), F3(1, 0, 0)) * -1)
        }
        for i in 0..<n {
            let a = st[i], b = st[i + 1]
            var na = nrm(i), nb = nrm(i + 1); if na.y < 0 { na = -na }; if nb.y < 0 { nb = -nb }
            func q(_ s: S, _ x: Float, _ y: Float, _ nn: F3, _ mat: Float) -> Vert { Vert(pos: F4(x, s.y + y, s.z, mat), nrm: F4(nn, 0)) }
            // Slightly crowned topsheet: flat centre, rolled shoulders.
            let xs: [Float] = [-1, -0.82, 0, 0.82, 1], ys: [Float] = [-0.003, 0, 0.0008, 0, -0.003], tx: [Float] = [-0.6, -0.12, 0, 0.12, 0.6]
            for k in 0..<4 {
                func c(_ s: S, _ nn: F3, _ k: Int) -> Vert { q(s, xs[k] * s.w, s.th + ys[k], normalize(nn + F3(tx[k], 0, 0)), 2) }
                let p = [c(a, na, k), c(a, na, k + 1), c(b, nb, k + 1), c(b, nb, k)]
                m.tri(p[0], p[1], p[2]); m.tri(p[0], p[2], p[3])
            }
            for s: Float in [-1, 1] {
                let N = F3(s, 0, 0)
                for (y0, y1, mat) in [(Float(0), Float(0.003), Float(3)), (0.003, -1, 5)] {
                    let ta = y1 < 0 ? a.th - 0.003 : y1, tb = y1 < 0 ? b.th - 0.003 : y1
                    let p = [q(a, s * a.w, y0, N, mat), q(b, s * b.w, y0, N, mat), q(b, s * b.w, tb, N, mat), q(a, s * a.w, ta, N, mat)]
                    m.tri(p[0], p[1], p[2]); m.tri(p[0], p[2], p[3])
                }
            }
            let D = F3(0, -1, 0), p = [q(a, -a.w, 0, D, 4), q(a, a.w, 0, D, 4), q(b, b.w, 0, D, 4), q(b, -b.w, 0, D, 4)]
            m.tri(p[0], p[1], p[2]); m.tri(p[0], p[2], p[3])
        }
        // Binding: plate, toe piece, heel piece and brake arms.
        m.box(F3(0, 0.023, 0.06), F3(0.030, 0.006, 0.25), 5, taper: 0.94)
        m.box(F3(0, 0.040, -0.125), F3(0.031, 0.014, 0.045), 5, taper: 0.75)
        m.box(F3(0, 0.062, -0.105), F3(0.026, 0.010, 0.026), 2, taper: 0.7)
        m.box(F3(-0.027, 0.054, -0.070), F3(0.006, 0.010, 0.022), 3); m.box(F3(0.027, 0.054, -0.070), F3(0.006, 0.010, 0.022), 3)
        m.box(F3(0, 0.042, 0.235), F3(0.029, 0.016, 0.055), 5, taper: 0.8)
        m.box(F3(0, 0.070, 0.225), F3(0.021, 0.018, 0.030), 2, taper: 0.65)
        m.box(F3(0, 0.088, 0.262), F3(0.014, 0.005, 0.030), 3, taper: 0.8)
        for s: Float in [-1, 1] { m.tube(F3(s * 0.040, 0.030, 0.13), F3(s * 0.047, 0.052, 0.30), 0.0035, 3) }
        return m.v
    }

    /// Conifer built from drooping branch tiers. nrm.w runs 0 at the trunk to 1 at the branch tip.
    /// `light` leaves out the undersides of the branches, for shadows and distant trees. The outline is the same.
    static func tree(seed: Int, light: Bool = false) -> [Vert] {
        var m = MeshBuilder(), r = RNG(seed); let tiers = 17, seg = 26
        m.tube(F3(0, -0.5, 0), F3(0, 1.4, 0), 0.13, 7, sides: 7)
        for t in 0..<tiers {
            let k = Float(t) / Float(tiers - 1), y = 0.75 + 6.6 * pow(k, 0.92), rad = (1.75 * pow(1 - k, 0.85) + 0.12), hh = 0.55 + 0.55 * (1 - k)
            let turn = r.next() * 6.28
            let rim = (0..<seg).map { i -> F3 in
                let g = Float(i) / Float(seg) * 2 * .pi + turn, tip = i % 2 == 0
                let q = rad * (tip ? 0.85 + 0.35 * r.next() : 0.50 + 0.12 * r.next())
                return F3(cos(g) * q, y - (tip ? 0.24 * rad : 0.05) - r.next() * 0.08, sin(g) * q)
            }
            let top = F3(0, y + hh, 0)
            for i in 0..<seg {
                let a = rim[i], b = rim[(i + 1) % seg]
                var fn = normalize(cross(b - top, a - top)); if fn.y < 0 { fn = -fn }
                func out(_ p: F3) -> F3 { normalize(fn + normalize(F3(p.x, 0.5, p.z)) * 0.6) }
                func w(_ j: Int) -> Float { j % 2 == 0 ? 1 : 0.55 }
                let va = Vert(pos: F4(a, 6), nrm: F4(out(a), w(i))), vb = Vert(pos: F4(b, 6), nrm: F4(out(b), w(i + 1)))
                m.tri(Vert(pos: F4(top, 6), nrm: F4(out((a + b) / 2), 0.05)), va, vb)
                if light { continue }
                let under = F3(0, y + hh * 0.25, 0)
                m.tri(Vert(pos: F4(under, 6), nrm: F4(0, -1, 0, 1)), Vert(pos: F4(a, 6), nrm: F4(0, -1, 0, 1)), Vert(pos: F4(b, 6), nrm: F4(0, -1, 0, 1)))
            }
        }
        return m.v
    }
    /// Start and finish gates: two posts and a banner with block letters, facing uphill.
    static func gate(_ word: String) -> [Vert] {
        let font: [Character: [Int]] = ["S": [15, 16, 16, 14, 1, 1, 30], "T": [31, 4, 4, 4, 4, 4, 4], "A": [14, 17, 17, 31, 17, 17, 17], "R": [30, 17, 17, 30, 20, 18, 17],
                                        "F": [31, 16, 16, 30, 16, 16, 16], "I": [14, 4, 4, 4, 4, 4, 14], "N": [17, 25, 21, 19, 17, 17, 17], "H": [17, 17, 17, 31, 17, 17, 17]]
        var m = MeshBuilder(); let half: Float = 12.4, px: Float = 0.17, top: Float = 6.6
        for s: Float in [-1, 1] { m.box(F3(s * half, 2.8, 0), F3(0.22, 4.0, 0.22), 10); m.box(F3(s * half, 0.7, 0), F3(0.45, 0.9, 0.45), 11) }
        m.box(F3(0, top - 0.9, 0), F3(half, 0.9, 0.12), 10); m.box(F3(0, top - 2.0, 0), F3(half, 0.2, 0.10), 11)
        var x = -Float(word.count * 6 - 1) * px / 2
        for c in word {
            for (row, bits) in font[c]!.enumerated() { for col in 0..<5 where bits & (16 >> col) != 0 {
                let a = x + Float(col) * px, b = top - 0.30 - Float(row) * px
                m.quad([F3(a, b, 0.14), F3(a, b - px, 0.14), F3(a + px, b - px, 0.14), F3(a + px, b, 0.14)], F3(0, 0, 1), 8)
            } }
            x += 6 * px
        }
        return m.v
    }
    /// A ski pole standing on its tip, 1.2 m tall.
    static func skiPole() -> [Vert] {
        var m = MeshBuilder()
        m.tube(F3(0, 0, 0), F3(0, 1.05, 0), 0.0085, 3, sides: 8); m.tube(F3(0, 0.45, 0), F3(0, 0.75, 0), 0.0095, 10, sides: 8)
        m.tube(F3(0, 0.085, 0), F3(0, 0.10, 0), 0.055, 5, sides: 12); m.tube(F3(0, 1.03, 0), F3(0, 1.18, 0), 0.017, 5, sides: 8); m.tube(F3(0, 1.18, 0), F3(0, 1.20, 0), 0.023, 10, sides: 8)
        return m.v
    }
    /// Something to slide on, along -z: a rounded bar whose top follows `Rail.Kind.height`.
    static func rail(_ k: Rail.Kind, small: Bool) -> [Vert] {
        var m = MeshBuilder(); let L = Float(k.length), n = Int(k.length * 3.5), w = Float(Rail.width(k, small: small)), deep = k == .box ? 0.20 : min(w, 0.15), foot = max(w * 1.4, 0.30), arc = 13
        func h(_ t: Float) -> Float { Float(k.height(Double(t))) }
        // Cross-section: a full round for narrow bars, and a wide one with a gently domed top for the rest.
        let ring = (0..<arc * 2).map { i -> (p: SIMD2<Float>, n: SIMD2<Float>) in
            let g = Float(i) / Float(arc * 2) * 2 * .pi, c = cos(g), s = sin(g), flat: Float = w > deep * 1.2 ? 0.55 : 1
            let x = w * (c < 0 ? -1 : 1) * pow(abs(c), flat), y = deep * (s < 0 ? -1 : 1) * pow(abs(s), flat == 1 ? 1 : 0.8)
            return (SIMD2(x, y - deep), normalize(SIMD2(c / w, s / deep)))
        }
        for i in 0..<n {
            let a = L * Float(i) / Float(n), b = L * Float(i + 1) / Float(n), ha = h(a), hb = h(b), band: Float = k.bump(Double(a + b) / 2) > 0.03 ? 8 : 10, tilt = (hb - ha) / (b - a)       // bumps are painted white
            for q in ring.indices {
                let u = ring[q], v = ring[(q + 1) % ring.count], mat: Float = u.p.y + v.p.y < -deep * 2.3 ? 5 : band
                let V = [(u, a, ha), (v, a, ha), (v, b, hb), (u, b, hb)].map { Vert(pos: F4($0.0.p.x, $0.2 + $0.0.p.y, -$0.1, mat), nrm: F4(normalize(F3($0.0.n.x, $0.0.n.y, $0.0.n.y * tilt)), 0)) }
                m.tri(V[0], V[1], V[2]); m.tri(V[0], V[2], V[3])
            }
        }
        for t in [Float(0), L] {        // domed ends
            let z: Float = t == 0 ? 1 : -1, tip = Vert(pos: F4(0, h(t) - deep, -t + z * 0.07, 3), nrm: F4(0, 0, z, 0))
            for q in ring.indices { let u = ring[q], v = ring[(q + 1) % ring.count]; m.tri(tip, Vert(pos: F4(u.p.x, h(t) + u.p.y, -t, 3), nrm: F4(normalize(F3(u.n.x, u.n.y, z)), 0)), Vert(pos: F4(v.p.x, h(t) + v.p.y, -t, 3), nrm: F4(normalize(F3(v.n.x, v.n.y, z)), 0))) }
        }
        // Splayed legs with a brace between each pair and a collar where they meet the bar.
        let count = Int(L / 3.4); for i in 0...count {
            let t = 0.5 + (L - 1.0) * Float(i) / Float(count), top = h(t) - deep * 1.6, spread = w * 0.55
            for s: Float in [-1, 1] { m.tube(F3(s * spread, top, -t), F3(s * foot, -0.9, -t), 0.032, 5, sides: 12); m.tube(F3(s * spread, top - 0.05, -t), F3(s * (spread + 0.01), top + 0.03, -t), 0.05, 3, sides: 12) }
            m.tube(F3(-(spread + foot) / 2, top * 0.45, -t), F3((spread + foot) / 2, top * 0.45, -t), 0.018, 5, sides: 8)
        }
        return m.v
    }
    /// The snow ramp onto a rail. Its top is level here; each one is tilted to run from the snow up to its rail, and carries on a little way under the snow.
    static func railRamp() -> [Vert] {
        var m = MeshBuilder(); let v = Float(Rail.mouth), e = Float(Rail.wedge) + 0.5, deep: Float = -1.8
        m.quad([F3(-v, 0, e), F3(v, 0, e), F3(v, 0, 0.02), F3(-v, 0, 0.02)], F3(0, 1, 0), 12)
        for s: Float in [-1, 1] { m.quad([F3(s * v, 0, e), F3(s * v, 0, 0.02), F3(s * (v + 0.9), deep, 0.02), F3(s * (v + 0.9), deep, e)], normalize(F3(s, 0.6, 0)), 12) }
        m.quad([F3(-v, 0, 0.02), F3(v, 0, 0.02), F3(v + 0.9, deep, -0.4), F3(-v - 0.9, deep, -0.4)], normalize(F3(0, 0.4, -1)), 12)
        return m.v
    }
    mutating func bend(_ p: [F3], _ r: Float, _ mat: Float, sides: Int = 12) { for i in 1..<p.count { tube(p[i - 1], p[i], r, mat, sides: sides) } }
    /// A chairlift chair hanging from its grip at the origin, facing +z. The seat is 2.5 m down.
    static func chair() -> [Vert] {
        var m = MeshBuilder(); let w: Float = 1.0
        // Grip: jaws round the cable, a spring barrel and two guide wheels.
        m.box(F3(0, 0.0, 0), F3(0.055, 0.075, 0.20), 5); m.box(F3(0.075, -0.02, 0), F3(0.03, 0.05, 0.12), 3); m.tube(F3(-0.10, -0.07, -0.16), F3(-0.10, -0.07, 0.16), 0.045, 3, sides: 16)
        for z: Float in [-0.24, 0.24] { m.tube(F3(-0.03, 0.05, z), F3(0.03, 0.05, z), 0.055, 5, sides: 16) }
        // The arm curves back behind the seat, then meets the frame at a bracket with bolts.
        m.bend([F3(0, -0.05, 0), F3(0, -0.25, -0.03), F3(0, -0.50, -0.14), F3(0, -0.75, -0.30), F3(0, -0.95, -0.40), F3(0, -1.20, -0.43), F3(0, -1.45, -0.43)], 0.038, 3, sides: 14)
        m.box(F3(0, -1.45, -0.42), F3(0.16, 0.055, 0.05), 5); for x: Float in [-0.11, 0.11] { m.tube(F3(x, -1.45, -0.48), F3(x, -1.45, -0.36), 0.016, 3, sides: 6) }
        // One bent tube each side runs from the top bar down the back and along under the seat.
        m.tube(F3(-w + 0.12, -1.45, -0.42), F3(w - 0.12, -1.45, -0.42), 0.032, 3, sides: 14)
        for s: Float in [-1, 1] {
            m.bend([F3(s * (w - 0.12), -1.45, -0.42), F3(s * (w - 0.03), -1.48, -0.42), F3(s * w, -1.57, -0.42), F3(s * w, -2.38, -0.36), F3(s * w, -2.50, -0.31), F3(s * w, -2.56, -0.20), F3(s * w, -2.56, 0.26)], 0.028, 3)
            m.bend([F3(s * (w - 0.02), -2.05, -0.36), F3(s * (w - 0.02), -2.10, 0.0), F3(s * (w - 0.02), -2.16, 0.40), F3(s * (w - 0.08), -2.17, 0.46)], 0.019, 3)      // safety bar arm
            m.tube(F3(s * (w + 0.03), -2.05, -0.36), F3(s * (w - 0.07), -2.05, -0.36), 0.036, 5, sides: 14)
            m.box(F3(s * (w - 0.02), -2.25, 0.02), F3(0.035, 0.018, 0.20), 5)                              // armrest
            // Footrest hanging from the bar.
            m.bend([F3(s * 0.30, -2.17, 0.46), F3(s * 0.30, -2.60, 0.58), F3(s * 0.30, -2.86, 0.62)], 0.014, 3, sides: 8); m.tube(F3(s * 0.12, -2.86, 0.62), F3(s * 0.52, -2.86, 0.62), 0.022, 5)
        }
        m.tube(F3(-w + 0.08, -2.17, 0.46), F3(w - 0.08, -2.17, 0.46), 0.021, 3, sides: 14)
        for x: Float in [-0.52, 0.52] { m.tube(F3(x - 0.27, -2.17, 0.46), F3(x + 0.27, -2.17, 0.46), 0.036, 5, sides: 16) }
        for x: Float in [-0.6, 0, 0.6] { m.tube(F3(x, -2.56, -0.26), F3(x, -2.56, 0.24), 0.018, 3, sides: 8) }
        // Padded seat and back in three places each, with a stitched gap between them.
        for i in -1...1 {
            let x = Float(i) * 0.64
            m.box(F3(x, -2.50, -0.01), F3(0.305, 0.030, 0.27), 5); m.box(F3(x, -2.455, 0.0), F3(0.295, 0.022, 0.255), 10, taper: 0.93)
            m.box(F3(x, -2.09, -0.375), F3(0.305, 0.29, 0.018), 5); m.box(F3(x, -2.09, -0.340), F3(0.290, 0.27, 0.022), 10, taper: 0.95)
        }
        m.quad([F3(-0.16, -1.86, -0.396), F3(0.16, -1.86, -0.396), F3(0.16, -2.12, -0.396), F3(-0.16, -2.12, -0.396)], F3(0, 0, -1), 8)      // number plate on the back
        return m.v
    }
    /// A rounded lump for bodies and helmets.
    mutating func blob(_ c: F3, _ r: F3, _ mat: Float, rows: Int = 10, sides: Int = 16) {
        func at(_ i: Int, _ j: Int) -> Vert { let a = Float(i) / Float(rows) * .pi, b = Float(j) / Float(sides) * 2 * .pi, n = F3(sin(a) * cos(b), cos(a), sin(a) * sin(b)); return Vert(pos: F4(c + n * r, mat), nrm: F4(normalize(n / r), 0)) }
        for i in 0..<rows { for j in 0..<sides { tri(at(i, j), at(i, j + 1), at(i + 1, j + 1)); tri(at(i, j), at(i + 1, j + 1), at(i + 1, j)) } }
    }
    mutating func limb(_ a: F3, _ b: F3, _ r: Float, _ mat: Float) { tube(a, b, r, mat, sides: 14); blob(a, F3(repeating: r), mat, rows: 7, sides: 14); blob(b, F3(repeating: r), mat, rows: 7, sides: 14) }
    /// Someone sitting on a chair, facing +z, with skis on. The origin is the seat under them. The head is separate, so it can turn.
    /// `greeter` leaves off the -x arm, which is drawn apart so it can wave.
    static func rider(greeter: Bool = false) -> [Vert] {
        var m = MeshBuilder()
        m.blob(F3(0, 0.13, -0.10), F3(0.19, 0.15, 0.17), 5); m.blob(F3(0, 0.36, -0.13), F3(0.20, 0.26, 0.145), 10, rows: 14, sides: 20)       // hips, jacket
        m.blob(F3(0, 0.53, -0.13), F3(0.215, 0.11, 0.125), 10); m.tube(F3(0, 0.56, -0.12), F3(0, 0.68, -0.11), 0.075, 5, sides: 14)             // shoulders, neck warmer
        m.tube(F3(0, 0.20, 0.032), F3(0, 0.55, 0.012), 0.007, 3, sides: 6)                                                                        // zip
        for s: Float in [-1, 1] {
            let shoulder = F3(s * 0.20, 0.52, -0.12), elbow = F3(s * 0.27, 0.30, 0.06), hand = F3(s * 0.17, 0.30, 0.36), hip = F3(s * 0.10, 0.11, -0.04), knee = F3(s * 0.12, 0.10, 0.40), ankle = F3(s * 0.13, -0.34, 0.47)
            if !greeter || s > 0 { m.limb(shoulder, elbow, 0.066, 10); m.limb(elbow, hand, 0.054, 10); m.blob(hand + F3(0, 0, 0.05), F3(0.052, 0.05, 0.068), greeter ? 8 : 5) }
            m.limb(hip, knee, 0.088, 5); m.limb(knee, ankle, 0.068, 5)
            m.tube(ankle + F3(0, 0.10, -0.01), ankle + F3(0, -0.08, 0.01), 0.078, 8, sides: 14); m.box(ankle + F3(0, -0.10, 0.06), F3(0.056, 0.045, 0.145), 8, taper: 0.85)      // boots
            for y: Float in [-0.02, 0.05] { m.box(ankle + F3(0, y, 0.075), F3(0.05, 0.008, 0.012), 5) }
            let ski = ankle + F3(0, -0.165, 0.10); m.box(ski, F3(0.044, 0.010, 0.72), 10); m.box(ski + F3(0, 0.026, -0.02), F3(0.036, 0.016, 0.17), 5)
            m.box(ski + F3(0, 0.022, 0.77), F3(0.040, 0.009, 0.07), 10); m.box(ski + F3(0, 0.055, 0.86), F3(0.028, 0.008, 0.035), 10)
        }
        for s: Float in [-1, 1] { m.tube(F3(s * 0.03 + 0.10, 0.22, 0.42), F3(s * 0.05 + 0.16, 0.05, -0.55), 0.009, 3, sides: 6) }       // poles across the lap
        return m.v
    }
    /// Upper arm, 1 long up the y axis. Scaled to fit between shoulder and elbow.
    static func upperArm() -> [Vert] { var m = MeshBuilder(); m.tube(F3(0, 0, 0), F3(0, 1, 0), 0.066, 10, sides: 14); m.blob(F3(0, 0, 0), F3(0.066, 0.24, 0.066), 10); m.blob(F3(0, 1, 0), F3(0.066, 0.24, 0.066), 10); return m.v }
    /// Forearm up the y axis with a gloved hand, palm facing +x: open for a wave, or two fingers up in a V.
    static func forearm(peace: Bool) -> [Vert] {
        var m = MeshBuilder(); m.tube(F3(0, 0, 0), F3(0, 0.25, 0), 0.052, 10, sides: 14); m.blob(F3(0, 0, 0), F3(repeating: 0.054), 10); m.tube(F3(0, 0.235, 0), F3(0, 0.275, 0), 0.047, 5, sides: 14)
        m.blob(F3(0, 0.325, 0), F3(0.024, 0.058, 0.048), 8)
        func finger(_ a: F3, _ b: F3) { m.limb(a, b, 0.0135, 8) }
        for (i, z) in [Float(-0.036), -0.012, 0.012, 0.036].enumerated() {
            let root = F3(0, 0.365, z)
            if peace {
                if i == 1 || i == 2 { finger(root, root + F3(0, 0.105, z * 2.6)) } else { finger(root, root + F3(0.034, 0.014, 0)); finger(root + F3(0.034, 0.014, 0), root + F3(0.036, -0.030, 0)) }
            } else { finger(root, root + F3(0, i == 0 || i == 3 ? 0.072 : 0.092, z * 0.9)) }
        }
        if peace { finger(F3(0.012, 0.315, 0.040), F3(0.044, 0.350, 0.004)) } else { finger(F3(0.006, 0.315, 0.036), F3(0.012, 0.362, 0.088)) }
        return m.v
    }
    /// Helmet, goggles and face covering. The origin is the top of the neck.
    static func riderHead() -> [Vert] {
        var m = MeshBuilder()
        m.blob(F3(0, 0.12, 0), F3(0.108, 0.125, 0.128), 10, rows: 14, sides: 22); m.blob(F3(0, 0.055, 0.035), F3(0.082, 0.085, 0.092), 5)
        m.blob(F3(0, 0.115, 0.075), F3(0.088, 0.044, 0.066), 5); m.blob(F3(0, 0.115, 0.088), F3(0.078, 0.034, 0.060), 3); m.tube(F3(-0.112, 0.11, 0.0), F3(0.112, 0.11, 0.0), 0.030, 5, sides: 12)
        for x: Float in [-0.05, 0, 0.05] { m.box(F3(x, 0.232 - abs(x) * 0.25, 0.01), F3(0.009, 0.010, 0.055), 5) }
        return m.v
    }
    /// A lift tower. The origin is at cable height, between the two cables.
    static func liftTower() -> [Vert] {
        var m = MeshBuilder(); m.tube(F3(0, -16, 0), F3(0, -5, 0), 0.30, 10, sides: 22); m.tube(F3(0, -5, 0), F3(0, 0.55, 0), 0.24, 10, sides: 22)
        for y: Float in [-10, -5] { m.tube(F3(0, y - 0.05, 0), F3(0, y + 0.05, 0), 0.40, 5, sides: 22); for i in 0..<10 { let g = Float(i) / 10 * 2 * .pi; m.tube(F3(cos(g) * 0.35, y - 0.09, sin(g) * 0.35), F3(cos(g) * 0.35, y + 0.09, sin(g) * 0.35), 0.02, 3, sides: 6) } }
        // Ladder up the back, and a number board on the front.
        for s: Float in [-1, 1] { m.tube(F3(s * 0.19, -14, 0.42), F3(s * 0.19, 0.9, 0.42), 0.018, 3, sides: 6) }
        for i in 0..<48 { let y = -13.8 + 0.3 * Float(i); m.tube(F3(-0.19, y, 0.42), F3(0.19, y, 0.42), 0.012, 3, sides: 5) }
        m.box(F3(0, -3.2, -0.30), F3(0.34, 0.34, 0.02), 8); m.box(F3(0, -3.2, -0.325), F3(0.27, 0.27, 0.005), 10)
        // Crossarm with braces, and a walkway with a rail beside each row of wheels.
        m.box(F3(0, 0.52, 0), F3(2.45, 0.12, 0.13), 10); m.box(F3(0, 0.66, 0), F3(2.45, 0.02, 0.17), 5)
        for s: Float in [-1, 1] {
            m.tube(F3(s * 0.18, -0.75, 0), F3(s * 1.45, 0.42, 0), 0.06, 10)
            m.box(F3(s * 2, 0.36, 0), F3(0.05, 0.06, 0.95), 5); m.tube(F3(s * 2, 0.36, 0), F3(s * 2, 0.50, 0), 0.07, 3)
            for i in 0..<6 {
                let z = -0.85 + 0.34 * Float(i)
                m.tube(F3(s * 2 - 0.055, 0.17, z), F3(s * 2 + 0.055, 0.17, z), 0.145, 5, sides: 20); m.tube(F3(s * 2 - 0.065, 0.17, z), F3(s * 2 + 0.065, 0.17, z), 0.065, 3, sides: 12)
                m.box(F3(s * 2 + 0.08, 0.27, z), F3(0.012, 0.11, 0.03), 3)
            }
            m.box(F3(s * 2.55, -0.10, 0), F3(0.22, 0.02, 1.15), 3)
            for z: Float in [-1.1, 0, 1.1] { m.tube(F3(s * 2.75, -0.10, z), F3(s * 2.75, 0.85, z), 0.016, 3, sides: 6) }
            for y: Float in [0.40, 0.85] { m.tube(F3(s * 2.75, y, -1.1), F3(s * 2.75, y, 1.1), 0.016, 3, sides: 6) }
            m.tube(F3(s * 2.45, 0.42, 0), F3(s * 2.60, -0.10, 0), 0.03, 5)
        }
        m.box(F3(0, 0.95, 0), F3(0.05, 0.30, 0.05), 5); m.tube(F3(0, 1.20, 0), F3(0, 1.32, 0.0), 0.12, 8, sides: 14)       // lamp
        return m.v
    }
    static func cable() -> [Vert] { var m = MeshBuilder(); m.tube(F3(0, 0, 0), F3(0, 0, 1), 0.024, 5, sides: 8); return m.v }
    /// The top station: a spoked wheel the cable turns around, a motor house, a hut with windows, and lights.
    static func liftStation() -> [Vert] {
        var m = MeshBuilder(); let n = 40
        for i in 0..<n { let a = Float(i) / Float(n) * 2 * .pi, b = Float(i + 1) / Float(n) * 2 * .pi; m.tube(F3(cos(a) * 1.95, 0, sin(a) * 1.95), F3(cos(b) * 1.95, 0, sin(b) * 1.95), 0.085, 10, sides: 10) }
        for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; m.tube(F3(cos(a) * 0.3, 0, sin(a) * 0.3), F3(cos(a) * 1.9, 0, sin(a) * 1.9), 0.05, 3) }
        m.tube(F3(0, -0.16, 0), F3(0, 0.16, 0), 0.38, 5, sides: 22); m.tube(F3(0, -9, 0), F3(0, 0.9, 0), 0.36, 5, sides: 20)
        // Rounded housing: stacked slabs, a white stripe, and snow lying on top.
        m.box(F3(0, 1.10, 0.5), F3(2.9, 0.28, 3.3), 10, taper: 0.97); m.box(F3(0, 1.45, 0.5), F3(2.8, 0.09, 3.2), 8); m.box(F3(0, 1.72, 0.5), F3(2.7, 0.20, 3.1), 10, taper: 0.86); m.box(F3(0, 1.99, 0.5), F3(2.35, 0.09, 2.7), 12, taper: 0.88)
        for i in 0..<7 { m.box(F3(-1.8 + 0.6 * Float(i), 1.10, -2.80), F3(0.20, 0.035, 0.03), 5) }
        for s: Float in [-1, 1] { m.box(F3(s * 2.6, 0.75, -2.6), F3(0.12, 0.08, 0.10), 8); m.tube(F3(s * 2.55, -9, 3.2), F3(s * 2.55, 0.9, 3.2), 0.15, 5, sides: 14); m.tube(F3(s * 2.55, -1.6, 3.2), F3(s * 1.2, 0.8, 3.2), 0.07, 5) }
        // The operator's hut stands off to the side, on the snow.
        let c = F3(6.2, -4.4, 1.0); m.box(c, F3(1.3, 1.35, 1.3), 7); m.box(c + F3(0, 1.50, 0), F3(1.65, 0.13, 1.65), 5); m.box(c + F3(0, 1.72, 0), F3(1.6, 0.13, 1.6), 12, taper: 0.86)
        m.box(c + F3(0, 0.30, -1.31), F3(0.80, 0.45, 0.02), 8); m.box(c + F3(0, 0.30, -1.335), F3(0.72, 0.38, 0.01), 2); m.box(c + F3(0, 0.30, -1.345), F3(0.02, 0.40, 0.01), 8)
        m.box(c + F3(-1.31, -0.25, 0.3), F3(0.02, 0.95, 0.42), 10)
        for i in 0..<6 { m.box(c + F3(0, -1.2 + 0.42 * Float(i), 0), F3(1.33, 0.02, 1.33), 5) }
        return m.v
    }
    static func pole() -> [Vert] {
        var m = MeshBuilder(); m.tube(F3(0, -0.4, 0), F3(0, 1.62, 0), 0.022, 8)
        for i in 0..<10 {
            let a = 0.03 + 0.078 * Float(i), b = a + 0.078
            m.quad([F3(a, 1.0, 0), F3(b, 1.0, 0), F3(b, 1.54, 0), F3(a, 1.54, 0)], F3(0, 0, 1), 9)
        }
        return m.v
    }
}
