import simd

/// Keeps the two skis from passing through each other. Each one is treated as a solid block, from its base to the top of the binding.
enum Apart {
    static let half = F3(0.066, 0.055, 0.875), middle: Float = 0.045, early: Float = 0.09
    /// Every direction in which two blocks can have a gap between them: the distance along it and the room both need.
    private static func gaps(_ a: float4x4, _ b: float4x4, _ pad: Float) -> [(axis: F3, c: Float, need: Float)] {
        func parts(_ m: float4x4) -> (p: F3, x: [F3], h: [Float]) {
            let v = [m.columns.0.xyz, m.columns.1.xyz, m.columns.2.xyz], l = v.map { max(length($0), 1e-4) }
            return (m.columns.3.xyz + v[1] * middle, [v[0] / l[0], v[1] / l[1], v[2] / l[2]], [half.x * l[0] + pad, half.y * l[1] + pad, half.z * l[2] + pad])
        }
        let A = parts(a), B = parts(b), d = B.p - A.p
        var axes = A.x + B.x; for i in A.x { for j in B.x { let c = cross(i, j), l = length(c); if l > 0.02 { axes.append(c / l) } } }
        return axes.map { n in
            var r: Float = 0; for i in 0..<3 { r += A.h[i] * abs(dot(A.x[i], n)) + B.h[i] * abs(dot(B.x[i], n)) }
            return (n, dot(d, n), r)
        }
    }
    /// How deep they are inside each other, in metres. Below zero there is a gap.
    static func depth(_ a: float4x4, _ b: float4x4, pad: Float = 0) -> Float { gaps(a, b, pad).map { $0.need - abs($0.c) }.min()! }
    /// How far to move the second ski along `way` so that they clear each other. It grows from nothing as they come close, so nothing jumps.
    static func push(_ a: float4x4, _ b: float4x4, _ way: F3) -> Float {
        var t = Float.infinity
        for g in gaps(a, b, 0.004) { let k = dot(way, g.axis); if abs(k) > 0.02 { t = min(t, max(k > 0 ? (g.need - g.c) / k : (g.need + g.c) / -k, 0)) } }
        return t.isFinite ? min(t, 0.8) : 0.8
    }
    static func nearness(_ a: float4x4, _ b: float4x4) -> Float { simd_smoothstep(0, early * 0.95, depth(a, b, pad: early / 2)) }
}
extension World {
    /// In a trick one ski rides over the other. On the snow, and in the V of a ski jump, they slide apart sideways.
    func keepApart(up faces: F3, flying: Bool, _ dt: Float) {
        let up = length(faces) > 0.1 ? normalize(faces) : F3(0, 1, 0)
        overMix += ((flying ? 1 : 0) - overMix) * easing(flying ? 30 : 10, dt); guard !board, Self.apart else { return }
        let near = Apart.nearness(skiMat[0], skiMat[1]); guard near > 0 else { overWay = nil; return }
        var r = skiMat[0].columns.0.xyz + skiMat[1].columns.0.xyz; r = length(r) > 0.3 ? normalize(r) : F3(1, 0, 0); if dot(r, skiMat[1].columns.3.xyz - skiMat[0].columns.3.xyz) < 0 { r = -r }
        // Picked once, and then kept until they are clear, so that they never cross.
        if overWay == nil { overWay = jumper != nil ? 0 : [1, 2].min { a, b in let w = [r, up, -up]; return Apart.push(skiMat[0], skiMat[1], w[a]) < Apart.push(skiMat[0], skiMat[1], w[b]) }! }
        let lifted = overWay == 0 ? r : overWay == 1 ? up : -up, way = normalize(mix(r, lifted, t: overMix)); var t = Apart.push(skiMat[0], skiMat[1], way) * near
        var b = skiMat[1]; b.columns.3 += F4(way * t, 0); if Apart.depth(skiMat[0], b) > 0 { t += Apart.push(skiMat[0], b, way) }
        let upper: Float = overWay == 0 ? 0.5 : 0.5 + 0.5 * overMix, high = overWay == 2 ? 1 - upper : upper        // of two crossed skis, only the upper one moves
        for (s, d) in [way * t * (high - 1), way * t * high].enumerated() { skiMat[s].columns.3 += F4(d, 0); skiGPU[s].x += d.x; skiGPU[s].y += d.z }
    }
}
