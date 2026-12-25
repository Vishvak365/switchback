import Foundation
import simd

public enum Biome: String, Codable, CaseIterable, Sendable {
    case alpine, coast, forest, desert, farmland, winter, fjord, highland, autumn, volcanic, blossom, park
    /// The invented landscapes, any of which can carry a new road. The park is a real place, so it is not one of them.
    public static let allCases: [Biome] = [.alpine, .coast, .forest, .desert, .farmland, .winter, .fjord, .highland, .autumn, .volcanic, .blossom]
    public var title: String {
        switch self {
        case .alpine: "Alpine"; case .coast: "Coast"; case .forest: "Forest"
        case .desert: "Desert"; case .farmland: "Farmland"; case .winter: "Winter"
        case .fjord: "Fjord"; case .highland: "Highland"; case .autumn: "Autumn"; case .volcanic: "Volcano"; case .blossom: "Blossom"; case .park: "City park"
        }
    }
}

public struct GeoPoint: Codable, Equatable, Sendable {
    public var lat: Double, lon: Double
    public init(lat: Double, lon: Double) { self.lat = lat; self.lon = lon }

    /// WGS84 series expansions, good to a few centimetres per degree.
    public static func metresPerDegreeLat(_ lat: Double) -> Double {
        let p = lat * .pi / 180
        return 111_132.92 - 559.82 * cos(2 * p) + 1.175 * cos(4 * p) - 0.0023 * cos(6 * p)
    }
    public static func metresPerDegreeLon(_ lat: Double) -> Double {
        let p = lat * .pi / 180
        return 111_412.84 * cos(p) - 93.5 * cos(3 * p) + 0.118 * cos(5 * p)
    }
}

/// A named stretch of road with its own leaderboard: a climb or a sprint.
public struct Segment: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case climb, sprint }
    public var id: String
    public var name: String
    public var kind: Kind
    public var start: Double
    public var end: Double
    public init(id: String, name: String, kind: Kind, start: Double, end: Double) {
        self.id = id; self.name = name; self.kind = kind; self.start = start; self.end = end
    }
    public var length: Double { end - start }
}

/// Something worth stopping for beside a road. Riding past it finds it.
public struct Place: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case lighthouse, windmill, ruin, chapel, stones, torii, pagoda, cross, lookout, balloon, boat, rockarch, windpump, barn, observatory, turbine
        /// Part of a real place. It is already in the world, so nothing is built for it.
        case landmark }
    /// Some places only show themselves at the right moment.
    public enum When: String, Codable, Sendable { case any, dawn, dusk, night, rain
        public func matches(hour: Double, wet: Double) -> Bool { switch self { case .any: true; case .dawn: hour >= 4.5 && hour < 8; case .dusk: hour >= 18 && hour < 21; case .night: hour >= 21 || hour < 4.5; case .rain: wet > 0.35 } }
        public var hint: String { switch self { case .any: ""; case .dawn: "Only before eight in the morning"; case .dusk: "Only in the evening"; case .night: "Only at night"; case .rain: "Only in the rain" } } }
    public var id: String, name: String, kind: Kind, note: String, at: Double, away: Double, when: When
    /// - Parameters: at: 0 to 1 along the road. away: metres from the centre line, negative on the left. Zero stands over the road.
    public init(_ id: String, _ name: String, _ kind: Kind, at: Double, away: Double, when: When = .any, _ note: String) { self.id = id; self.name = name; self.kind = kind; self.note = note; self.at = at; self.away = away; self.when = when }
}

/// A road through a world. Positions are metres: x east, y up, z south.
///
/// The centre line is resampled every `spacing` metres, which makes every lookup by
/// distance constant time.
public final class Route: Identifiable, @unchecked Sendable {
    public static let spacing = 2.0

    public let id: String
    public let name: String
    public let blurb: String
    public let biome: Biome
    public let seed: UInt64
    public let isLoop: Bool
    public let places: [Place]
    public let positions: [SIMD3<Double>]
    public let tangents: [SIMD3<Double>]
    /// Smoothed rise over run at each sample.
    public let grades: [Double]
    public let geo: [GeoPoint]?
    public let length: Double
    public let ascent: Double
    public private(set) var segments: [Segment] = []

    public init(id: String, name: String, blurb: String = "", biome: Biome, seed: UInt64, isLoop: Bool,
                path: [SIMD3<Double>], geo: [GeoPoint]? = nil, segments: [Segment]? = nil, places: [Place] = []) {
        self.places = places
        self.id = id; self.name = name; self.blurb = blurb; self.biome = biome; self.seed = seed; self.isLoop = isLoop
        // A road is always at least a straight line: nothing after this has to ask whether there is one.
        let good = path.indices.filter { simd_length(path[$0]).isFinite }; let line = good.count == path.count ? path : good.map { path[$0] }, here = geo.flatMap { g in g.count == path.count ? good.map { g[$0] } : nil }
        let (pts, geoOut) = line.count > 1 ? Self.resample(line, loop: isLoop, geo: here) : Self.resample([line.first ?? .zero, (line.first ?? .zero) + SIMD3(0, 0, -200)], loop: false, geo: nil)
        positions = pts
        self.geo = geoOut
        let n = pts.count
        length = Double(isLoop ? n : n - 1) * Self.spacing
        var tan = [SIMD3<Double>](repeating: .zero, count: n)
        var gr = [Double](repeating: 0, count: n)
        var up = 0.0
        for i in 0..<n {
            let a = isLoop ? pts[(i - 1 + n) % n] : pts[max(i - 1, 0)]
            let b = isLoop ? pts[(i + 1) % n] : pts[min(i + 1, n - 1)]
            let d = b - a
            tan[i] = simd_length(d) > 1e-9 ? simd_normalize(d) : i > 0 ? tan[i - 1] : SIMD3(0, 0, -1)
            gr[i] = d.y / max(simd_length(SIMD2(d.x, d.z)), 0.01)
            let next = isLoop ? pts[(i + 1) % n] : pts[min(i + 1, n - 1)]
            up += max(0, next.y - pts[i].y)
        }
        tangents = tan
        grades = Self.smooth(gr, radius: 8, loop: isLoop)
        ascent = up
        self.segments = segments ?? Self.findSegments(id: id, grades: grades, positions: pts, loop: isLoop)
    }

    /// A plain road with the ups and downs of a ride, for a ride whose own road is gone.
    public static func trace(_ s: [RideSample], name: String) -> Route {
        var p: [SIMD3<Double>] = []; for x in s { let d = min(x.distance, 300_000); if let l = p.last, d + l.z < 5 { continue }; p.append(SIMD3(sin(d / 900) * 300, x.elevation, -d)) }
        return Route(id: "gone", name: name, biome: .alpine, seed: 1, isLoop: false, path: p)
    }

    // MARK: Lookup

    /// Distance along the road for a total ridden distance: loops wrap, one-way roads
    /// turn round at each end.
    public func locate(_ ridden: Double) -> (along: Double, reversed: Bool) {
        guard ridden.isFinite else { return (0, false) }
        if isLoop {
            let m = ridden.truncatingRemainder(dividingBy: length)
            return (m < 0 ? m + length : m, false)
        }
        let period = 2 * length
        var m = ridden.truncatingRemainder(dividingBy: period)
        if m < 0 { m += period }
        return m <= length ? (m, false) : (period - m, true)
    }

    public func lap(_ ridden: Double) -> Int { Int(max(0, ridden) / length) }

    private func index(_ along: Double) -> (Int, Int, Double) {
        let n = positions.count
        let f = along.isFinite ? along / Self.spacing : 0
        let i = Int(f.rounded(.down))
        let t = f - Double(i)
        if isLoop { let a = ((i % n) + n) % n; return (a, (a + 1) % n, t) }
        let a = min(max(i, 0), n - 1)
        return (a, min(a + 1, n - 1), i < 0 ? 0 : (i >= n - 1 ? 0 : t))
    }

    public func position(along: Double) -> SIMD3<Double> {
        let (a, b, t) = index(along)
        return positions[a] + (positions[b] - positions[a]) * t
    }
    public func tangent(along: Double) -> SIMD3<Double> {
        let (a, b, t) = index(along)
        let d = tangents[a] + (tangents[b] - tangents[a]) * t; return simd_length(d) > 1e-9 ? simd_normalize(d) : tangents[a]
    }
    public func grade(along: Double) -> Double {
        let (a, b, t) = index(along)
        return grades[a] + (grades[b] - grades[a]) * t
    }
    public func elevation(along: Double) -> Double { position(along: along).y }

    /// Grade in the direction of travel.
    public func grade(ridden: Double) -> Double {
        let l = locate(ridden)
        return l.reversed ? -grade(along: l.along) : grade(along: l.along)
    }

    /// Signed curvature (1/m) in the direction the road is drawn; positive turns right.
    func curvature(along: Double) -> Double {
        let a = tangent(along: along - 6), b = tangent(along: along + 6)
        return atan2(a.x * b.z - a.z * b.x, a.x * b.x + a.z * b.z) / 12
    }
    /// How sharply the road turns for someone riding it (1/m); positive turns right. Everything that leans, steers or looks into a bend asks here.
    public func bend(ridden: Double) -> Double {
        let l = locate(ridden)
        return l.reversed ? -curvature(along: l.along) : curvature(along: l.along)
    }

    /// Where invented roads are pinned on a real map. It is open ocean, so an uploaded
    /// ride shows its true shape without landing on anybody's street.
    public static let placeholderOrigin = GeoPoint(lat: -31.5, lon: 85.0)

    /// Latitude and longitude of a point on the road. Imported roads keep their real
    /// coordinates; invented ones are laid out true to scale around the placeholder.
    public func geoPoint(along: Double) -> GeoPoint {
        guard let geo else {
            let p = position(along: along), o = Self.placeholderOrigin
            return GeoPoint(lat: o.lat - p.z / GeoPoint.metresPerDegreeLat(o.lat), lon: o.lon + p.x / GeoPoint.metresPerDegreeLon(o.lat))
        }
        let (a, b, t) = index(along)
        return GeoPoint(lat: geo[a].lat + (geo[b].lat - geo[a].lat) * t, lon: geo[a].lon + (geo[b].lon - geo[a].lon) * t)
    }

    /// Evenly spaced elevations for drawing a profile.
    public func profile(samples: Int) -> [Double] {
        (0..<samples).map { elevation(along: Double($0) / Double(max(samples - 1, 1)) * (length - Self.spacing)) }
    }

    // MARK: Building

    private static func resample(_ path: [SIMD3<Double>], loop: Bool, geo: [GeoPoint]?) -> ([SIMD3<Double>], [GeoPoint]?) {
        var pts = path
        var g = geo
        if loop, let f = path.first { pts.append(f); if let gf = geo?.first { g?.append(gf) } }
        var cum = [0.0]
        for i in 1..<max(pts.count, 1) {
            let d = pts[i] - pts[i - 1]
            cum.append(cum[i - 1] + simd_length(SIMD2(d.x, d.z)))
        }
        let total = max(cum.last ?? 0, spacing * 4)
        let n = max(4, Int((total / spacing).rounded()))
        let step = total / Double(n)
        var out: [SIMD3<Double>] = [], gout: [GeoPoint] = []
        out.reserveCapacity(n + 1)
        var j = 0
        for i in 0..<(loop ? n : n + 1) {
            let s = Double(i) * step
            while j < cum.count - 2 && cum[j + 1] < s { j += 1 }
            let t = min(max((s - cum[j]) / max(cum[j + 1] - cum[j], 1e-9), 0), 1)
            out.append(pts[j] + (pts[j + 1] - pts[j]) * t)
            if let g { gout.append(GeoPoint(lat: g[j].lat + (g[j + 1].lat - g[j].lat) * t, lon: g[j].lon + (g[j + 1].lon - g[j].lon) * t)) }
        }
        return (out, g == nil ? nil : gout)
    }

    public static func smooth(_ v: [Double], radius: Int, loop: Bool) -> [Double] {
        let n = v.count
        guard n > 2, radius > 0 else { return v }
        // Two box passes approximate a triangle filter in O(n).
        var src = v
        for _ in 0..<2 {
            var prefix = [0.0]; prefix.reserveCapacity(n + 1)
            if loop {
                let ext = (0..<(n + 2 * radius)).map { src[(($0 - radius) % n + n) % n] }
                for x in ext { prefix.append(prefix.last! + x) }
                src = (0..<n).map { (prefix[$0 + 2 * radius + 1 <= n + 2 * radius ? $0 + 2 * radius + 1 : n + 2 * radius] - prefix[$0]) / Double(2 * radius + 1) }
            } else {
                for x in src { prefix.append(prefix.last! + x) }
                src = (0..<n).map { let a = max(0, $0 - radius), b = min(n, $0 + radius + 1); return (prefix[b] - prefix[a]) / Double(b - a) }
            }
        }
        return src
    }

    /// Finds sustained climbs, then puts a sprint on the longest flat stretch.
    private static func findSegments(id: String, grades: [Double], positions: [SIMD3<Double>], loop: Bool) -> [Segment] {
        var climbs: [(Int, Int, Double)] = []
        var start: Int?, lastSteep = 0
        for i in 0..<grades.count {
            if grades[i] > 0.02 { if start == nil { start = i }; lastSteep = i }
            if let s = start, i - lastSteep > 120 || i == grades.count - 1 {
                let gain = positions[lastSteep].y - positions[s].y
                let len = Double(lastSteep - s) * spacing
                if gain > 25, len > 400, gain / len > 0.025 { climbs.append((s, lastSteep, gain)) }
                start = nil
            }
        }
        var out = climbs.sorted { $0.2 > $1.2 }.prefix(3).sorted { $0.0 < $1.0 }.enumerated().map { k, c in
            Segment(id: "\(id)-climb\(k + 1)", name: k == 0 && climbs.count == 1 ? "The Climb" : "Climb \(k + 1)", kind: .climb,
                    start: Double(c.0) * spacing, end: Double(c.1) * spacing)
        }
        let window = 150 // 300 m
        var best: (Int, Double)?
        var i = 100
        while i + window < grades.count - 50 {
            let s = grades[i..<(i + window)]
            let worst = s.map(abs).max() ?? 1
            let clash = out.contains { Double(i) * spacing < $0.end + 100 && Double(i + window) * spacing > $0.start - 100 }
            if !clash, worst < (best?.1 ?? 0.02) { best = (i, worst) }
            i += 25
        }
        if let b = best {
            out.append(Segment(id: "\(id)-sprint", name: "Sprint", kind: .sprint, start: Double(b.0) * spacing, end: Double(b.0 + window) * spacing))
        }
        return out.sorted { $0.start < $1.start }
    }
}
