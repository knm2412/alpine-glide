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

    /// Half the width of a snowboard, `z` metres from its middle, and how far the end has curled up.
    static func boardShape(_ z: Float) -> (w: Float, y: Float) {
        let k = abs(z) / 0.60, e = max((abs(z) - 0.60) / 0.18, 0), r = max((abs(z) - 0.55) / 0.23, 0)
        return ((0.125 + 0.023 * min(k * k, 1)) * sqrt(max(1 - e * e, 0)), 0.085 * r * r)
    }
    /// A 1.56 m twin-tip snowboard with two strap bindings, feet turned out like a duck. Its nose points to -z.
    static func board() -> [Vert] {
        var m = MeshBuilder(); let n = 88
        let zs = (0...n).map { i -> Float in -0.78 * cos(Float(i) / Float(n) * .pi) }      // closer together at the round ends
        func th(_ z: Float) -> Float { 0.007 + 0.004 * max(0, 1 - pow(abs(z) / 0.55, 2)) }
        func nrm(_ z: Float) -> F3 { let s = (boardShape(z + 0.002).y + th(z + 0.002) - boardShape(z - 0.002).y - th(z - 0.002)) / 0.004; return normalize(F3(0, 1, -s)) }
        for i in 0..<n {
            let a = zs[i], b = zs[i + 1], A = boardShape(a), B = boardShape(b), na = nrm(a), nb = nrm(b)
            func q(_ z: Float, _ x: Float, _ y: Float, _ nn: F3, _ mat: Float) -> Vert { Vert(pos: F4(x, boardShape(z).y + y, z, mat), nrm: F4(nn, 0)) }
            let xs: [Float] = [-1, -0.93, 0, 0.93, 1], ys: [Float] = [-0.003, 0, 0.0008, 0, -0.003], tx: [Float] = [-0.6, -0.06, 0, 0.06, 0.6]
            for k in 0..<4 {
                func c(_ z: Float, _ w: Float, _ nn: F3, _ k: Int) -> Vert { q(z, xs[k] * w, th(z) + ys[k], normalize(nn + F3(tx[k], 0, 0)), 22) }
                let p = [c(a, A.w, na, k), c(a, A.w, na, k + 1), c(b, B.w, nb, k + 1), c(b, B.w, nb, k)]
                m.tri(p[0], p[1], p[2]); m.tri(p[0], p[2], p[3])
            }
            for s: Float in [-1, 1] {      // steel edge below, sidewall above, following the curve of the outline
                let N = normalize(F3(s * (b - a), 0, -(B.w - A.w)))
                for (y0, ta, tb, mat) in [(Float(0), Float(0.003), Float(0.003), Float(3)), (0.003, th(a) - 0.003, th(b) - 0.003, 5)] {
                    let p = [q(a, s * A.w, y0, N, mat), q(b, s * B.w, y0, N, mat), q(b, s * B.w, tb, N, mat), q(a, s * A.w, ta, N, mat)]
                    m.tri(p[0], p[1], p[2]); m.tri(p[0], p[2], p[3])
                }
            }
            let D = F3(0, -1, 0), p = [q(a, -A.w, 0, D, 4), q(a, A.w, 0, D, 4), q(b, B.w, 0, D, 4), q(b, -B.w, 0, D, 4)]
            m.tri(p[0], p[1], p[2]); m.tri(p[0], p[2], p[3])
        }
        for s: Float in [-1, 1] {
            // Built with the toe towards +x, then turned and set down.
            var b = MeshBuilder()
            b.box(F3(0.005, 0.018, 0), F3(0.118, 0.007, 0.050), 5, taper: 0.95)                               // baseplate
            b.box(F3(0.088, 0.028, 0), F3(0.032, 0.005, 0.045), 23, taper: 0.9)                               // toe pad
            b.box(F3(-0.060, 0.028, 0), F3(0.045, 0.005, 0.040), 23, taper: 0.9)
            for k: Float in [-1, 1] { b.box(F3(-0.045, 0.042, k * 0.052), F3(0.070, 0.022, 0.005), 5, taper: 0.8) }    // side rails
            for (x, h, half, mat) in [(Float(-0.012), Float(0.112), Float(0.024), Float(5)), (0.078, 0.070, 0.017, 5)] {      // padded ankle and toe straps
                for i in 0..<10 {
                    func at(_ i: Int, _ x: Float, _ o: Float) -> F3 { let g = Float(i) / 10 * .pi; return F3(x + 0.022 * sin(g), 0.030 + sin(g) * (h - 0.030 + o), -cos(g) * (0.055 + o)) }
                    let g = (Float(i) + 0.5) / 10 * .pi, nn = normalize(F3(0, sin(g), -cos(g)))
                    b.quad([at(i, x - half, 0), at(i, x + half, 0), at(i + 1, x + half, 0), at(i + 1, x - half, 0)], nn, mat)
                    b.quad([at(i, x - half * 0.45, 0.004), at(i, x + half * 0.45, 0.004), at(i + 1, x + half * 0.45, 0.004), at(i + 1, x - half * 0.45, 0.004)], nn, 23)
                }
                b.box(F3(x + 0.010, h * 0.62, 0.062), F3(half * 0.7, 0.014, 0.006), 3, taper: 0.8)             // ratchet
            }
            let turn = simd_quatf(angle: s * 0.26, axis: F3(0, 1, 0)), o = F3(-0.004, 0, s * 0.27)
            m.v += b.v.map { Vert(pos: F4(turn.act($0.pos.xyz) + o, $0.pos.w), nrm: F4(turn.act($0.nrm.xyz), $0.nrm.w)) }
        }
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
        var m = MeshBuilder(); let v = Float(Rail.mouth), e = Float(Rail.wedge), deep: Float = -5, o: Float = 2.4
        // Rounded shoulders run far down on every side, so no slope or hollow can leave a gap underneath.
        m.quad([F3(-v, 0, e), F3(v, 0, e), F3(v, 0, 0.02), F3(-v, 0, 0.02)], F3(0, 1, 0), 12)
        let lip: Float = 1.6
        m.quad([F3(-v, 0, e), F3(v, 0, e), F3(v, -0.45, e + lip), F3(-v, -0.45, e + lip)], normalize(F3(0, 1, 0.28)), 12)
        m.quad([F3(-v, -0.45, e + lip), F3(v, -0.45, e + lip), F3(v, deep, e + lip + o), F3(-v, deep, e + lip + o)], normalize(F3(0, 0.6, 1)), 12)
        for s: Float in [-1, 1] {
            let a = F3(s * v, 0, e), b = F3(s * v, 0, 0.02), a1 = F3(s * (v + 0.35), -0.14, e), b1 = F3(s * (v + 0.35), -0.14, 0.02), a2 = F3(s * (v + o), deep, e), b2 = F3(s * (v + o), deep, 0.02)
            m.quad([a, b, b1, a1], normalize(F3(s * 0.4, 1, 0)), 12); m.quad([a1, b1, b2, a2], normalize(F3(s, 0.55, 0)), 12)
            m.quad([a, F3(s * v, -0.45, e + lip), F3(s * (v + 0.35), -0.55, e + lip), a1], normalize(F3(s * 0.4, 1, 0.2)), 12); m.quad([a1, F3(s * (v + 0.35), -0.55, e + lip), F3(s * (v + o), deep, e + lip + o), a2], normalize(F3(s, 0.55, 0.2)), 12)
        }
        m.quad([F3(-v, 0, 0.02), F3(v, 0, 0.02), F3(v + o, deep, -0.5), F3(-v - o, deep, -0.5)], normalize(F3(0, 0.4, -1)), 12)
        return m.v
    }
    mutating func bend(_ p: [F3], _ r: Float, _ mat: Float, sides: Int = 12) { for i in 1..<p.count { tube(p[i - 1], p[i], r, mat, sides: sides) } }
    /// A chairlift chair hanging from its grip at the origin, facing +z. The seat is 2.5 m down.
    /// A soft block: a rounded box, puffed up in the middle. `e` runs from 0.2, nearly square, to 1, an egg.
    mutating func pillow(_ c: F3, _ h: F3, _ mat: Float, e: Float = 0.42, rows: Int, sides: Int, param: Float = 0) {
        func q(_ v: Float) -> Float { (v < 0 ? -1 : 1) * pow(abs(v), e) }
        func at(_ i: Int, _ j: Int) -> Vert {
            let a = Float(i) / Float(rows) * .pi, b = Float(j % sides) / Float(sides) * 2 * .pi, p = F3(q(sin(a)) * q(cos(b)), q(cos(a)), q(sin(a)) * q(sin(b)))
            func g(_ v: Float) -> Float { (v < 0 ? -1 : 1) * pow(abs(v), 2 / e - 1) }
            return Vert(pos: F4(c + p * h, mat), nrm: F4(normalize(F3(g(p.x), g(p.y), g(p.z)) / h + F3(0, 1e-5, 0)), param))
        }
        for i in 0..<rows { for j in 0..<sides { tri(at(i, j), at(i, j + 1), at(i + 1, j + 1)); tri(at(i, j), at(i + 1, j + 1), at(i + 1, j)) } }
    }
    /// A chair without its safety bar. `fine` is for chairs close by.
    static func chair(fine: Bool) -> [Vert] {
        var m = MeshBuilder(); let w: Float = 1.0, k = fine ? 6 : 2, n = fine ? 18 : 8, R = fine ? 16 : 6, S = fine ? 28 : 12
        func r(_ a: Float, _ b: Float? = nil) -> SIMD2<Float> { SIMD2(a, b ?? a) }
        // Grip: a rounded clamp on the cable, its spring barrel and two rubber wheels.
        m.pillow(F3(0, 0, 0), F3(0.065, 0.085, 0.22), 5, e: 0.5, rows: R, sides: S); m.pillow(F3(0.085, -0.02, 0), F3(0.035, 0.055, 0.13), 3, e: 0.5, rows: R / 2, sides: S / 2)
        m.sweep([F3(-0.10, -0.07, -0.17), F3(-0.10, -0.07, 0.17)], [r(0.045), r(0.045)], 3, steps: 2, sides: n)
        for z: Float in [-0.25, 0.25] { m.pillow(F3(0, 0.055, z), F3(0.035, 0.062, 0.062), 5, e: 0.7, rows: R / 2, sides: S / 2) }
        // One smooth arm curves back behind the seat to a rubber joint.
        m.sweep([F3(0, -0.05, 0), F3(0, -0.30, -0.02), F3(0, -0.62, -0.20), F3(0, -0.95, -0.42), F3(0, -1.25, -0.50), F3(0, -1.50, -0.49)], [r(0.042), r(0.042), r(0.044), r(0.046), r(0.050), r(0.054)], 3, steps: k + 1, sides: n)
        m.pillow(F3(0, -1.50, -0.48), F3(0.17, 0.075, 0.075), 5, e: 0.6, rows: R, sides: S)
        // The frame is a single loop of tube with wide, soft corners.
        for s: Float in [-1, 1] {
            m.sweep([F3(0, -1.50, -0.47), F3(s * 0.45, -1.50, -0.47), F3(s * 0.84, -1.52, -0.47), F3(s * 1.00, -1.68, -0.47), F3(s * 1.02, -2.05, -0.45), F3(s * 1.02, -2.38, -0.40), F3(s * 1.00, -2.57, -0.26), F3(s * 0.98, -2.60, 0.02), F3(s * 0.90, -2.60, 0.24), F3(s * 0.70, -2.60, 0.28), F3(0, -2.60, 0.28)],
                    .init(repeating: r(0.034), count: 11), 3, steps: k, sides: n, across: normalize(F3(0.35, 0.55, 0.75)))
            // Armrest: a padded roll on a curved bracket.
            m.sweep([F3(s * 1.01, -2.40, -0.34), F3(s * 1.03, -2.27, -0.20), F3(s * 1.03, -2.24, 0.04), F3(s * 1.01, -2.36, 0.16), F3(s * 0.99, -2.58, 0.14)], .init(repeating: r(0.018), count: 5), 3, steps: k, sides: n / 2)
            m.pillow(F3(s * 1.03, -2.205, -0.07), F3(0.050, 0.034, 0.21), 20, e: 0.6, rows: R, sides: S, param: 2)
            m.pillow(F3(s * 1.02, -2.05, -0.40), F3(0.055, 0.065, 0.065), 5, e: 0.7, rows: R / 2, sides: S / 2)        // the bar's hinge
        }
        for x: Float in [-0.6, 0, 0.6] { m.sweep([F3(x, -2.60, 0.27), F3(x, -2.60, -0.10), F3(x, -2.55, -0.36), F3(x, -2.30, -0.44)], .init(repeating: r(0.020), count: 4), 3, steps: k, sides: n / 2) }
        // A moulded shell behind, then three deep seats: a thick cushion with a rolled front edge, a back of soft rolls and a headrest.
        m.pillow(F3(0, -2.10, -0.435), F3(0.965, 0.34, 0.045), 5, e: 0.30, rows: R, sides: S * 2)
        m.pillow(F3(0, -2.545, -0.03), F3(0.955, 0.035, 0.29), 5, e: 0.30, rows: R, sides: S * 2)
        for i in -1...1 {
            let x = Float(i) * 0.635
            m.pillow(F3(x, -2.470, -0.045), F3(0.312, 0.058, 0.275), 20, e: 0.46, rows: R + 4, sides: S + 8, param: 1)
            m.pillow(F3(x, -2.478, 0.235), F3(0.306, 0.056, 0.060), 20, e: 0.55, rows: R, sides: S)
            for q in 0..<4 { let y = -2.350 + 0.135 * Float(q), back = -0.352 - 0.012 * Float(q) + (q == 0 ? 0.012 : 0); m.pillow(F3(x, y, back), F3(0.306, 0.076, 0.066), 20, e: 0.58, rows: R, sides: S, param: 3) }
            m.pillow(F3(x, -1.755, -0.405), F3(0.215, 0.080, 0.062), 20, e: 0.62, rows: R, sides: S)
            for s: Float in [-0.10, 0.10] { m.tube(F3(x + s, -1.90, -0.43), F3(x + s, -1.76, -0.43), 0.012, 3, sides: 8) }
            // Piping round the cushion.
            if fine {
                let h = SIMD2<Float>(0.314, 0.277), ring: [F3] = (0..<24).map { let a = Float($0) / 24 * 2 * .pi, c = cos(a), d = sin(a); return F3(x + (c < 0 ? -1 : 1) * pow(abs(c), 0.46) * h.x, -2.470, -0.045 + (d < 0 ? -1 : 1) * pow(abs(d), 0.46) * h.y) }
                m.sweep(ring, .init(repeating: r(0.0075), count: 24), 5, steps: 2, sides: 8, across: F3(0, 1, 0), closed: true)
            }
        }
        // Number plate, with rounded corners, and two reflectors.
        m.pillow(F3(0, -1.99, -0.482), F3(0.17, 0.13, 0.008), 8, e: 0.25, rows: R, sides: S)
        for s: Float in [-1, 1] { m.pillow(F3(s * 0.72, -2.02, -0.480), F3(0.055, 0.055, 0.012), 10, e: 0.8, rows: R / 2, sides: S / 2) }
        return m.v
    }
    /// The safety bar with its foam grips and footrests. Its hinge is at the origin, so it can swing up over the seats.
    static func chairBar() -> [Vert] {
        var m = MeshBuilder(); let o = F3(0, 2.05, 0.40)
        func r(_ a: Float) -> SIMD2<Float> { SIMD2(a, a) }
        m.sweep([F3(-1.02, -2.05, -0.40), F3(-1.01, -2.08, -0.05), F3(-0.99, -2.14, 0.30), F3(-0.90, -2.17, 0.47), F3(-0.70, -2.17, 0.50), F3(0, -2.17, 0.50), F3(0.70, -2.17, 0.50), F3(0.90, -2.17, 0.47), F3(0.99, -2.14, 0.30), F3(1.01, -2.08, -0.05), F3(1.02, -2.05, -0.40)].map { $0 + o }, .init(repeating: r(0.021), count: 11), 3, steps: 6, sides: 14, across: F3(0, 1, 0))
        for x: Float in [-0.55, 0, 0.55] { m.pillow(F3(x, -2.17, 0.50) + o, F3(0.235, 0.040, 0.040), 5, e: 0.55, rows: 12, sides: 18); for s: Float in [-1, 1] { m.pillow(F3(x + s * 0.215, -2.17, 0.50) + o, F3(0.012, 0.044, 0.044), 20, e: 0.7, rows: 8, sides: 16) } }
        for s: Float in [-1, 1] {
            m.sweep([F3(s * 0.30, -2.17, 0.50), F3(s * 0.30, -2.42, 0.56), F3(s * 0.30, -2.70, 0.63), F3(s * 0.30, -2.87, 0.64)].map { $0 + o }, .init(repeating: r(0.016), count: 4), 3, steps: 5, sides: 12)
            m.pillow(F3(s * 0.32, -2.88, 0.64) + o, F3(0.235, 0.028, 0.034), 5, e: 0.55, rows: 12, sides: 18)
        }
        return m.v
    }
    /// A rounded lump for bodies and helmets.
    mutating func blob(_ c: F3, _ r: F3, _ mat: Float, rows: Int = 10, sides: Int = 16, param: Float = 0) {
        func at(_ i: Int, _ j: Int) -> Vert { let a = Float(i) / Float(rows) * .pi, b = Float(j) / Float(sides) * 2 * .pi, n = F3(sin(a) * cos(b), cos(a), sin(a) * sin(b)); return Vert(pos: F4(c + n * r, mat), nrm: F4(normalize(n / r), param)) }
        for i in 0..<rows { for j in 0..<sides { tri(at(i, j), at(i, j + 1), at(i + 1, j + 1)); tri(at(i, j), at(i + 1, j + 1), at(i + 1, j)) } }
    }
    mutating func limb(_ a: F3, _ b: F3, _ r: Float, _ mat: Float) { tube(a, b, r, mat, sides: 14); blob(a, F3(repeating: r), mat, rows: 7, sides: 14); blob(b, F3(repeating: r), mat, rows: 7, sides: 14) }
    /// A smooth tube through some points, with its own width and depth at each. The parameter is the distance along, for the fabric.
    mutating func sweep(_ p: [F3], _ r: [SIMD2<Float>], _ mat: Float, steps: Int, sides: Int, across: F3 = F3(1, 0, 0), from: Float = 0, closed: Bool = false, tone: ((Float) -> Float)? = nil) {
        let n = p.count, spans = closed ? n : n - 1
        func pick<T>(_ a: [T], _ i: Int) -> T { closed ? a[(i + n) % n] : a[min(max(i, 0), n - 1)] }
        func curve(_ i: Int, _ t: Float) -> (F3, SIMD2<Float>) {
            let a = pick(p, i - 1), b = pick(p, i), c = pick(p, i + 1), d = pick(p, i + 2), u = t * t, v = u * t
            let q0: F3 = b * 2 + (c - a) * t, k1: F3 = a * 2 - b * 5, k2: F3 = c * 4 - d, k3: F3 = (b - c) * 3, k4: F3 = d - a
            let at: F3 = (q0 + (k1 + k2) * u + (k3 + k4) * v) * 0.5, r0: SIMD2<Float> = pick(r, i), r1: SIMD2<Float> = pick(r, i + 1), e: Float = u * (3 - 2 * t)
            return (at, r0 + (r1 - r0) * e)
        }
        var rows: [[Vert]] = [], along = from, last: F3?
        for k in 0...(spans * steps) {
            let i = min(k / steps, spans - 1), t = Float(k - i * steps) / Float(steps), (c, w) = curve(i, t), dir = normalize(curve(i, min(t + 0.05, 1)).0 - curve(i, max(t - 0.05, 0)).0)
            if let l = last { along += length(c - l) }; last = c
            let z = normalize(cross(across, dir)), x = cross(dir, z), mark = tone.map { $0(along) } ?? along
            rows.append((0...sides).map { let g = Float($0) / Float(sides) * 2 * .pi, a = x * cos(g), b = z * sin(g); return Vert(pos: F4(c + a * w.x + b * w.y, mat), nrm: F4(normalize(a / w.x + b / w.y), mark)) })
        }
        for k in 1..<rows.count { for q in 0..<sides { tri(rows[k - 1][q], rows[k - 1][q + 1], rows[k][q + 1]); tri(rows[k - 1][q], rows[k][q + 1], rows[k][q]) } }
    }
    /// A reindeer without its legs, facing +z with the snow at y = 0. Material 24: 0 is coat, 1 pale fur, 2 antler.
    static func reindeer() -> [Vert] {
        var m = MeshBuilder(); func w(_ a: Float, _ b: Float? = nil) -> SIMD2<Float> { SIMD2(a, b ?? a) }
        m.sweep([F3(0, 1.00, -0.80), F3(0, 1.00, -0.74), F3(0, 1.00, -0.58), F3(0, 0.98, -0.25), F3(0, 0.96, 0.12), F3(0, 1.00, 0.42), F3(0, 1.06, 0.60), F3(0, 1.08, 0.66)], [w(0.02), w(0.13, 0.15), w(0.215, 0.245), w(0.235, 0.275), w(0.235, 0.295), w(0.190, 0.265), w(0.11, 0.17), w(0.02)], 24, steps: 6, sides: 26, tone: { max(0, 1 - $0 * 7) })
        // A thick pale mane down the front of the neck.
        m.sweep([F3(0, 0.98, 0.34), F3(0, 1.10, 0.58), F3(0, 1.26, 0.76), F3(0, 1.42, 0.90), F3(0, 1.50, 0.97)], [w(0.13, 0.20), w(0.125, 0.19), w(0.095, 0.135), w(0.080, 0.100), w(0.05)], 24, steps: 6, sides: 22, tone: { min(0.25 + $0 * 1.6, 0.85) })
        m.blob(F3(0, 1.02, 0.60), F3(0.085, 0.17, 0.10), 24, param: 1)
        m.sweep([F3(0, 1.52, 0.88), F3(0, 1.525, 0.92), F3(0, 1.515, 1.02), F3(0, 1.465, 1.16), F3(0, 1.415, 1.29), F3(0, 1.400, 1.35), F3(0, 1.398, 1.37)], [w(0.02), w(0.075, 0.080), w(0.088, 0.098), w(0.064, 0.074), w(0.050, 0.054), w(0.036, 0.040), w(0.01)], 24, steps: 5, sides: 20, tone: { $0 > 0.40 ? 0.7 : 0.1 })
        m.blob(F3(0, 1.415, 1.355), F3(0.030, 0.022, 0.022), 5); m.blob(F3(0, 1.05, -0.83), F3(0.05, 0.10, 0.05), 24, param: 1)
        for s: Float in [-1, 1] {
            func p(_ x: Float, _ y: Float, _ z: Float) -> F3 { F3(s * x, y, z) }
            m.blob(p(0.074, 1.530, 1.055), F3(0.014, 0.017, 0.018), 5); m.sweep([p(0.06, 1.565, 0.93), p(0.12, 1.60, 0.91), p(0.19, 1.605, 0.89), p(0.215, 1.60, 0.885)], [w(0.022, 0.030), w(0.020, 0.042), w(0.014, 0.030), w(0.003)], 24, steps: 5, sides: 12, tone: { _ in 0.35 })
            func horn(_ q: [F3], _ a: Float, _ b: Float) { m.sweep(q, q.indices.map { w(a + (b - a) * Float($0) / Float(q.count - 1)) }, 24, steps: 6, sides: 9, tone: { _ in 2 }); m.blob(q.last!, F3(repeating: b), 24, rows: 5, sides: 9, param: 2) }
            horn([p(0.040, 1.58, 0.96), p(0.10, 1.74, 0.88), p(0.22, 1.94, 0.74), p(0.31, 2.16, 0.72), p(0.30, 2.36, 0.84), p(0.24, 2.48, 0.98)], 0.024, 0.009)
            horn([p(0.055, 1.63, 0.94), p(0.075, 1.68, 1.06), p(0.060, 1.76, 1.18)], 0.016, 0.008); horn([p(0.14, 1.80, 0.84), p(0.19, 1.86, 0.98), p(0.20, 1.98, 1.09)], 0.015, 0.007)
            horn([p(0.30, 2.12, 0.72), p(0.35, 2.20, 0.62), p(0.37, 2.31, 0.56)], 0.014, 0.007); horn([p(0.31, 2.30, 0.80), p(0.37, 2.40, 0.80), p(0.39, 2.50, 0.84)], 0.012, 0.006); horn([p(0.27, 2.42, 0.91), p(0.31, 2.52, 0.97), p(0.31, 2.61, 1.04)], 0.011, 0.006)
        }
        return m.v
    }
    /// Half a leg, hanging from the joint at the origin.
    static func reindeerLeg(upper: Bool) -> [Vert] {
        var m = MeshBuilder(); func w(_ a: Float, _ b: Float? = nil) -> SIMD2<Float> { SIMD2(a, b ?? a) }
        if upper { m.sweep([F3(0, 0.12, 0), F3(0, 0.05, 0), F3(0, -0.14, 0), F3(0, -0.34, -0.005), F3(0, -0.47, 0)], [w(0.03), w(0.080, 0.125), w(0.068, 0.095), w(0.044, 0.056), w(0.040, 0.044)], 24, steps: 5, sides: 14, tone: { _ in 0 }); m.blob(F3(0, -0.46, 0), F3(repeating: 0.042), 24) }
        else {
            m.sweep([F3(0, 0, 0), F3(0, -0.12, 0), F3(0, -0.34, -0.005), F3(0, -0.42, 0.01)], [w(0.038, 0.042), w(0.029, 0.033), w(0.027, 0.030), w(0.036, 0.040)], 24, steps: 5, sides: 12, tone: { min($0 * 1.6, 0.6) })
            m.sweep([F3(0, -0.41, 0.01), F3(0, -0.45, 0.025), F3(0, -0.495, 0.04)], [w(0.036, 0.040), w(0.042, 0.052), w(0.048, 0.064)], 5, steps: 3, sides: 12)
        }
        return m.v
    }
    // Clothes and skin: 13 quilted jacket (10 is added to the parameter for the dark panels), 14 skin, 15 hair, 16 goggle lens, 17 trousers.
    /// Someone sitting on a chair, facing +z, with skis on. The origin is the seat under them. The head is separate, so it can turn.
    /// `greeter` is the person next to you: finer, and without the -x arm, which is drawn apart so it can wave.
    static func rider(greeter: Bool = false, standing: Bool = false) -> [Vert] {
        var m = MeshBuilder(); let k = greeter ? 8 : 3, n = greeter ? 40 : 14
        func w(_ a: Float, _ b: Float? = nil) -> SIMD2<Float> { SIMD2(a, b ?? a) }
        // Jacket: hem, waist, chest, shoulders and a stand-up collar.
        if standing { m.sweep([F3(0, -0.10, -0.085), F3(0, 0.02, -0.09), F3(0, 0.12, -0.096)], [w(0.204, 0.188), w(0.196, 0.174), w(0.178, 0.150)], 13, steps: k, sides: n, from: 0.3) }       // the jacket hangs lower on your feet
        m.sweep([F3(0, 0.03, -0.09), F3(0, 0.10, -0.095), F3(0, 0.22, -0.11), F3(0, 0.36, -0.125), F3(0, 0.47, -0.13), F3(0, 0.545, -0.128), F3(0, 0.590, -0.12), F3(0, 0.640, -0.114)],
                [w(0.180, 0.150), w(0.176, 0.148), w(0.164, 0.134), w(0.180, 0.138), w(0.182, 0.122), w(0.145, 0.102), w(0.086, 0.084), w(0.078, 0.082)], 13, steps: k, sides: n, tone: { $0 > 0.46 ? $0 + 10 : $0 })
        m.blob(F3(0, 0.08, -0.10), F3(0.178, 0.12, 0.165), 17, rows: k * 2, sides: n)
        let front = { (y: Float) -> Float in 0.036 + 0.012 * sin((y - 0.1) * 7) - max(y - 0.42, 0) * 0.30 }
        m.sweep([0.05, 0.16, 0.28, 0.40, 0.50, 0.58].map { F3(0, $0, front($0) + ($0 > 0.55 ? -0.012 : 0)) }, .init(repeating: w(0.0075), count: 6), 5, steps: greeter ? 4 : 2, sides: 8)          // zip flap
        if greeter {
            m.box(F3(0, 0.50, front(0.50) + 0.012), F3(0.004, 0.018, 0.003), 3)                                                          // zip pull
            m.sweep([F3(-0.188, 0.045, -0.09), F3(0, 0.040, 0.070), F3(0.188, 0.045, -0.09)], .init(repeating: w(0.006), count: 3), 5, steps: 8, sides: 8)                               // hem cord
            m.sweep([F3(0.060, 0.40, 0.012), F3(0.125, 0.415, -0.018)], [w(0.0045), w(0.0045)], 3, steps: 3, sides: 8)                      // chest pocket
            for s: Float in [-1, 1] { m.sweep([F3(s * 0.085, 0.20, 0.022), F3(s * 0.135, 0.12, 0.004)], [w(0.0045), w(0.0045)], 3, steps: 3, sides: 8) }        // hand pockets
        }
        for s: Float in [-1, 1] {
            let elbow = F3(s * 0.275, 0.30, 0.05), hand = F3(s * 0.17, 0.295, 0.33)
            if !greeter || s > 0 {
                m.sweep([F3(s * 0.12, 0.535, -0.128), F3(s * 0.192, 0.490, -0.115), F3(s * 0.240, 0.40, -0.045), elbow, F3(s * 0.235, 0.283, 0.18), hand], [w(0.056), w(0.068), w(0.063), w(0.060), w(0.054), w(0.046)], 13, steps: k, sides: n * 2 / 3)
                let d = normalize(hand - F3(s * 0.235, 0.283, 0.18))
                m.sweep([hand - d * 0.025, hand + d * 0.02], [w(0.057), w(0.055)], 5, steps: 2, sides: n / 2)                                     // glove cuff
                m.blob(hand + d * 0.055, F3(0.046, 0.036, 0.056), greeter ? 8 : 5, rows: k * 2, sides: n / 2)
                for f in 0..<4 { let o = F3((Float(f) - 1.5) * 0.021, 0.006, 0.0), a = hand + d * 0.085 + o; m.limb(a, a + F3(0, -0.026, 0.026), 0.0145, greeter ? 8 : 5) }       // fingers curled over the bar
            }
            // Trousers over the knee and down to the boot.
            if standing {      // knees bent, over the skis
                m.sweep([F3(s * 0.085, 0.09, -0.10), F3(s * 0.105, -0.10, 0.00), F3(s * 0.120, -0.32, 0.10), F3(s * 0.126, -0.40, 0.10), F3(s * 0.130, -0.56, 0.04), F3(s * 0.130, -0.70, 0.00)], [w(0.080, 0.080), w(0.090), w(0.084), w(0.082), w(0.076), w(0.082)], 17, steps: k, sides: n * 2 / 3)
            } else {
            m.sweep([F3(s * 0.085, 0.10, -0.10), F3(s * 0.105, 0.105, 0.12), F3(s * 0.118, 0.105, 0.33), F3(s * 0.124, 0.045, 0.435), F3(s * 0.128, -0.10, 0.455), F3(s * 0.130, -0.235, 0.462)], [w(0.100, 0.092), w(0.094, 0.086), w(0.082), w(0.080), w(0.074), w(0.082)], 17, steps: k, sides: n * 2 / 3)
            }
            let foot = standing ? F3(s * 0.13, -0.80, 0.0) : F3(s * 0.13, -0.34, 0.47)
            // Boots: cuff, shell, sole and buckles.
            m.sweep([foot + F3(0, 0.115, -0.012), foot + F3(0, 0.02, 0), foot + F3(0, -0.06, 0.012)], [w(0.076, 0.080), w(0.070, 0.076), w(0.060, 0.082)], 8, steps: k, sides: n / 2)
            m.blob(foot + F3(0, -0.075, 0.075), F3(0.056, 0.048, 0.135), 8, rows: k * 2, sides: n / 2); m.box(foot + F3(0, -0.128, 0.060), F3(0.046, 0.014, 0.155), 5)
            m.tube(foot + F3(0, 0.095, -0.01), foot + F3(0, 0.070, -0.006), 0.081, 5, sides: 18)
            for (y, z) in [(Float(0.045), Float(0.080)), (-0.005, 0.082), (-0.040, 0.120), (-0.048, 0.165)] { m.box(foot + F3(s * 0.012, y, z), F3(0.044, 0.007, 0.006), 5); m.box(foot + F3(s * 0.045, y, z - 0.008), F3(0.014, 0.010, 0.012), 3) }
            let ski = foot + F3(0, -0.165, 0.10); m.box(ski + F3(0, -0.009, 0), F3(0.045, 0.003, 0.70), 3)
            m.sweep([F3(0, 0.004, -0.76), F3(0, 0, -0.70), F3(0, 0, -0.2), F3(0, 0, 0.3), F3(0, 0, 0.68), F3(0, 0.022, 0.80), F3(0, 0.070, 0.90), F3(0, 0.095, 0.93)].map { $0 + ski }, [w(0.030, 0.006), w(0.044, 0.010), w(0.040, 0.011), w(0.040, 0.011), w(0.046, 0.010), w(0.046, 0.009), w(0.032, 0.008), w(0.006, 0.005)], 10, steps: greeter ? 5 : 2, sides: 10)
            m.box(ski + F3(0, 0.020, 0.115), F3(0.034, 0.018, 0.045), 5); m.box(ski + F3(0, 0.024, -0.165), F3(0.034, 0.022, 0.055), 5); m.box(ski + F3(0, 0.046, -0.170), F3(0.018, 0.008, 0.036), 3)
        }
        // Lift pass clipped to the jacket, and poles across the lap.
        m.box(F3(0.105, 0.045, 0.085), F3(0.028, 0.040, 0.002), 8); m.box(F3(0.105, 0.058, 0.088), F3(0.022, 0.014, 0.001), 10); m.tube(F3(0.105, 0.085, 0.082), F3(0.110, 0.125, 0.035), 0.003, 5, sides: 6)
        for s: Float in [-1, 1] { let a = standing ? F3(s * 0.175, 0.33, 0.385) : F3(s * 0.03 + 0.10, 0.225, 0.42), b = standing ? F3(s * 0.34, -0.72, -0.30) : F3(s * 0.05 + 0.16, 0.05, -0.55); m.tube(a, b, 0.009, 3, sides: 8); m.tube(a, a + (b - a) * 0.12, 0.016, 5, sides: 10); m.tube(b + (a - b) * 0.06, b + (a - b) * 0.07, 0.042, 5, sides: 12) }
        return m.v
    }
    /// Upper arm, 1 long up the y axis. Scaled to fit between shoulder and elbow.
    static func upperArm() -> [Vert] {
        var m = MeshBuilder(); let r = SIMD2<Float>(0.063, 0.063)
        m.sweep([F3(0, 0, 0), F3(0, 0.33, 0), F3(0, 0.66, 0), F3(0, 1, 0)], [r, r * 1.03, r, r * 0.92], 13, steps: 8, sides: 28, tone: { $0 * 0.26 })
        m.blob(F3(0, 0, 0), F3(0.063, 0.23, 0.063), 13, rows: 14, sides: 28, param: 0.02); m.blob(F3(0, 1, 0), F3(0.058, 0.21, 0.058), 13, rows: 14, sides: 28, param: 0.26); return m.v
    }
    /// Forearm up the y axis with a gloved hand, palm facing +x: open for a wave, or two fingers up in a V.
    static func forearm(peace: Bool) -> [Vert] {
        var m = MeshBuilder(); func r(_ a: Float) -> SIMD2<Float> { SIMD2(a, a) }
        m.sweep([F3(0, 0, 0), F3(0, 0.12, 0), F3(0, 0.245, 0)], [r(0.058), r(0.055), r(0.046)], 13, steps: 12, sides: 28, from: 0.26)
        m.sweep([F3(0, 0.225, 0), F3(0, 0.25, 0), F3(0, 0.285, 0)], [r(0.051), r(0.051), SIMD2(0.036, 0.046)], 5, steps: 4, sides: 24); m.box(F3(-0.045, 0.262, 0), F3(0.010, 0.012, 0.024), 10)       // cuff and its strap
        m.sweep([F3(0, 0.275, 0), F3(0, 0.305, 0.002), F3(0, 0.345, 0), F3(0, 0.378, 0)], [SIMD2(0.027, 0.036), SIMD2(0.029, 0.046), SIMD2(0.026, 0.050), SIMD2(0.018, 0.047)], 8, steps: 5, sides: 24)       // palm
        m.blob(F3(-0.016, 0.335, 0), F3(0.017, 0.036, 0.036), 5, rows: 12, sides: 18); m.blob(F3(0.014, 0.312, -0.026), F3(0.018, 0.030, 0.020), 8, rows: 12, sides: 18)               // back panel, base of the thumb
        // Fingers in two parts, slightly bent and rounded at the tip. It is a right hand: the thumb is on the -z side, towards its owner.
        func finger(_ a: F3, _ b: F3, _ c: F3) { let f = F3(1, 1, -1); m.sweep([a * f, b * f, c * f], [r(0.0150), r(0.0142), r(0.0125)], 8, steps: 5, sides: 14); m.blob(c * f, F3(repeating: 0.0125), 8, rows: 8, sides: 14) }
        for (i, z) in [Float(-0.037), -0.0125, 0.0125, 0.037].enumerated() {      // little finger first
            let root = F3(0, 0.365, z), tall: Float = [0.074, 0.094, 0.100, 0.088][i]
            if peace {
                if i > 1 { let lean: Float = i == 2 ? -0.022 : 0.030; finger(root, root + F3(0, 0.055, lean * 0.5), root + F3(0.003, 0.106, lean)) } else { finger(root, root + F3(0.028, 0.026, 0), root + F3(0.040, -0.022, 0.002)) }
            } else { finger(root, root + F3(-0.002, tall * 0.5, z * 0.32), root + F3(0.008, tall, z * 0.72)) }
        }
        if peace { finger(F3(0.018, 0.318, 0.036), F3(0.043, 0.338, 0.016), F3(0.050, 0.352, -0.014)) } else { finger(F3(0.012, 0.312, 0.034), F3(0.018, 0.336, 0.066), F3(0.018, 0.372, 0.088)) }
        return m.v
    }
    /// A helmeted head with goggles, looking along +z. The origin is the top of the neck.
    static func riderHead(fine: Bool = false) -> [Vert] {
        var m = MeshBuilder(); let R = fine ? 32 : 10, S = fine ? 48 : 16, k = fine ? 5 : 2
        func w(_ a: Float) -> SIMD2<Float> { SIMD2(a, a) }
        // A little skin at the temples. A neck warmer is pulled up over the nose, showing the shape of the face through it.
        m.blob(F3(0, 0.085, 0.006), F3(0.080, 0.095, 0.088), 14, rows: R, sides: S)
        m.sweep([F3(0, -0.060, -0.016), F3(0, -0.030, -0.010), F3(0, -0.002, 0.004), F3(0, 0.026, 0.012), F3(0, 0.056, 0.012), F3(0, 0.092, 0.008)],
                [SIMD2(0.080, 0.078), SIMD2(0.068, 0.070), SIMD2(0.062, 0.074), SIMD2(0.068, 0.084), SIMD2(0.078, 0.090), SIMD2(0.084, 0.092)], 19, steps: k, sides: S)
        m.blob(F3(0, 0.014, 0.058), F3(0.036, 0.030, 0.036), 19, rows: R / 2, sides: S / 2, param: 0.07); m.blob(F3(0, 0.068, 0.092), F3(0.017, 0.034, 0.024), 19, rows: R / 2, sides: S / 2, param: 0.12)
        m.blob(F3(0, 0.035, -0.058), F3(0.080, 0.080, 0.052), 15, rows: R / 2, sides: S / 2)        // hair at the back
        // Helmet: shell, padded ears, brim, a ridge and vents.
        let c = F3(0, 0.150, -0.010), r = F3(0.113, 0.113, 0.134); m.blob(c, r, 18, rows: R, sides: S)
        func shell(_ x: Float, _ g: Float, _ out: Float) -> F3 { let q = sqrt(max(1 - (x / r.x) * (x / r.x), 0)); return c + F3(x, (r.y + out) * q * cos(g), (r.z + out) * q * sin(g)) }
        for s: Float in [-1, 1] { m.blob(F3(s * 0.094, 0.080, -0.004), F3(0.021, 0.050, 0.043), 5, rows: R / 2, sides: S / 2) }
        m.sweep([Float(-0.092), -0.060, 0, 0.060, 0.092].map { let q: Float = $0 / 0.1; return F3($0, 0.176 - 0.010 * q * q, 0.128 - 0.055 * q * q) }, .init(repeating: SIMD2(0.007, 0.012), count: 5), 5, steps: k, sides: 10, across: F3(0, 1, 0))
        for x: Float in fine ? [-0.058, -0.022, 0.022, 0.058] : [-0.04, 0.04] { for g: (Float, Float) in [(-0.95, -0.35), (0.05, 0.60)] {
            m.sweep((0...3).map { shell(x, g.0 + (g.1 - g.0) * Float($0) / 3, -0.001) }, [w(0.003), w(0.0065), w(0.0065), w(0.003)], 5, steps: k, sides: 8) } }
        // Goggles: a curved mirrored lens in a soft frame, and the strap round the back.
        func rim(_ g: Float, _ s: Float) -> F3 { let a = cos(g), b = sin(g), x = 0.083 * s * (a < 0 ? -1 : 1) * pow(abs(a), 0.62), y = 0.041 * s * (b < 0 ? -1 : 1) * pow(abs(b), 0.72), notch = b < 0 ? 0.012 * s * exp(-x * x / 0.0003) : 0; return F3(x, 0.121 + y + notch, 0.121 - x * x * 6.6 + (1 - s * s) * 0.006) }
        let N = fine ? 28 : 12, around = fine ? 56 : 20
        m.sweep((0..<N).map { rim(Float($0) / Float(N) * 2 * .pi, 1) + F3(0, 0, -0.004) }, .init(repeating: SIMD2(0.0085, 0.012), count: N), 5, steps: fine ? 3 : 1, sides: 10, across: F3(0, 0, 1), closed: true)
        func lens(_ i: Int, _ j: Int) -> Vert { let p = rim(Float(j) / Float(around) * 2 * .pi, Float(i) / 6); return Vert(pos: F4(p, 16), nrm: F4(normalize(F3(p.x * 13.2, (p.y - 0.121) * 7, 1)), 0)) }
        for i in 0..<6 { for j in 0..<around { m.tri(lens(i, j), lens(i + 1, j), lens(i + 1, j + 1)); m.tri(lens(i, j), lens(i + 1, j + 1), lens(i, j + 1)) } }
        m.sweep((0...8).map { let g = Float($0) / 8 * .pi; return F3(cos(g) * 0.1165, 0.122 + 0.012 * sin(g), -0.010 - sin(g) * 0.128) }, .init(repeating: SIMD2(0.012, 0.004), count: 9), 5, steps: k, sides: 10, across: F3(0, 1, 0))
        for s: Float in [-1, 1] { m.sweep([F3(s * 0.086, 0.121, 0.070), F3(s * 0.108, 0.121, 0.040), F3(s * 0.1165, 0.122, -0.010)], .init(repeating: SIMD2(0.012, 0.004), count: 3), 5, steps: k, sides: 10, across: F3(0, 1, 0)) }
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
    /// A closed cabin hanging from its grip at the origin, facing +z, with a bench along the back where a chair's seat would be. The windows are open to look through.
    /// With `door`, just one half of one pair of doors, to be mirrored for the rest and slid open.
    static func gondola(door: Bool = false) -> [Vert] {
        var m = MeshBuilder(); let n = 56
        func leaf(_ k: Int) -> Bool { k == 0 || k == n - 1 || k == n / 2 || k == n / 2 - 1 }
        func part(_ k: Int) -> Bool { door ? k == 0 : !leaf(k) }
        if !door {
        // Grip and hanger.
        m.box(F3(0, 0, 0), F3(0.07, 0.09, 0.34), 5); for z: Float in [-0.36, 0.36] { m.tube(F3(-0.05, 0.05, z), F3(0.05, 0.05, z), 0.075, 5, sides: 16) }
        for z: Float in [-0.10, 0.10] { m.tube(F3(0, -0.05, z), F3(0, -0.90, z * 2.4), 0.032, 3, sides: 12) }; m.box(F3(0, -0.92, 0), F3(0.14, 0.05, 0.42), 5)
        }
        // The shell: rounded corners, bulging at the waist, built up in rings.
        func ring(_ y: Float, _ hx: Float, _ hz: Float) -> [F3] { (0...n).map { let a = Float($0) / Float(n) * 2 * .pi, c = cos(a), s = sin(a), q: Float = 0.42; return F3((c < 0 ? -1 : 1) * pow(abs(c), q) * hx, y, (s < 0 ? -1 : 1) * pow(abs(s), q) * hz) } }
        func skin(_ r: [[F3]], _ mat: Float, inward: Bool = false, only: ((Int) -> Bool)? = nil) {
            func nrm(_ i: Int, _ k: Int) -> F3 {
                let t = r[i][(k + 1) % n] - r[i][(k + n - 1) % n], u = r[min(i + 1, r.count - 1)][k] - r[max(i - 1, 0)][k]; let v = normalize(cross(u, t) + F3(0, 1e-6, 0))
                let away = F3(r[i][k].x, 0, r[i][k].z), o = dot(v, away) + v.y * (r[i][k].y + 2.1) < 0 ? -v : v; return inward ? -o : o
            }
            for i in 0..<r.count - 1 { for k in 0..<n where only?(k) ?? true {
                func p(_ a: Int, _ b: Int) -> Vert { Vert(pos: F4(r[a][b], mat), nrm: F4(nrm(a, b % n), 0)) }
                m.tri(p(i, k), p(i, k + 1), p(i + 1, k + 1)); m.tri(p(i, k), p(i + 1, k + 1), p(i + 1, k))
            } }
        }
        let low = [ring(-3.24, 0.74, 1.00), ring(-3.19, 0.88, 1.15), ring(-3.05, 0.95, 1.23), ring(-2.80, 0.985, 1.27), ring(-2.56, 1.0, 1.285)]
        let belt = [low[4], ring(-2.48, 1.0, 1.285)], sill = [belt[1], ring(-2.40, 0.998, 1.283)], glass = [sill[1], ring(-1.90, 0.98, 1.26), ring(-1.24, 0.94, 1.215)], roof = [glass[2], ring(-1.13, 0.91, 1.18), ring(-1.03, 0.83, 1.09), ring(-0.96, 0.66, 0.90), ring(-0.92, 0.30, 0.45), ring(-0.91, 0.001, 0.001)]
        skin(low, 10, only: part); skin(belt, 8, only: part); skin(sill, 10, only: part)
        func inset(_ r: [F3]) -> [F3] { r.map { F3($0.x * 0.965, $0.y, $0.z * 0.972) } }
        skin((low + [sill[1]]).map(inset), 8, inward: true, only: part)
        if door {
            m.tube(sill[1][0], sill[1][1], 0.022, 5, sides: 8); m.tube(F3(0.985, -2.40, 0.02), F3(0.925, -1.24, 0.02), 0.018, 5, sides: 10); m.tube(F3(0.985, -2.40, 0.49), F3(0.925, -1.24, 0.49), 0.022, 5, sides: 10); m.tube(F3(0.925, -1.25, 0.02), F3(0.925, -1.25, 0.49), 0.018, 5, sides: 8)
            for y: Float in [-2.62, -1.86] { m.tube(F3(1.10, y, 0.05), F3(1.10, y, 0.36), 0.016, 3, sides: 8); for z: Float in [0.07, 0.34] { m.tube(F3(0.96, y, z), F3(1.10, y, z), 0.014, 3, sides: 6) } }       // ski rack
            m.pillow(F3(1.09, -3.02, 0.20), F3(0.07, 0.03, 0.16), 5, e: 0.5, rows: 8, sides: 12); return m.v
        }
        skin(roof, 10)
        skin([ring(-3.24, 0.74, 1.00), ring(-3.25, 0.001, 0.001)], 5)
        // Pillars at the corners and posts either side of the doors.
        func pillar(_ k: Int) -> Bool { let p = (glass[1][k] + glass[1][k + 1]) / 2; return abs(p.x) > 0.84 && abs(p.z) > 1.10 }
        skin(glass, 10, only: pillar)
        skin(glass.map(inset), 5, inward: true, only: pillar); skin(roof.map { inset($0).map { F3($0.x, $0.y - 0.02, $0.z) } }, 8, inward: true)
        for (r, w) in [(sill[1], Float(0.022)), (glass[2], 0.022)] { for k in 0..<n where r[0].y > -2 || !leaf(k) { m.tube(r[k], r[k + 1], w, 5, sides: 6) } }       // rubber round the windows
        for s: Float in [-1, 1] {
            for z: Float in [-0.55, 0.55] { m.tube(F3(s * 0.985, -2.40, z), F3(s * 0.925, -1.24, z), 0.028, 5, sides: 10) }
            m.bend([F3(s * 0.90, -1.36, -1.0), F3(s * 0.84, -1.34, -0.9), F3(s * 0.84, -1.34, 0.9), F3(s * 0.90, -1.36, 1.0)], 0.014, 3, sides: 8)      // hand rails
        }
        m.box(F3(0, -3.14, 0), F3(0.86, 0.02, 1.12), 5)
        // The bench.
        m.pillow(F3(0, -2.53, -0.78), F3(0.90, 0.05, 0.31), 5, e: 0.3, rows: 10, sides: 32)
        for i in -1...1 {
            let x = Float(i) * 0.595; m.pillow(F3(x, -2.462, -0.77), F3(0.292, 0.056, 0.29), 20, e: 0.46, rows: 14, sides: 28, param: 1)
            for q in 0..<4 { m.pillow(F3(x, -2.345 + 0.135 * Float(q), -1.115), F3(0.288, 0.076, 0.062), 20, e: 0.58, rows: 12, sides: 20, param: 3) }
        }
        return m.v
    }
    /// The operator's hut, on a stone base deep enough for a slope. The snow is at the origin.
    static func liftHut() -> [Vert] {
        var m = MeshBuilder()
        let c = F3(0, 1.2, 0); m.box(c, F3(1.3, 1.35, 1.3), 7); m.box(c - F3(0, 2.4, 0), F3(1.2, 1.1, 1.2), 8); m.box(c + F3(0, 1.50, 0), F3(1.65, 0.13, 1.65), 5); m.box(c + F3(0, 1.72, 0), F3(1.6, 0.13, 1.6), 12, taper: 0.86)
        m.box(c + F3(0, 0.30, -1.31), F3(0.80, 0.45, 0.02), 8); m.box(c + F3(0, 0.30, -1.335), F3(0.72, 0.38, 0.01), 2); m.box(c + F3(0, 0.30, -1.345), F3(0.02, 0.40, 0.01), 8)
        m.box(c + F3(-1.31, -0.25, 0.3), F3(0.02, 0.95, 0.42), 10)
        for i in 0..<6 { m.box(c + F3(0, -1.2 + 0.42 * Float(i), 0), F3(1.33, 0.02, 1.33), 5) }
        return m.v
    }
    static func liftStation() -> [Vert] {
        var m = MeshBuilder(); let n = 40
        for i in 0..<n { let a = Float(i) / Float(n) * 2 * .pi, b = Float(i + 1) / Float(n) * 2 * .pi; m.tube(F3(cos(a) * 1.95, 0, sin(a) * 1.95), F3(cos(b) * 1.95, 0, sin(b) * 1.95), 0.085, 10, sides: 10) }
        for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; m.tube(F3(cos(a) * 0.3, 0, sin(a) * 0.3), F3(cos(a) * 1.9, 0, sin(a) * 1.9), 0.05, 3) }
        m.tube(F3(0, -0.16, 0), F3(0, 0.16, 0), 0.38, 5, sides: 22); m.tube(F3(0, -9, 0), F3(0, 0.9, 0), 0.36, 5, sides: 20)
        // Rounded housing: stacked slabs, a white stripe, and snow lying on top.
        m.box(F3(0, 1.10, 0.5), F3(2.9, 0.28, 3.3), 10, taper: 0.97); m.box(F3(0, 1.45, 0.5), F3(2.8, 0.09, 3.2), 8); m.box(F3(0, 1.72, 0.5), F3(2.7, 0.20, 3.1), 10, taper: 0.86); m.box(F3(0, 1.99, 0.5), F3(2.35, 0.09, 2.7), 12, taper: 0.88)
        for i in 0..<7 { m.box(F3(-1.8 + 0.6 * Float(i), 1.10, -2.80), F3(0.20, 0.035, 0.03), 5) }
        for s: Float in [-1, 1] { m.box(F3(s * 2.6, 0.75, -2.6), F3(0.12, 0.08, 0.10), 8); m.tube(F3(s * 2.55, -9, 3.2), F3(s * 2.55, 0.9, 3.2), 0.15, 5, sides: 14); m.tube(F3(s * 2.55, -1.6, 3.2), F3(s * 1.2, 0.8, 3.2), 0.07, 5) }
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
