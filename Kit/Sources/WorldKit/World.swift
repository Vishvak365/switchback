import Foundation
import RideCore
import simd

/// How a biome looks. Heights in metres.
public struct BiomeLook: Sendable {
    /// Height of the big mountains around the road, and how far apart they are.
    public var relief: Float, wavelength: Float
    /// Above these heights trees stop and snow lies.
    public var treeline: Float, snowline: Float
    /// 0 to 1.
    public var forest: Float, dryness: Float, rockiness: Float
    public var grassTint: SIMD3<Float>, rockTint: SIMD3<Float>
    /// Share of spruce, larch and birch.
    public var species: SIMD3<Float>
    public var sea: Float?
    /// Water level of lakes in the valleys.
    public var lake: Float?
    /// 1 farmland with fields and hedges, 2 desert with mesas, 3 autumn, 4 highland, 5 volcano, 6 blossom, 7 fjord. 0 otherwise.
    public var character: Float = 0
    /// Strength of the northern lights on a clear night.
    public var aurora: Float = 0

    public static func of(_ b: Biome, route: Route) -> BiomeLook {
        let lo = Float(route.positions.map(\.y).min() ?? 0), hi = Float(route.positions.map(\.y).max() ?? 0)
        switch b {
        case .alpine: return .init(relief: 1900, wavelength: 6100, treeline: max(lo + 420, hi - 120), snowline: hi + 330, forest: 0.62, dryness: 0.15, rockiness: 0.6, grassTint: [0.92, 1.0, 0.78], rockTint: [1, 1, 1], species: [0.72, 0.22, 0.06], sea: nil, lake: lo - 22)
        case .fjord: return .init(relief: 1750, wavelength: 5400, treeline: max(lo + 520, hi + 60), snowline: max(lo + 1050, hi + 420), forest: 0.55, dryness: 0.1, rockiness: 0.75, grassTint: [0.86, 1.0, 0.76], rockTint: [0.84, 0.88, 0.93], species: [0.5, 0, 0.5], sea: lo - 7, character: 7, aurora: 0.018)
        case .highland: return .init(relief: 900, wavelength: 4400, treeline: lo + 150, snowline: hi + 900, forest: 0.24, dryness: 0.25, rockiness: 0.55, grassTint: [0.98, 0.96, 0.72], rockTint: [0.92, 0.93, 0.95], species: [0.35, 0.05, 0.6], sea: nil, lake: lo - 11, character: 4)
        case .autumn: return .init(relief: 620, wavelength: 4200, treeline: 5000, snowline: 9000, forest: 0.68, dryness: 0.3, rockiness: 0.25, grassTint: [1.06, 0.95, 0.66], rockTint: [1, 0.97, 0.92], species: [0.10, 0.30, 0.60], sea: nil, lake: lo - 14, character: 3)
        case .volcanic: return .init(relief: 1250, wavelength: 5600, treeline: -1000, snowline: hi + 420, forest: 0, dryness: 0.45, rockiness: 0.8, grassTint: [0.9, 1.0, 0.55], rockTint: [0.36, 0.36, 0.40], species: [0, 0, 1], sea: nil, lake: lo - 9, character: 5)
        case .blossom: return .init(relief: 460, wavelength: 3500, treeline: 5000, snowline: 9000, forest: 0.52, dryness: 0, rockiness: 0.2, grassTint: [0.88, 1.05, 0.72], rockTint: [0.95, 0.96, 0.97], species: [0.14, 0, 0.86], sea: nil, lake: lo - 9, character: 6)
        case .winter: return .init(relief: 1300, wavelength: 5200, treeline: hi + 60, snowline: lo - 250, forest: 0.70, dryness: 0.3, rockiness: 0.5, grassTint: [0.9, 0.9, 0.75], rockTint: [0.92, 0.96, 1.02], species: [0.95, 0.05, 0], sea: nil, lake: lo - 20, aurora: 0.020)
        case .forest: return .init(relief: 420, wavelength: 3600, treeline: 5000, snowline: 9000, forest: 0.72, dryness: 0.05, rockiness: 0.15, grassTint: [0.8, 1.0, 0.7], rockTint: [0.9, 0.92, 0.88], species: [0.55, 0.15, 0.30], sea: nil, lake: lo - 14)
        case .farmland: return .init(relief: 210, wavelength: 4600, treeline: 5000, snowline: 9000, forest: 0.24, dryness: 0.2, rockiness: 0.05, grassTint: [0.95, 1.0, 0.72], rockTint: [1, 0.97, 0.9], species: [0.05, 0.05, 0.90], sea: nil, character: 1)
        case .desert: return .init(relief: 760, wavelength: 5200, treeline: -1000, snowline: 9000, forest: 0, dryness: 1, rockiness: 1, grassTint: [1.15, 0.92, 0.6], rockTint: [1.62, 0.84, 0.56], species: [0, 0, 1], sea: nil, character: 2)
        case .park: return .init(relief: 1, wavelength: 4000, treeline: 5000, snowline: 9000, forest: 0, dryness: 0, rockiness: 0, grassTint: [1, 1, 1], rockTint: [1, 1, 1], species: [0, 0, 1], sea: nil, character: 8)
        case .coast: return .init(relief: 460, wavelength: 3600, treeline: 5000, snowline: 9000, forest: 0.42, dryness: 0.4, rockiness: 0.45, grassTint: [1.0, 1.0, 0.75], rockTint: [1.1, 1.04, 0.95], species: [0.55, 0, 0.45], sea: lo - 9)
        }
    }
}

/// The road on a plane: fast nearest-road lookups for the CPU and the GPU. Coordinates are metres from `center`.
public struct RoadField {
    public static let halfWidth: Float = 3.4, bin: Float = 32, reach: Float = 44
    public let route: Route, center: SIMD2<Double>
    /// Side of the square world, metres; the square is centred on the origin.
    public let size: Float
    /// x, height, z, distance along the route. One point every `Route.spacing` × 2.
    public let points: [SIMD4<Float>]
    /// For bin i, segments `items[starts[i] ..< starts[i + 1]]`. Segment k joins points k and k + 1.
    public let binsAcross: Int, starts: [UInt32], items: [UInt32]

    public init(route: Route, margin: Float = 2600) {
        self.route = route
        let p = route.positions; var lo = SIMD2(p[0].x, p[0].z), hi = lo
        for q in p { lo = simd_min(lo, [q.x, q.z]); hi = simd_max(hi, [q.x, q.z]) }
        center = (lo + hi) / 2; let half = Float((hi - lo).max() / 2) + margin; size = (half * 2 / Self.bin).rounded(.up) * Self.bin
        var pts: [SIMD4<Float>] = []; pts.reserveCapacity(p.count / 2 + 2)
        for i in stride(from: 0, to: p.count, by: 2) { pts.append([Float(p[i].x - center.x), Float(p[i].y), Float(p[i].z - center.y), Float(Double(i) * Route.spacing)]) }
        if route.isLoop { pts.append([pts[0].x, pts[0].y, pts[0].z, Float(route.length)]) }
        points = pts
        let n = Int(size / Self.bin), h = size / 2, r = Self.reach; binsAcross = n
        // Count what falls in each square, then fill: one list however long the road, not one for every square of a big map.
        func each(_ f: (Int, UInt32) -> Void) { for k in 0..<(pts.count - 1) {
            let a = pts[k], b = pts[k + 1]; func c(_ v: Float) -> Int { min(max(Int((v + h) / Self.bin), 0), n - 1) }
            for z in c(min(a.z, b.z) - r)...c(max(a.z, b.z) + r) { for x in c(min(a.x, b.x) - r)...c(max(a.x, b.x) + r) { f(z * n + x, UInt32(k)) } }
        } }
        var s = [UInt32](repeating: 0, count: n * n + 1); each { c, _ in s[c + 1] += 1 }; for c in 0..<n * n { s[c + 1] += s[c] }
        var it = [UInt32](repeating: 0, count: Int(s[n * n])), at = s; each { c, k in it[Int(at[c])] = k; at[c] += 1 }
        if it.isEmpty { it = [0] }
        starts = s; items = it
    }

    /// Distance to the road centre line, the road's height there, and which side: positive is to the right of travel. Nil when farther than `reach`.
    public func nearest(_ x: Float, _ z: Float) -> (distance: Float, height: Float, side: Float, along: Float)? {
        let h = size / 2, n = binsAcross, cx = Int((x + h) / Self.bin), cz = Int((z + h) / Self.bin); guard cx >= 0, cz >= 0, cx < n, cz < n else { return nil }
        var best: (Float, Float, Float, Float)?
        for i in starts[cz * n + cx]..<starts[cz * n + cx + 1] {
            let a = points[Int(items[Int(i)])], b = points[Int(items[Int(i)]) + 1], d = SIMD2(b.x - a.x, b.z - a.z), q = SIMD2(x - a.x, z - a.z)
            let t = min(max(simd_dot(q, d) / max(simd_length_squared(d), 1e-6), 0), 1), o = q - d * t, l = simd_length(o)
            if l < (best?.0 ?? Self.reach) { best = (l, a.y + (b.y - a.y) * t, d.x * q.y - d.y * q.x > 0 ? 1 : -1, a.w + (b.w - a.w) * t) }
        }
        return best.map { ($0.0, $0.1, $0.2, $0.3) }
    }

    public func local(_ p: SIMD3<Double>) -> SIMD3<Double> { [p.x - center.x, p.y, p.z - center.y] }
}

/// What to add to the plain mountains so that they pass exactly through the road, spread smoothly over the whole square, and the distance to the road.
public struct RoadResidual {
    public let n: Int
    /// residual, distance.
    public var values: [SIMD2<Float>]

    /// `macro` is the height of the plain mountains on an n × n grid over the field's square.
    public init(field: RoadField, macro: [Float], n: Int) {
        self.n = n; let s = field.size, cell = s / Float(n)
        func at(_ x: Float, _ z: Float) -> Float {
            let fx = min(max((x + s / 2) / cell - 0.5, 0), Float(n) - 1.001), fz = min(max((z + s / 2) / cell - 0.5, 0), Float(n) - 1.001), i = Int(fx), j = Int(fz), u = fx - Float(i), v = fz - Float(j)
            let a = macro[j * n + i], b = macro[j * n + i + 1], c = macro[(j + 1) * n + i], d = macro[(j + 1) * n + i + 1]; return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
        }
        var sum = [Float](repeating: 0, count: n * n), w = sum
        for p in field.points {
            let i = min(max(Int((p.x + s / 2) / cell), 0), n - 1), j = min(max(Int((p.z + s / 2) / cell), 0), n - 1); sum[j * n + i] += p.y - at(p.x, p.z); w[j * n + i] += 1
        }
        // Distance in cells: two sweeps with exact offsets to the nearest road cell.
        var off = [SIMD2<Float>](repeating: [1e5, 1e5], count: n * n); for i in 0..<n * n where w[i] > 0 { off[i] = .zero }
        func relax(_ i: Int, _ j: Int, _ di: Int, _ dj: Int) {
            let a = i + di, b = j + dj; guard a >= 0, b >= 0, a < n, b < n else { return }
            let c = off[b * n + a] + SIMD2(Float(-di), Float(-dj)); if simd_length_squared(c) < simd_length_squared(off[j * n + i]) { off[j * n + i] = c }
        }
        for j in 0..<n { for i in 0..<n { relax(i, j, -1, 0); relax(i, j, 0, -1); relax(i, j, -1, -1); relax(i, j, 1, -1) }; for i in stride(from: n - 1, through: 0, by: -1) { relax(i, j, 1, 0) } }
        for j in stride(from: n - 1, through: 0, by: -1) { for i in stride(from: n - 1, through: 0, by: -1) { relax(i, j, 1, 0); relax(i, j, 0, 1); relax(i, j, 1, 1); relax(i, j, -1, 1) }; for i in 0..<n { relax(i, j, -1, 0) } }
        // Fill outwards: average down a pyramid, then back up, keeping known cells.
        var levels: [(n: Int, v: [Float], w: [Float])] = [(n, sum, w)]
        while let l = levels.last, l.n > 1 {
            let m = l.n / 2; var v = [Float](repeating: 0, count: m * m), u = v
            for j in 0..<m { for i in 0..<m { for (a, b) in [(0, 0), (1, 0), (0, 1), (1, 1)] { let k = (j * 2 + b) * l.n + i * 2 + a, q = min(l.w[k], 1); if l.w[k] > 0 { v[j * m + i] += l.v[k] / l.w[k] * q; u[j * m + i] += q } } } }
            levels.append((m, v, u))
        }
        var up = [levels.last!.w[0] > 0 ? levels.last!.v[0] / levels.last!.w[0] : 0]; var un = 1
        for l in levels.dropLast().reversed() {
            var v = [Float](repeating: 0, count: l.n * l.n)
            for j in 0..<l.n { for i in 0..<l.n {
                let fx = min(max((Float(i) + 0.5) / 2 - 0.5, 0), Float(un - 1)), fz = min(max((Float(j) + 0.5) / 2 - 0.5, 0), Float(un - 1)), a = Int(fx), b = Int(fz), a1 = min(a + 1, un - 1), b1 = min(b + 1, un - 1), x = fx - Float(a), y = fz - Float(b)
                let s = (up[b * un + a] * (1 - x) + up[b * un + a1] * x) * (1 - y) + (up[b1 * un + a] * (1 - x) + up[b1 * un + a1] * x) * y, k = j * l.n + i
                v[k] = l.w[k] > 0 ? l.v[k] / l.w[k] : s
            } }
            if l.n >= 8 { for _ in 0..<4 { var o = v; for j in 1..<l.n - 1 { for i in 1..<l.n - 1 where l.w[j * l.n + i] == 0 { let k = j * l.n + i; o[k] = (v[k - 1] + v[k + 1] + v[k - l.n] + v[k + l.n]) / 4 } }; v = o } }
            up = v; un = l.n
        }
        values = (0..<n * n).map { [up[$0], simd_length(off[$0]) * cell] }
    }
}

/// Things that stand beside the road. Placed the same way for everyone who rides the route.
public struct Prop: Sendable {
    public enum Kind: Int, CaseIterable, Sendable { case chalet1, chalet2, guardrail, kmstone, pole, fence, arch, sign, rock1, rock2, rock3
        case lighthouse, windmill, millsails, ruin, chapel, stones, torii, pagoda, cross, lookout, balloon, boat, rockarch, windpump, pumpwheel, barn, observatory, turbine, turbineblades
        /// Seen from far away and drawn whole.
        public var isBig: Bool { self == .chalet1 || self == .chalet2 || self == .arch || rawValue >= Kind.lighthouse.rawValue }
        /// Rough half size in metres.
        public var reach: Float { switch self { case .turbine, .turbineblades: 62; case .balloon, .rockarch, .lighthouse, .pagoda: 24; case .chalet1, .chalet2, .arch: 9; default: rawValue >= Kind.lighthouse.rawValue ? 17 : 2.5 } } }
    public var kind: Kind, position: SIMD3<Float>, yaw: Float, pitch: Float = 0, scale: Float = 1
    public var label: String?
    /// The place this belongs to, and when it can be seen.
    public var place: Place?
    /// Turns this fast, radians a second, and drifts up and down this far.
    public var spin: Float = 0, bob: Float = 0
}

public enum PropPlan {
    /// `ground` returns terrain heights for many points at once.
    public static func make(field f: RoadField, look: BiomeLook, ground: ([SIMD2<Float>]) -> [Float]) -> (props: [Prop], pads: [SIMD4<Float>]) {
        let r = f.route; var rng = SplitMix64(seed: r.seed &* 31 &+ 7), props: [Prop] = [], pads: [SIMD4<Float>] = []; let snowy = r.biome == .alpine || r.biome == .winter || r.biome == .fjord
        func road(_ s: Double) -> (SIMD3<Float>, SIMD2<Float>, Float) { let p = f.local(r.position(along: s)), t = r.tangent(along: s), h = simd_normalize(SIMD2(Float(t.x), Float(t.z))); return (SIMD3<Float>(p), h, Float(atan2(t.y, simd_length(SIMD2(t.x, t.z))))) }
        // Places to find. They come first, because everything else makes room for them.
        var clear: [(SIMD2<Float>, Float)] = []
        for pl in r.places {
            let (p, t, _) = road(pl.at * (r.length - 1)), n2 = SIMD2(-t.y, t.x), sg: Float = pl.away < 0 ? -1 : 1, c = SIMD2(p.x, p.z), kind = Prop.Kind.allCases.first { "\($0)" == pl.kind.rawValue }!, along = atan2(-t.x, -t.y), water = look.sea ?? look.lake
            func add(_ k: Prop.Kind, _ q: SIMD3<Float>, _ yaw: Float, scale: Float = 1, spin: Float = 0, bob: Float = 0) { props.append(Prop(kind: k, position: q, yaw: yaw, scale: scale, place: pl, spin: spin, bob: bob)) }
            if pl.away == 0 { add(kind, [p.x, p.y - 0.05, p.z], along); clear.append((c, 16)); pads.append([c.x, 0, c.y, 1024]); continue }
            var d = max(abs(Float(pl.away)), kind == .turbine ? 45 : kind == .cross ? 11 : 19), side = sg
            if kind == .boat, let water {
                // Out on the water if there is any, or pulled up beside the road.
                let far: [(Float, Float)] = stride(from: Float(30), to: 1500, by: 15).flatMap { [($0, sg), ($0, -sg)] }, hs = ground(far.map { c + n2 * $0.1 * $0.0 }); var hit: (Float, Float)?; for (i, w) in far.enumerated() where hs[i] < water - 2.5 && w.0 > abs(Float(pl.away)) * 0.5 { if let near = f.nearest((c + n2 * w.1 * w.0).x, (c + n2 * w.1 * w.0).y), near.distance < 25 { continue }; hit = w; break }
                if let h = hit { let q = c + n2 * h.1 * (h.0 + 18); add(.boat, [q.x, water + 0.12, q.y], along + 1.9, scale: h.0 > 250 ? 2.2 : 1.25, bob: 0.07); continue }
            }
            // Flat, dry ground near where the place was drawn on the plan.
            var best: (Float, SIMD2<Float>, Float)?; for s in [sg, -sg] { for k in 0..<14 { for shift in [Float(0), -14, 14, -30, 30] { let dd = d + Float(k) * 5, q = c + n2 * s * dd + t * shift; let e: Float = 5, h = ground([q, q + [e, 0], q - [e, 0], q + [0, e], q - [0, e]]), rise = h.max()! - h.min()!; if let near = f.nearest(q.x, q.y), near.distance < min(d, 26) * 0.85 { continue }; if let water, h.min()! < water + 1 { continue }; let cost = rise * 1.2 + abs(h[0] - p.y) * 0.35 + Float(k) * 0.55 + (s == sg ? 0 : 3) + abs(shift) * 0.05; if cost < best?.0 ?? .infinity { best = (cost, q, h[0]); side = s; d = dd } } } }
            guard let b = best else { continue }; let q = b.1, back = c - q, face = atan2(back.x, back.y) + (kind == .chapel || kind == .barn ? 0.5 : kind == .windmill || kind == .turbine || kind == .windpump ? 0.35 : 0), y = b.2 - 0.05
            if kind == .balloon { add(.balloon, [q.x, max(y, p.y) + 34, q.y], 0.4, bob: 5); continue }
            let foot: Float = kind == .cross || kind == .windpump ? 3.2 : kind == .lighthouse || kind == .barn || kind == .observatory || kind == .stones ? 10.5 : kind == .ruin ? 9 : 7; pads.append([q.x, y, q.y, foot]); clear.append((q, foot + 9)); add(kind, [q.x, y, q.y], face)
            // No tree may stand between the road and what you came to see. A size over 1000 means: only clear, do not level.
            pads.append([q.x, 0, q.y, 1000 + foot + 5]); for k in 1...3 { let m = q + back * Float(k) / 3; pads.append([m.x, 0, m.y, 1011]) }; for g: Float in [-1, 1] { let v = c + t * g * 24, m = (v + q) / 2; pads.append([v.x, 0, v.y, 1012]); pads.append([m.x, 0, m.y, 1010]) }
            // The hub in front of the tower, and what turns on it.
            func hub(_ k: Prop.Kind, _ out: Float, _ up: Float, _ spin: Float) { let v = SIMD2(sin(face), cos(face)); add(k, [q.x + v.x * out, y + up, q.y + v.y * out], face, spin: spin) }
            switch kind { case .windmill: hub(.millsails, 3.2, 10.9, 0.62); case .windpump: hub(.pumpwheel, 0.6, 9.6, 1.9); case .turbine: hub(.turbineblades, 3.0, 59.2, 0.85); default: break }
        }
        // Rails where the ground falls away on the outside.
        let step = 4.0, n = Int(r.length / step); var probe: [SIMD2<Float>] = []
        for i in 0..<n { let (p, t, _) = road(Double(i) * step + 2), q = SIMD2(p.x, p.z), side = SIMD2(-t.y, t.x); probe += [q + side * 13, q - side * 13] }
        let hs = ground(probe); var drop = [[Bool]](repeating: [Bool](repeating: false, count: n), count: 2)
        for i in 0..<n { let y = road(Double(i) * step + 2).0.y; for s in 0..<2 { drop[s][i] = hs[i * 2 + s] < y - 4.2 } }
        for s in 0..<2 {
            var on = drop[s]; for i in 0..<n where drop[s][i] { for k in max(0, i - 4)...min(n - 1, i + 4) { on[k] = true } }
            for i in 0..<n where on[i] {
                let (p, t, pitch) = road(Double(i) * step + 2), sg: Float = s == 0 ? 1 : -1, side = SIMD2(-t.y, t.x) * sg, q = SIMD2(p.x, p.z) + side * (RoadField.halfWidth + 1.0)
                guard let near = f.nearest(q.x, q.y), near.distance > RoadField.halfWidth + 0.8 else { continue }
                props.append(Prop(kind: .guardrail, position: [q.x, p.y - 0.05, q.y], yaw: atan2(side.x, side.y), pitch: sg > 0 ? pitch : -pitch))
            }
        }
        for k in 1..<max(2, Int(r.length / 1000) + 1) where Double(k) * 1000 < r.length { let (p, t, _) = road(Double(k) * 1000), q = SIMD2(p.x, p.z) + SIMD2(-t.y, t.x) * 4.25; props.append(Prop(kind: .kmstone, position: [q.x, p.y - 0.08, q.y], yaw: atan2(-t.x, -t.y), label: "\(k)")) }
        if snowy { for i in 0..<Int(r.length / 45) { let (p, t, _) = road(Double(i) * 45 + 9); guard p.y > look.treeline - 260 else { continue }; for s: Float in [-1, 1] { let q = SIMD2(p.x, p.z) + SIMD2(-t.y, t.x) * 4.75 * s; props.append(Prop(kind: .pole, position: [q.x, p.y - 0.1, q.y], yaw: 0)) } } }
        // Hamlets on gentle ground beside the road, below the trees' limit.
        if ![.desert, .volcanic, .blossom].contains(r.biome) {
            var tries: [(SIMD2<Float>, Float, Float)] = []; var s = 120.0
            while s < r.length - 100 { let hamlet = rng.range(0, 1) < 0.55; for _ in 0..<(hamlet ? 7 : 1) { let (p, t, _) = road(min(max(s + rng.range(-85, 85), 0), r.length)), sg: Float = rng.range(0, 1) < 0.5 ? 1 : -1, d = Float(rng.range(17, 42)), q = SIMD2(p.x, p.z) + SIMD2(-t.y, t.x) * sg * d; tries.append((q, atan2(t.x, t.y) + (sg > 0 ? .pi / 2 : -.pi / 2), p.y)) }; s += rng.range(650, 1500) }
            let e: Float = 6.5, around = ground(tries.flatMap { q in [SIMD2(0, 0), SIMD2(e, 0), SIMD2(-e, 0), SIMD2(0, e), SIMD2(0, -e)].map { q.0 + $0 } })
            for (i, (q, yaw, roadY)) in tries.enumerated() {
                let h = Array(around[i * 5..<i * 5 + 5]), lo = h.min()!, hi = h.max()!; guard hi - lo < 4.2, h[0] < look.treeline - 40, abs(h[0] - roadY) < 13, (look.sea ?? look.lake ?? -1e4) + 3 < lo else { continue }
                if let near = f.nearest(q.x, q.y), near.distance < 14.5 { continue }
                if clear.contains(where: { simd_distance($0.0, q) < $0.1 + 12 }) { continue }
                if pads.contains(where: { $0.w < 500 && simd_distance(SIMD2($0.x, $0.z), q) < 19 }) { continue }
                let y = (lo + hi) / 2 - 0.1; pads.append([q.x, y, q.y, 8.6]); props.append(Prop(kind: rng.range(0, 1) < 0.5 ? .chalet1 : .chalet2, position: [q.x, y, q.y], yaw: yaw + Float(rng.range(-0.25, 0.25))))
            }
        }
        // Meadow fences in runs.
        if r.biome != .desert && r.biome != .volcanic { var s = 60.0; while s < r.length - 80 { if rng.range(0, 1) < 0.5 { let sg: Float = rng.range(0, 1) < 0.5 ? 1 : -1; for k in 0..<Int(rng.range(10, 34)) { let i = Int((s + Double(k) * 3) / step), (p, t, _) = road(s + Double(k) * 3), side = sg > 0 ? 0 : 1; guard s + Double(k) * 3 < r.length, i < n, !drop[side][i], p.y < look.treeline - 60, !clear.contains(where: { simd_distance($0.0, SIMD2(p.x, p.z)) < $0.1 + 8 }) else { continue }; let q = SIMD2(p.x, p.z) + SIMD2(-t.y, t.x) * sg * 6.6; props.append(Prop(kind: .fence, position: [q.x, .nan, q.y], yaw: atan2(-t.x, -t.y) + .pi / 2 + (sg > 0 ? .pi : 0))) } }; s += rng.range(150, 420) } }
        // Boulders.
        var rocks: [Prop] = []; for _ in 0..<Int(r.length / 16 * Double(0.35 + look.rockiness)) { let (p, t, _) = road(rng.range(0, r.length)), sg: Float = rng.range(0, 1) < 0.5 ? 1 : -1, d = 6.5 + Float(pow(rng.range(0, 1), 2)) * 60, q = SIMD2(p.x, p.z) + SIMD2(-t.y, t.x) * sg * d; let big = Float(rng.range(0.15, 1)); if let near = f.nearest(q.x, q.y), near.distance < 5.4 + big { continue }; rocks.append(Prop(kind: [.rock1, .rock2, .rock3][Int(rng.next() % 3)], position: [q.x, .nan, q.y], yaw: Float(rng.range(0, 6.28)), scale: 0.18 + big * big * 1.5)) }
        props += rocks.filter { k in !clear.contains { simd_distance($0.0, SIMD2(k.position.x, k.position.z)) < $0.1 } && !pads.contains { simd_distance(SIMD2($0.x, $0.z), SIMD2(k.position.x, k.position.z)) < 11 } }
        for c in r.segments where c.kind == .climb { let (p, t, _) = road(max(0, c.start - 25)), q = SIMD2(p.x, p.z) + SIMD2(-t.y, t.x) * 5.6; props.append(Prop(kind: .sign, position: [q.x, .nan, q.y], yaw: atan2(-t.x, -t.y), label: c.name)); let (e, u, _) = road(c.end); props.append(Prop(kind: .arch, position: [e.x, e.y, e.z], yaw: atan2(-u.x, -u.y))) }
        let need = props.indices.filter { props[$0].position.y.isNaN }, ys = ground(need.map { [props[$0].position.x, props[$0].position.z] }); for (i, y) in zip(need, ys) { props[i].position.y = y - (props[i].kind == .fence ? 0.05 : 0.12) * max(1, props[i].scale) }
        return (props, pads)
    }
}
