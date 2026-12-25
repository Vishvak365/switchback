#include <metal_stdlib>
using namespace metal;
// Shared by every shader. Mirrors Uniforms.swift: only float4 and float4x4, so both sides agree on layout.
constant float PI = 3.14159265;
constant int LEVELS = 9; constant float LEVEL_N = 512;
struct Frame {
    float4x4 viewProj, viewProjFlat, prevViewProj, invViewProj; float4x4 shadow[4];
    float4 cam, prevCam, sunDir, sunColor, look0, look1, grassTint, rockTint, size, world, wind, fog, shadowInfo, mood, place; float4 clip[10]; float4 city, cityMap, shift;
};
// city: season 0 to 3 from spring, lamps lit, snow on the ground, glow of the town at night. cityMap: corner and size of the park's own maps.
// cam: xyz, time. look0: relief, 1/wavelength, treeline, snowline. look1: forest, dryness, rockiness, sea. size: w, h, 1/w, 1/h. world: size, bins across, seed, pads. fog: density, height falloff, base height, haze. shadowInfo: texel world sizes. mood: exposure, cloud cover, wetness, frame. wind.w: night, 0 to 1. place: volcano x, z, radius; northern lights.
struct SH { float4 c[9]; };
constexpr sampler smpR(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
constexpr sampler smpC(filter::linear, mip_filter::linear, address::clamp_to_edge);
constexpr sampler smpSky(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
constexpr sampler smpShadow(filter::linear, compare_func::less_equal, address::clamp_to_edge);
static inline uint hashu(uint x) { x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16; return x; }
static inline uint hash2u(int2 p) { return hashu(uint(p.x) * 0x9E3779B1u ^ hashu(uint(p.y) + 0x85EBCA77u)); }
static inline float hash1(int2 p) { return float(hash2u(p) >> 8) / 16777216.0; }
static inline float2 hash2(int2 p) { uint h = hash2u(p); return float2(h & 0xffffu, h >> 16) / 65535.0; }
static inline float ign(float2 p, float f) { p += 5.588238 * fmod(f, 64.0); return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))); }
/// Value noise in -1...1 with its gradient.
static float3 noised(float2 p) {
    float2 f = floor(p), u = p - f; int2 i = int2(f); float2 w = u * u * u * (u * (u * 6 - 15) + 10), dw = 30 * u * u * (u * (u - 2) + 1);
    float a = hash1(i), b = hash1(i + int2(1, 0)), c = hash1(i + int2(0, 1)), d = hash1(i + int2(1, 1)), k = a - b - c + d;
    return float3((a + (b - a) * w.x + (c - a) * w.y + k * w.x * w.y) * 2 - 1, 2 * dw * (float2(b - a, c - a) + k * w.yx));
}
static float fbm(float2 p, int n) { float s = 0, a = 0.5; for (int i = 0; i < n; i++) { s += a * noised(p).x; p = float2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 17.3; a *= 0.5; } return s; }
// Sky dome: u is the compass angle, v is 0 at the zenith, 0.5 at the horizon, finer near the horizon.
static float2 domeUV(float3 d) { float e = asin(clamp(d.y, -1.0, 1.0)); float v = 0.5 - 0.5 * sign(e) * sqrt(abs(e) / (PI / 2)); return float2(atan2(d.x, -d.z) / (2 * PI) + 0.5, v); }
static float3 domeDir(float2 uv) { float t = 1 - 2 * uv.y, e = sign(t) * t * t * PI / 2, a = (uv.x - 0.5) * 2 * PI; return float3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)); }
struct Scene {  // Textures used while lighting anything.
    texture2d<float> sky [[id(0)]]; texture2d<float> clouds [[id(1)]]; texture2d<float> sunVis [[id(2)]]; depth2d_array<float> shadow [[id(3)]];
    texture2d_array<float> ground [[id(4)]]; texture2d_array<float> detail [[id(5)]]; texture2d_array<float> heights [[id(6)]]; texture2d_array<float> normals [[id(7)]]; texture3d<float> noise3 [[id(8)]];
    texture2d<float> cover [[id(9)]]; texture2d<float> plots [[id(10)]]; texture2d<float> tops [[id(11)]]; texture2d<float> lamps [[id(12)]]; texture2d<float> tint [[id(13)]]; texture2d<float> wide [[id(14)]];  // The park: see 1_park.metal.
};
static float3 skyRadiance(constant Scene &S, float3 d, float lod) { float2 uv = domeUV(d); float3 s = S.sky.sample(smpSky, uv, level(0)).rgb; float4 c = S.clouds.sample(smpSky, uv, level(lod)); return s * c.a + c.rgb; }
static float3 ambient(constant SH &h, float3 n) {
    float3 a = h.c[0].rgb * 0.282095 + 0.488603 * (h.c[1].rgb * n.y + h.c[2].rgb * n.z + h.c[3].rgb * n.x) + 1.092548 * (h.c[4].rgb * n.x * n.y + h.c[5].rgb * n.y * n.z + h.c[7].rgb * n.x * n.z) + 0.315392 * h.c[6].rgb * (3 * n.z * n.z - 1) + 0.546274 * h.c[8].rgb * (n.x * n.x - n.y * n.y); return max(a, 0);
}
/// Skylight as an eye used to the shade sees it: still cool, no longer blue.
static float3 shade(float3 a) { a *= float3(1.42, 1.30, 1.14); return mix(a, float3(dot(a, float3(0.2126, 0.7152, 0.0722))) * float3(1.03, 1.0, 0.95), 0.42); }
/// An open road with cars instead of the park. Its stretches are drawn one after the other, so patterns are laid out from one origin: shift is where the middle of this one lies.
static bool isHighway(constant Frame &F) { return abs(F.rockTint.w - 8) < 0.5 && F.place.y > 0.5; }
/// A road with a map of its own paint, its own ground colours and the woods of a whole valley. place.z is the height of its river.
static bool isCourse(constant Frame &F) { return F.place.z > 0.5 && isHighway(F); }
static bool isPark(constant Frame &F) { return abs(F.rockTint.w - 8) < 0.5; }
/// Heights in the park's maps are packed into 16 bits: metres above -50, out of 800.
static float unpackH(float v) { return v * 800 - 50; }
/// Light that the lamps throw on a surface that looks along n.
static float3 lampLight(constant Frame &F, constant Scene &S, float3 p, float3 n) { if (F.city.y < 0.01) return 0; float e = S.lamps.sample(smpC, p.xz / F.world.x + 0.5, level(0)).r; return float3(1.0, 0.70, 0.40) * (e * e * 1.5 * F.city.y * (0.62 + 0.38 * n.y)); }
static float cloudShadow(constant Frame &F, float3 p) { float2 q = p.xz + F.shift.xy + F.sunDir.xz / max(F.sunDir.y, 0.15) * (1900 - p.y) + F.wind.xy * F.cam.w * 3.0; float n = fbm(q / 2100.0 + 3.1, 3) * 0.9 + 0.5; return 1 - F.sunColor.w * smoothstep(1.02 - F.mood.y, 1.32 - F.mood.y, n); }
/// Sunlight reaching a point given relative to the camera.
static float sunlight(constant Frame &F, constant Scene &S, float3 rel, float3 n, float2 pix, int from = 0) {
    float3 p = rel + F.cam.xyz; float2 uv = p.xz / F.world.x + 0.5; float far = 1; if (all(uv > 0) && all(uv < 1)) { float2 s = S.sunVis.sample(smpC, uv).rg; far = isPark(F) ? smoothstep(-2.5, 2.5, p.y - unpackH(s.r)) : s.r; }  // In town the map holds the height where the shade ends.
    float v = far * cloudShadow(F, p); if (v < 0.003) return 0;
    float ndl = saturate(dot(n, F.sunDir.xyz));
    for (int c = from; c < 4; c++) {
        float tex = F.shadowInfo[c]; float3 q = rel + n * tex * (1.2 + 1.5 * (1 - ndl)); float4 s = F.shadow[c] * float4(q, 1); float2 t = s.xy * float2(0.5, -0.5) + 0.5;
        if (all(abs(s.xy) < 0.97) && s.z > 0 && s.z < 1) {
            float a = ign(pix, F.mood.w) * 6.2832, r = (c == 0 ? 2.0 : 1.5) / 2048.0, sum = 0; for (int i = 0; i < 6; i++) { float k = a + i * 2.39996, d = sqrt((i + 0.5) / 6.0) * r; sum += S.shadow.sample_compare(smpShadow, t + float2(cos(k), sin(k)) * d, c, s.z); }
            if (c == 0) { // Trees are not in this box. Look 2.5 m toward the sun in the next one, past the rider's own body.
                // From high up the next box may not reach down to here; then the one after it knows.
                for (int b = 1; b < 4; b++) { float4 u = F.shadow[b] * float4(rel + F.sunDir.xyz * 2.5, 1); float2 w = u.xy * float2(0.5, -0.5) + 0.5; if (!(all(abs(u.xy) < 0.97) && u.z > 0 && u.z < 1)) continue; float crown = 0; for (int i = 0; i < 6; i++) { float k = a + i * 2.39996, d = sqrt((i + 0.5) / 6.0) * 2.0 / 2048.0; crown += S.shadow.sample_compare(smpShadow, w + float2(cos(k), sin(k)) * d, b, u.z); } sum *= crown / 6; break; }
            }
            float edge = c == 3 ? smoothstep(0.80, 0.97, max(abs(s.x), abs(s.y))) : 0; return v * mix(sum / 6, 1.0, edge);
        }
    }
    return v;
}
/// Sun on leaves. The fine box near the rider sees through every gap between them, the next one takes a crown for the solid thing it nearly is. Leaves ask that one at any distance, so a tree keeps its light as one rides up to it, and the fine one only adds its detail.
static float leafSun(constant Frame &F, constant Scene &S, float3 rel, float3 n, float2 pix) {
    float whole = sunlight(F, S, rel, n, pix, 2); if (whole < 0.01) return whole;
    float4 s = F.shadow[1] * float4(rel, 1); float near = 1 - smoothstep(0.6, 0.95, max3(abs(s.x), abs(s.y), abs(s.z * 2 - 1))); return near > 0 ? min(whole, mix(whole, sunlight(F, S, rel, n, pix, 1), near)) : whole;
}
/// Beyond the last shadow box trees no longer shade each other: how much of the sun a crown in a wood keeps there.
static float farShade(constant Frame &F, float3 rel) { float4 s = F.shadow[3] * float4(rel, 1); return mix(1.0, 0.60, smoothstep(0.80, 0.97, max(abs(s.x), abs(s.y)))); }
struct Surface { float3 albedo; float3 n; float rough; float metal; float ao; float trans; float sheen; };
static float3 lit(constant Frame &F, constant Scene &S, constant SH &sh, Surface s, float3 rel, float sun) {
    float3 v = -normalize(rel), l = F.sunDir.xyz, h = normalize(v + l); float nl = dot(s.n, l), nv = max(dot(s.n, v), 1e-3), nh = saturate(dot(s.n, h)), vh = saturate(dot(v, h)); bool leafy = s.trans > 0.3; if (leafy) nv = max(nv, 0.25); float a = max(s.rough * s.rough, 0.004), a2 = a * a, k = a * 0.5;
    float3 f0 = mix(float3(0.04), s.albedo, s.metal), fr = f0 + (1 - f0) * pow(1 - vh, 5); float nls = saturate(nl), d = a2 / (PI * pow(nh * nh * (a2 - 1) + 1, 2)), g = 0.25 / ((nls * (1 - k) + k) * (nv * (1 - k) + k)); float3 dif = s.albedo * (1 - s.metal) / PI;
    float3 direct = dif * nls + min(d, 400.0) * g * fr * nls * (leafy ? 0.35 : s.sheen > 0 ? 0.30 : 1.0);  /* Woven fibres scatter a highlight away, or black shorts turn tan in low sun. */ if (s.trans > 0) { float back = saturate(-nl * 0.6 + 0.4) * 0.45 + pow(saturate(dot(-v, l)), 5) * 0.7; direct += dif * float3(1.15, 1.25, 0.55) * back * s.trans; }
    if (s.sheen > 0) direct += s.sheen * pow(1 - nv, 4) * nls * s.albedo;
    float3 r = reflect(-v, s.n), env = skyRadiance(S, float3(r.x, max(r.y, 0.015), r.z), s.rough * 6); float gb = saturate(-r.y * 4 + 0.3); env = mix(env, (F.sunColor.rgb * max(l.y, 0.0) * 0.08 + ambient(sh, float3(0, 1, 0)) * 0.10) * F.grassTint.rgb, gb);
    if (s.sheen > 0) env = mix(env, shade(ambient(sh, normalize(r * 0.4 + s.n))) / PI, smoothstep(0.50, 0.75, s.rough));  // Cloth scatters: no horizon shows in it.
    if (s.trans > 0.3) env *= 0.22 * s.ao; float3 fe = f0 + (max(float3(1 - s.rough), f0) - f0) * pow(1 - nv, 5); return direct * F.sunColor.rgb * sun + (isPark(F) ? dif * (lampLight(F, S, rel + F.cam.xyz, s.n) * (leafy ? 0.5 : 1.0) + F.city.w * float3(1.0, 0.80, 0.62) * s.ao) : float3(0)) + (leafy ? 0.35 + 0.65 * s.ao : s.ao) * (dif * shade(ambient(sh, s.n)) + env * fe * (1 - 0.6 * s.rough));
}
/// Air between the eye and a point: haze that thins with height, tinted by the sky behind.
static float3 aerial(constant Frame &F, constant Scene &S, float3 c, float3 rel) {
    float dist = length(rel); float3 d = rel / max(dist, 1e-3); float b = F.fog.y, h0 = F.cam.y - F.fog.z, k = d.y * b, od = F.fog.x * exp(-max(h0, -200.0) * b) * (abs(k * dist) > 1e-3 ? (1 - exp(-k * dist)) / k : dist); float3 ext = exp(-od * float3(0.72, 0.92, 1.32));
    float3 dd = normalize(float3(d.x, max(d.y, 0.0) * 0.5 + 0.035, d.z)), s = S.sky.sample(smpSky, domeUV(dd), level(0)).rgb; float m = saturate(dot(d, F.sunDir.xyz)); s += F.sunColor.rgb * 0.018 * pow(m, 8) * F.fog.w; return c * ext + s * (1 - ext);
}
struct GOut { float4 color [[color(0)]]; float2 motion [[color(1)]]; };
static float2 motionOf(constant Frame &F, float4 now, float4 prev) { float2 a = now.xy / now.w, b = prev.xy / prev.w; return (b - a) * float2(0.5, -0.5); }
struct Vtx { packed_float3 p; packed_short4 n; packed_short4 t; packed_float2 uv; packed_uchar4 i; packed_uchar4 w; packed_uchar4 m; };
static inline float3 unpackN(packed_short4 n) { return float3(n[0], n[1], n[2]) / 32767.0; }
static inline float3x3 rotY(float a) { float c = cos(a), s = sin(a); return float3x3(float3(c, 0, -s), float3(0, 1, 0), float3(s, 0, c)); }
static float3 windOffset(constant Frame &F, float3 p, float sway, float phase) { float t = F.cam.w; float2 w = F.wind.xy; float g = noised(p.xz / 38.0 - w * t * 0.16).x * 0.5 + 0.6; float s = F.wind.z * g; return float3(w.x, -0.12, w.y) * sway * s * (0.75 + 0.35 * sin(t * 1.7 + phase)) + float3(sin(t * 5.3 + phase * 3 + p.x * 2), cos(t * 6.1 + p.z * 2 + phase), sin(t * 4.7 + phase)) * sway * s * 0.10; }
/// Ground height between grid points. Many iPhone and iPad chips cannot blend 32-bit textures themselves, so there it is done by hand.
static inline float2 smoothHeight(texture2d_array<float> H, float2 uv, uint l) {
#ifdef __METAL_MACOS__
    return H.sample(smpC, uv, l, level(0)).rg;
#else
    float2 q = uv * float(LEVEL_N) - 0.5, f = fract(q); int2 a = int2(floor(q)), top = int2(LEVEL_N - 1);
    #define AT(x, y) H.read(uint2(clamp(a + int2(x, y), int2(0), top)), l).rg
    return mix(mix(AT(0, 0), AT(1, 0), f.x), mix(AT(0, 1), AT(1, 1), f.x), f.y);
    #undef AT
#endif
}
