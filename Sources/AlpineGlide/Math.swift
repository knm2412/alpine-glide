import simd

typealias F3 = SIMD3<Float>
typealias F4 = SIMD4<Float>

func mixf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func easing(_ rate: Float, _ dt: Float) -> Float { 1 - exp(-rate * dt) }
extension F4 { var xyz: F3 { F3(x, y, z) } }

func basis(_ x: F3, _ y: F3, _ z: F3, _ t: F3) -> float4x4 {
    float4x4(F4(x, 0), F4(y, 0), F4(z, 0), F4(t, 1))
}
/// Infinite reverse-Z perspective: depth = near / distance, precise at every range.
func perspective(tanX: Float, tanY: Float, near: Float) -> float4x4 {
    float4x4(F4(1 / tanX, 0, 0, 0), F4(0, 1 / tanY, 0, 0), F4(0, 0, 0, -1), F4(0, 0, near, 0))
}
func viewMatrix(eye: F3, right r: F3, up u: F3, fwd f: F3) -> float4x4 {
    float4x4(F4(r.x, u.x, -f.x, 0), F4(r.y, u.y, -f.y, 0), F4(r.z, u.z, -f.z, 0),
             F4(-dot(r, eye), -dot(u, eye), dot(f, eye), 1))
}
/// Orthographic light matrix, snapped to whole texels so shadow edges do not crawl.
func shadowMatrix(center: F3, sun: F3, extent e: Float, depth d: Float, size: Float) -> float4x4 {
    let r = normalize(cross(F3(0, 1, 0), sun)), u = cross(sun, r), texel = 2 * e / size
    let cx = (dot(r, center) / texel).rounded() * texel, cy = (dot(u, center) / texel).rounded() * texel
    let f = -sun, cz = dot(f, center)
    return float4x4(F4(r.x / e, u.x / e, f.x / (2 * d), 0), F4(r.y / e, u.y / e, f.y / (2 * d), 0),
                    F4(r.z / e, u.z / e, f.z / (2 * d), 0), F4(-cx / e, -cy / e, 0.5 - cz / (2 * d), 1))
}
struct RNG {
    var s: UInt64
    init(_ seed: Int) { s = UInt64(bitPattern: Int64(seed)) &* 0x9E3779B97F4A7C15 | 1; _ = next(); _ = next() }
    mutating func next() -> Float {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return Float((s &* 0x2545F4914F6CDD1D) >> 40) / Float(1 << 24)
    }
}
