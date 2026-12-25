// People, horses and carriages. Their movements are stored as matrices: 22 bones a frame, blended between two frames.
struct ManI { float4 place, before, step, look; };
static float3x4 boneOf(const device float4 *M, uint at, uint4 i, float4 w) { float3x4 m = float3x4(0); for (int k = 0; k < 4; k++) { if (w[k] <= 0) continue; const device float4 *b = M + (at + i[k]) * 3; m[0] += b[0] * w[k]; m[1] += b[1] * w[k]; m[2] += b[2] * w[k]; } return m; }
static float3x4 poseOf(const device float4 *M, float4 step, float frame, uint4 i, float4 w) { uint n = uint(step.y), a = uint(frame) % n, b = (a + 1) % n; float f = fract(frame); float3x4 p = boneOf(M, uint(step.x) + a * 22, i, w), q = boneOf(M, uint(step.x) + b * 22, i, w); return p * (1 - f) + q * f; }
static float3 apply(float3x4 m, float4 p) { return float3(dot(m[0], p), dot(m[1], p), dot(m[2], p)); }
static float3 settle(float3 p, float slope, float size, float yaw) { p *= size; float c = cos(slope), s = sin(slope); return rotY(yaw) * float3(p.x, p.y * c - p.z * s, p.y * s + p.z * c); }
vertex MOut crowdVertex(uint id [[vertex_id]], uint ii [[instance_id]], constant Frame &F [[buffer(0)]], const device Vtx *vs [[buffer(1)]], const device ManI *I [[buffer(3)]], const device float4 *M [[buffer(5)]]) {
    Vtx v = vs[id]; ManI q = I[ii]; uint4 bi = uint4(uchar4(v.i)); float4 bw = float4(uchar4(v.w)) / 255.0; float3x4 m = poseOf(M, q.step, q.step.z, bi, bw); MOut o; float3 p = settle(apply(m, float4(float3(v.p), 1)), q.look.z, q.look.w, q.place.w); o.rel = p + q.place.xyz - F.cam.xyz; o.pos = F.viewProj * float4(o.rel, 1); o.now = F.viewProjFlat * float4(o.rel, 1);
    float3 old = settle(apply(poseOf(M, q.step, q.step.w, bi, bw), float4(float3(v.p), 1)), q.look.z, q.look.w, q.before.w) + q.before.xyz - F.prevCam.xyz; o.prev = F.prevViewProj * float4(old, 1); o.n = settle(apply(m, float4(unpackN(v.n), 0)), q.look.z, 1, q.place.w); o.t = 0; o.uv = float2(v.uv); o.side = q.look.y; o.ao = v.m[1] / 255.0; o.sway = v.m[2] / 40.0; o.mat = v.m[0]; o.data = uint(q.look.x); return o;
}
vertex float4 crowdShadow(uint id [[vertex_id]], uint ii [[instance_id]], constant Frame &F [[buffer(0)]], const device Vtx *vs [[buffer(1)]], constant uint &c [[buffer(4)]], const device ManI *I [[buffer(3)]], const device float4 *M [[buffer(5)]]) {
    Vtx v = vs[id]; ManI q = I[ii]; float3 p = settle(apply(poseOf(M, q.step, q.step.z, uint4(uchar4(v.i)), float4(uchar4(v.w)) / 255.0), float4(float3(v.p), 1)), q.look.z, q.look.w, q.place.w) + q.place.xyz - F.cam.xyz; return F.shadow[c] * float4(p, 1);
}
/// Shirts in the colours that runners wear.
static float3 shirt(float r) { int k = int(r * 11.99); const float3 c[12] = {float3(0.62, 0.10, 0.08), float3(0.06, 0.16, 0.42), float3(0.60, 0.62, 0.62), float3(0.05, 0.05, 0.06), float3(0.10, 0.42, 0.40), float3(0.72, 0.36, 0.06), float3(0.52, 0.60, 0.08), float3(0.62, 0.62, 0.60), float3(0.42, 0.10, 0.26), float3(0.16, 0.34, 0.58), float3(0.09, 0.10, 0.12), float3(0.66, 0.28, 0.30)}; return c[k]; }
fragment GOut crowdFragment(MOut in [[stage_in]], constant Frame &F [[buffer(0)]], constant Scene &S [[buffer(1)]], constant SH &sh [[buffer(2)]], constant float4 *C [[buffer(3)]], texture2d_array<float> T [[texture(0)]], bool front [[front_facing]]) {
    float3 n = normalize(in.n); Surface s{float3(0.5), n, 0.8, 0, in.ao, 0, 0}; float glow = 0; int job = int(in.side); float r = fract(in.side);
    if (in.data < 12) {
        float4 c = T.sample(smpR, in.uv, in.data * 2 + (in.mat == 0 ? 0 : 1)); if (in.mat == 2 && c.a < 0.40) { discard_fragment(); return GOut{}; }
        if (in.mat == 2 && dot(n, in.rel) > 0) n = -n; s.albedo = c.rgb * 0.92; float l = dot(c.rgb, float3(0.3, 0.6, 0.1)); s.rough = in.mat == 0 ? 0.85 : 0.6;
        if (in.mat == 0) {
            int z = int(in.sway + 0.5); float hi = max(c.r, max(c.g, c.b)), sat = (hi - min(c.r, min(c.g, c.b))) / max(hi, 0.01), skin = smoothstep(1.10, 1.30, c.r / max(c.g, 0.01)) * smoothstep(1.02, 1.12, c.g / max(c.b, 0.01)) * smoothstep(0.18, 0.28, sat) * step(sat, 0.85); bool sport = in.data < 2 || in.data == 5 || in.data == 9, cold = F.city.z > 0.5;
            if (sport && (z == 1 || z == 2)) { float3 w = shirt(fract(r * 7.13)) * clamp(l / (in.data == 0 ? 0.045 : in.data == 1 ? 0.33 : in.data == 5 ? 0.045 : 0.22), 0.35, 1.5); s.albedo = mix(w, s.albedo, skin * (in.data == 5 ? step(1.5, float(z)) : 1.0)); }
            if (in.data == 1 && z == 3 && l > 0.12) s.albedo = shirt(fract(r * 7.13)) * clamp(l / 0.33, 0.35, 1.5);
            if (in.data == 1 && z == 3 && l <= 0.12) s.albedo *= 0.45;
            if (in.data == 0 && z == 3 && skin < 0.5) s.albedo = c.rgb * (fract(r * 3.7) < 0.6 ? 0.06 : 0.5);
            if (cold && sport && (z == 2 || z == 3)) s.albedo = mix(s.albedo, z == 2 ? shirt(fract(r * 7.13)) * 0.9 : float3(0.022, 0.023, 0.027), skin);  // Sleeves and tights for the winter.
            if (cold && sport && z == 1) s.albedo = mix(s.albedo, shirt(fract(r * 7.13)) * 0.9, skin);
            // Race volunteers wear lime, the police dark blue with a bright vest.
            if (job >= 2) { float fold = 0.72 + 0.55 * smoothstep(0.02, 0.5, l); if (job < 4) { if (z == 1 || (z == 2 && skin < 0.4)) s.albedo = mix(float3(0.42, 0.72, 0.04) * fold, s.albedo, z == 2 ? skin : 0.0); } else { s.albedo = z == 1 ? float3(0.46, 0.66, 0.03) * fold : z == 2 ? mix(float3(0.020, 0.028, 0.060), s.albedo, skin) : z == 3 ? float3(0.016, 0.020, 0.036) * (0.7 + fold) : s.albedo; } }
            else if (!sport) s.albedo *= mix(float3(1), 0.7 + 0.5 * float3(fract(r * 3.1), fract(r * 5.3), fract(r * 9.7)), 0.45);
        } else if (in.mat == 1) s.albedo *= mix(0.86, 1.04, fract(r * 5.1));
    } else {
        float4 c = C[min(in.mat, 11u)]; s.albedo = c.rgb; s.rough = c.a; if (in.mat == 0) { float3 t = T.sample(smpR, in.uv, 24).rgb; float l = dot(t, float3(0.333)); s.albedo = r < 0.40 ? t : r < 0.62 ? t * float3(0.42, 0.36, 0.34) : r < 0.82 ? mix(t, l * float3(1.25, 1.18, 1.08) + 0.16, 0.85) : t * float3(1.15, 0.80, 0.62); }
        if (in.mat == 1 || in.mat == 2) { if (dot(n, in.rel) > 0) n = -n; s.sheen = in.mat == 1 ? 0.3 : 0; } if (in.mat == 5) s.albedo = r < 0.55 ? c.rgb : r < 0.8 ? float3(0.18, 0.012, 0.018) : float3(0.020, 0.028, 0.045); if (in.mat == 10) glow = F.city.y; if (in.mat == 3) s.metal = 0.8;
    }
    s.n = n; GOut o; float3 c = lit(F, S, sh, s, in.rel, sunlight(F, S, in.rel, n, in.pos.xy)); c += float3(1.0, 0.70, 0.36) * glow * 0.9; o.color = float4(aerial(F, S, c, in.rel), 1); o.motion = motionOf(F, in.now, in.prev); return o;
}
