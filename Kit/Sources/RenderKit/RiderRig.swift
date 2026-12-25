import Foundation
import simd

/// Where a hand holds something: the centre of the grip and the turn away from the hoods position the model was made in.
struct Grip {
    var c: SIMD3<Float>, q: simd_quatf
    init(_ c: SIMD3<Float>, _ q: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)) { self.c = c; self.q = q }
    func matrix(from bind: SIMD3<Float>) -> simd_float4x4 { translation(c) * simd_float4x4(q) * translation(-bind) }
    func mixed(_ o: Grip, _ t: Float) -> Grip { t <= 0 ? self : t >= 1 ? o : Grip(c + (o.c - c) * t, simd_slerp(q, o.q, t)) }
}

/// Turns a pose into bone matrices. Feet follow the pedals and hands hold what they hold; hips, spine, shoulders and head carry the effort.
struct RiderRig {
    static let count = 32
    let head: [SIMD3<Float>], tail: [SIMD3<Float>], index: [String: Int], bindCrank: Float, crank: Float
    init(_ m: Mesh) throws { let b = m.header.bones ?? []; guard !b.isEmpty, b.count <= Self.count, b.allSatisfy({ $0.head.count == 3 && $0.tail.count == 3 }) else { throw RenderError.broken("rider") }; head = b.map { SIMD3($0.head[0], $0.head[1], $0.head[2]) }; tail = b.map { SIMD3($0.tail[0], $0.tail[1], $0.tail[2]) }; index = Dictionary(b.enumerated().map { ($1.name, $0) }, uniquingKeysWith: { a, _ in a }); bindCrank = (m.header.crankAngle ?? 100) * .pi / 180; crank = m.header.crank ?? 0.1725 }

    /// Heel lift through the stroke, radians. Must match tools/blender/rider_pose.py.
    static func heel(_ t: Float) -> Float { (16 + 11 * sin(t - 115 * .pi / 180)) * .pi / 180 }
    static func joint(_ a: SIMD3<Float>, _ c: SIMD3<Float>, _ l1: Float, _ l2: Float, _ pole: SIMD3<Float>) -> SIMD3<Float> { let d = c - a, L = min(simd_length(d), (l1 + l2) * 0.999), u = simd_normalize(d), x = (l1 * l1 - l2 * l2 + L * L) / (2 * L), h = max(l1 * l1 - x * x, 0).squareRoot(); return a + u * x + simd_normalize(pole - u * simd_dot(pole, u)) * h }
    /// Turns the right hand so that it wraps round a rod: thumb side along `rod`, knuckles pointing as near `ahead` as they can.
    static func wrap(_ rod: SIMD3<Float>, _ ahead: SIMD3<Float>) -> simd_quatf {
        func frame(_ u: SIMD3<Float>, _ f: SIMD3<Float>) -> simd_float3x3 { let u = simd_normalize(u), g = simd_normalize(f - u * simd_dot(f, u)); return simd_float3x3(u, g, simd_cross(u, g)) }
        return simd_quatf(frame(rod, ahead) * frame([-0.518, 0.806, -0.114], [-0.10, -0.20, -0.96]).transpose)
    }
    static func ease(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }

    /// Bones in the bike's own space.
    func bones(_ p: RiderPose) -> [simd_float4x4] {
        var out = [simd_float4x4](repeating: matrix_identity_float4x4, count: Self.count); func i(_ n: String) -> Int { index[n] ?? 0 }; let X = SIMD3<Float>(1, 0, 0), Y = SIMD3<Float>(0, 1, 0), Z = SIMD3<Float>(0, 0, 1), ease = Self.ease
        func about(_ c: SIMD3<Float>, _ r: simd_float4x4) -> simd_float4x4 { translation(c) * r * translation(-c) }
        func aim(_ n: Int, _ a: SIMD3<Float>, _ b: SIMD3<Float>) -> simd_float4x4 { translation(a) * simd_float4x4(simd_quatf(from: simd_normalize(tail[n] - head[n]), to: simd_normalize(b - a))) * translation(-head[n]) }
        func at(_ m: simd_float4x4, _ v: SIMD3<Float>) -> SIMD3<Float> { let q = m * SIMD4(v, 1); return [q.x, q.y, q.z] }
        func turn(_ m: simd_float4x4, _ v: SIMD3<Float>) -> SIMD3<Float> { let q = m * SIMD4(v, 0); return [q.x, q.y, q.z] }
        let c = Float(p.crank.truncatingRemainder(dividingBy: 2 * .pi)), w = Float(p.wheel.truncatingRemainder(dividingBy: 2 * .pi)), bb = head[i("crank")], up = Float(p.stand), e = Float(p.effort), tired = Float(p.fatigue), still = Float(p.coast), work = 1 - still, t = Float(p.time.truncatingRemainder(dividingBy: 1000))
        // Bars, fork and front wheel turn about the steering axis.
        let sa = simd_normalize(tail[i("steer")] - head[i("steer")]), steer = about(head[i("steer")], rotation(Float(p.steer) - sin(c) * 0.035 * up * work, sa)); out[i("steer")] = steer
        out[i("wheelF")] = steer * about(head[i("wheelF")], rotation(-w, X)); out[i("wheelR")] = about(head[i("wheelR")], rotation(-w, X)); out[i("crank")] = about(bb, rotation(-(c - bindCrank), X))
        // Seated, the hips stay still on the saddle: a rider whose hips move sits too high. Only a tired one lets go a little. Out of the saddle the bike leans, so the body leans back against it.
        let s = sin(c) * work, breath = Float(sin(p.breath * 2 * .pi)), depth = Float(p.breathDepth), hipHead = head[i("pelvis")], rock = 1 + 0.9 * tired, down = Float(p.rest), turnIn = Float(p.lean + 0.085 * p.rest) * (1 - up), seat = (1 - up) * 0.10 * tired * e; let roll = -Self.lean(p), dk = Float(p.drink), reach = ease(0.02, 0.14, dk) * (1 - ease(0.18, 0.30, dk)) + ease(0.72, 0.82, dk) * (1 - ease(0.87, 0.98, dk))
        let sway = SIMD3<Float>(-s * 0.036 * up, up * (0.020 + 0.020 * cos(2 * c)), -up * 0.235 + Float(p.tuck) * 0.012) + SIMD3(-0.035 * down, -0.100 * down + 0.13 * sin(down * .pi), -0.265 * down)
        func torso(_ a: Float) -> (simd_float4x4, [simd_float4x4]) {
            let pelvis = about(.zero, rotation(roll, Z)) * translation(sway) * about(hipHead, rotation(s * (0.08 * up + seat), Z) * rotation(-s * 0.04 * up, Y) * rotation(up * 0.10 + a * 0.40, X)); var m = pelvis, o: [simd_float4x4] = []
            for (k, n) in ["spine1", "spine2", "chest"].enumerated() { m = m * about(head[i(n)], rotation(-s * (0.0025 * e * rock + 0.013 * up) - reach * 0.105, Z) * rotation((k == 1 ? breath * 0.010 * depth : k == 2 ? breath * 0.007 * depth : 0) - e * 0.012 + up * 0.03 + a * 0.20 - tired * 0.022 - reach * 0.150, X)); o.append(m) }; return (pelvis, o)
        }
        // How far the back goes down: a little for the drops, and on aero bars exactly until the elbows rest on the pads.
        let aero = Float(p.aero), drops = Float(p.drops), tops = Float(p.tops); var pitch = 0.055 * tops - 0.215 * drops - 0.13 * Float(p.tuck) + 0.045 * Float(p.brake) * (1 - Float(p.aero)); let pad = SIMD3<Float>(0.092, 0.945, -0.452)
        if aero > 0 { var lo: Float = -0.95, hi: Float = 0.2; let ua = i("uparm.R"), L = simd_distance(head[ua], head[i("forearm.R")]); for _ in 0..<14 { let a = (lo + hi) / 2, sh = at(torso(a).1[2], head[ua]); if simd_distance(sh, pad) > L { hi = a } else { lo = a } }; pitch = pitch * (1 - aero) + (lo + hi) / 2 * aero }
        // Out of the saddle, or standing over the bike, the back leans just as far as the hands need to hold the bars with soft elbows.
        let free = max(up, down); if free > 0.001 { var lo: Float = -0.9, hi: Float = 0.7; let ua = i("uparm.R"), fa = i("forearm.R"), ha = i("hand.R"), L = simd_distance(head[ua], head[fa]) + simd_distance(head[fa], head[ha]); for _ in 0..<13 { let a = (lo + hi) / 2, m = torso(a).1[2], far = max(simd_distance(at(m, head[ua]), head[ha]), simd_distance(at(m, head[i("uparm.L")]), head[i("hand.L")])); if far > L * 0.945 { hi = a } else { lo = a } }; pitch = pitch * (1 - free) + (lo + hi) / 2 * free }
        let (pelvis, spine) = torso(pitch); out[i("pelvis")] = pelvis; for (k, n) in ["spine1", "spine2", "chest"].enumerated() { out[i(n)] = spine[k] }; let chest = spine[2]
        // The eyes stay on the road however low the back goes.
        let drink = Float(p.drink), sip = ease(0.36, 0.43, drink) * (1 - ease(0.60, 0.66, drink)), level = -pitch * 0.92 + (up > 0 ? -up * 0.16 : 0), neck = chest * about(head[i("neck")], rotation(level * 0.5 + 0.010 * breath * depth + sip * 0.12 + reach * 0.10, X)); out[i("neck")] = neck
        let hd = neck * about(head[i("head")], rotation(Float(p.look) * 0.85, Y) * rotation(level * 0.5 - 0.03 * e + 0.012 * sin(2 * c) * e * work - tired * 0.16 * (1 - sip) * (1 - reach) * (0.75 + 0.25 * sin(t * 0.7)) + sip * 0.22 + Float(p.nod), X) * rotation(-s * 0.012 * e * rock - roll * 0.8 + turnIn * 0.55, Z)); out[i("head")] = hd
        // Hair swings behind the head: speed lifts it, pedalling and leaning move it.
        if let h1 = index["hair1"], let h2 = index["hair2"] { let v = Float(p.speed), lift = min(v * v * 0.0022, 0.85), a = hd * about(head[h1], rotation(-lift - level * 0.6 + 0.10 * sin(2 * c - 0.7) * e * work + 0.05 * lift * sin(t * 9), X) * rotation(0.16 * sin(c - 0.8) * (0.3 + e) * work, Z)); out[h1] = a; out[h2] = a * about(head[h2], rotation(-lift * 0.35 + 0.14 * sin(2 * c - 1.6) * e * work + 0.10 * lift * sin(t * 9 - 1), X) * rotation(0.18 * sin(c - 1.7) * (0.3 + e) * work, Z)) }
        // Hands.
        let bottle = i("bottle"), bax = simd_normalize(tail[bottle] - head[bottle]); var bottleM = matrix_identity_float4x4
        for (side, tag) in [(Float(-1), ".L"), (1, ".R")] {
            let cl = i("clav" + tag), ua = i("uparm" + tag), fa = i("forearm" + tag), ha = i("hand" + tag), bind = SIMD3<Float>(side * 0.198, 0.893, -0.590); func q(_ x: Float, _ y: Float, _ z: Float) -> simd_quatf { simd_quatf(angle: side * y, axis: Y) * simd_quatf(angle: x, axis: X) * simd_quatf(angle: side * z, axis: Z) }
            var g = Grip(bind); g = g.mixed(Grip([side * 0.108, 0.868, -0.500], q(-0.10, 1.05, 0)), tops); g = g.mixed(Grip([side * 0.206, 0.790, -0.548], q(-0.62, 0.05, 0.10)), drops)
            if p.triBars { g = Grip([side * 0.198, 0.846, -0.588], q(-0.12, 0, 0)); let a = sin(aero * .pi) * 0.03; g = g.mixed(Grip([side * 0.050, 0.958, -0.788], q(0.72, 0.10, -0.25)), aero); g.c.y += a }
            g.c = at(steer, g.c); g.q = simd_quatf(steer) * g.q; let onBars = g
            if side > 0, drink > 0 { // Down to the bottle, up to the mouth, back again. The bottle moves with the hand while it is held.
                let hold = Grip(head[bottle] + bax * 0.055 + [0.020, 0, 0], Self.wrap(bax, [0, -0.6, -0.8])), mouth = at(hd, head[i("head")] + [0, -0.012, -0.128]), toLips = simd_normalize(turn(hd, [-0.34, -0.42, 1])), hq = Self.wrap(toLips, turn(hd, [-0.45, 1, 0])), bq = hq * hold.q.inverse, spout = tail[bottle] - head[bottle], lift = Grip(mouth - bq.act(spout) + bq.act(hold.c - head[bottle]), hq)
                g = onBars.mixed(hold, ease(0, 0.13, drink)); let clear = Grip((hold.c + lift.c) / 2 + [0.17, 0.02, -0.06], simd_slerp(hold.q, lift.q, 0.5)); if drink > 0.17 { g = drink < 0.27 ? hold.mixed(clear, ease(0.17, 0.27, drink)) : clear.mixed(lift, ease(0.27, 0.38, drink)) }; if drink > 0.62 { g = drink < 0.73 ? lift.mixed(clear, ease(0.62, 0.73, drink)) : clear.mixed(hold, ease(0.73, 0.83, drink)) }; if drink > 0.87 { g = hold.mixed(onBars, ease(0.87, 1, drink)) }
                if drink > 0.15, drink < 0.85 { bottleM = g.matrix(from: bind) * hold.matrix(from: bind).inverse }
            }
            if side < 0, p.wave > 0 { let h = ease(0, 0.22, Float(p.wave)) * (1 - ease(0.78, 1, Float(p.wave))); g = onBars.mixed(Grip(at(chest, head[ua]) + [-0.27, 0.22, -0.20], q(1.35, 0.2, 0.25 * sin(t * 9))), h) }
            // One shoulder drops as the other leg pushes; both rise with deep breaths.
            let sh0 = head[ua], shrug = translation([0, breath * 0.003 * depth + side * s * 0.004 * rock, 0]), cm = chest * shrug; out[cl] = cm; let sh = at(cm, sh0), hand0 = g.matrix(from: bind), L = (simd_distance(sh0, head[fa]) + simd_distance(head[fa], head[ha])) * 0.985, w0 = at(hand0, head[ha]), far = simd_distance(w0, sh), wr = far > L ? sh + (w0 - sh) * (L / far) : w0, hand = translation(wr - w0) * hand0, el0 = head[fa], mid = (sh0 + head[ha]) / 2
            let bent: SIMD3<Float> = [side * 0.55, -0.55, 0.45], free = simd_mix(el0 - mid + SIMD3(side * 0.05 * up, 0, 0), bent * 0.12, SIMD3(repeating: Swift.max(drops, tops * 0.7, drink > 0 && side > 0 ? 0.8 : 0))), pole = simd_mix(free, SIMD3(side * pad.x, pad.y, pad.z) - (sh + wr) / 2, SIMD3(repeating: aero))
            let el = Self.joint(sh, wr, simd_distance(sh0, el0), simd_distance(el0, head[ha]), pole); out[ua] = aim(ua, sh, el); out[fa] = aim(fa, el, wr); out[ha] = hand
            let a = side < 0 ? c : c + .pi, a0 = side < 0 ? bindCrank : bindCrank + .pi, pd = i("pedal" + (side < 0 ? "L" : "R")), old = head[pd], new = SIMD3(old.x, bb.y + crank * cos(a), bb.z - crank * sin(a)); var foot = translation(new) * rotation(-(Self.heel(a) * (1 - 0.6 * still) - Self.heel(a0)), X) * translation(-old)
            if side < 0, down > 0 { // The left foot goes out and down to the road, sole flat.
                let k = ease(0.15, 1, down), road = SIMD3<Float>(-0.255, 0.255 * 0.085 - 0.012, -0.045), way = new + (road - new) * k + SIMD3(-0.06, 0.05, 0) * sin(k * .pi), tip = -(Self.heel(a) * (1 - 0.6 * still) - Self.heel(a0)) * (1 - k) + Self.heel(a0) * k; foot = translation(way) * rotation(0.22 * k, Y) * rotation(tip, X) * translation(-old) }
            let th = i("thigh" + tag), sk = i("shank" + tag), ft = i("foot" + tag), hip = at(pelvis, head[th]), an = at(foot, head[ft]), kn = Self.joint(hip, an, simd_distance(head[th], head[sk]), simd_distance(head[sk], head[ft]), [side * (0.05 + 0.05 * tired - 0.05 * aero + 0.9 * Swift.max(0, side * turnIn - 0.12) * still + (side < 0 ? 0.25 * down : 0)), 0.25, -1]); out[th] = aim(th, hip, kn); out[sk] = aim(sk, kn, an); out[ft] = foot; out[i("toes" + tag)] = foot; out[pd] = side < 0 && down > 0 ? translation(new) * translation(-old) : foot
        }
        out[bottle] = bottleM; return out
    }
    /// How far the bike tips under a standing rider: away from the leg that pushes.
    static func lean(_ p: RiderPose) -> Float { Float(-sin(p.crank) * 0.085 * p.stand * (1 - p.coast)) }
    static func model(_ p: RiderPose, from cam: SIMD3<Double>) -> simd_float4x4 { translation(SIMD3<Float>(p.position - cam)) * rotation(Float(p.yaw), [0, 1, 0]) * rotation(Float(p.pitch), [1, 0, 0]) * rotation(Float(-p.lean) + lean(p), [0, 0, 1]) }
}
