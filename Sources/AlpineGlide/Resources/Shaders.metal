#include <metal_stdlib>
using namespace metal;

// Positions are "rel": world minus a rolling origin, so precision holds on long runs. Downhill is -z.
struct Hill {
    float4 h;        // curve, bumpiness, mound height (negative: only in stretches), ski jump height
    float4 a[2];     // this trail and the next: sway, its length, second sway, its length
    float4 b[2];     // width, length, phase, start
    float4 form;     // ski jumping: metres to the lip (0 for none); cliff height; where the hill rolls off; how wooded it is
    float4 marks;    // ski jumping: metres to the K point and the hill size. Then 1 for three jumps side by side, and metres from one jump to the next
    float4 piece[8]; // ski jumping: start, drop, slope, bend. Must match JumpHill.Piece
};
struct U {
    float4x4 viewProj, shadowNear, shadowFar;
    float4 cam;      // xyz, time
    float4 right;    // xyz, tan(fovx/2)
    float4 up;       // xyz, tan(fovy/2)
    float4 fwd;      // xyz, near plane
    float4 sunDir;   // xyz, night 0..1
    float4 sunCol;   // rgb, exposure
    float4 zenith;   // rgb, cloud
    float4 horizon;  // rgb, aurora
    float4 fog;      // rgb, density
    float4 misc;     // snowfall, headlamp, slope, speed
    float4 origin;   // world x, world z, patch centre rel x, z
    float4 track;    // centre rel x,z, previous centre rel x,z
    float4 res;      // w, h, 1/w, 1/h
    float4 ski[2];   // rel x, z, yaw, edge
    float4 skiDown;  // left, right
    float4 skiPrev[2];
    Hill hill;
    float4 peak;     // height, seed, landmark size, volcano
    float4 second;   // the other colour of a snowboard
};
struct Inst { float4x4 m; float4 color; };
struct Vert { float4 pos; float4 nrm; };   // pos.w material, nrm.w parameter

constant float WIN = 24.0;
constant float PI = 3.14159265;

// ---------------------------------------------------------------- noise and snow surface
static uint hashu(int2 p) {
    uint h = uint(p.x) * 374761393u + uint(p.y) * 668265263u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return h ^ (h >> 16);
}
static float h1(int2 p) { return float(hashu(p) & 0xffffffu) / 16777215.0; }
static float3 h3(int2 p) {
    uint h = hashu(p), k = h * 747796405u + 2891336453u, l = k * 747796405u + 2891336453u;
    return float3(h & 0xffffu, (k >> 8) & 0xffffu, (l >> 8) & 0xffffu) / 65535.0;
}
static float vn(float2 p) {
    float2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6 - 15) + 10);
    int2 n = int2(i);
    return mix(mix(h1(n), h1(n + int2(1, 0)), u.x), mix(h1(n + int2(0, 1)), h1(n + int2(1, 1)), u.x), u.y);
}
// The same noise with its random values looked up in a texture instead of worked out. It repeats every 1024 cells.
constexpr sampler noiseS(filter::linear, address::repeat);
static float vn(float2 p, texture2d<float> t) {
    float2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6 - 15) + 10); float4 g = t.gather(noiseS, (i + 1) / 1024);
    return mix(mix(g.w, g.z, u.x), mix(g.x, g.y, u.x), u.y);
}
static float2 vn2(float2 p, texture2d<float> t) {      // two different noises at once, for fine grain
    float2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6 - 15) + 10); return t.sample(noiseS, (i + u + 0.5) / 1024, level(0)).rg;
}
static float fbm(float2 p, int oct, texture2d<float> t) {
    float a = 0.5, s = 0;
    for (int i = 0; i < oct; i++) { s += a * vn(p, t); p = float2(1.6 * p.x + 1.2 * p.y, -1.2 * p.x + 1.6 * p.y) + 13.7; a *= 0.5; }
    return s;
}
static float3 vnd(float2 p) {                          // the noise and its slope
    float2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6 - 15) + 10), du = 30 * f * f * (f * (f - 2) + 1); int2 n = int2(i);
    float a = h1(n), b = h1(n + int2(1, 0)), c = h1(n + int2(0, 1)), d = h1(n + int2(1, 1)), k = a - b - c + d;
    return float3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y, du * (float2(b - a, c - a) + k * u.yx));
}
static float fbm(float2 p, int oct) {
    float a = 0.5, s = 0;
    for (int i = 0; i < oct; i++) { s += a * vn(p); p = float2(1.6 * p.x + 1.2 * p.y, -1.2 * p.x + 1.6 * p.y) + 13.7; a *= 0.5; }
    return s;
}
// The hill's description is read in place, never copied: it is large, and this runs for every pixel. `h` is its first row, which distant ground changes.
struct Spot { float s, k, c, w; int i; };       // metres from the start, 0..1 on the trail proper, its middle, its half width
static Spot spot(float z, constant Hill &H, float4 h) {             // must match Snow.place and pathCenter in Swift
    Spot o; o.i = 0; o.s = H.b[0].w - z; float total = H.b[0].y + 90;
    if (o.s > total && H.b[1].y > 0) { o.i = 1; o.s -= total; }
    float4 a = H.a[o.i], b = H.b[o.i];
    if (b.y > 1e8) { o.k = 0; o.w = 13; o.c = h.x * (a.x * sin(z / a.y) + a.z * sin(z / a.w)); return o; }
    o.k = smoothstep(0.0, 1.0, (o.s - 20) / 90) * smoothstep(0.0, 1.0, (b.y - o.s) / 90);
    o.c = o.k * (a.x * sin(o.s / a.y + b.z) + a.z * sin(o.s / a.w + 2 * b.z)); o.w = H.form.x > 0 ? mix(4.0, b.x, smoothstep(0.0, 1.0, (o.s - H.form.x + 2) / 17)) : mix(13.0, b.x, o.k); return o;
}
static float2 rampAt(Spot q, constant Hill &H, float4 h) {          // which ski jump, and metres along it
    float t = q.s - 80, gap = H.marks.w, k = floor(t / gap); return float2(80 + k * gap + 135 < H.b[q.i].y ? k : -1, t - k * gap);
}
static float mogulH(Spot q, constant Hill &H, float4 h) {
    if (h.z >= 0) return h.z;
    float2 r = rampAt(q, H, h); if (r.x < 0 || fmod(r.x, 2.0) > 0.5) return 0;
    return -h.z * smoothstep(0.0, 1.0, saturate((r.y - 65) / 6) * saturate((118 - r.y) / 6));
}
static float3 rampUV(float x, Spot q, constant Hill &H, float4 h) { // across and along the nearest ski jump, in metres, and its size
    float2 r = rampAt(q, H, h); if (r.x < 0) return float3(99);
    if (H.marks.z > 0) { float c = x - q.c, l = clamp(round(c / 8.5), -1.0, 1.0); return float3(c - l * 8.5, r.y, 1 + 0.5 * l); }     // must match Snow.rampAcross
    return float3(x - q.c - min(5.0, max(H.b[q.i].x - 5, 0.0)) * sin(2.4 * r.x + 0.7), r.y, 1);
}
static float profile(float s, constant Hill &H, float4 h) {
    if (s <= 0) return 0; int i = 7; while (i > 0 && s < H.piece[i].x) i--;
    float4 p = H.piece[i]; float t = s - p.x; return p.y + t * (p.z + 0.5 * p.w * t);
}
static float mogulC(float cx, float z) {     // must match Snow.mound
    float n = round(z / 6), a = cx - (n - 2 * floor(n / 2)) * 2.0, u = (a - 4 * round(a / 4)) / 1.6, v = (z - n * 6) / 2.75, w = v * 1.15;
    float c = saturate(1 - u * u - (v > 0 ? w * w * w : v * v)), h = c * c * (3 - 2 * c);
    return h - 0.14 * smoothstep(0.6, 1.0, h);
}     // must match Snow.mound
static float swell(float2 w, constant Hill &H, float4 h) { return h.y * (2.2 * (vn(w / 38) - 0.5) + 0.7 * (vn(w / 11 + 17) - 0.5)); }
static float3 swellD(float2 w, constant Hill &H, float4 h) { return h.y * (2.2 * (vnd(w / 38) - float3(0.5, 0, 0)) * float3(1, 1 / 38.0, 1 / 38.0) + 0.7 * (vnd(w / 11 + 17) - float3(0.5, 0, 0)) * float3(1, 1 / 11.0, 1 / 11.0)); }
static float baseH(float2 w, constant Hill &H, float4 h, float n) { // must match Snow.bumps in Swift. `n` is the swell there
    Spot q = spot(w.y, H, h); float cx = w.x - q.c;
    float d = max(abs(cx) - q.w, 0.0);
    if (H.form.x > 0) return n * smoothstep(0.0, 12.0, d) + mix(-1.6, 1.0, smoothstep(0.0, 1.0, (q.s - H.form.x + 5) / 45)) * (7 * (1 - exp(-d * d / 250)) + d * 0.1) - profile(q.s, H, h);
    if (H.form.y > 0) { float v = fract(q.s / 260); n += H.form.y * (v - smoothstep(0.0, 1.0, (v - 0.80) / 0.12)) * q.k; }
    n += 7 * (1 - exp(-d * d / (400 - 250 * q.k))) + d * 0.1;
    float mh = h.z != 0 && abs(cx) < q.w ? mogulH(q, H, h) : 0;
    if (mh > 0) { float c = mogulC(cx, w.y); n += mh * c * smoothstep(0.0, 1.0, (q.w - 1.5 - abs(cx)) / 2); }
    if (h.w > 0) {
        float2 r = rampAt(q, H, h); float v = r.y / 9;
        if (r.x >= 0 && r.y < 9.9) { float3 j = rampUV(w.x, q, H, h); n += h.w * j.z * smoothstep(0.0, 1.0, 3.6 - abs(j.x)) * (v < 1 ? v * v : 1 - (r.y - 9) / 0.9); }
    }
    return n;
}
static float baseH(float2 w, constant Hill &H, float4 h) { return baseH(w, H, h, swell(w, H, h)); }
static float ign(float2 p) { return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))); }

// ---------------------------------------------------------------- sky
static float3 skyColor(float3 d, constant U &u, bool full) {
    float y = max(d.y, 0.0);
    float3 c = mix(u.horizon.rgb, u.zenith.rgb, pow(y, 0.5));
    float s = saturate(dot(d, u.sunDir.xyz)), day = 1 - u.sunDir.w;
    c += u.sunCol.rgb * (0.035 * pow(s, 6.0) + 0.10 * pow(s, 48.0) + 0.5 * pow(s, 700.0)) * mix(0.25, 1.0, day);
    if (d.y > 0.01) {
        if (full) {
            c += u.sunCol.rgb * smoothstep(0.99985, 0.99993, s) * mix(14.0, 8.0, u.sunDir.w);
            float2 sp = d.xz / (1 + d.y) * 260; int2 ip = int2(floor(sp));
            float3 r = h3(ip);
            float star = smoothstep(0.16, 0.0, length(sp - floor(sp) - 0.3 - 0.4 * r.xy)) * step(0.93, r.z);
            c += star * u.sunDir.w * (0.4 + 0.6 * sin(u.cam.w * 2 + r.x * 40)) * 0.9 * smoothstep(0.02, 0.25, d.y);
        }
        float2 cp = d.xz / (d.y + 0.12) * 1.3 + u.cam.w * 0.006;
        float cl = fbm(cp * float2(0.7, 1.5), full ? 6 : 3);
        float cov = smoothstep(0.62 - 0.4 * u.zenith.w, 0.95 - 0.3 * u.zenith.w, cl) * smoothstep(0.0, 0.22, d.y);
        float3 cc = u.horizon.rgb * 0.85 + u.sunCol.rgb * (0.06 + 0.3 * pow(s, 5.0)) * mix(0.3, 1.0, day);
        c = mix(c, cc, cov * 0.85);
        if (u.horizon.w > 0.01) {
            float3 a = 0; int n = full ? 16 : 6;
            for (int i = 0; i < n; i++) {
                float h = float(i) / n;
                float2 p = d.xz / (d.y + 0.08) * (1 + h * 0.55);
                float w = p.x * 0.8 + 1.5 * vn(p * 0.55 + u.cam.w * 0.03) + 0.4 * sin(p.y * 0.8 + u.cam.w * 0.1);
                float band = exp(-22 * pow(abs(fract(w * 0.33) - 0.5), 1.5) * 1.6);
                band *= 0.5 + 0.8 * vn(float2(w * 7, p.y * 0.6 + u.cam.w * 0.15));
                a += band * mix(float3(0.08, 1.0, 0.45), float3(0.55, 0.15, 0.95), smoothstep(0.15, 0.95, h)) * (1 - h * 0.7) / n;
            }
            c += a * u.horizon.w * smoothstep(0.03, 0.3, d.y) * 2.2;
        }
    }
    return c;
}
static float3 ambient(float3 n, constant U &u) {
    float3 up = mix(u.horizon.rgb, u.zenith.rgb, 0.55), low = u.horizon.rgb * 0.75 + u.sunCol.rgb * 0.02;
    float3 a = mix(low, up, saturate(n.y * 0.5 + 0.5));
    return a + float3(0.10, 0.5, 0.28) * u.horizon.w * 0.10 * saturate(n.y);
}

// ---------------------------------------------------------------- ski tracks (persistent snow deformation)
kernel void noiseFill(texture2d<float, access::write> t [[texture(0)]], uint2 id [[thread_position_in_grid]]) {
    int2 i = int2(id); i -= select(int2(0), int2(1024), i >= 512); t.write(float4(h1(i), h1(i + int2(5003, 91)), 0, 0), id);
}
// Runs only on the ground near the skis and on ground just coming into range. The rest of the texture keeps its grooves.
kernel void trackUpdate(texture2d<float, access::read_write> map [[texture(0)]],
                        constant U &u [[buffer(0)]], constant int2 &from [[buffer(1)]], uint2 at [[thread_position_in_grid]]) {
    float size = map.get_width(); uint2 id = uint2((int2(at) + from) & (int(size) - 1));
    float2 uvw = (float2(id) + 0.5) / size * WIN;
    float2 now = u.track.xy + (fract((uvw - u.track.xy) / WIN + 0.5) - 0.5) * WIN;
    float2 old = u.track.zw + (fract((uvw - u.track.zw) / WIN + 0.5) - 0.5) * WIN;
    float d = any(abs(now - old) > 1.0) ? 0.0 : map.read(id).r;   // texel wrapped to new ground
    for (int i = 0; i < 2; i++) {
        if (u.skiDown[i] < 0.5) continue;
        if (length(now - u.ski[i].xy) > 2.2) continue;
        // Sweep between frames, or a fast yawed ski leaves scalloped edges.
        for (int k = 1; k <= 8; k++) {
        float4 S = mix(u.skiPrev[i], u.ski[i], k / 8.0);
        float2 q = now - S.xy; float c = cos(S.z), s = sin(S.z);
        float across = q.x * c + q.y * s, along = q.x * s - q.y * c;
        float al = along > 0 ? smoothstep(0.93, 0.86, along) : smoothstep(0.80, 0.70, -along);     // cut right up to the bent tip
        bool wide = u.skiDown[i] > 1.5; float w = wide ? 0.142 : 0.056;      // a snowboard is rounded at both ends
        if (wide) al = smoothstep(0.78, 0.68, abs(along));
        float inside = smoothstep(w + 0.055, w - 0.004, abs(across)) * al;
        float tilt = clamp(across * tan(S.w * 0.9), -0.05, 0.07);
        float cut = inside * ((wide ? 0.058 : 0.088) + 1.3 * tilt);      // a board floats higher than skis
        d = max(d, cut);
        float side = across * sign(S.w + 1e-4);
        float berm = exp(-pow((abs(across) - w - 0.094) / 0.042, 2)) * al * (0.018 + 0.05 * abs(S.w) * step(side, 0.0));
        berm *= 0.8 + 0.4 * vn((now + u.origin.xy) * 14);
        if (d < 0.004) d = min(d, -berm);
        }
    }
    map.write(float4(d, 0, 0, 0), id);
}
constexpr sampler wrapS(filter::linear, address::repeat);
constexpr sampler linS(filter::linear, address::clamp_to_edge);
static float trackAt(texture2d<float> t, float2 rel, constant U &u) {
    float2 a = abs(rel - u.track.xy);
    float k = smoothstep(WIN * 0.49, WIN * 0.44, max(a.x, a.y));
    return k > 0 ? t.sample(wrapS, rel / WIN, level(0)).r * k : 0;
}

// ---------------------------------------------------------------- geometry
struct VO { float4 clip [[position]]; float3 p; float3 n; float3 local; float4 color; float mat [[flat]]; float param; };
struct GB { float4 a [[color(0)]]; float4 b [[color(1)]]; };   // albedo+rough, normal+material

// Trail flags. Must match Flag.shape and Flag.paint in Profile.swift. q runs from 0 to 1 across and up the flag.
static bool flagShape(int st, float2 q) {
    if ((st >= 10 && st < 20) || (st >= 100 && st < 200)) return abs(q.y - 0.5) <= 0.5 * (1 - q.x);      // pennant
    return st < 200 || q.x < 0.72 + 0.56 * abs(q.y - 0.5);                                               // swallowtail
}
static float3 flagPaint(int st, float2 q, float3 c) {
    int k = st < 20 ? st % 10 : st % 100; float3 w = float3(0.88), dark = float3(0.012), gold = float3(1.0, 0.62, 0.01), red = float3(0.80, 0.02, 0.03);
    float2 p = float2((q.x - 0.5) * 1.44, q.y - 0.5); float r = length(p), t = atan2(p.x, p.y);
    if (k == 1) return fmod(floor(q.x * 6) + floor(q.y * 4), 2.0) > 0.5 ? c : w;
    if (k == 2) return fract(q.y * 3) > 0.5 ? c : w;
    if (k == 3) return q.y > q.x ? c : w;
    if (k == 20) return q.x < 0.3333 ? c : q.x < 0.6667 ? w : red;                                       // three upright bands
    if (k == 21) return q.y > 0.6667 ? dark : q.y > 0.3333 ? red : gold;
    if (k == 22 || k == 23) { bool on = abs(p.x + 0.17) < 0.09 || abs(p.y) < 0.09; return k == 22 ? (on ? gold : c) : (on ? c : w); }      // Nordic cross
    if (k == 24) return (abs(p.x) < 0.09 && abs(p.y) < 0.30) || (abs(p.y) < 0.09 && abs(p.x) < 0.30) ? w : c;
    if (k == 37) return abs(p.y) < 0.1667 ? w : c;
    if (k == 25) return r < 0.29 ? c : w;
    if (k == 26) { float s = abs(fract(t / 1.256637 + 0.5) - 0.5) * 1.256637; return r * (cos(s) + 1.376 * sin(s)) < 0.36 ? w : c; }      // star
    if (k == 27) return fract((p.x + p.y) * 3.2) > 0.5 ? c : w;
    if (k == 28) return q.x < 0.62 * (1 - 2 * abs(q.y - 0.5)) ? gold : q.y > 0.5 ? c : w;
    if (k == 29) { float m = p.y > 0 ? 0.42 * p.y - 0.09 : 0.42 * p.y + 0.09, h = p.y > 0 ? 0.02 + 0.12 * (1 - p.y * 0.8) : 0.15 * (1 + p.y / 0.42); return abs(p.y) < 0.42 && abs(p.x - m) < h ? gold : c; }      // lightning
    if (k == 30) { float h = q.y * 5.0; float3 v = float3(cos(h), cos(h - 2.094), cos(h + 2.094)) * 0.5 + 0.5; return v * v; }
    if (k == 31) return mix(gold, c, smoothstep(0.15, 0.85, q.x + 0.10 * sin(q.y * 19)));
    if (k == 32) {      // smiley
        if (length(float2(abs(p.x) - 0.12, p.y - 0.10)) < 0.045 || (abs(length(p - float2(0, 0.02)) - 0.23) < 0.028 && p.y < -0.06)) return dark;
        return r < 0.38 ? gold : c;
    }
    if (k == 33) return length(fract(float2(q.x * 4, q.y * 3)) - 0.5) < 0.30 ? w : c;
    if (k == 34) {      // skull and crossbones
        float2 s = p - float2(0, 0.07);
        if (length(float2(abs(s.x) - 0.075, s.y + 0.01)) < 0.045 || (abs(s.x) < 0.018 && abs(s.y + 0.10) < 0.022)) return dark;
        if (length(s) < 0.19 || (abs(s.x) < 0.10 && s.y < 0 && s.y > -0.23)) return w;
        return abs(p.x) < 0.42 && abs(abs(p.x) * 0.45 - abs(p.y + 0.20)) < 0.032 ? w : c;
    }
    if (k == 35) {      // snowflake
        float s = abs(fract(t / 1.047198 + 0.5) - 0.5) * 1.047198, x = r * sin(s), y = r * cos(s);
        return y < 0.40 && (x < 0.022 || (abs(y - 0.20 - x * 0.7) < 0.026 && x < 0.10) || (abs(y - 0.30 - x * 0.7) < 0.024 && x < 0.07)) ? w : c;
    }
    if (k == 36) { float x = p.x / 0.30, y = (p.y + 0.02) / 0.30, v = x * x + y * y - 1; return v * v * v - x * x * y * y * y < 0 ? c : w; }
    return c;
}

vertex VO meshV(uint vid [[vertex_id]], uint iid [[instance_id]], const device Vert *v [[buffer(0)]],
                const device Inst *in [[buffer(1)]], constant U &u [[buffer(2)]]) {
    VO o; Vert q = v[vid]; Inst k = in[iid];
    if (q.pos.w > 8.5 && q.pos.w < 9.5) { float t = q.pos.x * 7 - u.cam.w * 9 + k.m[3].z; q.pos.z += sin(t) * 0.10 * q.pos.x; q.nrm.x -= cos(t) * 0.5 * q.pos.x * q.nrm.z; }   // flag in the wind
    float4 w = k.m * float4(q.pos.xyz, 1);
    o.p = w.xyz; o.clip = u.viewProj * w; o.n = (k.m * float4(q.nrm.xyz, 0)).xyz;
    o.local = q.pos.xyz; o.color = k.color; o.mat = q.pos.w; o.param = q.nrm.w;
    return o;
}
vertex float4 meshShadowV(uint vid [[vertex_id]], uint iid [[instance_id]], const device Vert *v [[buffer(0)]],
                          const device Inst *in [[buffer(1)]], constant float4x4 &m [[buffer(2)]]) {
    return m * (in[iid].m * float4(v[vid].pos.xyz, 1));
}
static float tri(float v) { return abs(fract(v) - 0.5) - 0.25; }
// The rest of the designs, from pattern 23 up. Must match Skin.more in Designs.swift, line for line.
static float smooth(float a, float b, float v) { float t = saturate((v - a) / (b - a)); return t * t * (3 - 2 * t); }
// A random number for a pair of whole numbers. Whole-number arithmetic, so that it is exactly the same in Swift.
static float noise(float a, float b) { uint h = uint(int(a)) * 374761393u + uint(int(b)) * 668265263u; h = (h ^ (h >> 13)) * 1274126177u; return float((h ^ (h >> 16)) & 65535u) / 65536; }
static float len(float a, float b) { return sqrt(a * a + b * b); }
static float oval(float x, float y, float a, float b) { return smooth(1.08, 0.95, len(x / a, y / b)); }
static float3 rgb(float r, float g, float b) { return float3(r, g, b); }
static float3 blend(float3 a, float3 b, float t) { return a + (b - a) * t; }
static float3 hue(float h) { float3 r = cos(h * 6.28318 + float3(0, 2.094, 4.189)) * 0.5 + 0.5; return r * r; }
// Uneven cells: distance to the middle, distance to the edge, and a number for each cell.
static float3 cells(float x, float y) {
    float a = 9, b = 9, id = 0;
    for (int m = -1; m <= 1; m++) for (int n = -1; n <= 1; n++) {
        float i = floor(x) + m, j = floor(y) + n, h = noise(i, j), d = len(i + 0.5 + 0.8 * (h - 0.5) - x, j + 0.5 + 0.8 * (noise(j + 3.0, i + 7.0) - 0.5) - y);
        if (d < a) { b = a; a = d; id = h; } else if (d < b) b = d;
    }
    return float3(a, b - a, id);
}
static __attribute__((noinline)) float4 morePaint(int pat, float x, float z, float3 c) {
    float g = 0;
    switch (pat) {
    case 23: {      // leopard
        float row = floor(z / 0.030); float u = x / 0.030 + fract(row * 0.5); float h = noise(row, floor(u)); float k = noise(floor(u) + 7.0, row + 3.0); float px = fract(u) - 0.5 + (h - 0.5) * 0.24;
        float pz = fract(z / 0.030) - 0.5 + (k - 0.5) * 0.24; float d = len(px * 1.1, pz); float gap = abs(fract(atan2(px, pz) / 6.28318 + h) - 0.5);
        g = 1.0 - smooth(0.11, 0.05, abs(d - 0.27)) * smooth(0.05, 0.11, gap); c = blend(c, c * rgb(0.55, 0.40, 0.30), smooth(0.27, 0.22, d));
        break; }
    case 24: {      // snakeskin
        float p = abs(fract(x * 13.0 + 0.5) - 0.5) + abs(fract(z * 9.0) - 0.5); g = smooth(0.02, 0.06, abs(p - 0.5)); c = c * (p > 0.5 ? 0.40 : 1.0);
        c = blend(c, rgb(0.90, 0.86, 0.70), smooth(0.20, 0.15, p));
        break; }
    case 25: {      // giraffe
        float3 v = cells(x / 0.034, z / 0.034); g = 1.0; c = blend(rgb(0.90, 0.76, 0.46), c * (0.75 + 0.25 * v.z), smooth(0.08, 0.14, v.y));
        break; }
    case 26: {      // cracked ice
        float3 v = cells(x / 0.042, z / 0.042); g = 1.0; c = blend(rgb(0.92, 0.96, 1.0), c * (0.30 + 0.70 * v.z), smooth(0.02, 0.08, v.y));
        break; }
    case 27: {      // stained glass
        float3 v = cells(x / 0.030, z / 0.030); g = smooth(0.05, 0.11, v.y); c = blend(hue(v.z), c, 0.25);
        break; }
    case 28: {      // penguins
        float v = (0.5 - fract(z * 8.0)) / 8.0; float ax = abs(x); g = 1.0; c = blend(c, rgb(1.0, 0.42, 0.01), oval(ax - 0.009, v + 0.047, 0.0075, 0.0045));
        c = blend(c, rgb(0.012, 0.014, 0.02), max(oval(x, v + 0.008, 0.022, 0.038), oval(x, v - 0.027, 0.0155, 0.018)));
        c = blend(c, rgb(0.90, 0.90, 0.90), max(oval(x, v + 0.014, 0.0145, 0.028), oval(ax - 0.0062, v - 0.028, 0.0058, 0.0075)));
        c = blend(c, rgb(0.012, 0.014, 0.02), oval(ax - 0.0055, v - 0.029, 0.0022, 0.0028)); c = blend(c, rgb(1.0, 0.42, 0.01), smooth(1.1, 0.9, ax / 0.0055 + abs(v - 0.020) / 0.0050));
        break; }
    case 29: {      // paw prints
        float n = floor(z * 10.0); float v = (0.5 - fract(z * 10.0)) / 10.0; float ax = abs(x + (fract(n * 0.5) > 0.2 ? 0.013 : -0.013));
        float toes = max(oval(ax - 0.0052, v - 0.0135, 0.0042, 0.0062), oval(ax - 0.0142, v - 0.0050, 0.0038, 0.0056)); g = max(toes, oval(ax, v + 0.0085, 0.0125, 0.0105));
        break; }
    case 30: {      // shark teeth
        float t = abs(fract(z * 17.0) - 0.5) * 2.0; float e = abs(x); g = 1.0; float3 gum = c; c = blend(c * 0.10, rgb(0.90, 0.90, 0.88), smooth(0.0, 0.0016, e - 0.010 - 0.021 * t));
        c = blend(c, gum, smooth(0.0300, 0.0312, e));
        break; }
    case 31: {      // peacock
        float row = floor(z / 0.046); float u = fract(x / 0.044 + 0.5 + fract(row * 0.5)) - 0.5; float d = len(u * 1.15, fract(z / 0.046) - 0.55); g = 0.35 + 0.65 * smooth(0.46, 0.42, d);
        c = blend(c, rgb(0.95, 0.58, 0.05), smooth(0.36, 0.33, d)); c = blend(c, rgb(0.02, 0.62, 0.62), smooth(0.27, 0.24, d)); c = blend(c, rgb(0.02, 0.03, 0.40), smooth(0.15, 0.12, d));
        break; }
    case 32: {      // melon slice
        float e = abs(x); float row = floor(z / 0.032); float u = (fract(x / 0.022 + fract(row * 0.5)) - 0.5) * 0.022; float w = (fract(z / 0.032) - 0.5) * 0.032;
        g = 1.0 - oval(u, w, 0.0027, 0.0052) * step(e, 0.021); c = blend(c, rgb(0.85, 0.92, 0.70), smooth(0.0240, 0.0255, e)); c = blend(c, rgb(0.02, 0.36, 0.06), smooth(0.0285, 0.0300, e));
        break; }
    case 33: {      // sprinkles
        float i = floor(x / 0.017); float j = floor(z / 0.017); float a = noise(i, j) * 6.28318; float px = (fract(x / 0.017) - 0.5) * 0.017; float pz = (fract(z / 0.017) - 0.5) * 0.017;
        float along = max(abs(px * cos(a) + pz * sin(a)) - 0.0038, 0.0); float d = len(along, pz * cos(a) - px * sin(a)); g = 1.0;
        c = blend(c, hue(noise(j + 5.0, i + 9.0)), smooth(0.0023, 0.0015, d));
        break; }
    case 34: {      // pizza
        float row = floor(z / 0.044); float u = x / 0.044 + fract(row * 0.5) + 0.25; float px = (fract(u) - 0.5) * 0.044 + (noise(row, floor(u)) - 0.5) * 0.010;
        float pz = (fract(z / 0.044) - 0.5) * 0.044 + (noise(floor(u) + 4.0, row) - 0.5) * 0.010; float i = floor(x / 0.019); float j = floor(z / 0.019);
        float bit = step(0.55, noise(i + 2.0, j)) * oval((fract(x / 0.019) - 0.5) * 0.019, (fract(z / 0.019) - 0.5) * 0.019, 0.0065, 0.0032); g = 1.0;
        c = c * (0.86 + 0.14 * sin(x * 190.0 + 2.0 * sin(z * 120.0))); c = blend(c, rgb(0.05, 0.30, 0.03), bit); c = blend(c, rgb(0.42, 0.03, 0.01), oval(px, pz, 0.0155, 0.0155));
        c = blend(c, rgb(0.78, 0.07, 0.02), oval(px, pz, 0.0132, 0.0132));
        break; }
    case 35: {      // snowflakes
        float q = (fract(z * 14.0) - 0.5) / 14.0; float r = len(x, q); float a = abs(fract(atan2(x, q) * 0.95493 + 0.5) - 0.5) / 0.95493; float p = r * cos(a); float t = r * sin(a);
        float arm = smooth(0.0024, 0.0014, t) * smooth(0.0290, 0.0278, p); float twig = smooth(0.0022, 0.0012, abs(p - 0.0105 - t * 0.9)) * smooth(0.0090, 0.0080, t);
        float tip = smooth(0.0020, 0.0010, abs(p - 0.0185 - t * 0.9)) * smooth(0.0066, 0.0056, t); g = 1.0; c = blend(c, rgb(0.93, 0.96, 1.0), max(arm, max(twig, tip)));
        break; }
    case 36: {      // pines
        float y = fract(z * 9.0) / 9.0 - 0.010; float tier = floor(y / 0.026); float k = fract(y / 0.026); float wide = 0.004 + k * (0.011 + 0.005 * tier);
        float tree = smooth(0.0010, -0.0010, abs(x) - wide) * step(0.0, y) * step(y, 0.078); g = 1.0; c = blend(c, rgb(0.10, 0.05, 0.02), step(abs(x), 0.0035) * step(0.077, y) * step(y, 0.090));
        c = blend(c, rgb(0.01, 0.22, 0.08), tree); c = blend(c, rgb(0.92, 0.95, 1.0), tree * smooth(0.42, 0.34, k + 0.10 * sin(x * 700.0)));
        break; }
    case 37: {      // mountain peaks
        float y = fract(z * 6.5); float ridge = y - 0.12 - abs(x) * 15.0; float rock = smooth(0.0, 0.02, ridge); float jag = 0.24 * abs(fract(x * 75.0 + 0.5) - 0.5); g = 1.0;
        float3 stone = c * (x > 0.0 ? 0.45 : 1.0); c = blend(c * 0.12, stone, rock);
        c = blend(c, rgb(0.92, 0.95, 1.0) * (x > 0.0 ? 0.62 : 1.0), rock * smooth(0.02, 0.0, y - 0.32 - jag - abs(x) * 5.0));
        break; }
    case 38: {      // waves
        float v = z * 13.0 + 0.32 * sin(x * 88.0); float f = fract(v); float foam = smooth(0.16, 0.12, f) + 0.6 * smooth(0.03, 0.01, abs(f - 0.26)); g = 1.0;
        c = blend(c * (0.22 + 0.78 * f), rgb(0.90, 0.96, 1.0), min(foam, 1.0));
        break; }
    case 39: {      // northern lights
        float a = sin(z * 7.0 + 1.6 * sin(x * 42.0 + z * 9.0)); float b = 0.5 + 0.5 * sin(z * 5.0 + x * 38.0 + 2.0); g = 0.08 + 0.92 * (0.5 + 0.5 * a) * (0.5 + 0.5 * a);
        c = blend(c, rgb(c.y, c.x, c.z) * 0.4 + rgb(0.35, 0.02, 0.60) * 0.8, b);
        break; }
    case 40: {      // ringed planets
        float n = floor(z * 6.5); float v = (0.5 - fract(z * 6.5)) / 6.5; float px = x + (fract(n * 0.5) > 0.2 ? 0.005 : -0.005); float ru = px * 0.94 + v * 0.34; float rv = v * 0.94 - px * 0.34;
        float ring = len(ru / 0.032, rv / 0.010); float ball = oval(px, v, 0.0185, 0.0185); float band = smooth(1.04, 0.98, ring) * smooth(0.66, 0.72, ring) * (1.0 - ball * step(0.0, rv));
        float i = floor(x * 95.0); float j = floor(z * 95.0); float star = step(0.90, noise(i, j)) * smooth(0.0040, 0.0016, len(x - (i + 0.5) / 95.0, z - (j + 0.5) / 95.0));
        g = max(max(ball, band), star); c = blend(c * (0.72 + 0.28 * sin(rv * 420.0)), rgb(0.95, 0.80, 0.50), band); c = blend(c, rgb(0.95, 0.95, 0.95), star * (1.0 - max(ball, band)));
        break; }
    case 41: {      // maze
        float i = floor(x / 0.022); float j = floor(z / 0.022); float px = (fract(x / 0.022) - 0.5) * (noise(i, j) > 0.5 ? 1.0 : -1.0); float pz = fract(z / 0.022) - 0.5;
        float d = min(abs(len(px - 0.5, pz - 0.5) - 0.5), abs(len(px + 0.5, pz + 0.5) - 0.5)); g = smooth(0.19, 0.13, d);
        break; }
    case 42: {      // digital camo
        float i = floor(x / 0.0105); float j = floor(z / 0.0105); float w = sin(i * 0.9 + 2.0 * sin(j * 0.5)) + sin(j * 0.7 + 1.5 * sin(i * 1.1)) + (noise(i, j) - 0.5) * 1.5;
        g = w < -0.5 ? 0.12 : (w < 0.5 ? 0.45 : 1.0);
        break; }
    case 43: {      // honeycomb
        float sx = x / 0.021; float sz = z / 0.021; float ax = fract(sx) - 0.5; float az = (fract(sz / 1.73205) - 0.5) * 1.73205; float bx = fract(sx + 0.5) - 0.5;
        float bz = (fract(sz / 1.73205 + 0.5) - 0.5) * 1.73205; float near = step(len(ax, az), len(bx, bz)); float hx = bx + (ax - bx) * near; float hz = bz + (az - bz) * near;
        float d = max(abs(hx) * 0.5 + abs(hz) * 0.86603, abs(hx)); float h = noise(floor((sx - hx) * 2.0 + 0.5), floor((sz - hz) * 1.1547 + 0.5)); g = smooth(0.46, 0.41, d) * (0.45 + 0.55 * h);
        break; }
    case 44: {      // argyle
        float q = abs(fract(z * 10.0) - 0.5) / 10.0; float d = abs(x) / 0.030 + q / 0.050; float s = abs(x) / 0.030 + (0.050 - q) / 0.050; g = 1.0; c = blend(c * 0.22, c, smooth(1.02, 0.98, d));
        c = blend(c, rgb(0.90, 0.90, 0.90), smooth(0.05, 0.03, abs(s - 1.0)));
        break; }
    case 45: {      // spider web
        float q = (fract(z * 8.0) - 0.5) / 8.0; float r = len(x, q); float a = abs(fract(atan2(x, q) * 1.27324 + 0.5) - 0.5) / 1.27324; float rr = r * (0.80 + 0.5 * a);
        g = max(smooth(0.0016, 0.0008, r * sin(a)), smooth(0.0014, 0.0007, abs(fract(rr * 95.0) - 0.5) / 95.0));
        break; }
    case 46: {      // skulls
        float v = (0.5 - fract(z * 11.0)) / 11.0; float ax = abs(x); float jaw = smooth(0.0010, -0.0010, ax - 0.0125) * smooth(-0.0280, -0.0265, v) * step(v, 0.0);
        float eyes = max(oval(ax - 0.0090, v - 0.0050, 0.0064, 0.0070), oval(x, v + 0.0085, 0.0026, 0.0042)); float teeth = step(v, -0.0165) * smooth(0.18, 0.10, abs(fract(x * 160.0) - 0.5));
        g = max(oval(x, v - 0.008, 0.0225, 0.0205), jaw) * (1.0 - max(eyes, teeth));
        break; }
    case 47: {      // smileys
        float v = (0.5 - fract(z * 15.0)) / 15.0; float mouth = smooth(0.0022, 0.0013, abs(len(x, v - 0.001) - 0.0145)) * step(v, -0.0035);
        g = oval(x, v, 0.0250, 0.0250) * (1.0 - max(mouth, oval(abs(x) - 0.0082, v - 0.0070, 0.0030, 0.0054)));
        break; }
    case 48: {      // paint splatter
        float row = floor(z / 0.036); float u = x / 0.036 + fract(row * 0.5); float h = noise(row, floor(u)); float px = fract(u) - 0.5; float pz = fract(z / 0.036) - 0.5; float a = atan2(px, pz);
        float r = 0.30 + 0.09 * sin(a * 5.0 + h * 20.0) + 0.06 * sin(a * 8.0 + h * 40.0); g = 1.0; c = blend(c, hue(noise(floor(u) + 3.0, row + 8.0)), smooth(0.03, -0.03, len(px, pz) - r));
        break; }
    case 49: {      // marble
        float w = sin(z * 14.0 + x * 30.0 + 2.2 * sin(z * 6.0 + x * 22.0 + 1.5 * sin(x * 55.0 + z * 17.0))); g = 1.0;
        c = blend(c * (0.82 + 0.18 * w), rgb(0.95, 0.56, 0.10), smooth(0.15, 0.03, abs(w)));
        break; }
    case 50: {      // equalizer
        float j = floor(z / 0.015); float e = abs(x) / 0.042; float lit = step(e, 0.25 + 0.75 * noise(j, 3.0)) * step(abs(fract(e * 7.0) - 0.5), 0.36) * step(abs(fract(z / 0.015) - 0.5), 0.36);
        g = 0.05 + 0.95 * lit; c = blend(c, rgb(1.0, 0.75, 0.02), smooth(0.35, 0.50, e)); c = blend(c, rgb(1.0, 0.04, 0.02), smooth(0.62, 0.76, e));
        break; }
    case 51: {      // spirals
        float n = floor(z * 8.0); float q = (fract(z * 8.0) - 0.5) / 8.0 * (fract(n * 0.5) > 0.2 ? -1.0 : 1.0); float s = abs(fract(len(x, q) * 42.0 - atan2(x, q) / 6.28318) - 0.5); g = 1.0;
        c = blend(rgb(0.90, 0.90, 0.90), c, smooth(0.22, 0.28, s));
        break; }
    case 52: {      // flowers
        float n = floor(z * 14.0); float q = (fract(z * 14.0) - 0.5) / 14.0; float px = x + (fract(n * 0.5) > 0.2 ? 0.009 : -0.009); float r = len(px, q);
        float k = 0.5 + 0.5 * cos(atan2(px, q) * 5.0 + n); g = smooth(0.0010, -0.0010, r - 0.0125 - 0.0125 * sqrt(k));
        c = blend(c * (0.45 + 22.0 * r), rgb(1.0, 0.62, 0.02), smooth(0.0068, 0.0056, r));
        break; }
    case 53: {      // cherries
        float v = (0.5 - fract(z * 11.0)) / 11.0; float ax = abs(x); float stem = smooth(0.0019, 0.0010, abs(ax - 0.012 * (0.030 - v) / 0.036)) * step(-0.006, v) * step(v, 0.030); g = 1.0;
        c = blend(c, rgb(0.05, 0.36, 0.04), max(stem, oval(x - 0.010, v - 0.030, 0.0105, 0.0048))); c = blend(c, rgb(0.80, 0.01, 0.04), oval(ax - 0.0125, v + 0.0160, 0.0110, 0.0110));
        c = blend(c, rgb(1.0, 0.75, 0.75), oval(ax - 0.0155, v + 0.0120, 0.0022, 0.0030));
        break; }
    case 54: {      // meteors
        float i = floor(x / 0.019 + 0.5); float px = x - i * 0.019; float y = fract(z * 5.0 + noise(i, 1.0)) - 0.12; float t = clamp(y / 0.75, 0.0, 1.0);
        float tail = smooth(0.0010, -0.0010, abs(px) - 0.0042 * (1.0 - t)) * (1.0 - t) * step(0.0, y); float head = oval(px, y / 5.0, 0.0058, 0.0070); g = max(tail, head);
        c = blend(c, rgb(1.0, 0.95, 0.85), max(head, tail * smooth(0.30, 0.0, t)));
        break; }
    case 55: {      // tie-dye
        float q = (fract(z * 3.2) - 0.5) / 3.2; float a = atan2(x * 1.6, q); float t = len(x * 1.6, q) * 9.0 + 0.10 * sin(a * 8.0) + 0.05 * sin(a * 14.0); g = 1.0; c = blend(hue(t), c, 0.25);
        c = blend(c, rgb(0.95, 0.93, 0.90), 0.55 * smooth(0.12, 0.02, abs(fract(t * 2.0) - 0.5)));
        break; }
    case 56: {      // party lights
        float zc = (floor(z / 0.038) + 0.5) * 0.038; float px = x - 0.017 * sin(zc * 40.0); float bulb = oval(px, z - zc, 0.0085, 0.0115); float glow = exp(-len(px, z - zc) * 90.0) * 0.55;
        float wire = smooth(0.0018, 0.0010, abs(x - 0.017 * sin(z * 40.0))); g = max(bulb, max(glow, wire * 0.6)); c = blend(c, blend(hue(zc * 6.0), c, 0.15), max(bulb, 1.0 - wire));
        break; }
    case 57: {      // ladybird
        float row = floor(z / 0.040); float u = (fract(x / 0.034 + fract(row * 0.5) + 0.25) - 0.5) * 0.034; float w = (fract(z / 0.040) - 0.5) * 0.040;
        g = 1.0 - max(oval(u, w, 0.0088, 0.0098), smooth(0.0018, 0.0010, abs(x)));
        break; }
    case 58: {      // carbon fibre
        float i = floor(x / 0.008); float j = floor(z / 0.008); float over = step(fract((i + j) * 0.25), 0.4); float s = abs((over > 0.5 ? fract(x / 0.008) : fract(z / 0.008)) - 0.5);
        g = over * 0.20 + 0.10 - 0.12 * s; g = max(g, step(abs(x), 0.0045));
        break; }
    case 93: {      // carbon fibre with a rainbow running through the weave
        float i = floor(x / 0.008); float j = floor(z / 0.008); float over = step(fract((i + j) * 0.25), 0.4); float s = abs((over > 0.5 ? fract(x / 0.008) : fract(z / 0.008)) - 0.5);
        g = over * 0.62 + 0.10 - 0.16 * s; g = max(g, step(abs(x), 0.0045)); c = hue(z * 1.5 + x * 2.0);
        break; }
    case 59: {      // two-tone
        g = 1.0; c = blend(c, rgb(c.z, c.x, c.y), smooth(-0.70, 0.55, z));
        break; }
    case 60: {      // butterflies
        float v = (0.5 - fract(z * 12.0)) / 12.0; float ax = abs(x); float wings = max(oval(ax - 0.0135, v - 0.0080, 0.0130, 0.0115), oval(ax - 0.0100, v + 0.0100, 0.0090, 0.0095));
        float body = oval(x, v, 0.0026, 0.0170); g = max(wings, body); c = blend(c, c * 0.35, max(oval(ax - 0.0150, v - 0.0090, 0.0068, 0.0060), oval(ax - 0.0105, v + 0.0105, 0.0045, 0.0048)));
        c = blend(c, rgb(0.95, 0.95, 0.92), max(oval(ax - 0.0155, v - 0.0095, 0.0034, 0.0030), body));
        break; }
    case 61: {      // fish
        float v = (0.5 - fract(z * 10.0)) / 10.0; float ax = abs(x); float body = oval(x, v - 0.0080, 0.0165, 0.0250);
        float tail = smooth(0.0010, -0.0010, ax + (v + 0.0100) * 0.62) * step(-0.0370, v); g = 1.0; c = blend(c, rgb(1.0, 0.36, 0.01), max(body, tail));
        c = blend(c, rgb(0.95, 0.95, 0.95), body * smooth(0.0040, 0.0028, abs(v - 0.0060))); c = blend(c, rgb(0.95, 0.95, 0.95), tail * smooth(0.0034, 0.0022, abs(v + 0.0220)));
        c = blend(c, rgb(0.01, 0.01, 0.02), oval(ax - 0.0085, v - 0.0185, 0.0026, 0.0030));
        break; }
    case 62: {      // rubber ducks
        float v = (0.5 - fract(z * 12.0)) / 12.0; g = 1.0; c = blend(c, rgb(1.0, 0.36, 0.01), oval(x - 0.0190, v - 0.0095, 0.0068, 0.0036));
        c = blend(c, rgb(1.0, 0.74, 0.02), max(oval(x + 0.0030, v + 0.0110, 0.0210, 0.0130), oval(x - 0.0070, v - 0.0110, 0.0115, 0.0115)));
        c = blend(c, rgb(0.95, 0.55, 0.01), oval(x + 0.0060, v + 0.0100, 0.0095, 0.0050)); c = blend(c, rgb(0.01, 0.01, 0.02), oval(x - 0.0100, v - 0.0140, 0.0022, 0.0026));
        break; }
    case 63: {      // cats
        float v = (0.5 - fract(z * 12.5)) / 12.5; float ax = abs(x); float ears = smooth(0.0010, -0.0010, abs(ax - 0.0125) - (0.0255 - v) * 0.42) * step(0.0020, v);
        float eyes = oval(ax - 0.0082, v + 0.0005, 0.0038, 0.0052); float hair = step(0.0110, ax) * smooth(0.0014, 0.0007, abs(abs(v + 0.0085) - 0.0024));
        g = max(oval(x, v + 0.0040, 0.0215, 0.0175), ears) * (1.0 - max(eyes, hair)); c = blend(c, rgb(1.0, 0.20, 0.32), oval(x, v + 0.0085, 0.0030, 0.0022));
        break; }
    case 64: {      // bats
        float v = (0.5 - fract(z * 14.0)) / 14.0; float ax = abs(x); float top = smooth(0.0010, -0.0010, v - 0.0125 + ax * 0.10);
        float low = smooth(0.0010, -0.0010, ax * 0.22 - 0.0090 + 0.0060 * abs(sin(ax * 210.0)) - v); float ears = smooth(0.0008, -0.0008, abs(ax - 0.0038) - (0.0190 - v) * 0.35) * step(0.0050, v);
        g = 1.0; c = blend(c, rgb(0.012, 0.010, 0.020), max(max(top * low * step(ax, 0.0315), ears), oval(x, v, 0.0068, 0.0125)));
        c = blend(c, rgb(1.0, 0.85, 0.10), oval(ax - 0.0027, v - 0.0060, 0.0014, 0.0016));
        break; }
    case 65: {      // bones
        float v = (0.5 - fract(z * 10.0)) / 10.0; float ax = abs(x); float shaft = smooth(0.0008, -0.0008, ax - 0.0055) * step(abs(v), 0.0260);
        g = max(shaft, oval(ax - 0.0068, abs(v) - 0.0280, 0.0082, 0.0086));
        break; }
    case 66: {      // leaves
        float v = (0.5 - fract(z * 12.0)) / 12.0; float ax = abs(x); float t = clamp((v + 0.0370) / 0.0720, 0.0, 1.0);
        float vein = max(smooth(0.0014, 0.0006, ax), smooth(0.16, 0.08, abs(fract((v - ax * 0.9) * 105.0) - 0.5)));
        g = smooth(0.0010, -0.0010, ax - 0.0230 * sin(3.14159 * t) * (1.15 - 0.45 * t)) * step(0.001, t) * step(t, 0.999); c = c * (1.0 - 0.62 * vein);
        break; }
    case 67: {      // sunrays
        float q = (fract(z * 4.0) - 0.5) / 4.0; float r = len(x, q); float s = abs(fract(atan2(x, q) * 2.54648) - 0.5); g = 1.0; c = blend(c, rgb(1.0, 0.90, 0.66), smooth(0.22, 0.28, s));
        c = blend(c, rgb(1.0, 0.80, 0.10), smooth(0.0215, 0.0200, r));
        break; }
    case 68: {      // raindrops
        float n = floor(z * 16.0); float v = (0.5 - fract(z * 16.0)) / 16.0; float px = abs(x + (fract(n * 0.5) > 0.2 ? 0.0120 : -0.0120));
        float tip = smooth(0.0010, -0.0010, px - (0.0250 - v) * 0.31) * step(-0.0040, v); g = max(oval(px, v + 0.0075, 0.0105, 0.0105), tip);
        c = blend(c, rgb(0.95, 0.98, 1.0), oval(px - 0.0045, v + 0.0085, 0.0018, 0.0042));
        break; }
    case 69: {      // moon and stars
        float v = (0.5 - fract(z * 11.0)) / 11.0; float moon = oval(x, v, 0.0240, 0.0240) * (1.0 - oval(x - 0.0105, v - 0.0050, 0.0200, 0.0200));
        float s = sqrt(abs(x - 0.0130)) + sqrt(abs(v - 0.0050)); float k = sqrt(abs(x + 0.0190)) + sqrt(abs(abs(v) - 0.0340)); g = max(moon, max(smooth(0.114, 0.104, s), smooth(0.078, 0.070, k)));
        break; }
    case 70: {      // toadstools
        float v = (0.5 - fract(z * 13.0)) / 13.0; float ax = abs(x); float cap = oval(x, v + 0.0010, 0.0245, 0.0250) * step(-0.0010, v);
        float stem = smooth(0.0008, -0.0008, ax - 0.0095 + v * 0.10) * step(-0.0240, v) * step(v, 0.0); g = max(cap, stem);
        c = blend(c, rgb(0.92, 0.88, 0.76), max(stem, cap * max(oval(x, v - 0.0140, 0.0056, 0.0048), oval(ax - 0.0145, v - 0.0065, 0.0044, 0.0040))));
        break; }
    case 71: {      // doughnuts
        float v = (0.5 - fract(z * 13.0)) / 13.0; float r = len(x, v); float wavy = 0.0012 * sin(atan2(x, v) * 7.0); float i = floor(x / 0.0068); float j = floor(z / 0.0068);
        float icing = smooth(0.0008, -0.0008, abs(r - 0.0165) - 0.0072 - wavy);
        float bit = oval((fract(x / 0.0068) - 0.5) * 0.0068, (fract(z / 0.0068) - 0.5) * 0.0068, 0.0013, 0.0026) * step(0.35, noise(i, j)); g = smooth(0.0010, -0.0010, abs(r - 0.0165) - 0.0102);
        c = blend(rgb(0.82, 0.48, 0.17), c, icing); c = blend(c, hue(noise(j + 2.0, i + 6.0)), bit * icing);
        break; }
    case 72: {      // ice cream
        float v = (0.5 - fract(z * 9.5)) / 9.5; float ax = abs(x); float cone = smooth(0.0008, -0.0008, ax - (v + 0.0440) * 0.40) * step(v, 0.0020);
        float grid = max(smooth(0.16, 0.08, abs(fract((x + v) * 130.0) - 0.5)), smooth(0.16, 0.08, abs(fract((x - v) * 130.0) - 0.5)));
        float drip = smooth(0.0010, -0.0010, ax - 0.0200) * step(-0.0035 - 0.0030 * sin(x * 420.0), v) * step(v, 0.0120); float scoop = max(oval(x, v - 0.0130, 0.0210, 0.0190), drip);
        float top = oval(x, v - 0.0350, 0.0064, 0.0064); g = max(cone, max(scoop, top)); c = blend(c, rgb(0.86, 0.52, 0.18) * (1.0 - 0.45 * grid), cone * (1.0 - scoop));
        c = blend(c, rgb(0.85, 0.01, 0.05), top);
        break; }
    case 73: {      // strawberries
        float v = (0.5 - fract(z * 12.5)) / 12.5; float ax = abs(x); float t = clamp((0.0100 - v) / 0.0400, 0.0, 1.0); float u = clamp((v - 0.0100) / 0.0110, 0.0, 1.0);
        float berry = smooth(0.0010, -0.0010, ax - 0.0225 * (1.0 - t * t) * sqrt(1.0 - u * u)) * step(-0.0295, v) * step(v, 0.0205); float row = floor(v / 0.0085);
        float seed = oval((fract(x / 0.0095 + fract(row * 0.5)) - 0.5) * 0.0095, (fract(v / 0.0085) - 0.5) * 0.0085, 0.0013, 0.0021);
        float leaf = max(oval(ax - 0.0085, v - 0.0190, 0.0105, 0.0042), oval(x, v - 0.0240, 0.0026, 0.0070)); g = max(berry, leaf); c = blend(c, rgb(1.0, 0.78, 0.25), seed);
        c = blend(c, rgb(0.05, 0.42, 0.05), leaf);
        break; }
    case 74: {      // bricks
        float row = floor(z / 0.0200); float u = x / 0.0420 + fract(row * 0.5); float ex = (0.5 - abs(fract(u) - 0.5)) * 0.0420; float ez = (0.5 - abs(fract(z / 0.0200) - 0.5)) * 0.0200; g = 1.0;
        c = blend(rgb(0.55, 0.52, 0.48), c * (0.62 + 0.38 * noise(floor(u), row)), smooth(0.0010, 0.0020, min(ex, ez)));
        break; }
    case 75: {      // houndstooth
        float p = fract(x / 0.0240); float q = fract(z / 0.0240); float a = step(0.5, p); float b = step(0.5, q); float d = step(0.5, fract((p + q) * 2.0)); g = abs(a - b) < 0.5 ? a : d;
        break; }
    case 76: {      // bubbles
        float row = floor(z / 0.0380); float u = x / 0.0380 + fract(row * 0.5) + 0.25; float h = noise(row, floor(u)); float px = (fract(u) - 0.5) * 0.0380;
        float pz = (fract(z / 0.0380) - 0.5) * 0.0380; float r = 0.0085 + 0.0085 * h; float d = len(px, pz); float shine = oval(px - r * 0.40, pz + r * 0.40, r * 0.26, r * 0.20);
        g = max(max(smooth(0.0022, 0.0012, abs(d - r)), 0.30 * smooth(r, r - 0.001, d)), shine); c = blend(c, rgb(0.95, 0.98, 1.0), shine);
        break; }
    case 77: {      // music notes
        float n = floor(z * 13.0); float v = (0.5 - fract(z * 13.0)) / 13.0; float px = x + (fract(n * 0.5) > 0.2 ? 0.0080 : -0.0060); float ox = px + 0.0065; float oy = v + 0.0170;
        float head = oval(ox * 0.92 + oy * 0.38, oy * 0.92 - ox * 0.38, 0.0100, 0.0070); float stem = smooth(0.0024, 0.0015, abs(px - 0.0010)) * step(-0.0170, v) * step(v, 0.0270);
        float flag = smooth(0.0048, 0.0036, abs(v - 0.0230 + (px - 0.0010) * 0.85)) * step(0.0010, px) * step(px, 0.0150); g = 1.0 - max(head, max(stem, flag));
        break; }
    case 78: {      // ghosts
        float v = (0.5 - fract(z * 13.0)) / 13.0; float ax = abs(x); float dome = oval(x, v - 0.0050, 0.0195, 0.0215) * step(0.0050, v);
        float sheet = smooth(0.0008, -0.0008, ax - 0.0190) * step(-0.0260 + 0.0058 * abs(sin(x * 248.0)), v) * step(v, 0.0052);
        float face = max(oval(ax - 0.0072, v - 0.0070, 0.0036, 0.0056), oval(x, v + 0.0045, 0.0034, 0.0044)); g = max(dome, sheet) * (1.0 - face);
        break; }
    case 79: {      // rockets
        float v = (0.5 - fract(z * 8.5)) / 8.5; float ax = abs(x); float t = clamp((v + 0.0060) / 0.0480, -1.0, 1.0);
        float hull = smooth(0.0010, -0.0010, ax - 0.0135 * (1.0 - t * t)) * step(-0.0260, v);
        float fins = smooth(0.0010, -0.0010, ax - 0.0100 + (v + 0.0060) * 0.55) * step(-0.0300, v) * step(v, -0.0060);
        float fire = smooth(0.0010, -0.0010, ax - (v + 0.0540) * 0.36) * step(v, -0.0260) * step(-0.0510, v); g = 1.0;
        c = blend(c, blend(rgb(1.0, 0.80, 0.08), rgb(1.0, 0.18, 0.01), smooth(-0.0280, -0.0480, v)), fire); c = blend(c, rgb(0.85, 0.03, 0.03), fins); c = blend(c, rgb(0.92, 0.92, 0.94), hull);
        c = blend(c, rgb(0.85, 0.03, 0.03), hull * step(0.0220, v)); c = blend(c, rgb(0.03, 0.30, 0.75), oval(x, v - 0.0080, 0.0062, 0.0062));
        break; }
    case 80: {      // flying saucers
        float v = (0.5 - fract(z * 11.0)) / 11.0; float ax = abs(x); float dish = oval(x, v - 0.0060, 0.0285, 0.0082); float dome = oval(x, v - 0.0120, 0.0135, 0.0140) * step(0.0100, v);
        float beam = smooth(0.0010, -0.0010, ax - 0.0060 + (v - 0.0020) * 0.45) * step(v, 0.0020) * step(-0.0400, v);
        float lamp = max(oval(x, v - 0.0050, 0.0026, 0.0026), max(oval(ax - 0.0100, v - 0.0055, 0.0026, 0.0026), oval(ax - 0.0195, v - 0.0065, 0.0022, 0.0022)));
        g = max(max(dish, dome), 0.45 * beam); c = blend(blend(c, rgb(0.45, 1.0, 0.35), beam * (1.0 - dish)), rgb(0.35, 0.85, 1.0), dome * (1.0 - dish)); c = blend(c, rgb(1.0, 0.90, 0.20), lamp);
        break; }
    case 81: {      // space bugs
        float v = (0.5 - fract(z * 14.0)) / 14.0; float j = floor((0.0232 - v) / 0.0058); float k = floor(abs(x) / 0.0058 + 0.5); float a = j < 1.0 ? 8.0 : (j < 2.0 ? 4.0 : (j < 3.0 ? 15.0 : 27.0));
        float b = j < 5.0 ? 63.0 : (j < 6.0 ? 47.0 : (j < 7.0 ? 40.0 : 6.0)); float m = j < 4.0 ? a : b; float lo = k < 1.0 ? 1.0 : (k < 2.0 ? 2.0 : 4.0);
        float hi = k < 4.0 ? 8.0 : (k < 5.0 ? 16.0 : 32.0); float bit = floor(m / (k < 3.0 ? lo : hi)); g = step(0.25, fract(bit * 0.5)) * step(0.0, j) * step(j, 7.5) * step(k, 5.5);
        break; }
    case 82: {      // dice
        float v = (0.5 - fract(z * 15.0)) / 15.0; float ax = abs(x); float av = abs(v); float d = len(max(ax - 0.0175, 0.0), max(av - 0.0175, 0.0));
        float pips = max(oval(ax - 0.0120, av - 0.0120, 0.0044, 0.0044), oval(x, v, 0.0044, 0.0044)); g = smooth(0.0060, 0.0045, d) * (1.0 - pips);
        break; }
    case 83: {      // pumpkins
        float v = (0.5 - fract(z * 13.0)) / 13.0; float ax = abs(x); float body = max(oval(ax - 0.0105, v + 0.0030, 0.0140, 0.0185), oval(x, v + 0.0030, 0.0110, 0.0195));
        float eyes = smooth(0.0008, -0.0008, abs(ax - 0.0085) - (0.0085 - v) * 0.62) * step(0.0005, v);
        float grin = smooth(0.0006, -0.0006, abs(v + 0.0095 - ax * 0.28) - 0.0036) * step(ax, 0.0155) * (1.0 - step(abs(ax - 0.0060), 0.0018) * step(-0.0085, v));
        float stalk = smooth(0.0008, -0.0008, abs(x - (v - 0.0150) * 0.3) - 0.0032) * step(0.0140, v) * step(v, 0.0260); g = max(body * (1.0 - max(eyes, grin)), stalk);
        c = c * (0.72 + 0.28 * smooth(0.0002, 0.0022, abs(ax - 0.0085))); c = blend(c, rgb(0.08, 0.38, 0.05), stalk);
        break; }
    case 84: {      // footballs
        float v = (0.5 - fract(z * 14.0)) / 14.0; float r = len(x, v); float a = abs(fract(atan2(x, v) * 0.79577 + 0.5) - 0.5) / 0.79577; float b = 0.62832 - a;
        float ball = oval(x, v, 0.0255, 0.0255); float mid = smooth(0.0088, 0.0076, r * cos(b)); float rim = smooth(0.0190, 0.0202, r * cos(a));
        float seam = smooth(0.0014, 0.0007, r * sin(a)) * step(0.0080, r); g = 1.0; c = blend(c, rgb(0.93, 0.93, 0.93), ball); c = blend(c, rgb(0.015, 0.015, 0.02), ball * max(mid, max(rim, seam)));
        break; }
    case 85: {      // basketballs
        float v = (0.5 - fract(z * 14.0)) / 14.0; float ax = abs(x); float line = min(min(ax, abs(v)), abs(len(ax - 0.0310, v) - 0.0190));
        g = oval(x, v, 0.0255, 0.0255) * smooth(0.0007, 0.0016, line);
        break; }
    case 86: {      // wood
        float w = x * 170.0 + 3.0 * sin(z * 6.0) + 1.6 * sin(z * 17.0 + x * 30.0); float f = 0.5 + 0.5 * sin(w + 1.2 * sin(w * 0.37)); g = 1.0; c = c * (0.42 + 0.58 * f);
        break; }
    case 87: {      // circuit board
        float i = floor(x / 0.0200); float j = floor(z / 0.0200); float px = (fract(x / 0.0200) - 0.5) * (noise(i, j) > 0.5 ? 1.0 : -1.0); float pz = fract(z / 0.0200) - 0.5;
        float d = abs(abs(px + pz) - 0.5) * 0.7071; float nx = 0.5 - abs(px); float nz = 0.5 - abs(pz); float node = min(len(nx, pz), len(px, nz));
        g = max(smooth(0.10, 0.06, d) * step(0.13, node), smooth(0.05, 0.02, abs(node - 0.15))); g = max(g, 0.10);
        break; }
    case 88: {      // low poly
        float i = floor(x / 0.0340 + 0.5); float j = floor(z / 0.0340); float p = fract(x / 0.0340 + 0.5); float q = fract(z / 0.0340); float flip = fract((i + j) * 0.5) > 0.2 ? 1.0 : 0.0;
        float s = step(1.0, (flip > 0.5 ? 1.0 - p : p) + q); g = 0.16 + 0.84 * noise(i * 2.0 + s, j);
        break; }
    case 89: {      // diagonal stripes
        g = 1.0; c = blend(rgb(0.92, 0.92, 0.92), c, smooth(0.23, 0.27, abs(fract((z + x) * 13.0) - 0.5)));
        break; }
    case 90: {      // bands
        float n = floor(z * 24.0); float k = n - 3.0 * floor(n / 3.0); g = 1.0; c = k < 1.0 ? c : (k < 2.0 ? c * 0.40 : blend(c, rgb(0.95, 0.95, 0.95), 0.72));
        break; }
    case 91: {      // cubes
        float sx = x / 0.0300; float sz = z / 0.0300; float ax = fract(sx) - 0.5; float az = (fract(sz / 1.73205) - 0.5) * 1.73205; float bx = fract(sx + 0.5) - 0.5;
        float bz = (fract(sz / 1.73205 + 0.5) - 0.5) * 1.73205; float near = step(len(ax, az), len(bx, bz)); float hx = bx + (ax - bx) * near; float hz = bz + (az - bz) * near;
        float a = fract(atan2(hx, hz) / 6.28318 + 0.16667) * 3.0; g = 1.0; c = a < 1.0 ? c * 0.22 : (a < 2.0 ? c * 0.55 : blend(c, rgb(1.0, 1.0, 1.0), 0.15));
        break; }
    case 92: {      // tartan
        float a = step(abs(fract(x * 18.0 + 0.25) - 0.5), 0.24); float b = step(abs(fract(z * 10.0) - 0.5), 0.24); g = 0.16 + 0.42 * a + 0.42 * b;
        c = blend(c, rgb(1.0, 0.78, 0.10), smooth(0.0018, 0.0010, abs(fract(z * 10.0 + 0.5) - 0.5) / 10.0)); c = blend(c, rgb(0.92, 0.92, 0.92), smooth(0.0016, 0.0009, abs(abs(x) - 0.0140)));
        g = max(g, max(smooth(0.0018, 0.0010, abs(fract(z * 10.0 + 0.5) - 0.5) / 10.0), smooth(0.0016, 0.0009, abs(abs(x) - 0.0140))));
        break; }
    default: break;
    }
    return float4(c, g);
}
// The colour at a point on the ski, and in w how much of it shows. Must match Skin.paint in Profile.swift.
static float4 skiPaint(int pat, float x, float z, float3 c) {
    if (pat > 22) return morePaint(pat, x, z, c);
    float g = 0;
    if (pat == 1) g = smoothstep(0.35, -0.75, z);
    else if (pat == 2) g = fmod(floor(z / 0.03 + 100) + floor(x / 0.03 + 100), 2.0);
    else if (pat == 3) g = smoothstep(0.004, 0.0, abs(x - tri(z * 6) * 0.13) - 0.010);
    else if (pat == 4) g = smoothstep(0.022, 0.019, length(float2(x, (fract(z * 12) - 0.5) / 12)));
    else if (pat == 5) g = smoothstep(0.013, 0.011, abs(x)) + smoothstep(0.003, 0.001, abs(abs(x) - 0.026));
    else if (pat == 6) {
        float f = z + 0.50 - 0.42 * abs(fract(x * 26 + 0.5) - 0.5) * 2 * (0.65 + 0.35 * sin(x * 95 + 1));
        g = smoothstep(0.012, 0.0, f); c = mix(c, float3(1.0, 0.72, 0.04), smoothstep(-0.03, -0.30, f));
    } else if (pat == 7) {
        float q = (fract(z * 9) - 0.5) / 9, k = abs(fract(atan2(x, -q) * 0.795775) - 0.5) * 2;
        g = smoothstep(0.002, 0.0, length(float2(x, q)) - 0.014 - 0.022 * pow(k, 1.5));
    } else if (pat == 8) {
        float v = sin(x * 70 + sin(z * 9) * 2) + sin(z * 23 + sin(x * 60) * 1.5);
        g = 0.22 + 0.33 * smoothstep(-0.42, -0.36, v) + 0.45 * smoothstep(0.50, 0.56, v);
    } else if (pat == 9) g = smoothstep(0.03, 0.0, abs(fract((z - abs(x) * 1.5) * 7) - 0.5) - 0.22);
    else if (pat == 10) { float3 r = cos(z * 0.75 * 6.28318 + float3(0, 2.094, 4.189)) * 0.5 + 0.5; c = r * r; g = 1; }
    else if (pat == 11) {
        float d = abs(x - tri(z * 3.1) * 0.10 - tri(z * 10.7 + 0.3) * 0.045);
        g = smoothstep(0.007, 0.004, d) + 0.35 * exp(-d * 70); c = mix(c, float3(1), 0.7 * smoothstep(0.004, 0.001, d));
    } else if (pat == 12) {
        float cloud = 0.5 + 0.25 * sin(z * 11 + sin(x * 50) * 1.2) + 0.25 * sin(z * 5 - x * 45); float2 q = floor(float2(z, x) * 95);
        float star = step(0.90, fract(sin(q.x * 12.9898 + q.y * 78.233) * 437.585)) * smoothstep(0.0042, 0.0015, length(float2(z, x) - (q + 0.5) / 95));
        g = max(cloud * cloud, star); c = mix(c, float3(1), star);
    } else if (pat == 13) g = 1;
    else if (pat == 14) {
        float v = abs(fract(z * 9 + abs(x) * 9 + (x > 0 ? 0.35 : 0) + 0.12 * sin(z * 31)) - 0.5);
        g = smoothstep(0.0, 0.05, v - 0.30 * smoothstep(0.004, 0.045, abs(x)));
    } else if (pat == 15) g = 1 - smoothstep(0.62, 0.70, sin(x * 55 + sin(z * 7) * 3) + sin(z * 17 + sin(x * 40) * 2));
    else if (pat == 16) { g = 1; c = mix(c, float3(1.0, 0.62, 0.05), smoothstep(-0.75, 0.70, z)); }
    else if (pat == 17) {
        float row = floor(z / 0.026), u = fract(x / 0.030 + 0.5 * (row - 2 * floor(row / 2))) - 0.5;
        g = 0.12 + 0.88 * smoothstep(1.05, 0.25, length(float2(u * 1.7, fract(z / 0.026))));
    } else if (pat == 18) g = max(smoothstep(0.40, 0.46, abs(fract(x * 32) - 0.5)), smoothstep(0.43, 0.47, abs(fract(z * 15) - 0.5))) + 0.12;
    else if (pat == 19) {
        float u = x / 0.024, v = 0.15 - (fract(z * 10) - 0.5) / 0.24, k = u * u + v * v - 1;
        g = smoothstep(0.05, -0.05, k * k * k - u * u * v * v * v);
    } else if (pat == 20) {
        float d = abs(sin(x * 62 + sin(z * 12) * 2) + sin(z * 26 + sin(x * 50) * 2));
        g = smoothstep(0.50, 0.05, d); c = mix(c, float3(1.0, 0.85, 0.15), smoothstep(0.22, 0.02, d));
    } else if (pat == 21) g = 0.10 + 0.45 * smoothstep(0.02, 0.0, abs(fract(x * 18 + 0.25) - 0.5) - 0.24) + 0.45 * smoothstep(0.02, 0.0, abs(fract(z * 10) - 0.5) - 0.24);
    else if (pat == 22) {
        float f = z + 0.50 - 0.42 * abs(fract(x * 26 + 0.5) - 0.5) * 2 * (0.65 + 0.35 * sin(x * 95 + 1));
        g = smoothstep(0.012, 0.0, f); c = mix(c, float3(0.45, 0.92, 1.0), smoothstep(-0.03, -0.30, f));
    }
    else g = smoothstep(0.004, 0.0, abs(fract((z + x * 1.6) * 5.0) - 0.5) - 0.13 * smoothstep(0.1, -0.85, z)) * step(z, 0.05);
    return float4(c, g);
}
// A snowboard wears the same graphics, scaled up: one colour at the nose, the other at the tail. Must match Skin.boardPaint.
static float4 boardPaint(int pat, float x, float z, float3 a, float3 b) {
    bool ends = pat == 0 || pat == 1 || pat == 6 || pat == 16 || pat == 22 || pat == 59, full = ends || pat == 10 || pat == 11 || pat == 39 || pat == 55;
    return skiPaint(pat, x / 2.4, ends ? -abs(z) * 1.13 : full ? z * 1.13 : z / 2.4, z + x * 0.5 < 0 ? a : b);
}
// Tilts a normal to follow a small height map, in metres.
static float3 bumped(float3 n, float3 p, float h) {
    float3 dx = dfdx(p), dy = dfdy(p), a = cross(dy, n), b = cross(n, dx); float d = dot(dx, a);
    float3 v = abs(d) * n - (d < 0 ? -1.0 : 1.0) * (dfdx(h) * a + dfdy(h) * b); return dot(v, v) > 0 ? normalize(v) : n;
}
// Trees are drawn without the ski designs, so that those cost nothing there.
constant bool treesOnly [[function_constant(0)]];
constant bool designs = !is_function_constant_defined(treesOnly);
fragment GB meshF(VO i [[stage_in]], constant U &u [[buffer(0)]]) {
    float3 n = normalize(i.n), a = 0.5; float rough = 0.6, id = 1; int m = int(i.mat + 0.5);
    float3 V = normalize(u.cam.xyz - i.p);
    if (m != 6 && dot(n, V) < 0) n = -n;
    if (designs && m == 2) {                               // ski topsheet: lacquered graphic
        float z = i.local.z, x = i.local.x; id = 2; rough = 0.10;
        float3 base = float3(0.012, 0.016, 0.026);
        float4 paint = skiPaint(int(i.color.w + 0.5), x, z, i.color.rgb);
        a = mix(base, paint.rgb, saturate(paint.w));
        float3 fade = mix(paint.rgb, base, smoothstep(-0.84, -0.60, z));
        a = max(a, fade * step(z, -0.60));
        a = mix(a, paint.rgb, smoothstep(0.50, 0.505, z) * step(z, 0.74));
        a = mix(a, float3(0.85), step(abs(z - 0.49), 0.006) + step(abs(abs(x) - 0.034), 0.0012) * step(abs(z), 0.62));
    } else if (designs && m == 22) {                       // snowboard topsheet
        float z = i.local.z, x = i.local.x, e = abs(z); id = 2; rough = 0.10; float3 base = float3(0.012, 0.016, 0.026);
        float4 paint = boardPaint(int(i.color.w + 0.5), x, z, i.color.rgb, u.second.rgb);
        a = mix(base, paint.rgb, saturate(paint.w));
        a = max(a, mix(base, paint.rgb, smoothstep(0.58, 0.76, e)));
        a = mix(a, float3(0.85), saturate(step(abs(x), 0.112) * step(0.1095, abs(x)) * step(e, 0.52) + step(abs(z + x * 0.5), 0.0035) * step(0.05, length(i.color.rgb - u.second.rgb))));
    } else if (m == 23) { a = i.color.rgb; rough = 0.35;                              // coloured binding parts
    } else if (m == 3) { a = float3(0.62, 0.64, 0.68); rough = 0.22; id = 3; }     // steel edge
    else if (m == 4) { float z = i.local.z; a = mix(float3(0.02), i.color.rgb, step(abs(fract(z * 1.6 + 0.5) - 0.5), 0.36)); rough = 0.25; }
    else if (m == 5) { a = float3(0.022, 0.024, 0.03); rough = 0.38; }             // binding plastic
    else if (m == 6) {                                                              // conifer
        float2 w = i.p.xz + u.origin.xy;
        float nz = 0.6 * vn(float2(w.x + i.p.y * 0.7, w.y - i.p.y * 0.9) * 11) + 0.4 * vn(float2(w.x - i.p.y, w.y + i.p.y * 0.6) * 27);
        float snow = smoothstep(0.78, 0.50, i.param + (nz - 0.5) * 0.9) * step(0.0, n.y);
        a = mix(float3(0.018, 0.040, 0.026) * (0.6 + nz * 0.9), float3(0.86, 0.90, 0.95), snow);
        rough = 0.9; id = mix(1.0, 0.0, step(0.5, snow));
        n = normalize(n + (h3(int2(floor(float2(w.x + i.p.y, w.y - i.p.y) * 26))) - 0.5) * 0.55);
    } else if (m == 7) { a = float3(0.055, 0.036, 0.024); rough = 0.95; }
    else if (m == 8) { a = float3(0.75); rough = 0.3; }
    else if (m == 9) {                                                              // trail flag
        float2 q = float2((i.local.x - 0.03) / 0.78, (i.local.y - 1.0) / 0.54); int st = int(i.color.w + 0.5);
        if (!flagShape(st, q)) discard_fragment();
        a = flagPaint(st, q, i.color.rgb); rough = 0.7;
    } else if (m == 10) { a = i.color.rgb; rough = 0.5; }                            // gate banner
    else if (m == 11) { a = float3(fmod(floor(i.local.x / 0.3 + 100) + floor(i.local.y / 0.3 + 100), 2.0) * 0.86 + 0.02); rough = 0.5; }
    else if (m == 12) { a = float3(0.90, 0.93, 0.97); rough = 0.85; id = 0; }          // packed snow
    else if (m == 13) {                                                             // quilted jacket
        float near = smoothstep(9.0, 3.0, length(u.cam.xyz - i.p)), panel = step(5.0, i.param), t = i.param - 10 * panel, q = i.param > 1.2 && i.param < 9.99 ? 0 : abs(sin(t * PI / 0.062));      // a plain seam where the panels meet
        if (q == 0) t = 0, panel = 1;
        float creases = vn(i.local.xy * 38 + i.local.z * 21) + 0.5 * vn(i.local.yz * 90);
        n = bumped(n, i.p, near * (0.0075 * pow(q, 0.45) + 0.0032 * creases * (1.3 - q)));
        a = mix(i.color.rgb, i.color.rgb * 0.34 + 0.008, panel) * (0.62 + 0.38 * pow(q, 0.35)) * (0.94 + 0.12 * vn(i.local.xy * 900 + i.local.z * 700) * near); rough = 0.62;
    } else if (m == 14) {                                                            // skin, warmer on the nose and cheeks
        a = mix(float3(0.66, 0.38, 0.27), float3(0.13, 0.055, 0.032), i.color.w); float warm = smoothstep(0.055, 0.015, abs(i.local.y - 0.055)) * smoothstep(0.06, 0.11, i.local.z);
        a = mix(a, a * float3(1.12, 0.74, 0.70), 0.65 * warm); a = mix(a, a * float3(0.72, 0.36, 0.36), saturate(i.param)); rough = 0.50;
    } else if (m == 24) {                                                            // penguin: 0 is the body, 1 orange, 2 plain dark feathers
        float3 l = i.local; float down = vn(float2(l.x * 90 + l.z * 70, l.y * 55)); rough = 0.55;
        float3 dark = float3(0.020, 0.023, 0.032) * (0.7 + 0.7 * down), white = float3(0.86, 0.86, 0.83) * (0.90 + 0.14 * down); a = dark;
        if (i.param < 0.5) {
            float front = smoothstep(0.0, 0.025, l.z + 0.03 - 0.30 * abs(l.x) - 0.10 * smoothstep(0.20, 0.05, l.y)), chest = smoothstep(0.915, 0.885, l.y - 0.10 * abs(l.x)); a = mix(dark, white, front * chest);
            float2 c = float2(l.z - 0.012, (l.y - 0.955) * 0.55); float patch = smoothstep(0.050, 0.034, length(c)) * smoothstep(0.045, 0.070, abs(l.x)); a = mix(a, float3(0.95, 0.50, 0.03), patch);      // golden patches behind the cheeks
            a = mix(a, float3(0.93, 0.70, 0.25), front * chest * smoothstep(0.74, 0.90, l.y) * 0.75);
        } else if (i.param < 1.5) { a = float3(0.90, 0.34, 0.03); rough = 0.4; }
    } else if (m == 15) {                                                            // hair
        float s = vn(float2(i.local.x * 420 + i.local.z * 300, i.local.y * 24)); a = mix(float3(0.24, 0.12, 0.045), float3(0.012, 0.009, 0.008), saturate(i.color.w * 1.6)) * (0.55 + 0.9 * s); rough = 0.45;
    } else if (m == 16) { a = mix(float3(1.0, 0.42, 0.10), float3(0.25, 0.42, 1.0), smoothstep(0.085, 0.155, i.local.y + 0.25 * i.local.x)); rough = 0.05; id = 3; }      // mirrored lens
    else if (m == 17) {                                                              // trousers
        float near = smoothstep(9.0, 3.0, length(u.cam.xyz - i.p)), folds = vn(float2(i.param * 34, i.local.x * 30)) + 0.5 * vn(i.local.yz * 70);
        n = bumped(n, i.p, near * 0.0055 * folds); a = mix(float3(0.035, 0.040, 0.052), i.color.rgb, 0.05) * (0.75 + 0.35 * folds); rough = 0.75;
    } else if (m == 19) {                                                            // knitted neck warmer, gathered in soft folds
        float near = smoothstep(9.0, 3.0, length(u.cam.xyz - i.p)), a0 = atan2(i.local.x, i.local.z), fold = sin(i.param * 210 + 2.2 * sin(a0 * 2.5) + 3 * vn(i.local.xy * 22)), knit = sin(i.local.y * 2600) * sin(a0 * 190);
        n = bumped(n, i.p, near * (0.0016 * fold + 0.0002 * knit)); float band = smoothstep(0.004, 0.003, abs(abs(i.local.y - 0.022) - 0.010));
        a = mix(i.color.rgb * 0.22 + 0.015, float3(0.75), band * 0.8) * (0.86 + 0.14 * fold); rough = 0.85;
    } else if (m == 20) {                                                            // padded seat covers: soft, grained and stitched
        float near = smoothstep(8.0, 2.0, length(u.cam.xyz - i.p)), grain = vn(i.local.xy * 420 + i.local.z * 300) + vn(i.local.yz * 420), give = vn(i.local.xz * 9) + vn(i.local.xy * 11);
        float2 q = float2(i.local.x - 0.635 * round(i.local.x / 0.635), i.local.z + 0.045); float tuft = 0, seam = 0;
        if (i.param > 0.5 && i.param < 1.5) {      // buttons pulled into the cushion, with creases running between them
            float2 g = float2(q.x / 0.155, q.y / 0.150), c = round(g); float2 d = (g - c) * 0.15; float in = step(abs(c.x), 1.0) * step(abs(c.y), 1.0);
            tuft = -exp(-dot(d, d) * 1500) * in; float2 v = abs(fract(float2(g.x + g.y, g.x - g.y) * 0.5) - 0.5); seam = -0.35 * (exp(-pow(0.5 - v.x, 2.0) * 260) + exp(-pow(0.5 - v.y, 2.0) * 260)) * smoothstep(0.30, 0.22, abs(q.x)) * smoothstep(0.26, 0.19, abs(q.y));
        } else if (i.param > 2.5) seam = 0.10 * sin(q.x * 150) * smoothstep(0.05, 0.02, abs(fract((i.local.y + 2.4175) / 0.135) - 0.5));
        n = bumped(n, i.p, near * (0.020 * tuft + 0.012 * seam + 0.004 * give + 0.0003 * grain));
        a = i.color.rgb * (0.80 + 0.12 * give) * (1 + 0.55 * tuft + 0.35 * seam); rough = 0.44 + 0.06 * grain;
    } else if (m == 21) {                                                            // parachute cloth, lit through by the sun
        float cell = i.param; float band = fmod(floor(cell) + 40, 6.0); float3 w = float3(0.86);
        a = band < 0.5 ? w : fmod(floor(cell / 6) + 40, 2.0) < 0.5 ? i.color.rgb : mix(i.color.rgb, float3(0.02, 0.03, 0.07), 0.55);
        float seam = abs(fract(cell) - 0.5); a *= 0.80 + 0.20 * smoothstep(0.5, 0.40, seam); a *= 1 + 0.9 * saturate(-dot(n, u.sunDir.xyz)) * (1 - u.sunDir.w); rough = 0.62;
    } else if (m == 18) {                                                            // helmet: glossy, with a darker stripe over the top
        a = mix(i.color.rgb, i.color.rgb * 0.12 + 0.01, smoothstep(0.0135, 0.0125, abs(i.local.x)) * step(0.16, i.local.y)); rough = 0.20;
    }
    GB o; o.a = float4(a, rough); o.b = float4(n, id); return o;
}

struct TO { float4 clip [[position]]; float3 p; float kind [[flat]]; };
struct FS { float4 clip [[position]]; float2 uv; };
static float3 patchPos(uint vid, constant uint2 &n, texture2d<float> tr, constant U &u) {
    float2 g = float2(vid % n.x, vid / n.x) / float2(n - 1) - 0.5;
    float2 r = u.origin.zw + g * 12.0;
    float h = baseH(r + u.origin.xy, u.hill, u.hill.h) + u.misc.z * r.y;
    float e = smoothstep(0.5, 0.45, max(abs(g.x), abs(g.y)));
    return float3(r.x, h - trackAt(tr, r, u) * e, r.y);
}
vertex TO patchV(uint vid [[vertex_id]], constant uint2 &n [[buffer(0)]], constant U &u [[buffer(2)]], texture2d<float> tr [[texture(0)]]) {
    TO o; o.p = patchPos(vid, n, tr, u); o.clip = u.viewProj * float4(o.p, 1); o.kind = 0; return o;
}
vertex float4 patchShadowV(uint vid [[vertex_id]], constant uint2 &n [[buffer(0)]], constant U &u [[buffer(2)]], texture2d<float> tr [[texture(0)]]) {
    return u.shadowNear * float4(patchPos(vid, n, tr, u), 1);
}
// Rows of the wide mesh: `fine` rows an eighth of a metre apart, `even` rows a quarter apart, then further and further. Returns the distance and the spacing there.
static float2 farRow(float k, float fine, float even, float a) {
    float q = abs(k), m = max(q - fine - even, 0.0), e = exp(a * m);
    return float2(sign(k) * (min(q, fine) * 0.125 + clamp(q - fine, 0.0, even) * 0.25 + 0.25 * (e - 1) / a), q <= fine ? 0.125 : 0.25 * exp2(ceil(log2(e) - 0.001)));
}
vertex TO farV(uint vid [[vertex_id]], constant uint2 &n [[buffer(0)]], constant U &u [[buffer(2)]]) {
    // Detailed to 20 m each side, 70 m downhill and 12 m behind. Every point sits on a grid fixed to the hill, never to the skier, or the mounds would change shape as you move.
    float2 k = float2(float(vid % n.x) - float(n.x / 2), float(vid / n.x) - 450);
    float2 fx = farRow(k.x, 64, 48, 0.0645), fz = farRow(k.y, k.y < 0 ? 160 : 0, k.y < 0 ? 200 : 48, 0.0553);
    float2 cells = float2(fx.y, fz.y), r = round((float2(fx.x, fz.x) + u.origin.zw + u.origin.xy) / cells) * cells - u.origin.xy;
    float out = length(r - u.origin.zw);
    float4 hh = u.hill.h; hh.z *= smoothstep(100.0, 72.0, out); hh.w *= smoothstep(230.0, 180.0, out);     // mesh is too coarse for mounds far away
    if (hh.w > 0) {     // the row nearest a jump's lip moves onto it, so the edge stays sharp and still from any distance
        float gap = 9 - rampAt(spot(r.y + u.origin.y, u.hill, hh), u.hill, hh).y, cell = cells.y;
        if (abs(gap) < cell * 0.5) r.y -= gap - 0.001;
    }
    if (u.hill.form.x > 0) {      // keeps the take-off edge sharp from far away, as for the ramps
        float gap = u.hill.form.x - (u.hill.b[0].w - r.y - u.origin.y), cell = cells.y;
        if (abs(gap) < cell * 0.5) r.y -= gap - 0.001; else if (gap < 0 && gap > -cell * 1.5) r.y -= gap + 0.6;
    }
    TO o; o.p = float3(r.x, baseH(r + u.origin.xy, u.hill, hh) + u.misc.z * r.y, r.y);
    // Beyond the trail the hill rolls off into the valley.
    float d = length(r - u.origin.zw); o.p.y -= pow(max(d - u.hill.form.z, 0.0) / 100, 2.0) * 9;
    o.clip = u.viewProj * float4(o.p, 1); o.kind = 1; return o;
}
static float peaks(float2 p, int oct = 7) {
    float s = 0, a = 0.5; float2 q = p / 900 + 7.3; float w = 1;
    for (int i = 0; i < oct; i++) {
        float n = 1 - abs(vn(q) * 2 - 1); n *= n; s += a * n * w; w = saturate(n * 1.6);
        q = float2(1.6 * q.x + 1.2 * q.y, -1.2 * q.x + 1.6 * q.y) + 5.1; a *= 0.48;
    }
    return s;
}
// The mountains stand in a ring around the camera. Their heights and slopes are worked out once for each place and kept in two textures.
constant float RING = 8200.0, LOW = -900.0, TALL = 3600.0;       // half the width of the textures; the lowest ground and the height range, in metres
constexpr sampler ringS(filter::linear, address::clamp_to_edge);
static float2 ringUV(float2 p) { return p / (2 * RING) + 0.5; }
static float massif(float2 p, float4 k) {       // the mountains before water and ice have carved them
    float2 w = p + 420 * (float2(vn(p / 1300 + k.y), vn(p / 1300 + 31 + k.y)) - 0.5);
    float h = 560 + 1150 * k.x * peaks(w * 0.40 + k.y * 400, 4) * mix(0.78, 1.24, vn(p / 2900 + 9 + k.y));
    if (k.z > 0.01) {       // one famous peak standing over the rest
        float2 q = (p - float2(500, -5200)) / 1000; q = float2(0.8 * q.x + 0.6 * q.y, -0.6 * q.x + 0.8 * q.y);
        float sharp = pow(saturate(1 - max(abs(q.x + 0.12 * q.y), abs(q.y)) / 1.25), 1.15) * (0.92 + 0.16 * peaks(p * 1.4, 4));
        float cone = exp(-length(q) * 1.45) * 1.12 - 0.10 * smoothstep(0.16, 0.0, length(q));
        h = max(h, 560 + 1420 * k.z * mix(sharp, cone, k.w));
    }
    return smoothstep(900.0, 4200.0, length(p)) * h;
}
// Gullies: stripes that run straight down the slope. Returns their height, -1 to 1, and which way they lean.
static float3 gully(float2 p, float2 across) {
    float2 i = floor(p), f = p - i; float3 s = 0; float w = 0;
    for (int y = -1; y <= 2; y++) for (int x = -1; x <= 2; x++) {
        float2 d = f - float2(x, y) - (h3(int2(i) + int2(x, y)).xy - 0.5) * 0.9; float k = exp(-dot(d, d) * 2.2), t = dot(d, across) * 2 * PI;
        s += k * float3(cos(t), -sin(t) * across); w += k;
    }
    return s / w;
}
kernel void ringHeight(uint2 id [[thread_position_in_grid]], texture2d<float, access::write> out [[texture(0)]], constant float4 &k [[buffer(0)]]) {
    float2 p = ((float2(id) + 0.5) / out.get_width() - 0.5) * 2 * RING; const float e = 14;
    float h = massif(p, k); float2 g = float2(massif(p + float2(e, 0), k) - h, massif(p + float2(0, e), k) - h) / e;
    float steep = smoothstep(0.10, 0.75, length(g)), cell = 420, a = 80; float2 lean = 0;
    for (int o = 0; o < 5; o++) {       // big gullies first, then smaller ones that branch off their sides
        float2 v = g + lean * 0.9; float l = length(v); v *= min(1.5, l * 1.5) / max(l, 1e-4);
        float3 q = gully(p / cell + o * 17.3, float2(-v.y, v.x)); float n = 1 - abs(q.x); n = mix(q.x, 1 - 2 * n * n, 0.5);       // sharper crests than hollows
        h += a * steep * n; lean += a * steep * q.yz * 2 * PI / cell; cell *= 0.47; a *= 0.42;
    }
    out.write(saturate(h / TALL), id);
}
// The slope, how open the sky is, and whether the ground is a hollow (above a half) or a crest.
#define at(o) (ht.sample(ringS, uv + (o) / N, level(0)).r * TALL)
kernel void ringRelief(uint2 id [[thread_position_in_grid]], texture2d<float> ht [[texture(0)]], texture2d<float, access::write> out [[texture(1)]]) {
    float N = ht.get_width(), m = 2 * RING / N; float2 uv = (float2(id) + 0.5) / N;
    float h = at(float2(0)), l = at(float2(-1, 0)), r = at(float2(1, 0)), d = at(float2(0, -1)), u = at(float2(0, 1));
    float3 n = normalize(float3(l - r, 2 * m, d - u)); float open = 0;
    for (int a = 0; a < 8; a++) {
        float t = (a + 0.5) * PI / 4, top = 0; float2 v = float2(cos(t), sin(t));
        for (float s = 1.5; s < 60; s *= 1.8) top = max(top, (at(v * s) - h) / (s * m));
        open += 1 - top / sqrt(1 + top * top);
    }
    float wide = (at(float2(-4, 0)) + at(float2(4, 0)) + at(float2(0, -4)) + at(float2(0, 4))) / 4 - h, close = (l + r + d + u) / 4 - h;
    out.write(float4(n.xz * 0.5 + 0.5, open / 8, saturate(0.5 + wide / 60 + close / 14)), id);
}
#undef at
// Only the half in front of the camera is drawn. It turns in whole steps, so the outline never swims.
vertex TO mountV(uint vid [[vertex_id]], constant uint2 &n [[buffer(0)]], constant U &u [[buffer(2)]], texture2d<float> ht [[texture(1)]]) {
    float2 g = float2(vid % n.x, vid / n.x); float turn = PI / (n.x - 1), way = atan2(u.fwd.x, u.fwd.z), t = g.y / (n.y - 1);
    float r = mix(600.0, 8000.0, t * t * 0.45 + t * 0.55), a = (round(way / turn) + g.x) * turn - PI / 2;
    float2 p = float2(sin(a), cos(a)) * r;
    TO o; o.p = float3(p.x, LOW + ht.sample(ringS, ringUV(p), level(0)).r * TALL, p.y) + u.cam.xyz; o.clip = u.viewProj * float4(o.p, 1); o.kind = 2; return o;
}
static float faceNoise(float3 p, float3 n, float s, int oct, texture2d<float> nz) {      // noise that doesn't smear on steep faces
    float a = abs(n.x), b = abs(n.z), k = smoothstep(0.35, 0.65, a / (a + b + 1e-4)); return mix(fbm(float2(p.x, p.y * 0.8) / s, oct, nz), fbm(float2(p.z + 71, p.y * 0.8) / s, oct, nz), k);
}
static GB mountain(float3 p, constant U &u, texture2d<float> nz, texture2d<float> ht, texture2d<float> rt) {
    float far = length(p.xz), h = ht.sample(ringS, ringUV(p.xz), level(0)).r * TALL; float4 t = rt.sample(ringS, ringUV(p.xz), level(0));
    float3 n = float3(t.x * 2 - 1, 0, t.y * 2 - 1); n.y = sqrt(saturate(1 - dot(n, n))); p.y = h; float fine = smoothstep(7000.0, 2500.0, far);
    float a = faceNoise(p, n, 46, 4, nz), b = faceNoise(p + 300, n, 17, 3, nz), c = fbm(p.xz / 210, 3, nz);
    // Snow lies on ledges and in the gullies, and blows off the crests and the steepest faces.
    float hold = n.y + 0.42 * (t.w - 0.5) + 0.26 * (a - 0.47) + 0.20 * (b - 0.44) * fine + 0.16 * (c - 0.44) + 0.05 * smoothstep(900.0, 2300.0, h);
    float snow = smoothstep(0.445, 0.495, hold), dust = smoothstep(0.26, 0.45, hold) * 0.40;
    // Rock: tilted layers, a warm and a cool stone, dark wet streaks.
    float layer = fbm(float2((h + 0.16 * p.x + 0.09 * p.z + 26 * a) / 19, c * 3), 3, nz), streak = faceNoise(float3(p.x, p.y * 0.14, p.z), n, 11, 2, nz);
    float3 rock = mix(float3(0.150, 0.142, 0.142), float3(0.235, 0.200, 0.165), smoothstep(0.30, 0.62, c)) * (0.50 + 1.10 * layer) * mix(1.0, 0.55 + 0.95 * streak, 0.6 * fine + 0.2);
    // Forest climbs the lower slopes in ragged tongues, where there is any.
    float line = 700 + 260 * (c - 0.44) * 2 + 150 * (t.w - 0.5), wood = smoothstep(60.0, -60.0, h - line + 160 * (a - 0.47)) * smoothstep(0.45, 0.62, n.y) * smoothstep(0.02, 0.4, u.hill.form.w);
    float crowns = vn(p.xz / 9, nz) * 0.6 + vn(p.xz / 23, nz) * 0.4; wood *= smoothstep(0.52, 0.47, c + 0.25 * (crowns - 0.5) - 0.10 * (u.hill.form.w - 0.5));
    // Small bumps: craggy on rock, soft on snow.
    float3 bump = float3(faceNoise(p + 40, n, 21, 3, nz), 0.44, faceNoise(p + 90, n, 21, 3, nz)) - 0.44;
    n = normalize(n + bump * mix(0.9, 0.22, snow) * mix(0.45, 1.0, fine));
    float3 col = mix(mix(rock, float3(0.62, 0.66, 0.72), dust), float3(0.88, 0.91, 0.96), snow); col = mix(col, float3(0.018, 0.034, 0.028) + float3(0.10, 0.12, 0.13) * smoothstep(0.50, 0.78, crowns), wood * 0.96); n = normalize(mix(n, float3(n.x, 0.8, n.z), wood * 0.5));
    // The sun, seen past the other mountains.
    float3 L = u.sunDir.xyz; float lit = 1, s = 26; h += 5;
    for (int i = 0; i < 18 && lit > 0; i++) { float3 q = float3(p.x, h, p.z) + L * s; if (q.y > TALL) break; lit = min(lit, 0.5 + (q.y - ht.sample(ringS, ringUV(q.xz), level(0)).r * TALL) / (s * 0.035 + 6)); s *= 1.30; }
    GB o; o.a = float4(col * mix(0.58, 1.0, smoothstep(0.25, 0.90, t.z)), 0.95); o.b = float4(n, 0.45 * (1 - saturate(lit))); return o;
}
// The snow is coloured in two steps. Its meshes are made of tiny triangles, and colouring those directly repeats the work several times
// for each pixel. So the meshes only leave a mark, and snowF then colours each visible pixel once.
fragment GB markF(TO i [[stage_in]], constant U &u [[buffer(0)]]) {
    if (i.kind > 0.5 && i.kind < 1.5) { float2 q = abs(i.p.xz - u.origin.zw); if (max(q.x, q.y) < 5.95) discard_fragment(); }
    GB o; o.a = 0; o.b = float4(0, 1, 0, -1 - i.kind); return o;
}
static float3 rayAt(float2 uv, constant U &u);
static float linZ(float d, constant U &u);
struct Spotted { float3 p; float kind; };
fragment GB snowF(FS f [[stage_in]], GB was, constant U &u [[buffer(0)]], texture2d<float> tr [[texture(0)]], depth2d<float> dt [[texture(1)]], texture2d<float> nz [[texture(2)]],
                  texture2d<float> ht [[texture(3)]], texture2d<float> rt [[texture(4)]]) {
    if (was.b.w > -0.5) return was;
    Spotted i; i.kind = -1 - was.b.w; i.p = u.cam.xyz + rayAt(f.uv, u) * linZ(dt.read(uint2(f.clip.xy)), u);
    GB o;
    if (i.kind > 1.5) {
        return mountain(i.p - u.cam.xyz, u, nz, ht, rt);
    }
    float2 r = i.p.xz, w = r + u.origin.xy;
    float dist = length(i.p - u.cam.xyz), e = 0.03 + dist * 0.004;
    float3 sw = swellD(w, u.hill, u.hill.h); float h = baseH(w, u.hill, u.hill.h, sw.x);
    float2 g = float2(baseH(w + float2(e, 0), u.hill, u.hill.h, sw.x + sw.y * e) - h, baseH(w + float2(0, e), u.hill, u.hill.h, sw.x + sw.z * e) - h) / e + float2(0, u.misc.z);
    float trk = trackAt(tr, r, u);
    if (dist < 14) {
        float te = WIN / tr.get_width() * 1.2;
        g -= float2(trackAt(tr, r + float2(te, 0), u) - trackAt(tr, r - float2(te, 0), u),
                    trackAt(tr, r + float2(0, te), u) - trackAt(tr, r - float2(0, te), u)) / (2 * te);
    }
    Spot sp = spot(w.y, u.hill, u.hill.h); float cx = w.x - sp.c, piste = smoothstep(sp.w - 0.5, sp.w - 2.5, abs(cx) + 2 * (vn2(w / 3, nz).x - 0.5));
    float rough = saturate(mogulH(sp, u.hill, u.hill.h) * 3); bool hillRough = rough > 0;       // mounds are skied-out snow, never groomed
    // Untouched powder lies in soft pillows.
    if (dist < 70) g += (vn2(w * 1.7, nz) - 0.5) * 0.14 * smoothstep(70.0, 20.0, dist);
    // Grain and soft wind ripples.
    float k = smoothstep(16.0, 2.0, dist);
    if (k > 0) g += (vn2(w * 42, nz) - 0.5) * 0.22 * k;
    if (dist < 60) g += (vn2(w * 9, nz) - 0.5) * 0.16 * smoothstep(60.0, 5.0, dist) * (1.4 - piste);
    o.a = float4(0.90, 0.93, 0.97, 0.82);
    if (u.hill.h.w > 0) {     // blue dye along the lip and edges, as on real jumps
        float2 q = rampUV(w.x, sp, u.hill, u.hill.h).xy; float soft = 0.02 + dist * 0.004;
        float lip = smoothstep(0.22 + soft, 0.22, abs(q.y - 8.65)) * step(abs(q.x), 2.9);
        float side = smoothstep(0.09 + soft, 0.09, abs(abs(q.x) - 2.7)) * step(1.0, q.y) * step(q.y, 8.9);
        o.a.rgb = mix(o.a.rgb, float3(0.05, 0.22, 0.85), 0.85 * max(lip, side));
    }
    if (hillRough) {        // bluer, darker snow down in the dips, so the way through reads at a glance
        float c = mogulC(cx, w.y), dip = (1 - c / 0.86) * smoothstep(0.0, 1.0, (sp.w - 1.5 - abs(cx)) / 2);
        o.a.rgb *= mix(float3(1), float3(0.40, 0.56, 0.80), dip * 0.8 * rough);
    }
    if (u.hill.form.x > 0 && abs(cx) < sp.w + 1) {
        float s = sp.s, L = u.hill.form.x, soft = 0.02 + dist * 0.003, ax = abs(cx);
        if (s < L) {            // two iced tracks, with fir twigs along the edges of the table
            float ice = smoothstep(0.075 + soft, 0.055, abs(ax - 0.19)); o.a = mix(o.a, float4(0.42, 0.58, 0.76, 0.28), ice * 0.8 * smoothstep(120.0, 40.0, dist));
            o.a.rgb = mix(o.a.rgb, float3(0.02, 0.16, 0.06), smoothstep(0.14 + soft, 0.12, abs(ax - 1.7)));
            o.a.rgb = mix(o.a.rgb, float3(0.80, 0.03, 0.03), smoothstep(0.16 + soft, 0.16, abs(s - L + 0.35)) * step(ax, 1.7));
        } else {                // the K point in red, the hill size in blue, and a green tick every ten metres
            float line = 0.18 + dist * 0.0022;
            o.a.rgb = mix(o.a.rgb, float3(0.80, 0.03, 0.03), smoothstep(line + soft, line, abs(s - u.hill.marks.x)) * step(ax, sp.w - 1));
            o.a.rgb = mix(o.a.rgb, float3(0.03, 0.16, 0.80), smoothstep(line + soft, line, abs(s - u.hill.marks.y)) * step(ax, sp.w - 1));
            float t = (s - L) / 8.7; if (t > 2.5 && s < u.hill.marks.y + 20) o.a.rgb = mix(o.a.rgb, float3(0.02, 0.30, 0.10), smoothstep(line + soft, line, abs(t - round(t)) * 8.7) * step(sp.w - 3.2, ax) * step(ax, sp.w - 1));
        }
    }
    o.b = float4(normalize(float3(-g.x, 1, -g.y)), 0);
    return o;
}

// ---------------------------------------------------------------- screen-space passes
vertex FS fsV(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2); FS o; o.clip = float4(p * 2 - 1, 0, 1); o.uv = float2(p.x, 1 - p.y); return o;
}
static float3 rayAt(float2 uv, constant U &u) {
    float2 n = float2(uv.x * 2 - 1, 1 - uv.y * 2);
    return u.fwd.xyz + n.x * u.right.w * u.right.xyz + n.y * u.up.w * u.up.xyz;
}
static float linZ(float d, constant U &u) { return u.fwd.w / max(d, 1e-7); }
constexpr sampler ptS(filter::nearest, address::clamp_to_edge);

fragment float aoF(FS i [[stage_in]], constant U &u [[buffer(0)]], depth2d<float> dt [[texture(0)]], texture2d<float> nt [[texture(1)]]) {
    // This pass is half size, so its pixels fall between depth pixels: snap to a centre, or rounding draws bands.
    float2 size = float2(dt.get_width(), dt.get_height()), at = (floor(i.uv * size + 0.25) + 0.5) / size;
    float d = dt.sample(ptS, at); if (d < 5e-6) return 1;
    float z = linZ(d, u); float3 p = u.cam.xyz + rayAt(at, u) * z, n = nt.sample(ptS, at).xyz;
    // Contact-scale occlusion near the skis, growing to tree-scale in the distance.
    float R = clamp(z * 0.09, 0.30, 5.0), px = R / (z * u.up.w * 2) ;
    float rot = ign(i.clip.xy), occ = 0; const int D = 4, S = 5;
    for (int a = 0; a < D; a++) {
        float t = (a + rot) * PI / D; float2 dir = float2(cos(t) * u.res.y / u.res.x, sin(t));
        for (int side = -1; side <= 1; side += 2) {
            float best = 0;
            for (int s = 1; s <= S; s++) {
                float f = (s - 0.5 * fract(rot * 7.3 + a * 0.37)) / S; f *= f;
                float2 uv = at + dir * side * max(f * px, 1.5 * u.res.w * s);
                if (any(uv < 0) || any(uv > 1)) break;
                uv = (floor(uv * size) + 0.5) / size;
                float3 v = u.cam.xyz + rayAt(uv, u) * linZ(dt.sample(ptS, uv), u) - p;
                float l = length(v) + 1e-5;
                best = max(best, (dot(v / l, n) - 0.06) * saturate(1 - l * l / (R * R)));
            }
            occ += best;
        }
    }
    return pow(saturate(1 - occ / (D * 2) * 1.55), 1.4);
}
fragment float aoBlurF(FS i [[stage_in]], constant U &u [[buffer(0)]], depth2d<float> dt [[texture(0)]], texture2d<float> ao [[texture(1)]]) {
    float2 px = 1.0 / float2(ao.get_width(), ao.get_height()); float z = linZ(dt.sample(ptS, i.uv), u), s = 0, w = 0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        float2 uv = i.uv + float2(x, y) * px;
        float k = exp(-abs(linZ(dt.sample(ptS, uv), u) - z) / (0.02 * z + 0.01)) + 1e-4;
        s += ao.sample(ptS, uv).r * k; w += k;
    }
    return s / w;
}
constexpr sampler shS(filter::linear, address::clamp_to_edge, compare_func::less_equal);
static float shadowTap(depth2d<float> m, float4x4 M, float3 p, float bias, float rad, float rot, thread bool &in) {
    float4 q = M * float4(p, 1); float2 uv = q.xy * float2(0.5, -0.5) + 0.5;
    in = all(uv > 0.01) && all(uv < 0.99) && q.z < 1 && q.z > 0; if (!in) return 1;
    float s = 0;
    for (int i = 0; i < 8; i++) {
        float r = sqrt((i + 0.5) / 8.0), t = i * 2.39996 + rot * 6.283;
        s += m.sample_compare(shS, uv + float2(cos(t), sin(t)) * r * rad, q.z - bias);
    }
    return s / 8;
}
static float shadow(float3 p, float3 n, constant U &u, depth2d<float> a, depth2d<float> b, float rot) {
    bool in; float s = 1;
    float nearS = shadowTap(a, u.shadowNear, p + n * 0.006, 0.0004, 0.0012, rot, in); if (in) s = nearS; if (s <= 0) return 0;
    float farS = shadowTap(b, u.shadowFar, p + n * 0.12, 0.0006, 0.0012, rot, in); if (in) s = min(s, farS);
    return s;
}
static float3 applyFog(float3 c, float3 ray, float z, constant U &u) {
    float3 d = normalize(ray); float dist = z * length(ray);
    float f = 1 - exp(-dist * u.fog.w * exp(-max(d.y, 0.0) * 3));
    float s = saturate(dot(d, u.sunDir.xyz));
    return mix(c, u.fog.rgb + u.sunCol.rgb * 0.10 * pow(s, 8.0) * (1 - u.sunDir.w), f);
}
fragment float4 lightF(FS i [[stage_in]], constant U &u [[buffer(0)]], depth2d<float> dt [[texture(0)]],
                       texture2d<float> ga [[texture(1)]], texture2d<float> gb [[texture(2)]], texture2d<float> aot [[texture(3)]],
                       depth2d<float> sa [[texture(4)]], depth2d<float> sb [[texture(5)]]) {
    float d = dt.sample(ptS, i.uv); float3 ray = rayAt(i.uv, u), rd = normalize(ray);
    if (d < 5e-6) return float4(skyColor(rd, u, true), 1);
    float z = linZ(d, u); float3 p = u.cam.xyz + ray * z, V = -rd, L = u.sunDir.xyz, H = normalize(L + V);
    float4 A = ga.sample(ptS, i.uv), B = gb.sample(ptS, i.uv);
    float3 n = normalize(B.xyz), alb = A.rgb; float rough = A.a, ao = aot.sample(linS, i.uv).r;
    bool snow = B.w < 0.5, metal = B.w > 2.5;
    float sh = shadow(p, n, u, sa, sb, ign(i.clip.xy));
    if (snow) sh *= saturate(1 - B.w / 0.45);       // mountains in the shade of others
    float nl = dot(n, L), diff = snow ? saturate((nl + 0.12) / 1.12) : saturate(nl);
    float3 col = metal ? 0 : alb * (u.sunCol.rgb * diff * sh + ambient(n, u) * ao * (snow ? mix(float3(0.80, 0.92, 1.1), float3(1), ao) : float3(1)));
    // Sun highlight (GGX).
    float r2 = max(rough * rough, 0.004), a2 = r2 * r2, nh = saturate(dot(n, H)), q = nh * nh * (a2 - 1) + 1;
    float vis = 0.25 / (mix(max(nl, 0.0), 1.0, r2 * 0.5) * mix(saturate(dot(n, V)), 1.0, r2 * 0.5) + 0.02);
    float F = 0.04 + 0.96 * pow(1 - saturate(dot(H, V)), 5.0);
    float3 spec = (metal ? alb : float3(F)) * min(a2 / (PI * q * q) * vis, 30.0) * saturate(nl) * sh;
    col += u.sunCol.rgb * spec * (snow && rough > 0.5 ? 0.35 : 1);
    if (snow && z < 60) {
        // Light scattering forward through the pack, then individual crystals catching the sun.
        col += u.sunCol.rgb * alb * 0.10 * pow(saturate(dot(rd, L)), 4.0) * (0.3 + 0.7 * sh);
        float2 w = p.xz + u.origin.xy;
        for (int k = 0; k < 3; k++) {
            float cell = 0.007 * pow(3.2, float(k)), f = smoothstep(cell * 90, cell * 160, z) * smoothstep(cell * 900, cell * 350, z);
            if (k == 0) f = smoothstep(6.0, 2.5, z);
            if (f <= 0) continue;
            float2 c = w / cell; float3 h = h3(int2(floor(c)) + k * 977);
            float dotm = smoothstep(0.5, 0.1, length(fract(c) - 0.5));
            float3 fn = normalize(n + (h * 2 - 1) * 0.9);
            col += (u.sunCol.rgb * (0.2 + 0.8 * sh) + u.zenith.rgb * 0.4) * pow(saturate(dot(fn, H)), 500.0) * dotm * f * 5 * step(0.5, rough);
        }
    }
    if (u.misc.y > 0) {                                                             // headlamp
        float3 lp = u.cam.xyz + u.up.xyz * 0.3, l = lp - p; float ld = length(l); l /= ld;
        float cone = smoothstep(0.78, 0.97, dot(-l, normalize(u.fwd.xyz + u.up.xyz * 0.05)));
        float3 lc = float3(1.0, 0.93, 0.82) * u.misc.y * cone / (1 + ld * ld * 0.012);
        float lh = saturate(dot(n, normalize(l + V)));
        col += alb * lc * saturate(dot(n, l)) * mix(0.5, 1.0, ao) + lc * 0.05 * pow(lh, 2 / a2) * saturate(1 - rough);
    }
    return float4(applyFog(col, ray, z, u), 1);
}

// Screen-space reflections with the sky as fallback.
fragment float4 ssrF(FS i [[stage_in]], constant U &u [[buffer(0)]], depth2d<float> dt [[texture(0)]],
                     texture2d<float> ga [[texture(1)]], texture2d<float> gb [[texture(2)]], texture2d<float> lit [[texture(3)]],
                     texture2d<float> aot [[texture(4)]]) {
    float3 c = lit.sample(ptS, i.uv).rgb; float d = dt.sample(ptS, i.uv), rough = ga.sample(ptS, i.uv).a;
    if (d < 5e-6 || rough > 0.5) return float4(c, 1);
    float4 B = gb.sample(ptS, i.uv); float3 alb = ga.sample(ptS, i.uv).rgb, n = normalize(B.xyz);
    float z = linZ(d, u); float3 ray = rayAt(i.uv, u), rd = normalize(ray), p = u.cam.xyz + ray * z;
    float3 r = reflect(rd, n); float nv = saturate(-dot(rd, n));
    float3 ref = skyColor(normalize(float3(r.x, abs(r.y) + 0.01, r.z)), u, false);
    if (r.y < 0) ref = ambient(float3(0, 1, 0), u) * 0.8 + u.sunCol.rgb * 0.12;
    float t = 0.03 + z * 0.004, step = t, jit = ign(i.clip.xy), prev = 0; t *= 0.5 + jit;
    for (int s = 0; s < 44; s++) {
        float3 q = p + n * 0.004 + r * t; float4 cl = u.viewProj * float4(q, 1); if (cl.w < u.fwd.w) break;
        float2 uv = cl.xy / cl.w * float2(0.5, -0.5) + 0.5; if (any(uv < 0) || any(uv > 1)) break;
        float dz = cl.w - linZ(dt.sample(ptS, uv), u);
        if (dz > 0 && dz < step * 2.5 + 0.05) {
            float lo = prev, hi = t;
            for (int b = 0; b < 5; b++) {
                float m = (lo + hi) * 0.5; float4 k = u.viewProj * float4(p + n * 0.004 + r * m, 1);
                uv = k.xy / k.w * float2(0.5, -0.5) + 0.5;
                if (k.w > linZ(dt.sample(ptS, uv), u)) hi = m; else lo = m;
            }
            float2 e = smoothstep(0.0, 0.08, uv) * smoothstep(1.0, 0.92, uv);
            ref = mix(ref, lit.sample(linS, uv).rgb, e.x * e.y); break;
        }
        prev = t; step *= 1.13; t += step;
    }
    ref = min(ref, 12.0);
    float F = 0.05 + (B.w > 0.5 ? 0.45 : 0.85) * pow(1 - nv, 5.0);
    float3 k = B.w > 2.5 ? alb : float3(F); float g = (1 - rough) * (1 - rough);
    float occ = mix(1.0, aot.sample(linS, i.uv).r, 0.7);
    return float4(c * (B.w > 2.5 ? 1 : 1 - F * g) + ref * k * mix(g, 1.0, 0.25) * occ * exp(-z * u.fog.w), 1);
}

// ---------------------------------------------------------------- spray and snowfall
struct Part { float4 p; float4 c; };       // xyz size, alpha
struct PO { float4 clip [[position]]; float2 q; float a; float3 col; float z; };
vertex PO sprayV(uint vid [[vertex_id]], uint iid [[instance_id]], const device Part *ps [[buffer(0)]], constant U &u [[buffer(2)]]) {
    float2 q = float2(vid & 1, vid >> 1) * 2 - 1; Part k = ps[iid];
    float3 p = k.p.xyz + (u.right.xyz * q.x + u.up.xyz * q.y) * k.p.w;
    PO o; o.clip = u.viewProj * float4(p, 1); o.q = q; o.a = k.c.x; o.z = o.clip.w;
    float back = pow(saturate(dot(normalize(p - u.cam.xyz), u.sunDir.xyz)), 3.0);
    o.col = ambient(float3(0, 1, 0), u) * 0.95 + u.sunCol.rgb * (0.32 + 0.7 * back) + float3(1, .93, .82) * u.misc.y * 0.22; return o;
}
vertex PO fallV(uint vid [[vertex_id]], uint iid [[instance_id]], constant U &u [[buffer(2)]]) {
    float2 q = float2(vid & 1, vid >> 1) * 2 - 1; float3 h = h3(int2(iid, 3)), g = h3(int2(iid, 11));
    float3 box = float3(16, 10, 16), wind = float3(1.6 * u.misc.x, -1.5 - g.x, 0.6) * u.cam.w;
    float3 w = h * box + wind + float3(sin(u.cam.w + g.y * 9), 0, cos(u.cam.w * 0.8 + g.z * 9)) * 0.25;
    float3 o3 = float3(u.origin.x, 0, u.origin.y);
    float3 c = fract((w - u.cam.xyz - o3) / box) * box - box * 0.5 + u.cam.xyz;
    float3 p = c + (u.right.xyz * q.x + u.up.xyz * q.y) * (0.006 + 0.010 * g.y);
    PO o; o.clip = u.viewProj * float4(p, 1); o.q = q; o.z = o.clip.w; o.a = g.z < u.misc.x ? 0.75 * smoothstep(0.4, 1.4, o.z) : 0;
    o.col = ambient(float3(0, 1, 0), u) + u.sunCol.rgb * 0.35 + float3(1, .93, .82) * u.misc.y * 0.3 / (1 + o.z * 0.2); return o;
}
fragment float4 partF(PO i [[stage_in]], constant U &u [[buffer(0)]], depth2d<float> dt [[texture(0)]]) {
    float r = length(i.q); float a = smoothstep(1.0, 0.0, r); a *= a * i.a;
    float z = linZ(dt.read(uint2(i.clip.xy)), u); a *= saturate((z - i.z) * 12);
    return float4(i.col * a, a);
}

// ---------------------------------------------------------------- finish
fragment float4 brightF(FS i [[stage_in]], texture2d<float> t [[texture(0)]], constant U &u [[buffer(0)]]) {
    float2 px = 1.0 / float2(t.get_width(), t.get_height()); float3 c = 0;
    for (int k = 0; k < 4; k++) c += min(t.sample(linS, i.uv + (float2(k & 1, k >> 1) * 2 - 1) * px).rgb, 20.0) * 0.25;
    c *= u.sunCol.w; float l = max(c.r, max(c.g, c.b)); return float4(c * smoothstep(0.7, 1.8, l), 1);
}
static float3 aces(float3 v) {
    float3 a = float3(dot(v, float3(0.59719, 0.35458, 0.04823)), dot(v, float3(0.07600, 0.90834, 0.01566)), dot(v, float3(0.02840, 0.13383, 0.83777)));
    a = (a * (a + 0.0245786) - 0.000090537) / (a * (0.983729 * a + 0.4329510) + 0.238081);
    return saturate(float3(dot(a, float3(1.60475, -0.53108, -0.07367)), dot(a, float3(-0.10208, 1.10813, -0.00605)), dot(a, float3(-0.00327, -0.07276, 1.07602))));
}
fragment float4 toneF(FS i [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> t [[texture(0)]],
                      texture2d<float> b1 [[texture(1)]], texture2d<float> b2 [[texture(2)]]) {
    float3 c = t.sample(ptS, i.uv).rgb * u.sunCol.w;
    c += b1.sample(linS, i.uv).rgb * 0.16 + b2.sample(linS, i.uv).rgb * 0.12;
    float2 q = i.uv - 0.5; c *= 1 - dot(q, q) * 0.55;
    c = pow(aces(c * 1.35), 1 / 2.2);
    float g = dot(c, float3(0.3, 0.6, 0.1)); c = saturate(mix(float3(g), c, 1.12));
    // Focus: the edges darken and cool, and the middle stays clear.
    float f = u.skiDown.w * smoothstep(0.03, 0.36, dot(q, q)); c = mix(c, float3(dot(c, float3(0.3, 0.59, 0.11))) * float3(0.30, 0.48, 0.72), f * 0.85);
    // Wasted: colour drains away and the edges go dark.
    float w = u.skiDown.z; float gray = dot(c, float3(0.3, 0.59, 0.11));
    c = mix(c, smoothstep(0.02, 1.05, gray) * float3(0.80, 0.83, 0.88), w);
    c *= 1 - w * smoothstep(0.08, 0.50, dot(q, q)) * 0.75;
    return float4(c + (ign(i.clip.xy + fract(u.cam.w) * 61) - 0.5) * 0.012, 1);
}
fragment float4 fxaaF(FS i [[stage_in]], texture2d<float> t [[texture(0)]]) {
    float2 px = 1.0 / float2(t.get_width(), t.get_height()); const float3 L = float3(0.299, 0.587, 0.114);
    float3 m = t.sample(linS, i.uv).rgb;
    float a = dot(t.sample(linS, i.uv + float2(-1, -1) * px).rgb, L), b = dot(t.sample(linS, i.uv + float2(1, -1) * px).rgb, L);
    float c = dot(t.sample(linS, i.uv + float2(-1, 1) * px).rgb, L), d = dot(t.sample(linS, i.uv + float2(1, 1) * px).rgb, L), e = dot(m, L);
    float lo = min(e, min(min(a, b), min(c, d))), hi = max(e, max(max(a, b), max(c, d)));
    float2 dir = float2(-((a + b) - (c + d)), (a + c) - (b + d));
    float k = 1 / (min(abs(dir.x), abs(dir.y)) + max((a + b + c + d) * 0.03125, 0.0078));
    dir = clamp(dir * k, -8, 8) * px;
    float3 A = 0.5 * (t.sample(linS, i.uv - dir / 6).rgb + t.sample(linS, i.uv + dir / 6).rgb);
    float3 B = A * 0.5 + 0.25 * (t.sample(linS, i.uv - dir * 0.5).rgb + t.sample(linS, i.uv + dir * 0.5).rgb);
    float l = dot(B, L); return float4(l < lo || l > hi ? A : B, 1);
}
