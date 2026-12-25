import Foundation
import RideCore
import WorldKit
import simd

/// Cars on an open road. They keep their lane and their distance, slow down for bends, and leave a cyclist a good metre of room, or wait behind until the other side is free. Scenery: they never touch the ride.
struct Cars {
    struct Car { var id, kind: Int, s, u, v: Float, way: Float, inner: Bool, hurry: Float, slide: Float = 0, last: SIMD3<Float>? }
    /// Somebody on a bike: metres along this stretch, metres right of the middle, speed along the road.
    struct Bike { var s, u, v: Float }
    /// How long each kind of car is, from middle to bumper.
    static let kinds = ["road_suv_white", "road_suv_black", "road_suv_grey", "road_suv_red", "road_sedan_silver", "road_sedan_black", "road_sedan_blue", "road_sedan_white", "road_pickup_grey", "road_pickup_white", "road_van_white"], reach: Float = 440, room: Float = 2.45
    private(set) var cars: [Car] = []; private var line: [SIMD4<Float>] = [], widths: [SIMD4<Float>] = [], up: [Float] = [], down: [Float] = []; private var start = 0.0, rng = Seeded(seed: 90), next = 0, gaps: [Float] = [90, 60, 140, 50], began = false, race = false, closed = false
    init() {}
    /// Takes over the road of a new stretch. Cars that are already out stay where they are.
    mutating func enter(_ f: RoadField, _ park: ParkWorld) {
        let by = Float(start - park.roadStart), old = began; start = park.roadStart; line = f.points; widths = park.widths; race = park.race; closed = race && (park.roadStart < 8000 || park.roadStart > 74_100); let n = line.count; if old { for i in cars.indices { cars[i].s += by; cars[i].last = nil }; cars.removeAll { $0.s < 0 || $0.s > Float(n - 1) * 4 } }
        // The speed that the road allows: the limit, less in bends, and slowing down in time for them.
        var bare = (0..<n).map { i -> Float in let c = widths[i].w, limit: Float = c < 0.5 ? 4 : c < 1.5 ? 20.5 : c > 2.5 ? 17 : 11.5, a = line[max(i - 2, 0)], b = line[i], e = line[min(i + 2, n - 1)], p = SIMD2(b.x - a.x, b.z - a.z), q = SIMD2(e.x - b.x, e.z - b.z); guard simd_length(p) > 0.1, simd_length(q) > 0.1 else { return limit }; let k = abs(asin(min(max((p.x * q.y - p.y * q.x) / simd_length(p) / simd_length(q), -1), 1))) / 8; return min(limit, (2.3 / max(k, 1e-4)).squareRoot()) }
        func ease(_ v: [Float]) -> [Float] { var v = v; for i in stride(from: n - 2, through: 0, by: -1) { v[i] = min(v[i], (v[i + 1] * v[i + 1] + 2 * 1.5 * 4).squareRoot()) }; for i in 1..<n { v[i] = min(v[i], (v[i - 1] * v[i - 1] + 2 * 1.1 * 4).squareRoot()) }; return v }; up = ease(bare); bare.reverse(); down = ease(bare).reversed()
    }
    private func width(_ s: Float) -> SIMD4<Float> { widths[min(max(Int(s / 4 + 0.5), 0), widths.count - 1)] }
    private func limit(_ s: Float, _ way: Float) -> Float { let i = min(max(Int(s / 4 + 0.5), 0), up.count - 1); return way > 0 ? up[i] : down[i] }
    /// Middle of a lane, metres right of the road's middle as that driver sees it.
    private func lane(_ s: Float, _ inner: Bool) -> Float { let w = width(s); switch w.w.rounded() { case 4: return inner ? 1.75 : 5.0; case 5: return inner ? 3.35 : 6.7; case 3: return 3.4; case 1: return 1.75; default: return min(1.8, w.x - (w.x > 4.6 ? 3.3 : 2.2)) } }
    func place(_ s: Float, _ u: Float) -> SIMD3<Float> { let f = min(max(s / 4, 0), Float(line.count) - 1.001), i = Int(f), t = f - Float(i), a = line[i], b = line[i + 1], a0 = line[max(i - 1, 0)], b1 = line[min(i + 2, line.count - 1)], p = a + (b - a) * t, d = simd_normalize(SIMD2(b.x - a0.x, b.z - a0.z) * (1 - t) + SIMD2(b1.x - a.x, b1.z - a.z) * t + SIMD2(1e-6, 0)); return [p.x - d.y * u, p.y + Route.rise(ParkWorld.lean(widths, f), min(max(u, -9), 9)), p.z + d.x * u] }
    /// How many cars are about: 0 to 1.
    static func share(_ hour: Double) -> Float { let h = hour; return Float(min(1, 0.10 + 0.75 * exp(-pow((h - 8.5) / 1.8, 2)) + 0.70 * exp(-pow((h - 13) / 3.8, 2)) + 0.85 * exp(-pow((h - 17.5) / 2.2, 2)))) }

    mutating func step(dt: Float, hour: Double, me: Float, bikes: [Bike]) {
        guard line.count > 60 else { return }; let end = Float(line.count - 1) * 4, share = race ? 0.10 : max(Self.share(hour), 0.06); if closed { cars = []; return }; let first = !began; began = true
        let w = widths; cars.removeAll { abs($0.s - me) > Self.reach + 60 || $0.s < 6 || $0.s > end - 6 || (w[min(max(Int($0.s / 4 + 0.5), 0), w.count - 1)].w < 0.5 && abs($0.s - me) > 150) }
        // New ones drive in at the edges of what can be seen. The first time, the road is already full.
        func fresh(_ s: Float, _ way: Float) { guard s > 12, s < end - 12, width(s).w > 0.5, cars.count < 40 else { return }; let two = width(s).w > 3.5, inner = two && Float.random(in: 0...1, using: &rng) < 0.55; next += 1; cars.append(Car(id: next, kind: Int.random(in: 0..<Self.kinds.count, using: &rng), s: s, u: lane(s, inner) * way, v: limit(s, way) * 0.92, way: way, inner: inner, hurry: Float.random(in: 0.88...1.10, using: &rng), last: nil)) }
        func gap() -> Float { let r = Float.random(in: 0.02...1, using: &rng); return min(26 + -log(r) * 105 / share, 900) }
        if first { for way: Float in [1, -1] { var s = me - Self.reach + gap(); while s < me + Self.reach { if abs(s - me) > 24 { fresh(s, way) }; s += gap() } } }
        for (k, (way, side)) in [(Float(1), Float(1)), (1, -1), (-1, 1), (-1, -1)].enumerated() { let e = me + side * Self.reach, near = cars.filter { $0.way == way }.map { abs($0.s - e) }.min() ?? 1e9; if near > gaps[k] { fresh(e, way); gaps[k] = gap() } }
        guard dt > 0 else { return }; let old = cars
        for i in cars.indices { var c = old[i]; let far = { (s: Float) in (s - c.s) * c.way }, mine = c.u * c.way; var v0 = limit(c.s, c.way) * c.hurry; var want = lane(c.s, c.inner), a: Float = 1.7
            func behind(_ gap: Float, _ v: Float) { let need = 3.5 + max(0, c.v * 1.15 + c.v * (c.v - v) / 4.2); a = min(a, 1.7 * (1 - pow(need / max(gap, 0.4), 2))) }
            for (j, o) in old.enumerated() where j != i && o.way == c.way { let d = far(o.s); if d > 0 || (d == 0 && j < i), d < 110, abs(o.u - c.u) < 1.9 { behind(d - 4.8, o.v) } }
            // Cyclists going the same way: move over early, or wait.
            for b in bikes { let d = far(b.s), side = b.u * c.way, along = b.v * c.way; guard along > -0.5, side > -1.5 || abs(along) < 0.5, d > -9, d < 70 else { continue }; let line = side - Self.room; if mine <= line + 0.25, want <= line + 0.05 { continue }; let when = d / max(c.v - along, 0.5); if d > 0, when > 5.5, d > 28 { continue }
                let cross = line - 1.0 < 0.1, clash = cross && old.contains { o in o.way != c.way && { let q = far(o.s); return q > -8 && q < 60 + (c.v + o.v) * 3.6 }() }
                if clash, d > 5, mine > line + 0.4 { behind(d - 5.5, max(along, 0)); v0 = min(v0, max(along, 1.5) + max(0, (d - 9) * 0.22)) } else { want = min(want, line); if mine > line + 0.35, d > 0 { behind(max(d - 5, 0.5), max(along, 0)) } } }
            a = min(a, 1.7 * (1 - pow(c.v / max(v0, 0.5), 4))); c.v = max(0, c.v + max(a, -7) * dt); c.s += c.v * c.way * dt
            let pull = min(max((want - mine) * 0.9, -1.5), 1.5) * min(c.v / 5, 1); c.slide += (pull - c.slide) * min(1, dt * 2.6); c.u += c.slide * dt * c.way; cars[i] = c }
    }
    /// Where each stands now: its kind, a turn-and-place matrix by rows, and how far it came since the last frame.
    mutating func poses() -> [(kind: Int, rows: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>), at: SIMD3<Float>, gone: SIMD3<Float>)] {
        cars.indices.map { i in let c = cars[i], slip = c.v > 0.5 ? c.slide / c.v : 0, f = place(c.s + 1.35 * c.way, c.u + slip * 1.35 * c.way), b = place(c.s - 1.35 * c.way, c.u - slip * 1.35 * c.way), p = (f + b) / 2, z = simd_normalize(b - f), x = simd_normalize(simd_cross([0, 1, 0], z)), y = simd_cross(z, x), gone = p - (c.last ?? p); cars[i].last = p; return (c.kind, (SIMD4(x.x, y.x, z.x, p.x), SIMD4(x.y, y.y, z.y, p.y), SIMD4(x.z, y.z, z.z, p.z)), p, gone) }
    }
}
