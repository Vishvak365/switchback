import Foundation
import RideCore
import simd

/// Other people on bikes who happen to be out on a real road. They are scenery: no names, no places in any list, and nobody drafts behind them.
/// Each has a steady power, and rides at the speed that this power gives on every metre of the road. Where they are depends only on the clock.
public struct Traffic {
    private struct Rider { var kit: KitStyle, table: Int, start, home, chance, cadence: Double }
    private let route: Route, season: Season, riders: [Rider], tables: [[Double]], step = 5.0, slopes: [Double]; private let open: Bool, race: Bool; private var side: [Int: Double] = [:], motion: [Int: RiderMotion] = [:]
    public init?(route: Route, season: Season) {
        guard route.biome == .park else { return nil }; self.route = route; self.season = season; open = !route.stretches.isEmpty; race = route.isRace(season); let open = open, race = race; let step = step, L = route.length, n = Int(L / step), cold = season == .winter
        // Slopes as a rolling bike feels them: the average over the last and next forty metres.
        slopes = (0..<n).map { i in var g = 0.0; for k in -8...8 { g += route.grade(ridden: (Double(i + k) * step + L).truncatingRemainder(dividingBy: L)) }; return g / 17 }
        // How long the loop takes to each point, for a range of strengths.
        let s = slopes, physics = RidePhysics(riderKg: 74, heightCm: 176, bikeKg: 9)
        tables = (0..<16).map { j in let w = race ? 95 + Double(j) * 11.0 : 85 + Double(j) * 11.5; var t = [0.0]; t.reserveCapacity(n + 1); for i in 0..<n { let g = s[i], p = w * (g > 0.015 ? 1.18 : g < -0.025 ? 0.25 : 1), v = min(max(physics.steadySpeed(power: p, grade: g) * (race ? 1.07 : 1), 2.6), race ? 15 : 12.2); t.append(t[i] + L / Double(n) / v) }; return t }
        var r = Seeded(seed: 1866); func one(_ l: [UInt32]) -> UInt32 { l[Int.random(in: 0..<l.count, using: &r)] }; func chance(_ p: Double) -> Bool { Double.random(in: 0...1, using: &r) < p }
        let whole = tables.map { $0[n] }; var club: Rider?, left = 0
        riders = (0..<(race ? 2100 : open ? 520 : 130)).map { _ in
            var k = KitStyle(); k.jersey = one([0xC23B32, 0x20242B, 0x2F5D8C, 0xE9E7E1, 0x3E7A5E, 0xD98A2B, 0x6B3A5B, 0x8FB7C9, 0xF0C33C, 0x1F3A5F, 0x7A8B3A, 0xE2745A]); k.accent = one([0x20242B, 0xF2EFE8, 0x1F3A5F, 0x8C2F2A, 0x44505C]); k.trim = one([0xF2EFE8, 0x20242B, 0xC9CED2]); k.shorts = one([0x1C1D21, 0x1C1D21, 0x202B3C]); k.socks = one([0xF0EEE8, 0x20242B, 0xC23B32]); k.helmet = one([0xF1EEE7, 0x22252A, 0xC23B32, 0x2F5D8C, 0x9BA3A8]); k.bike = one([0x202226, 0x9A2A24, 0xB9BEC2, 0x2B5C50, 0xE7E4DC, 0x274C7A]); k.fade = k.bike; k.skin = one([0xE0B79C, 0xC99373, 0xB88771, 0x8D5A3C, 0x5E3A28, 0xD6A98C]); k.hair = one([0x1B1512, 0x35271F, 0x6A4A2E, 0x8E8A86])
            k.pattern = [.solid, .classic, .hoops, .sash, .fade][Int.random(in: 0..<5, using: &r)]; k.bikeKind = [.aero, .climber, .gravel, .steel, .climber, .aero, .tri][Int.random(in: 0..<7, using: &r)]; k.femaleBody = chance(0.42); k.ponytail = k.femaleBody && chance(0.6); k.glasses = chance(0.7); k.build = Double.random(in: -0.6...0.7, using: &r); k.glovesOn = cold || chance(0.5); k.longSleeves = cold || chance(season == .summer ? 0.03 : 0.35); k.legs = cold ? 2 : season == .summer ? 0 : chance(0.3) ? 1 : 0
            if race {  // Time-trial bikes, pointed helmets, bare arms, and nobody in anybody's wheel.
                k.bikeKind = chance(0.76) ? .tri : chance(0.7) ? .aero : .climber; k.helmetShape = k.bikeKind == .tri && chance(0.72) ? .aero : .vented; k.shorts = chance(0.6) ? 0x1C1D21 : k.jersey; k.longSleeves = false; k.legs = 0; k.glovesOn = false; k.glasses = chance(0.85); k.femaleBody = chance(0.36); k.ponytail = k.femaleBody && chance(0.6); let j = min(max(Int((Double.random(in: 0...16, using: &r) + Double.random(in: 0...16, using: &r)) / 2), 0), 15)
                return Rider(kit: k, table: j, start: Double.random(in: 0...1, using: &r), home: Double.random(in: 0.05...0.40, using: &r), chance: Double.random(in: 0...1, using: &r), cadence: Double.random(in: 78...92, using: &r)) }
            if open, left > 0, let c = club { left -= 1; club!.start += Double.random(in: 0.55...0.85, using: &r) / whole[c.table] * (left % 2 == 0 ? 1 : 0.15); return Rider(kit: k, table: c.table, start: club!.start, home: left % 2 == 0 ? -0.55 : 0.30, chance: c.chance, cadence: Double.random(in: 80...92, using: &r)) }  // Friends who ride out together, two abreast.
            let j = Int.random(in: 0..<16, using: &r); if open { let x = Rider(kit: k, table: j, start: Double.random(in: 0...1, using: &r), home: Double.random(in: -0.15...0.35, using: &r), chance: Double.random(in: 0...1, using: &r), cadence: Double.random(in: 76...92, using: &r)); if chance(0.24) { club = x; club!.home = 0.30; left = Int.random(in: 1...6, using: &r) }; return x }; return Rider(kit: k, table: j, start: Double.random(in: 0...1, using: &r), home: 0.95 - Double(j) / 15 * 0.95 + Double.random(in: -0.12...0.12, using: &r), chance: Double.random(in: 0...1, using: &r), cadence: Double.random(in: 74...92, using: &r)) }
    }
    /// How much of the race is on the road: full from the first wave until noon, then thinning out to the cut-off.
    static func field(_ h: Double) -> Double { h < 6.4 ? 0.12 : h < 12 ? 1 : max(1 - (h - 12) * 0.32, 0.12) }
    /// Metres along the road at this moment, and speed.
    private func place(_ r: Rider, _ time: Double) -> (Double, Double) { let t = tables[r.table], all = t[t.count - 1]; var x = (time + r.start * all).truncatingRemainder(dividingBy: all); if x < 0 { x += all }; var lo = 0, hi = t.count - 1; while hi - lo > 1 { let m = (lo + hi) / 2; if t[m] <= x { lo = m } else { hi = m } }; let d = route.length / Double(t.count - 1), v = d / (t[lo + 1] - t[lo]); return ((Double(lo) + (x - t[lo]) / (t[lo + 1] - t[lo])) * d, v) }
    /// Those near you, posed and ready to draw. `others` are the people who ride with you: metres along the loop, and metres to the right of the middle of the bike lane.
    public mutating func poses(time: Double, dt: Double, hour: Double, wet: Double, along: Double, others: [(along: Double, lane: Double)], local: (SIMD3<Double>) -> SIMD3<Double>) -> [RiderPose] {
        let L = route.length, share = race ? Self.field(hour) : Double(Crowd.share(hour: hour, season: season, wet: wet).people) * (season == .winter ? 0.55 : 0.95); func gap(_ a: Double, _ b: Double) -> Double { var d = (a - b).truncatingRemainder(dividingBy: L); if d > L / 2 { d -= L } else if d < -L / 2 { d += L }; return d }
        let twin = open ? route.otherSide(along) : nil; var near: [(i: Int, d: Double, s: Double, v: Double)] = []; for (i, r) in riders.enumerated() where r.chance < share { let (s, v) = place(r, time), d = gap(s, along); if d > -70, d < 260 { near.append((i, d, s, v)) } else if open, let twin { let back = -gap(s, twin); if back > -70, back < 260 { near.append((i, back, s, v)) } } }  // On a road there and back, others come towards you.
        near.sort { abs($0.d) < abs($1.d) }; near = Array(near.prefix(race ? 19 : open ? 16 : 12)); let here = Set(near.map(\.i)); side = side.filter { here.contains($0.key) }; motion = motion.filter { here.contains($0.key) }
        // Sideways: everybody holds a line, the slower ones further right, and moves over in time to leave room. You and your group are never asked to.
        var want: [Int: Double] = [:]; for q in near { var x = riders[q.i].home; let now = side[q.i] ?? x
            for o in others { let g = gap(q.s, o.along), far = open ? 16.0 : 9; if abs(g) < far { let room = 1.15 * min(1, (far - abs(g)) / 4); if abs(x - o.lane) < room { x = o.lane + (now >= o.lane - 0.15 && (!open || o.lane + 1.15 <= 0.5) ? room : -room) } } }
            for p in near where p.i != q.i && abs(gap(q.s, p.s)) < 8 { let m = side[p.i] ?? riders[p.i].home, room = 0.95 * min(1, (8 - abs(gap(q.s, p.s))) / 3.5); if abs(x - m) < room, q.v > p.v || (q.v == p.v && q.i > p.i) { x = m - room } }
            want[q.i] = open ? min(max(x, -1.9), 0.5) : min(max(x, -1.25), 1.75) }
        return near.map { q in
            let r = riders[q.i], w = want[q.i]!; var x = side[q.i] ?? w; let shift = (w - x) * (1 - exp(-dt / 0.9)); x += min(max(shift, -0.8 * dt), 0.8 * dt); side[q.i] = x; let s = q.s, i = min(Int(s / step), slopes.count - 1), g = slopes[i], ease = g < -0.025 && q.v > 10.5
            var m = motion[q.i] ?? { var m = RiderMotion(seed: UInt64(q.i + 77)); for _ in 0..<40 { m.step(.init(intensity: 0.6, cadence: r.cadence, speed: q.v, grade: g), dt: 0.1, bike: r.kit.bikeKind) }; return m }(); m.step(.init(intensity: ease ? 0.1 : 0.55 + 6 * max(g, 0), cadence: ease ? 0 : r.cadence - 260 * max(g, 0), speed: q.v, grade: g, bend: -route.curvature(along: s), bendAhead: -route.curvature(along: (s + q.v * 1.6).truncatingRemainder(dividingBy: L))), dt: dt, bike: r.kit.bikeKind); motion[q.i] = m
            let t = route.tangent(along: s), f = simd_normalize(SIMD3(t.x, 0, t.z)), right = SIMD3(-f.z, 0, f.x), p = local(route.position(along: s)) + right * x - [0, route.fall(x, along: s), 0]; var o = m.pose(id: 5000 + q.i, position: p, yaw: atan2(-f.x, -f.z), lift: atan(route.grade(along: s)), speed: q.v, fatigue: 0.2, style: RiderLook(r.kit)); o.tail = hour > 17 || hour < 7.5 || r.chance < 0.3 ? 1 : 0; return o }
    }
}
