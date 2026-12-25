import RenderKit
import RideCore
import SwiftUI
import WorldKit
import simd

/// The land you rode through as a scale model: the real ground and water level, your power painted on the road, and a pin for each place you passed.
enum Relief {
    private struct Grid { let n: Int; var v: [Float]; subscript(_ i: Int, _ j: Int) -> Float { v[min(max(j, 0), n - 1) * n + min(max(i, 0), n - 1)] }
        func at(_ x: Float, _ y: Float) -> Float { let i = Int(x.rounded(.down)), j = Int(y.rounded(.down)), a = x - Float(i), b = y - Float(j); return (self[i, j] * (1 - a) + self[i + 1, j] * a) * (1 - b) + (self[i, j + 1] * (1 - a) + self[i + 1, j + 1] * a) * b } }
    private static func hash(_ x: Int, _ y: Int, _ s: Int) -> Float { var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ s &* 1274126177); h = (h ^ (h >> 13)) &* 1274126177; return Float((h ^ (h >> 16)) & 0xFFFF) / 65535 }
    private static func noise(_ x: Float, _ y: Float, _ s: Int) -> Float { let i = Int(x.rounded(.down)), j = Int(y.rounded(.down)); var a = x - Float(i), b = y - Float(j); a = a * a * (3 - 2 * a); b = b * b * (3 - 2 * b); return (hash(i, j, s) * (1 - a) + hash(i + 1, j, s) * a) * (1 - b) + (hash(i, j + 1, s) * (1 - a) + hash(i + 1, j + 1, s) * a) * b }
    private static func step(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
    private typealias C = SIMD3<Float>
    private struct Paint { var low: C, high: C, rock: C, trees: [C], fields = false
        static func of(_ b: Biome) -> Paint { let stone: C = [0.42, 0.40, 0.37], green: [C] = [[0.05, 0.14, 0.05], [0.08, 0.19, 0.06], [0.12, 0.25, 0.07]]
            switch b {
            case .desert: return .init(low: [0.56, 0.30, 0.16], high: [0.66, 0.40, 0.24], rock: [0.50, 0.22, 0.11], trees: [[0.16, 0.22, 0.09]])
            case .winter: return .init(low: [0.80, 0.85, 0.92], high: [0.93, 0.95, 0.98], rock: [0.36, 0.37, 0.40], trees: [[0.42, 0.52, 0.56], [0.62, 0.70, 0.74], [0.28, 0.38, 0.38]])
            case .autumn: return .init(low: [0.36, 0.33, 0.12], high: [0.46, 0.38, 0.18], rock: stone, trees: [[0.62, 0.20, 0.04], [0.72, 0.36, 0.05], [0.50, 0.10, 0.04], [0.12, 0.20, 0.06]])
            case .blossom: return .init(low: [0.24, 0.36, 0.12], high: [0.40, 0.46, 0.22], rock: stone, trees: [[0.78, 0.44, 0.52], [0.86, 0.58, 0.64], [0.16, 0.28, 0.09]])
            case .highland: return .init(low: [0.30, 0.32, 0.12], high: [0.40, 0.22, 0.30], rock: [0.36, 0.34, 0.31], trees: green)
            case .volcanic: return .init(low: [0.10, 0.10, 0.11], high: [0.17, 0.15, 0.15], rock: [0.08, 0.07, 0.07], trees: [[0.24, 0.32, 0.05]])
            case .farmland: return .init(low: [0.30, 0.40, 0.11], high: [0.42, 0.46, 0.18], rock: stone, trees: green, fields: true)
            default: return .init(low: [0.21, 0.34, 0.10], high: [0.40, 0.43, 0.22], rock: stone, trees: green) } } }

    static func make(_ route: Route, _ samples: [RideSample], ftp: Double, offset: Double = 0, places: Set<String> = [], width: Int = 2160) -> CGImage? {
        guard let dev = MTLCreateSystemDefaultDevice(), let r = try? Renderer(device: dev, quality: .light), (try? r.load(route)) != nil else { return nil }
        let line = route.positions.map { r.local($0) }; guard let x0 = line.map(\.x).min(), let x1 = line.map(\.x).max(), let z0 = line.map(\.z).min(), let z1 = line.map(\.z).max() else { return nil }
        let span = max(x1 - x0, z1 - z0) * 1.16 + 260, cx = (x0 + x1) / 2, cz = (z0 + z1) / 2, look = BiomeLook.of(route.biome, route: route), paint = Paint.of(route.biome), seed = Int(route.seed % 997), sea = Float(r.waterLevel)
        // The ground, then a finer map of it with trees standing on it.
        let n = 440, m = 1500, step0 = span / Double(n - 1); var ground = Grid(n: n, v: .init(repeating: 0, count: n * n)); for j in 0..<n { for i in 0..<n { ground.v[j * n + i] = Float(r.groundHeight(x: cx - span / 2 + Double(i) * step0, z: cz - span / 2 + Double(j) * step0)) } }
        let bed = ground, lo = max(ground.v.min() ?? 0, sea - 30), hi = ground.v.max() ?? 0, up = Float(min(1.7, max(1, span * 0.20 / Double(max(hi - lo, 1))))), cell = Float(span) / Float(m - 1), k = Float(n - 1) / Float(m - 1), unit = Float(span) / 1500
        var near = Grid(n: n, v: .init(repeating: 1e9, count: n * n)); for p in line { let i = Int((p.x - cx + span / 2) / step0), j = Int((p.z - cz + span / 2) / step0); for b in -3...3 { for a in -3...3 where (0..<n).contains(i + a) && (0..<n).contains(j + b) { let q = (j + b) * n + i + a; near.v[q] = min(near.v[q], Float(hypot(cx - span / 2 + Double(i + a) * step0 - p.x, cz - span / 2 + Double(j + b) * step0 - p.z))) } } }
        nonisolated(unsafe) let tall = UnsafeMutablePointer<Float>.allocate(capacity: m * m), color = UnsafeMutablePointer<C>.allocate(capacity: m * m); defer { tall.deallocate(); color.deallocate() }
        let g = ground, nr = near
        DispatchQueue.concurrentPerform(iterations: m) { j in for i in 0..<m {
            let x = Float(i) * k, y = Float(j) * k, h = g.at(x, y), e: Float = 0.8, dx = (g.at(x + e, y) - g.at(x - e, y)) / (2 * e * Float(step0)), dz = (g.at(x, y + e) - g.at(x, y - e)) / (2 * e * Float(step0)), slope = (dx * dx + dz * dz).squareRoot(), wx = Float(i) * cell, wz = Float(j) * cell, q = j * m + i
            if h < sea { let d = sea - h, t = Self.step(0, 14, d); tall[q] = sea; color[q] = C(0.16, 0.42, 0.44) * (1 - t) + C(0.03, 0.13, 0.21) * t; if d < 1.3 { color[q] = C(0.55, 0.62, 0.58) }; continue }
            let patch = Self.noise(wx / 170, wz / 170, seed) * 0.65 + Self.noise(wx / 55, wz / 55, seed + 3) * 0.35, f = Self.step(lo, hi, h); var c = paint.low + (paint.high - paint.low) * min(max(f * 0.7 + (patch - 0.5) * 1.1, 0), 1)
            if paint.fields { let u = 19000 + wx * 0.94 + wz * 0.34 + 40 * Self.noise(wx / 400, wz / 400, seed), w = 13000 + wz * 0.94 - wx * 0.34, a = Int(u / 190), b = Int((w + Float(a % 2) * 70) / 130), t = Self.hash(a, b, seed); let set: [C] = [[0.30, 0.42, 0.10], [0.52, 0.44, 0.13], [0.38, 0.46, 0.14], [0.30, 0.21, 0.11], [0.60, 0.50, 0.10]]; c = set[min(Int(t * 5), 4)]; if u.truncatingRemainder(dividingBy: 190) < 8 || (w + Float(a % 2) * 70).truncatingRemainder(dividingBy: 130) < 8 { c = [0.10, 0.17, 0.05] } }
            if route.biome == .volcanic, patch > 0.56 { c = C(0.34, 0.40, 0.07) }
            c += (paint.rock * (0.85 + 0.35 * patch) - c) * Self.step(0.55, 0.95, slope); if route.biome == .desert { c *= 0.9 + 0.22 * Float(Int(h / 13) % 2) * Self.step(0.4, 0.9, slope) }
            let snow = Self.step(look.snowline - 60, look.snowline + 60, h + (patch - 0.5) * 160) * (1 - Self.step(0.9, 1.4, slope)); c += (C(0.92, 0.94, 0.97) - c) * snow; if h - sea < 3 { c += (C(0.62, 0.55, 0.40) - c) * 0.7 }
            // Trees: little cones, larger than life like on a model railway.
            var top = h; let grove = Self.noise(wx / 260, wz / 260, seed + 9) * 0.7 + Self.noise(wx / 80, wz / 80, seed + 11) * 0.3, dens = look.forest * 0.95 + 0.02
            if nr.at(x, y) > 7 * unit + 9, h > sea + 4, h < look.treeline + 40 * (patch - 0.5) { let s = 7.6 * unit, a = Int((wx / s).rounded(.down)), b = Int((wz / s).rounded(.down)); for bb in b - 1...b + 1 { for aa in a - 1...a + 1 { let u = Self.hash(aa, bb, seed + 21); guard u < (1 - Self.step(dens - 0.12, dens + 0.10, grove)) * 0.92 + 0.012, slope < 1.0 else { continue }; let px = (Float(aa) + 0.2 + 0.6 * Self.hash(aa, bb, 5)) * s, pz = (Float(bb) + 0.2 + 0.6 * Self.hash(aa, bb, 6)) * s, size = 0.65 + 0.55 * Self.hash(aa, bb, 7), d = hypot(wx - px, wz - pz) / (s * 0.62 * size); if d < 1 { let t = h + (1 - d * d) * s * 1.25 * size / up; if t > top { top = t; let v = Self.hash(aa, bb, 8); c = paint.trees[min(Int(v * Float(paint.trees.count)), paint.trees.count - 1)] * (0.55 + 0.75 * (1 - d)) } } } } }
            tall[q] = top; color[q] = c } }
        // Sun over your left shoulder, with shadows that really fall, and dimmer hollows.
        var soft = ground; for _ in 0..<2 { let s = soft; for j in 0..<n { for i in 0..<n { var t: Float = 0; for d in [-9, -5, -2, 2, 5, 9] { t += s[i + d, j] + s[i, j + d] }; soft.v[j * n + i] = t / 12 } } }; let hollow = soft
        nonisolated(unsafe) let light = UnsafeMutablePointer<C>.allocate(capacity: m * m); defer { light.deallocate() }; let sun = simd_normalize(C(-0.80, 0.55, 0.28)), way = SIMD2(sun.x, sun.z) / hypot(sun.x, sun.z), climb = sun.y / hypot(sun.x, sun.z) * cell
        DispatchQueue.concurrentPerform(iterations: m) { j in for i in 0..<m {
            func T(_ a: Int, _ b: Int) -> Float { tall[min(max(b, 0), m - 1) * m + min(max(a, 0), m - 1)] * up }; let q = j * m + i, h = T(i, j), nrm = simd_normalize(C(T(i - 1, j) - T(i + 1, j), 2 * cell, T(i, j - 1) - T(i, j + 1))); var lit: Float = 1, t: Float = 2
            while t < 260 { let a = Int(Float(i) + way.x * t), b = Int(Float(j) + way.y * t); if a < 0 || b < 0 || a >= m || b >= m { break }; let over = T(a, b) - h - climb * t; if over > 0 { lit = min(lit, max(0, 1 - over / (cell * (0.6 + t * 0.10)))); if lit == 0 { break } }; t += 1 + t * 0.045 }
            let ao = min(max(1 - (hollow.at(Float(i) * k, Float(j) * k) - g.at(Float(i) * k, Float(j) * k)) * up / Float(span) * 26, 0.62), 1.1); light[q] = color[q] * (C(1.75, 1.58, 1.34) * max(simd_dot(nrm, sun), 0) * lit + C(0.40, 0.48, 0.60) * (0.55 + 0.45 * nrm.y) * ao) } }
        // Draw each column of the picture from the front edge to the back.
        let W = width, S = Float(span) * 0.70711, kk = Float(W) * 0.485 / S, tilt: Float = 0.56, rise: Float = 0.83, base = lo - Float(span) * 0.055 / up; func py(_ h: Float, _ v: Float) -> Float { v * kk * tilt - (h - base) * up * kk * rise }
        var top: Float = 0; for j in stride(from: 0, to: m, by: 6) { for i in stride(from: 0, to: m, by: 6) { top = min(top, py(tall[j * m + i], (Float(i + j) * cell - Float(span)) * 0.70711)) } }; let head = -top + 90, H = min(max(Int(head + S * kk * tilt) + 40, 41), 9000)
        nonisolated(unsafe) let px = UnsafeMutablePointer<UInt8>.allocate(capacity: W * H * 4); px.initialize(repeating: 0, count: W * H * 4); let half = Float(span) / 2
        DispatchQueue.concurrentPerform(iterations: W) { a in let u = (Float(a) + 0.5 - Float(W) / 2) / kk, reach = S - abs(u); guard reach > 0 else { return }
            func put(_ y: Int, _ c: C) { guard y >= 0, y < H else { return }; let o = (y * W + a) * 4; func b(_ v: Float) -> UInt8 { UInt8(min(max(v / (1 + v * 0.18), 0), 1).squareRoot() * 255) }; px[o] = b(c.x); px[o + 1] = b(c.y); px[o + 2] = b(c.z); px[o + 3] = 255 }
            func cellAt(_ v: Float) -> Int { let x = (u + v) * 0.70711 + half, z = (v - u) * 0.70711 + half; return min(max(Int(z / cell), 0), m - 1) * m + min(max(Int(x / cell), 0), m - 1) }
            var edge = Int((head + py(base, reach)).rounded()); let front = cellAt(reach - cell), face = tall[front], deep = bed.at(Float(front % m) * k, Float(front / m) * k), shade: Float = u > 0 ? 0.62 : 1.0, bottom = edge; var y = edge // The cut side: water if there is any, then soil, then stone.
            let lip = Int(head + py(face, reach)); while y >= lip { let h = base + Float(bottom - y) / (up * kk * rise), d = deep - h, band = Self.noise(Float(a) / 240, d / 7, 77); let c: C = h > deep ? C(0.06, 0.24, 0.32) * (1 + 0.8 * Self.step(face - 10, face, h)) : d < 5 ? C(0.16, 0.10, 0.06) : C(0.30, 0.26, 0.21) * (0.72 + 0.5 * band); put(y, c * shade); y -= 1 }; edge = min(edge, lip)
            var v = reach - cell; while v > -reach { let q = cellAt(v), s = Int(head + py(tall[q], v)); if s < edge { for y in s..<edge { put(y, light[q]) }; edge = s }; v -= cell * 0.55 } }
        guard let c = CGContext(data: px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { px.deallocate(); return nil }; defer { px.deallocate() }
        func at(_ p: SIMD3<Double>, _ lift: Double = 0) -> CGPoint { let x = Float(p.x - cx), z = Float(p.z - cz); return .init(x: CGFloat(Float(W) / 2 + (x - z) * 0.70711 * kk), y: CGFloat(Float(H) - head - py(Float(p.y), (x + z) * 0.70711)) + lift) }
        let every = max(samples.count / 1600, 1), ridden = stride(from: 0, to: samples.count, by: every).map { i -> (CGPoint, Double) in let w = samples[max(0, i - 15)...min(samples.count - 1, i + 15)]; return (at(r.local(route.position(along: route.locate(samples[i].distance + offset).along)), 3), w.reduce(0) { $0 + $1.power } / Double(w.count)) }
        c.setLineCap(.round); c.setLineJoin(.round); let full = CGMutablePath(); full.addLines(between: stride(from: 0, to: line.count, by: 3).map { at(line[$0], 3) }); if route.isLoop { full.closeSubpath() }
        c.addPath(full); c.setLineWidth(9); c.setStrokeColor(CGColor(red: 0.07, green: 0.08, blue: 0.09, alpha: 0.75)); c.strokePath(); c.addPath(full); c.setLineWidth(4.5); c.setStrokeColor(CGColor(red: 0.95, green: 0.93, blue: 0.88, alpha: 0.85)); c.strokePath()
        if ridden.count > 1 { let p = CGMutablePath(); p.addLines(between: ridden.map(\.0)); c.addPath(p); c.setLineWidth(20); c.setStrokeColor(CGColor(red: 0.05, green: 0.07, blue: 0.08, alpha: 1)); c.strokePath(); c.setLineWidth(11); for i in 1..<ridden.count { c.setStrokeColor(Ink.zone(.zone(watts: ridden[i].1, ftp: ftp)).resolve(in: .init()).cgColor); c.move(to: ridden[i - 1].0); c.addLine(to: ridden[i].0); c.strokePath() } }
        for p in route.places where places.contains(p.id) { let q = at(r.local(route.position(along: p.at * route.length)), 3), t = CGPoint(x: q.x, y: q.y + 78); c.setStrokeColor(CGColor(red: 0.95, green: 0.93, blue: 0.88, alpha: 1)); c.setLineWidth(5); c.move(to: q); c.addLine(to: t); c.strokePath(); c.setFillColor(CGColor(red: 0.06, green: 0.08, blue: 0.09, alpha: 1)); c.fillEllipse(in: CGRect(x: t.x - 21, y: t.y - 21, width: 42, height: 42)); c.setFillColor(Ink.sign.resolve(in: .init()).cgColor); c.fillEllipse(in: CGRect(x: t.x - 15, y: t.y - 15, width: 30, height: 30)) }
        return c.makeImage()
    }
}
