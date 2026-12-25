import Foundation
import simd

/// Built-in roads, plus a new one every day.
public enum RouteLibrary {
    /// A closed loop whose radius and height vary smoothly round the circle.
    static func loop(km: Double, seed: UInt64, wiggle: Double, stretch: Double = 1.35, height: (Double) -> Double) -> [SIMD3<Double>] {
        var rng = SplitMix64(seed: seed)
        let waves = (2...13).map { k in (Double(k), rng.range(0.4, 1) * wiggle / pow(Double(k), 1.05), rng.range(0, 2 * .pi)) }
        let n = 1600
        func pts(_ R: Double) -> [SIMD3<Double>] {
            (0..<n).map { i in
                let u = Double(i) / Double(n), a = u * 2 * .pi
                let r = R * (1 + waves.reduce(0) { $0 + $1.1 * cos($1.0 * a + $1.2) })
                return SIMD3(cos(a) * r * stretch, height(u), sin(a) * r)
            }
        }
        var p = pts(1000)
        var len = 0.0
        for i in 0..<n { let d = p[(i + 1) % n] - p[i]; len += (d.x * d.x + d.z * d.z).squareRoot() }
        p = pts(1000 * km * 1000 / len)
        return p
    }

    /// Smooth periodic height through (position 0...1, metres) control points.
    /// Heights for a road with two ends: the same smooth curve, level at both of them.
    static func rise(_ c: [(Double, Double)]) -> (Double) -> Double { let h = heights(c.map { ($0.0 / 2, $0.1) } + c.reversed().filter { $0.0 > 0 && $0.0 < 1 }.map { (1 - $0.0 / 2, $0.1) }); return { h(min(max($0, 0), 1) / 2) } }
    static func heights(_ c: [(Double, Double)]) -> (Double) -> Double {
        { u in
            let n = c.count
            var i = c.lastIndex { $0.0 <= u } ?? n - 1
            if u < c[0].0 { i = n - 1 }
            func at(_ k: Int) -> (Double, Double) { let m = ((k % n) + n) % n; return (c[m].0 + Double((k - m) / n), c[m].1) }
            let a = at(i), b = at(i + 1), p = at(i - 1 + n), q = at(i + 2)
            var uu = u; if uu < a.0 { uu += 1 }
            let w = b.0 - a.0, t = min(max((uu - a.0) / w, 0), 1)
            // Monotone tangents: no overshoot, so no surprise walls.
            let s0 = (a.1 - p.1) / max(a.0 - (p.0 - 1), 1e-6), s1 = (b.1 - a.1) / w, s2 = (q.1 - b.1) / max(q.0 - b.0, 1e-6)
            let m0 = s0 * s1 <= 0 ? 0 : 2 * s0 * s1 / (s0 + s1), m1 = s1 * s2 <= 0 ? 0 : 2 * s1 * s2 / (s1 + s2)
            let t2 = t * t, t3 = t2 * t
            return (2 * t3 - 3 * t2 + 1) * a.1 + (t3 - 2 * t2 + t) * w * m0 + (-2 * t3 + 3 * t2) * b.1 + (t3 - t2) * w * m1
        }
    }

    /// Valley road, then hairpins stacked up a mountainside.
    static func hairpins(approach: Double, legs: Int, legLength: Double, spacing: Double, grade: Double, finish: Double, seed: UInt64) -> [SIMD3<Double>] {
        var rng = SplitMix64(seed: seed)
        var pts: [SIMD2<Double>] = []
        // Work in plan first: z decreases up the mountain.
        let r = spacing / 2
        for i in 0...Int(approach / 20) {
            let s = Double(i) * 20
            pts.append(SIMD2(sin(s / 420) * 90 - sin(0) * 90, approach - s))
        }
        let corner = SIMD2(pts.last!.x + 70, pts.last!.y)
        for i in 1...12 { let a = Double(i) / 12 * .pi / 2; pts.append(SIMD2(corner.x - cos(a) * 70, corner.y - sin(a) * 70)) }
        var pos = pts.last!, side = 1.0
        for k in 0..<legs {
            let len = legLength * rng.range(0.72, 1.18), bow = rng.range(-26, 26), lift = rng.range(18, 40)
            let n = Int(len / 12)
            let from = pos
            for i in 1...n {
                let t = Double(i) / Double(n)
                pts.append(SIMD2(from.x + side * len * t, from.y - lift * t + bow * sin(t * .pi) + 6 * sin(t * 9 + Double(k))))
            }
            pos = pts.last!
            if k < legs - 1 {
                let c = SIMD2(pos.x, pos.y - r)
                for i in 1...14 {
                    let a = .pi / 2 - Double(i) / 14 * .pi
                    pts.append(SIMD2(c.x + side * cos(a) * r, c.y + sin(a) * r))
                }
                pos = pts.last!
            }
            side = -side
        }
        side = -side
        let from = pos
        for i in 1...Int(finish / 20) { let s = Double(i) * 20; pts.append(SIMD2(from.x + side * s * 0.9 + 30 * sin(s / 180), from.y - s * 0.42)) }
        // Resample evenly, then round the plan off so that no corner is a kink.
        var even = [pts[0]], carry = 0.0
        for i in 1..<pts.count {
            let d = pts[i] - pts[i - 1], l = simd_length(d)
            var s = 4 - carry
            while s <= l { even.append(pts[i - 1] + d * (s / l)); s += 4 }
            carry = l - (s - 4)
        }
        let sx = Route.smooth(even.map(\.x), radius: 7, loop: false), sy = Route.smooth(even.map(\.y), radius: 7, loop: false)
        pts = zip(sx, sy).map { SIMD2($0, $1) }
        var out: [SIMD3<Double>] = [], s = 0.0, y = 320.0
        for i in 0..<pts.count {
            if i > 0 {
                let d = simd_length(pts[i] - pts[i - 1]); s += d
                let up = min(max((s - approach * 0.55) / 500, 0), 1)
                y += d * grade * (0.12 * (1 - up) + up) * (1 + 0.22 * sin(s / 310) + 0.12 * sin(s / 97))
            }
            out.append(SIMD3(pts[i].x, y, pts[i].y))
        }
        return out
    }

    private static let first = ["Amber", "Quiet", "High", "Long", "Hollow", "Silver", "Windy", "Old", "Copper", "Lower", "Far", "Broken", "Stony", "Little"]
    private static let second = [Biome.alpine: ["Pass", "Col", "Saddle", "Tarn"], .coast: ["Head", "Cove", "Strand", "Point"], .forest: ["Wood", "Glen", "Hollow", "Pines"],
                                 .desert: ["Mesa", "Wash", "Butte", "Flats"], .farmland: ["Lanes", "Vale", "Meadows", "Mill"], .winter: ["Fell", "Drift", "Tarn", "Ridge"],
                                 .fjord: ["Fjord", "Sound", "Arm", "Narrows"], .highland: ["Moor", "Loch", "Brae", "Glen"], .autumn: ["Copse", "Hollow", "Beeches", "Brook"], .volcanic: ["Crater", "Cinder", "Caldera", "Ash"], .blossom: ["Garden", "Orchard", "Terrace", "Shrine"]]

    /// Two or three finds for a road that nobody planned.
    static func somePlaces(_ b: Biome, seed: UInt64) -> [Place] {
        var r = SplitMix64(seed: seed ^ 0x51ACE); let fit: [Biome: [(Place.Kind, String)]] = [.alpine: [(.cross, "Summit cross"), (.chapel, "Mountain chapel"), (.lookout, "Lookout")], .coast: [(.lighthouse, "Lighthouse"), (.boat, "Sailing boat"), (.ruin, "Old watchtower")], .forest: [(.lookout, "Fire lookout"), (.chapel, "Forest chapel"), (.stones, "Standing stones")], .desert: [(.windpump, "Wind pump"), (.rockarch, "Stone arch"), (.balloon, "Balloon")], .farmland: [(.windmill, "Windmill"), (.barn, "Red barn"), (.balloon, "Balloon")], .winter: [(.chapel, "Snowbound chapel"), (.observatory, "Observatory"), (.cross, "Summit cross")], .fjord: [(.boat, "Fishing boat"), (.chapel, "Stave church"), (.lighthouse, "Small light")], .highland: [(.stones, "Standing stones"), (.ruin, "Ruined tower"), (.turbine, "Wind turbine")], .autumn: [(.barn, "Old barn"), (.windmill, "Windmill"), (.ruin, "Ruined tower")], .volcanic: [(.observatory, "Observatory"), (.cross, "Crater cross"), (.lighthouse, "Ash light")], .blossom: [(.torii, "Gate"), (.pagoda, "Pagoda"), (.boat, "Lake boat")]]
        return fit[b]!.enumerated().prefix(2 + Int(r.next() % 2)).map { i, k in Place("\(b.rawValue)-\(seed)-\(i)", k.1, k.0, at: (Double(i) + r.range(0.3, 0.8)) / 3, away: k.0 == .torii || k.0 == .rockarch ? 0 : r.range(20, 45) * (r.next() % 2 == 0 ? 1 : -1), "Found on a road nobody had ridden before.") }
    }

    /// The same road for everyone who rides on the same day.
    public static func daily(_ date: Date = .now, calendar: Calendar = .current) -> Route {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let key = UInt64(max((c.year ?? 2026) * 10_000 + (c.month ?? 1) * 100 + (c.day ?? 1), 0))
        return generated(seed: key, id: "daily-\(key)", blurb: "Today's road. It's different tomorrow.")
    }

    public static func generated(seed: UInt64, id: String? = nil, biome: Biome? = nil, km: Double? = nil, blurb: String = "A road nobody has ridden before.") -> Route {
        var rng = SplitMix64(seed: seed &* 7919)
        for _ in 0..<3 { _ = rng.next() }
        let b = biome ?? Biome.allCases[Int(rng.next() % UInt64(Biome.allCases.count))]
        let dist = km ?? rng.range(8, 22)
        let hilly: Double = [.alpine: 1.0, .winter: 0.8, .forest: 0.6, .coast: 0.45, .farmland: 0.25, .desert: 0.3, .fjord: 0.5, .highland: 0.75, .autumn: 0.6, .volcanic: 0.8, .blossom: 0.45][b]!
        let base: Double = [.alpine: 900, .winter: 1300, .forest: 220, .coast: 24, .farmland: 90, .desert: 640, .fjord: 12, .highland: 160, .autumn: 260, .volcanic: 210, .blossom: 120][b]!
        // Limit the climb so that the average grade of the main hill stays rideable.
        let big = min(dist * 1000 * 0.22 * 0.075, 420) * hilly * rng.range(0.55, 1)
        let peak = rng.range(0.35, 0.65), w1 = rng.range(0, 6), k1 = Double(Int(rng.range(3, 6))), k2 = Double(Int(rng.range(7, 12)))
        let roll = dist * 1000 / 900 * hilly
        let h: (Double) -> Double = { u in
            let d = abs(u - peak) / 0.27
            let hill = d < 1 ? 0.5 + 0.5 * cos(d * .pi) : 0
            return base + big * hill + roll * 0.55 * sin(u * 2 * .pi * k1 + w1) + roll * 0.25 * sin(u * 2 * .pi * k2) + (b == .coast || b == .fjord ? roll : 0)
        }
        let name = "\(first[Int(rng.next() % UInt64(first.count))]) \(second[b]![Int(rng.next() % 4)])"
        return Route(id: id ?? "gen-\(seed)", name: name, blurb: blurb, biome: b, seed: seed, isLoop: true,
                     path: loop(km: dist, seed: seed ^ 0xA5A5, wiggle: rng.range(0.13, 0.25), stretch: rng.range(1, 1.6), height: h), places: somePlaces(b, seed: seed))
    }

    public static func find(_ id: String) -> Route? {
        if let r = all.first(where: { $0.id == id }) ?? real.first(where: { $0.id == id }) { return r }
        if id.hasPrefix("daily-"), let k = UInt64(id.dropFirst(6)) { return generated(seed: k, id: id, blurb: "Today's road. It's different tomorrow.") }
        if id.hasPrefix("gen-"), let k = UInt64(id.dropFirst(4)) { return generated(seed: k) }
        return nil
    }
}

/// Turns recorded or planned real-world tracks into roads.
public enum RouteImport {
    public enum ImportError: LocalizedError {
        case noTrack, tooLong
        public var errorDescription: String? { switch self { case .noTrack: "That file has no track with enough points to ride."; case .tooLong: "That track is too long. A road can be up to 300 km, inside a square of 120 km." } }
    }

    public static func gpx(_ data: Data, name: String, biome: Biome) throws -> Route {
        let p = GPXParser(); let x = XMLParser(data: data); x.delegate = p; x.parse()
        return try route(points: p.points, name: p.name.isEmpty ? name : p.name, biome: biome)
    }
    public static func fit(_ data: Data, name: String, biome: Biome) throws -> Route {
        let a = try FIT.decode(data)
        let pts = zip(a.geo, a.samples).compactMap { g, s in g.map { ($0, Optional(s.elevation)) } }
        return try route(points: pts, name: name, biome: biome)
    }

    public static func route(points raw: [(GeoPoint, Double?)], name: String, biome: Biome) throws -> Route {
        let raw = raw.filter { $0.0.lat.isFinite && $0.0.lon.isFinite && abs($0.0.lat) <= 85 && abs($0.0.lon) <= 180 }.map { ($0.0, $0.1.flatMap { $0.isFinite && $0 > -600 && $0 < 9500 ? $0 : nil }) }
        guard let o = raw.first?.0 else { throw ImportError.noTrack }
        let k = GeoPoint.metresPerDegreeLon(o.lat), kLat = GeoPoint.metresPerDegreeLat(o.lat)
        var pts: [SIMD3<Double>] = [], geo: [GeoPoint] = [], lastEle = raw.compactMap(\.1).first ?? 50
        for (g, e) in raw {
            if let e { lastEle = e }
            let p = SIMD3((g.lon - o.lon) * k, lastEle, -(g.lat - o.lat) * kLat)
            if let l = pts.last, simd_length(SIMD2(p.x - l.x, p.z - l.z)) < 6 { continue }
            pts.append(p); geo.append(g)
        }
        guard pts.count > 20 else { throw ImportError.noTrack }
        guard let a = pts.map(\.x).min(), let b = pts.map(\.x).max(), let c = pts.map(\.z).min(), let d = pts.map(\.z).max(), max(b - a, d - c) < 120_000, zip(pts, pts.dropFirst()).reduce(0, { $0 + simd_distance($1.0, $1.1) }) < 300_000 else { throw ImportError.tooLong }
        // GPS elevation is noisy; without this every bump becomes a 15 % ramp.
        let y = Route.smooth(pts.map(\.y), radius: 6, loop: false)
        let xs = Route.smooth(pts.map(\.x), radius: 1, loop: false), zs = Route.smooth(pts.map(\.z), radius: 1, loop: false)
        for i in pts.indices { pts[i] = SIMD3(xs[i], y[i], zs[i]) }
        let closes = simd_length(SIMD2(pts.last!.x - pts[0].x, pts.last!.z - pts[0].z)) < 120
        var h: UInt64 = 1469598103934665603
        for b in name.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Route(id: "import-\(h)", name: name, blurb: "Imported from a file.", biome: biome, seed: h, isLoop: closes, path: pts, geo: geo)
    }

    private final class GPXParser: NSObject, XMLParserDelegate {
        var points: [(GeoPoint, Double?)] = [], name = "", text = ""
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            text = ""
            if e == "trkpt" || e == "rtept", let la = a["lat"].flatMap(Double.init), let lo = a["lon"].flatMap(Double.init) { points.append((GeoPoint(lat: la, lon: lo), nil)) }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { text += s }
        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if e == "ele", !points.isEmpty { points[points.count - 1].1 = Double(t) }
            if e == "name", name.isEmpty { name = t }
        }
    }
}
