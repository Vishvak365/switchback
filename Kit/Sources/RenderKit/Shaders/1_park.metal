// Central Park. The ground is measured, not invented: a height map, maps of what covers it, and the widths of the drive.
struct Cover { float pave, dirt, water, wood, park, lawn, rock, beds; };  // Metres inside the edge of each, negative outside. wood is a share, 0 to 1.
static Cover coverAt(constant Frame &F, texture2d<float> A, texture2d<float> B, float2 p) {
    float2 uv = (p - F.cityMap.xy) / F.cityMap.zw; float4 a = A.sample(smpC, uv, level(0)), b = B.sample(smpC, uv, level(0)); if (any(uv < 0) || any(uv > 1)) { a = float4(0.5, 0, 0, 0); b = 0; if (F.place.y > 0.5) { a = float4(0, 0, 0, 0.75); b = float4(1, 0, 0, 0); } }
    return {(a.x - 0.5) * 12, (a.y - 0.5) * 12, (a.z - 0.5) * 12, a.w, (b.x - 0.5) * 12, (b.y - 0.5) * 12, (b.z - 0.5) * 6, (b.w - 0.5) * 6};
}
/// Smooth between the 2 m points of the height map: no facets on the lawns.
static float smoothMap(texture2d<float> T, float2 uv) {
    float2 n = float2(T.get_width(), T.get_height()), q = uv * n - 0.5, i = floor(q), f = q - i, w0 = (1 - f) * (1 - f) * (1 - f) / 6, w3 = f * f * f / 6, w1 = (4 - 6 * f * f + 3 * f * f * f) / 6, w2 = 1 - w0 - w1 - w3, s0 = w0 + w1, s1 = w2 + w3, a = (i - 1 + w1 / s0 + 0.5) / n, b = (i + 1 + w3 / s1 + 0.5) / n;
    return (T.sample(smpC, float2(a.x, a.y), level(0)).r * s0.x + T.sample(smpC, float2(b.x, a.y), level(0)).r * s1.x) * s0.y + (T.sample(smpC, float2(a.x, b.y), level(0)).r * s0.x + T.sample(smpC, float2(b.x, b.y), level(0)).r * s1.x) * s1.y;
}
/// The measured ground, fitted to the kerbs. After the road's points come its half widths and where side paths meet it. `edge` is the distance to the kerb.
static float parkHeight(constant Frame &F, texture2d<float> map, texture2d<float> rim, const device float4 *road, const device uint *starts, const device uint *items, float2 p, float texel, thread float &edge) {
    float h = unpackH(smoothMap(map, p / F.world.x + 0.5)); if (isCourse(F)) { float e = F.world.x * 0.5 - max(abs(p.x), abs(p.y)); if (e < 400) h = mix(unpackH(smoothMap(rim, (p + F.shift.zw) / 32768.0 + 0.5)), h, smoothstep(20.0, 400.0, e)); } edge = 44; int n = int(F.world.y); int2 c = int2((p + F.world.x * 0.5) / 32.0); if (any(c < 0) || any(c >= n)) return h;
    float best = 1e9, by = 0, hw = 5, kerb = 0, rise = 0, in = 0; uint N = uint(F.place.x), k = c.y * n + c.x;
    for (uint i = starts[k]; i < starts[k + 1]; i++) { uint j = items[i]; float4 A = road[j], B = road[j + 1]; float2 s = B.xz - A.xz, q = p - A.xz; float t = saturate(dot(q, s) / max(dot(s, s), 1e-6)), r = length(q - s * t); float4 w = mix(road[N + j], road[N + j + 1], t); if (r - w.x < best) { best = r - w.x; hw = w.x; by = mix(A.y, B.y, t); bool rt = s.x * q.y - s.y * q.x > 0; kerb = 0.13 * (1 - (rt ? w.z : w.y)); float c0 = road[N + j].w, c1 = road[N + j + 1].w, bk = mix(c0 - round(c0), c1 - round(c1), t) / 3, e = (rt ? bk : -bk) - 0.015 * saturate(1.3 - 14 * abs(bk)); rise = e * hw; in = e * min(r, hw); } }
    if (best > 1e8) return h; edge = min(best, 44.0); float side = by + rise + kerb + 0.02 * max(best, 0.0); h = mix(side, h, smoothstep(0.4, 4.5, best));
    float under = by + min(rise, in) - 0.10 - min(texel, 16.0) * 0.16; return mix(under, h, smoothstep(0.20 + texel * 0.6, 0.65 + texel * 1.4, best));
}
/// The grass through the year: fresh, deep, tired, asleep.
static float3 parkLawn(constant Frame &F, float2 p) {
    float a = fbm(p / 90, 3), b = fbm(p / 14 + 7, 2), c = noised(p / 3.1 + 2).x; int s = int(F.city.x + 0.5); float3 g = s == 0 ? float3(0.29, 0.47, 0.11) : s == 1 ? float3(0.235, 0.370, 0.115) : s == 2 ? float3(0.33, 0.39, 0.13) : float3(0.52, 0.47, 0.28), d = s == 0 ? float3(0.38, 0.48, 0.16) : s == 1 ? float3(0.350, 0.415, 0.165) : s == 2 ? float3(0.43, 0.39, 0.18) : float3(0.58, 0.51, 0.33);
    return mix(g, d, saturate(0.35 + a * 1.1 + b * 0.5 + c * 0.12)) * (0.92 + 0.22 * b + 0.10 * c);
}
/// Leaf colours. In autumn every tree picks its own, by kind: elms yellow, oaks and maples russet to red, planes brown, cherries orange.
static float3 parkLeaf(constant Frame &F, float3 c, uint d) {
    uint sp = d & 7; float a = ((d >> 19) & 255) / 255.0, b = fract(a * 7.31), l = dot(c, float3(0.3, 0.6, 0.1)); int s = int(F.city.x + 0.5); if (sp == 4) return c * mix(0.8, 1.15, a);
    if (s == 2) { float3 gold = mix(float3(2.35, 1.50, 0.18), float3(2.2, 1.18, 0.14), b), rust = mix(float3(1.75, 0.74, 0.14), float3(1.55, 0.36, 0.09), b), brown = mix(float3(1.45, 0.90, 0.28), float3(1.10, 0.66, 0.24), b), green = float3(0.80, 0.98, 0.26), t = sp == 0 ? gold : sp == 1 ? (a < 0.34 ? gold : rust) : sp == 2 ? brown : mix(gold, rust, 0.6); if (fract(a * 13.7) < 0.17) t = green; return l * t * (0.75 + 0.3 * fract(a * 29.3)); }
    if (s == 3) return c * mix(0.85, 1.12, a); if (s == 0) return c * mix(float3(0.92, 0.96, 0.9), float3(1.10, 1.04, 0.92), a) * 0.95; return c * mix(c, l * float3(1.10, 1.22, 0.62), 0.35) / c * mix(float3(0.80, 0.93, 0.86), float3(1.16, 1.04, 0.84), a) * (0.70 + 0.22 * b);
}
/// Plane trees shed their bark in patches; cherries are banded and dark; the rest is grey and furrowed.
static float3 parkBark(float3 c, float2 u, uint d) { uint sp = d & 7; float l = dot(c, float3(0.333)); if (sp == 2) { float n = noised(u * float2(3.0, 1.3)).x + 0.4 * noised(u * float2(7, 3) + 3).x; return n > 0.18 ? float3(0.50, 0.47, 0.36) * (0.75 + l) : n > -0.14 ? float3(0.33, 0.34, 0.23) * (0.75 + l) : float3(0.20, 0.17, 0.12) * (0.75 + l); } return sp == 3 ? c * float3(0.75, 0.55, 0.50) : mix(c, float3(l) * float3(1.04, 1.0, 0.94), 0.65) * 0.85; }
