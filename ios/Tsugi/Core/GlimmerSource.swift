/// The drawings of the themes, for the graphics chip. The chip's own compiler reads them when the
/// app first needs one, so building Tsugi needs no Metal toolchain. `tools/glimmer/run.py` runs the same
/// lines on a computer without a Mac.
///
/// Everything is measured from the lower left corner, in pixels.
let glimmerSource = #"""
#include <metal_stdlib>
using namespace metal;

struct Spot { float4 at [[position]]; };

vertex Spot whole(uint i [[vertex_id]]) {
    float2 p = float2(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0);
    Spot o;
    o.at = float4(p.x, p.y, 0.0, 1.0);
    return o;
}

constexpr sampler smoothly(filter::linear, address::clamp_to_edge);

static float dice(float2 q) { q = fract(q * float2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
static float cloud(float2 q) {
    float2 i = floor(q), f = fract(q);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(dice(i), dice(i + float2(1, 0)), f.x), mix(dice(i + float2(0, 1)), dice(i + float2(1, 1)), f.x), f.y);
}
static float clouds(float2 q) {
    float a = 0.5, s = 0.0;
    for (int i = 0; i < 4; i++) { s += a * cloud(q); q = float2(1.6 * q.x - 1.2 * q.y, 1.2 * q.x + 1.6 * q.y) + 3.7; a *= 0.5; }
    return s;
}

// The honeycomb. A cell is one wide; `edge` is 0 in its middle and 0.5 at its border.
static float edge(float2 g) { g = abs(g); return max(g.x * 0.5 + g.y * 0.8660254, g.x); }
static float2 around(float2 q, float2 r) { return q - r * floor(q / r); }
static float4 cell(float2 q) {
    float2 r = float2(1.0, 1.7320508);
    float2 a = around(q, r) - r * 0.5, b = around(q - r * 0.5, r) - r * 0.5;
    float2 g = dot(a, a) < dot(b, b) ? a : b;
    return float4(g.x, g.y, q.x - g.x, q.y - g.y);
}
static float3 glow(float x) { return float3(0.02, 0.13, 0.72) * x + float3(0.055, 0.23, 0.41) * x * x + float3(0.10, 0.11, 0.08) * x * x * x; }
static float sq(float x) { return x * x; }

static float3 comb(float2 u, float mn, float T, float2 m, float L, float boost) {
    float S = 8.5, px = S / mn;
    float2 drift = float2(T * 0.03, 0.0), q = u * S + drift;
    float4 c = cell(q);
    float e = 0.5 - edge(c.xy);
    float2 w = (c.zw - drift) / S;
    float n = clouds(w * 1.5 + float2(T * 0.10, -T * 0.07));
    float ring = (length(w - float2(-0.4, 0.1)) - fmod(T * 0.16, 2.6)) * 5.0;
    float lit = pow(smoothstep(0.37, 0.74, n), 1.4) + exp(-ring * ring) * 0.5 + L * exp(-dot(w - m, w - m) * 9.0) * 1.4 + boost * (0.4 + n);
    float gap = 1.0 - smoothstep(0.018 - px * 0.7, 0.018 + px * 0.7, e);
    float x = gap * lit * 0.95 + exp(-sq(e / 0.010)) * lit * 0.55 + exp(-e * 13.0) * lit * 0.5;
    float3 a = float3(0.030, 0.038, 0.052) * (1.0 - gap) * (0.35 + 0.65 * (0.5 + 0.5 * dice(floor(c.zw * 2.0 + 0.5)))) * (0.6 + 0.9 * (c.y + 0.5));
    a += float3(0.06, 0.085, 0.12) * smoothstep(0.034 + px, 0.026, e) * (1.0 - gap) * smoothstep(-0.15, 0.45, c.y);
    float3 o = float3(0.012, 0.015, 0.022) * (1.0 - gap) + glow(x) + a;
    return 1.0 - exp(-o * 1.35);
}

// u[0] size, time, quiet   u[1] finger, how firmly
fragment float4 honeycomb(Spot in [[stage_in]], constant float4 *u [[buffer(0)]]) {
    float2 R = u[0].xy, f = float2(in.at.x, R.y - in.at.y);
    float mn = min(R.x, R.y);
    float3 c = comb((f - 0.5 * R) / mn, mn, u[0].z, (u[1].xy - 0.5 * R) / mn, u[1].z, 0.0) * u[0].w;
    c += (dice(f + fract(u[0].z)) - 0.5) / 220.0;
    return float4(c.x, c.y, c.z, 1.0);
}

static float3 look(texture2d<float> t, float2 f, float2 R) { return t.sample(smoothly, float2(f.x / R.x, 1.0 - f.y / R.y)).xyz; }

// How deep in the page the eye lands when it looks `d` deep into a rim as thick as `w`. It leaves the
// flat glass without a step, and the closer to the edge the longer the page is drawn out.
static float dive(float d, float w) {
    float t = clamp(d / w, 0.0, 1.0), a = 0.665;
    if (d >= w) return d;
    return w * (a * (2.0 * t * t * t - 3.0 * t * t + 1.0) + (3.0 * t * t - 2.0 * t * t * t) + (t * t * t - t * t));
}

// Two pages and the thick round rim of glass between them: s is the distance to its middle, n the way
// toward the old page. Both pages flow into the rim and into each other. Nothing is drawn on it.
static float3 rim(texture2d<float> A, texture2d<float> B, float2 f, float2 fb, float2 R, float s, float2 n, float w, float k) {
    float core = w * 0.30, far = max(s, 0.0), near = max(-s, 0.0);
    float3 a = look(A, f + n * (dive(far, w) - s), R);
    float3 b = look(B, fb - n * (dive(near, w) + s), R);
    float m = smoothstep(-core, core, s);
    float3 c = mix(b, a, m);
    // The glass is thicker here, and it stands a little above the page it covers.
    c *= 1.0 - k * (0.05 * exp(-sq(s / (w * 0.55))) + 0.07 * exp(-sq((s - w * 0.55) / (w * 0.9))) * step(0.0, s) * smoothstep(0.0, w * 0.5, s));
    return c;
}

// u[0] size, time, way (1: from the right)   u[1] kind, p, E, G   u[2] Gr, pull, -
// u[3] place, rim, scale   u[4] line, lag, its height, wave   u[5...] the rope, two points each
fragment float4 turning(Spot in [[stage_in]], constant float4 *u [[buffer(0)]], texture2d<float> A [[texture(0)]], texture2d<float> B [[texture(1)]]) {
    float2 R = u[0].xy, f = float2(in.at.x, R.y - in.at.y), O = u[3].xy;
    float T = u[0].z, D = u[0].w, p = u[1].y, w = u[3].z, mn = min(R.x, R.y);
    int kind = int(u[1].x + 0.5);
    float2 q = (f - 0.5 * R) / mn, o = (O - 0.5 * R) / mn;
    float3 c = float3(0.0, 0.0, 0.0);
    if (kind == 1) {
        // Glass drawn over the page by the finger.
        float Fx = u[4].x, Lag = u[4].y, Fy = u[4].z, Wv = u[4].w;
        float h = (f.y - Fy) / (R.y * 0.2), g = exp(-h * h), a = f.y / R.y * 9.0 + T * 5.0;
        float x = Fx + D * Lag * (1.0 - g) + Wv * sin(a) * mn * 0.010;
        float slope = D * Lag * g * 2.0 * h / (R.y * 0.2) + Wv * cos(a) * 9.0 / R.y * mn * 0.010;
        float2 n = float2(-D, D * slope);
        float len = length(n), s = D * (x - f.x) / len;
        n = -n / len;
        n = -n;
        c = rim(A, B, f, f + float2(D * (1.0 - p) * 0.05 * R.x, 0.0), R, s, n, w, 1.0);
    } else if (kind == 2) {
        // A drop that grows from where a favourite was touched.
        float2 g = f - O;
        float L = length(g), an = atan2(g.y, g.x), calm = 1.0 - smoothstep(0.5, 0.95, p);
        float r = u[4].x * (1.0 + calm * (0.03 * sin(5.0 * an + T * 5.0) + 0.018 * sin(3.0 * an - T * 3.5 + 1.0)));
        float rw = min(w, max(u[4].x * 0.6, 1.0));
        float2 fb = O + g * mix(0.85, 1.0, smoothstep(0.0, 1.0, p));
        c = rim(A, B, f, fb, R, L - r, g / (L + 0.001), rw, 1.0);
    } else if (kind == 3) {
        // The page comes apart into cells that follow the finger, along a rope that hangs from it.
        float S = 9.0, E = u[1].z, G = u[1].w, Gr = u[2].x;
        float2 F = o, V = u[2].yz, fd = q - F, wu = q - V * exp(-dot(fd, fd) * 11.0);
        float4 h = cell(wu * S);
        float2 cu = h.zw / S;
        float rn = dice(floor(h.zw * 4.0 + 0.5)), best = -9.0;
        for (int i = 0; i < 9; i++) {
            float4 P0 = u[5 + i / 2], P1 = u[5 + (i + 1) / 2];
            float2 a = (i % 2 == 0) ? P0.xy : P0.zw, z = (i % 2 == 0) ? P1.zw : P1.xy, ab = z - a;
            float k = clamp(dot(cu - a, ab) / max(dot(ab, ab), 0.00001), 0.0, 1.0), tt = (float(i) + k) / 9.0;
            best = max(best, mix(0.10, 0.36, tt * tt) * Gr - length(cu - a - ab * k));
        }
        float2 cf = cu - F;
        float near = exp(-dot(cf, cf) * 22.0) * G;
        float gone = clamp((best + E + (rn - 0.5) * 0.08 - 0.045) / 0.23, 0.0, 1.0);
        gone = max(gone * gone * (3.0 - 2.0 * gone), near * (0.30 + 0.12 * rn));
        float k = 1.0 - gone, dd = edge(h.xy), lit = sin(3.14159 * gone);
        float2 su = (h.zw + h.xy / max(k, 0.02)) / S;
        float3 fresh = look(B, f + float2(D * 0.04 * R.x * (1.0 - smoothstep(0.0, 1.1, E)), 0.0), R) * mix(0.16, 1.0, smoothstep(0.3, 1.0, gone));
        float in_ = max(1.0 - smoothstep(-0.012, 0.012, dd - 0.5 * k), step(0.9995, k)) * step(0.001, k);
        float3 old = look(A, su * mn + 0.5 * R, R) * (1.0 + 0.25 * lit) + glow(lit * 0.5);
        c = mix(fresh, old, in_);
        float ed = abs(dd - 0.5 * k);
        c += glow((exp(-sq(ed / 0.018)) * 1.5 + exp(-ed * 11.0) * 0.7) * lit);
        c += glow(exp(-(0.5 - dd) * 26.0) * lit * 0.7);
        c += glow(exp(-dot(fd, fd) * 34.0) * 0.55 * G);
    } else if (kind == 4) {
        // The same in an upright band, for the arrows.
        float S = 9.0;
        float4 h = cell(q * S);
        float2 cu = h.zw / S, cw = (cu * mn + 0.5 * R) / R;
        float cs = D > 0.0 ? cw.x : 1.0 - cw.x, cy = cw.y - O.y / R.y, at = 1.10 - p * 1.62 + 0.22 * cy * cy;
        float gone = clamp((cs - at + (dice(floor(h.zw * 4.0 + 0.5)) - 0.5) * 0.10) / 0.40, 0.0, 1.0);
        gone = gone * gone * (3.0 - 2.0 * gone);
        float k = 1.0 - gone, dd = edge(h.xy), lit = sin(3.14159 * gone);
        float2 su = (h.zw + h.xy / max(k, 0.02)) / S;
        float3 fresh = look(B, f + float2(D * 0.05 * R.x * (1.0 - gone), 0.0), R) * mix(0.12, 1.0, smoothstep(0.25, 1.0, gone));
        float in_ = max(1.0 - smoothstep(-0.012, 0.012, dd - 0.5 * k), step(0.9995, k)) * step(0.001, k);
        float3 old = look(A, su * mn + 0.5 * R, R) * (1.0 + 0.25 * lit) + glow(lit * 0.55);
        c = mix(fresh, old, in_);
        float ed = abs(dd - 0.5 * k);
        c += glow((exp(-sq(ed / 0.018)) * 1.5 + exp(-ed * 11.0) * 0.75) * lit);
        c += glow(exp(-(0.5 - dd) * 26.0) * lit * 0.7);
    } else {
        // A hexagon opens where a favourite was touched.
        float act = sin(3.14159 * clamp(p, 0.0, 1.0));
        float2 g = q - o;
        float far = length(R / mn * 0.5 + abs(o)) * 1.02, r = pow(p, 1.7) * far + 0.055 * smoothstep(0.0, 0.12, p);
        float dd = edge(g) - r, press = exp(-abs(dd) * 9.0) * act;
        float2 way = g / (length(g) + 0.0001);
        float3 fresh = look(B, O + (f - O) * mix(1.28, 1.0, smoothstep(0.0, 1.0, p)), R);
        float grey = dot(fresh, float3(0.33, 0.33, 0.33)), inn = 1.0 - smoothstep(-0.002, 0.002, dd);
        fresh = mix(fresh, float3(0.4, 0.8, 1.4) * grey, exp(min(dd, 0.0) * 7.0) * act * 0.8);
        c = mix(look(A, f - way * press * 0.045 * mn, R) * (1.0 - 0.45 * act), fresh, inn);
        c += glow((exp(-sq(dd / 0.006)) * 2.6 + exp(-abs(dd) * 15.0) * 0.9) * (1.0 - 0.5 * p) * smoothstep(1.0, 0.9, p));
        for (int i = 1; i < 4; i++) {
            float fi = float(i), e2 = edge(g) - r * (1.0 + fi * 0.16) - fi * 0.035;
            c += glow(exp(-sq(e2 / 0.0035)) * (1.25 - 0.33 * fi) * act);
        }
        float4 h = cell(q * 8.5 + float2(T * 0.03, 0.0));
        float e = 0.5 - edge(h.xy), wave = exp(-sq((edge(h.zw / 8.5 - o) - r - 0.16) * 6.0));
        c += glow((exp(-e * 16.0) * 0.8 + 0.12) * wave * act);
    }
    c += (dice(f + fract(T)) - 0.5) / 255.0;
    return float4(c.x, c.y, c.z, 1.0);
}
"""#
