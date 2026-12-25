import Foundation
import Metal
import RideCore
import WorldKit
import simd

/// A file of measured things: a header that says where each part is, then the parts, each packed on its own. Written by tools/central-park/world.py and tools/9w/world.py.
struct WorldFile {
    struct Chunk: Decodable { var at, size, full: Int }
    struct Header: Decodable { var chunks: [String: Chunk]; var box, groundSize: [Int]; var farSize, farHalf, roofSize, roofCell, canopyCell, roadPoints: Int; var canopySize, walkLengths, crossings: [Int]; var thingKinds: [String]
        /// For a stretch of a long road: where its own middle lies, how its heights are packed, and which metre of the road it starts at.
        var origin: [Int]?, heightStep, heightBase: Float?, highway: Bool?, roadStart: Double?
        /// True when heights are stored as steps and trees by columns, and the height of the river.
        var packed: Bool?, waterLevel: Float? }
    let head: Header; private let data: Data, start: Int; private let name: String
    init(_ name: String) throws {
        let u = AssetFolder.url.appendingPathComponent("worlds/\(name).world"); guard let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { throw RenderError.missing(u.lastPathComponent) }
        guard d.count > 8, d.prefix(4) == Data("SBW1".utf8) else { throw RenderError.broken(name) }; let n = Int(d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }); guard n > 0, 8 + n < d.count else { throw RenderError.broken(name) }
        head = try JSONDecoder().decode(Header.self, from: d[8..<8 + n]); data = d; start = 8 + n; self.name = name
    }
    func bytes(_ k: String) throws -> Data { guard let c = head.chunks[k], c.at >= 0, c.size >= 0, start + c.at + c.size <= data.count, let o = try? (data[(start + c.at)..<(start + c.at + c.size)] as NSData).decompressed(using: .zlib) as Data, o.count == c.full else { throw RenderError.broken("\(name), \(k)") }; return o }
    func array<T>(_ k: String, _: T.Type, count: Int? = nil) throws -> [T] { let d = try bytes(k), n = d.count / MemoryLayout<T>.stride; guard count == nil || n == count else { throw RenderError.broken("\(name), \(k)") }; return [T](unsafeUninitializedCapacity: n) { b, c in _ = d.copyBytes(to: UnsafeMutableRawBufferPointer(b)); c = n } }
    /// A map of heights. In newer files it is stored as the change of the change from point to point, low bytes before high ones, which takes a third of the room.
    func heights(_ k: String, _ w: Int, _ h: Int) throws -> [UInt16] {
        guard head.packed == true else { return try array(k, UInt16.self, count: w * h) }; let d = try bytes(k), n = w * h; guard w > 0, d.count == n * 2 else { throw RenderError.broken("\(name), \(k)") }
        return d.withUnsafeBytes { (b: UnsafeRawBufferPointer) in [UInt16](unsafeUninitializedCapacity: n) { o, c in var last = [UInt16](repeating: 0, count: w); for j in 0..<h { var v: UInt16 = 0; for i in 0..<w { let q = j * w + i, z = UInt16(b[q]) | UInt16(b[n + q]) << 8, e = (z >> 1) ^ (0 &- (z & 1)); if i == 0 { v = e &+ (j > 0 ? o[q - w] : 0) } else { last[i] = e &+ last[i]; v = v &+ last[i] }; o[q] = v } }; c = n } }
    }
    /// Rows of a table that is stored column by column.
    func rows(_ k: String, _ width: Int) throws -> Data { let d = try bytes(k); guard head.packed == true else { return d }; let n = d.count / width; var o = Data(count: n * width); d.withUnsafeBytes { (s: UnsafeRawBufferPointer) in o.withUnsafeMutableBytes { (t: UnsafeMutableRawBufferPointer) in for c in 0..<width { for i in 0..<n { t[i * width + c] = s[c * n + i] } } } }; return o }
}

/// Something small that stands in the park. Positions are from the field's centre.
struct Thing { var kind: Int, position: SIMD3<Float>, yaw: Float, mirror: Bool }

/// Central Park, or a stretch of a longer road, ready to draw: its ground, drive, trees, town, water and furniture.
final class ParkWorld {
    let season: Season, center: SIMD3<Float>, size: Float, box: SIMD4<Float>
    /// Whose leaves are shown, and whether snow lies: by mid May the woods in the south are as full as in summer, and it hardly ever snows.
    let leaves: Season, snow: Bool
    /// The morning of a race: what was put up for it, and who came to watch.
    struct Fan { var position: SIMD3<Float>, yaw: Float, clip, who: Int, taste, size: Float }
    private(set) var fans: [Fan] = []; let race: Bool, waterLevel: Float
    /// For each point of the road eight lines of paint, their kinds, and what the surface is like. Maps of the ground's own colours, the woods round about, and the mountains beyond.
    let paint: MTLBuffer?, tint, wide, rim: MTLTexture?
    /// An open road with cars, and the metre of the whole road at which this stretch begins.
    let highway: Bool, roadStart: Double
    /// What stands here, sorted by kind.
    private(set) lazy var sorted: [[Thing]] = { var o = [[Thing]](repeating: [], count: thingKinds.count); for t in things { o[t.kind].append(t) }; return o }()
    /// One stretch of a long road as a road of its own.
    static func stretch(_ ride: Route, _ k: Int) throws -> Route {
        let id = "\(ride.id)-\(k)", w = try WorldFile(id), p = try w.array("line", Int32.self); guard let o = w.head.origin, o.count == 2, p.count >= 12 else { throw RenderError.broken(id) }
        return Route(id: id, name: ride.name, blurb: "", biome: ride.biome, seed: ride.seed, isLoop: false, path: stride(from: 0, to: p.count - 2, by: 3).map { [Double(p[$0]) / 100 + Double(o[0]), Double(p[$0 + 1]) / 100, Double(p[$0 + 2]) / 100 + Double(o[1])] })
    }
    /// Ground heights every two metres over the whole square, and the tops of roofs and trees every four.
    let ground: MTLTexture, tops: MTLTexture, lamps: MTLTexture, cover: MTLTexture, plots: MTLTexture
    let trees: MTLBuffer, treeCount: Int, blocks: MTLBuffer, blockIndices: MTLBuffer, blockCount: Int, water: MTLBuffer, waterIndices: MTLBuffer, waterCount: Int
    private(set) var things: [Thing], walks: [[SIMD3<Float>]]; let thingKinds: [String], widths: [SIMD4<Float>], crossings: [Double], circuit: [SIMD3<Float>]
    /// Stands everything on the ground as it is drawn, which is a little smoother than the survey. What is on a bridge stays up there.
    func settle(_ ground: ([SIMD2<Float>]) -> [Float], _ field: RoadField) {
        let y = ground(things.map { [$0.position.x, $0.position.z] }); for i in things.indices where abs(y[i] - things[i].position.y) < 1.2 && !(highway && onRoad(things[i].position, field)) { things[i].position.y = y[i] }
        let e = ground(fans.map { [$0.position.x, $0.position.z] }); for i in fans.indices where abs(e[i] - fans[i].position.y) < 1.2 && !onRoad(fans[i].position, field) { fans[i].position.y = e[i] }
        let w = ground(walks.flatMap { $0.map { [$0.x, $0.z] } }); var o = 0; for i in walks.indices { for k in walks[i].indices { if abs(w[o] - walks[i][k].y) < 1.2 { walks[i][k].y = w[o] }; o += 1 } }
        let t = trees.contents().assumingMemoryBound(to: Float.self), g = ground((0..<treeCount).map { [t[$0 * 4], t[$0 * 4 + 2]] }); for i in 0..<treeCount where abs(g[i] - 0.12 - t[i * 4 + 1]) < 1.5 { t[i * 4 + 1] = g[i] - 0.12 }
    }
    private func onRoad(_ p: SIMD3<Float>, _ f: RoadField) -> Bool { guard let q = f.nearest(p.x, p.z) else { return false }; return q.distance < widths[min(Int(q.along / 4 + 0.5), widths.count - 1)].x + 0.3 }
    private let map: [UInt16], n: Int
    static func pack(_ h: Float) -> UInt16 { UInt16(min(max((h + 50) / 800 * 65535, 0), 65535)) }

    init(route: Route, field: RoadField, season: Season, device d: MTLDevice) throws {
        let w = try WorldFile(route.id), h = w.head; self.season = season; leaves = route.leaves(season); snow = route.hasSnow(season); race = route.isRace(season); waterLevel = h.waterLevel ?? 0; let o0 = h.origin ?? [0, 0], step = h.heightStep ?? 800, low = h.heightBase ?? 5; guard o0.count == 2, step > 0 else { throw RenderError.broken(route.id) }; highway = h.highway ?? false; roadStart = h.roadStart ?? 0; center = [Float(field.center.x - Double(o0[0])), 0, Float(field.center.y - Double(o0[1]))]; size = field.size; let X0 = Float(h.box[0]), Z0 = Float(h.box[1]), X1 = Float(h.box[2]), Z1 = Float(h.box[3]); box = [X0 - center.x, Z0 - center.z, X1 - X0, Z1 - Z0]
        func buf<T>(_ a: [T]) throws -> MTLBuffer { try need(a.withUnsafeBytes { d.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }, "memory") }
        func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ bytes: UnsafeRawPointer, _ row: Int) throws -> MTLTexture { let q = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false); q.storageMode = .shared; let t = try need(d.makeTexture(descriptor: q), "texture"); t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: row); return t }
        let maps = highway ? route.id.replacingOccurrences(of: "-", with: "_") : ""; let cut = maps.lastIndex(of: "_") ?? maps.endIndex; cover = try TextureFile.load(highway ? maps[..<cut] + "_cover" + maps[cut...] : "park_cover", d); plots = try TextureFile.load(highway ? maps[..<cut] + "_land" + maps[cut...] : "park_land", d)
        // One map of the ground: laser survey inside the box, the wider town outside.
        let gw = h.groundSize[0], gh = h.groundSize[1], fine = try w.heights("ground", gw, gh), fs = h.farSize, far = try w.heights("far", fs, fs), half = Float(h.farHalf), S = field.size, c = center, m = Int(S / 2); n = m
        func at(_ a: UnsafeBufferPointer<UInt16>, _ w: Int, _ h: Int, _ x: Float, _ y: Float) -> Float { let x = min(max(x, 0), Float(w) - 1.001), y = min(max(y, 0), Float(h) - 1.001), i = Int(x), j = Int(y), u = x - Float(i), v = y - Float(j), k = j * w + i; return ((Float(a[k]) * (1 - u) + Float(a[k + 1]) * u) * (1 - v) + (Float(a[k + w]) * (1 - u) + Float(a[k + w + 1]) * u) * v) / step - low }
        var g = [UInt16](repeating: 0, count: m * m); fine.withUnsafeBufferPointer { fine in far.withUnsafeBufferPointer { far in g.withUnsafeMutableBufferPointer { g in nonisolated(unsafe) let (g, fine, far) = (g, fine, far); DispatchQueue.concurrentPerform(iterations: m) { j in let z = (Float(j) + 0.5) * 2 - S / 2 + c.z; for i in 0..<m {
            let x = (Float(i) + 0.5) * 2 - S / 2 + c.x, e = min(min(x - X0, X1 - x), min(z - Z0, Z1 - z)) - 3; var v: Float = 0; if e < 40 { v = at(far, fs, fs, (x + half) / 10 - 0.5, (z + half) / 10 - 0.5) }; if e > 0 { let f = at(fine, gw, gh, (x - X0) / 2 - 0.5, (z - Z0) / 2 - 0.5), k = min(e / 40, 1); v = v * (1 - k) + f * k }; g[j * m + i] = Self.pack(v) } } } } }
        map = g; ground = try tex(.r16Unorm, m, m, g, m * 2)
        func extra(_ k: String) throws -> MTLTexture? { w.head.chunks["paint"] == nil ? nil : try TextureFile.load(maps[..<cut] + "_\(k)" + maps[cut...], d) }; tint = try extra("tint"); wide = try extra("wide")
        rim = w.head.chunks["rim"] == nil ? nil : try tex(.r16Unorm, 512, 512, try w.heights("rim", 512, 512).map { Self.pack(Float($0) / step - low) }, 1024)
        let woods = w.head.chunks["farWood"] == nil ? nil : try w.array("farWood", UInt8.self, count: 256 * 256), wet = h.waterLevel ?? 1.1
        // Tops of roofs and leaves, as real heights.
        let rs = h.roofSize, roof = try w.array("roofs", UInt16.self, count: rs * rs), cw = h.canopySize[0], ch = h.canopySize[1], can = try w.array("canopy", UInt8.self, count: cw * ch), t = Int(S / 4), rh = Float(rs * h.roofCell) / 2; var tp = [UInt16](repeating: 0, count: t * t * 2)
        for j in 0..<t { for i in 0..<t { let lx = (Float(i) + 0.5) * 4 - S / 2, lz = (Float(j) + 0.5) * 4 - S / 2, x = lx + c.x, z = lz + c.z, a = Int((x + rh) / Float(h.roofCell)), b = Int((z + rh) / Float(h.roofCell)); let y = Float(g[min(j * 2, m - 1) * m + min(i * 2, m - 1)]) / 65535 * 800 - 50; if a >= 0, b >= 0, a < rs, b < rs, x > -rh, z > -rh, roof[b * rs + a] > 0 { tp[(j * t + i) * 2] = Self.pack(Float(roof[b * rs + a]) / 100) }; let p = Int((x - X0) / 4), q = Int((z - Z0) / 4); if x > X0, z > Z0, p < cw, q < ch, can[q * cw + p] > 7 { tp[(j * t + i) * 2 + 1] = Self.pack(y + Float(can[q * cw + p]) / 7) } } }
        tops = try tex(.rg16Unorm, t, t, tp, t * 4)
        // Trees stand where they were measured.
        var tr = try w.rows("trees", 16); let count = tr.count / 16; tr.withUnsafeMutableBytes { b in for k in 0..<count { b.storeBytes(of: b.loadUnaligned(fromByteOffset: k * 16, as: Float.self) - c.x, toByteOffset: k * 16, as: Float.self); b.storeBytes(of: b.loadUnaligned(fromByteOffset: k * 16 + 8, as: Float.self) - c.z, toByteOffset: k * 16 + 8, as: Float.self) } }; if highway { // Beyond the survey's edge: woods over the hills, thinner where people live, none in the river.
            let gap: Float = 17, k = Int(S / gap); var more = [[SIMD4<Float>]](repeating: [], count: k); let bx = box; more.withUnsafeMutableBufferPointer { more in g.withUnsafeBufferPointer { g in nonisolated(unsafe) let (more, g) = (more, g); DispatchQueue.concurrentPerform(iterations: k) { j in
                var r = Seeded(seed: UInt64(j) &* 7919 &+ 9), row: [SIMD4<Float>] = []; for i in 0..<k { let x = (Float(i) + Float.random(in: 0..<1, using: &r)) * gap - S / 2, z = (Float(j) + Float.random(in: 0..<1, using: &r)) * gap - S / 2, keep = Float.random(in: 0..<1, using: &r), tall = Float.random(in: 0.42...0.86, using: &r), bits = UInt32.random(in: 0...UInt32.max, using: &r)
                    if x > bx.x - 4, z > bx.y - 4, x < bx.x + bx.z + 4, z < bx.y + bx.w + 4 { continue }; let y = Float(g[min(Int((z + S / 2) / 2), m - 1) * m + min(Int((x + S / 2) / 2), m - 1)]) / 65535 * 800 - 50; let share: Float = woods.map { a in Float(a[min(max(Int((z + c.z) / 48) + 128, 0), 255) * 256 + min(max(Int((x + c.x) / 48) + 128, 0), 255)]) / 255 } ?? 0.62 + 0.36 * sin((x + c.x) / 310) * cos((z + c.z) / 270); guard y > wet + 0.5, keep < (woods == nil ? share : y > 350 ? max(share * 1.25, 0.85) : share * 1.25) else { continue }
                    let sp: UInt32 = bits % 23 == 0 ? 4 : bits % 5 == 0 ? 0 : 1, d = sp | (bits >> 8 & 255) << 3 | UInt32((tall - 0.10) / 1.18 * 255) << 11 | (bits >> 16 & 255) << 19; row.append([x, y - 0.3, z, Float(bitPattern: d)]) }; more[j] = row } } }; for r in more { r.withUnsafeBytes { tr.append(contentsOf: $0) } } }
        treeCount = tr.count / 16; trees = try need(tr.withUnsafeBytes { d.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }, "memory")
        let bv = try w.bytes("blocks"), bi = try w.array("blockIndex", UInt32.self), wv = try w.array("water", Float.self), wi = try w.array("waterIndex", UInt32.self); guard bi.max().map({ Int($0) < bv.count / 32 }) ?? false, wi.max().map({ Int($0) < wv.count / 3 }) ?? false else { throw RenderError.broken(route.id) }
        blocks = try need(bv.withUnsafeBytes { d.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }, "memory"); blockIndices = try buf(bi); blockCount = bi.count; water = try buf(wv); waterIndices = try buf(wi); waterCount = wi.count
        let th = try w.array("things", Float.self) + (race ? w.array("race", Float.self) : []); thingKinds = h.thingKinds; things = stride(from: 0, to: th.count - 5, by: 6).compactMap { k in Int(th[k]) < h.thingKinds.count ? Thing(kind: Int(th[k]), position: SIMD3(th[k + 1], th[k + 2], th[k + 3]) - c, yaw: th[k + 4], mirror: th[k + 5] < 0) : nil }
        // Half widths and side openings, one set for every point of the field, laid out along the route's own metres.
        if race { let f = try w.array("fans", Float.self); fans = stride(from: 0, to: f.count - 7, by: 8).map { k in Fan(position: SIMD3(f[k], f[k + 1], f[k + 2]) - c, yaw: f[k + 3], clip: Int(f[k + 4]), who: Int(f[k + 5]), taste: f[k + 6], size: f[k + 7]) } }
        let kb = try w.array("kerb", Float.self, count: h.roadPoints * 4), per = (route.isLoop ? Double(h.roadPoints) : Double(h.roadPoints - 1)) / route.length; widths = field.points.map { p in let k = Int((Double(p.w) * per).rounded()) % h.roadPoints; return [kb[k * 4], kb[k * 4 + 1], kb[k * 4 + 2], kb[k * 4 + 3]] }; crossings = h.crossings.map { Double($0) / per }
        if h.crossings.contains(where: { $0 < 0 }) { throw RenderError.broken(route.id) }
        if w.head.chunks["paint"] != nil { let p = try w.array("paint", Float.self, count: h.roadPoints * 20); var q: [Float] = []; q.reserveCapacity(field.points.count * 20 + 20); for a in field.points { let k = min(Int((Double(a.w) * per).rounded()), h.roadPoints - 1); q += p[k * 20..<(k + 1) * 20] }; q += q.suffix(20); paint = try buf(q) } else { paint = nil }
        let ci = try w.array("circuit", Float.self), wk = try w.array("walks", Float.self); circuit = stride(from: 0, to: ci.count - 2, by: 3).map { SIMD3(ci[$0], ci[$0 + 1], ci[$0 + 2]) - c }; var o = 0, ws: [[SIMD3<Float>]] = []; for l in h.walkLengths { guard o + l * 3 <= wk.count else { throw RenderError.broken(route.id) }; ws.append((0..<l).map { SIMD3(wk[o + $0 * 3], wk[o + $0 * 3 + 1], wk[o + $0 * 3 + 2]) - c }); o += l * 3 }; walks = ws
        // Pools of light under the lamps. The square root is stored, so that the faint edges keep their steps small.
        let L = 2048, cell = S / Float(L); var li = [Float](repeating: 0, count: L * L); if highway { for q in things where h.thingKinds[q.kind] == "road_light" { let x = q.position.x - cos(q.yaw) * 2.4, z = q.position.z + sin(q.yaw) * 2.4, i = Int((x + S / 2) / cell), j = Int((z + S / 2) / cell); for b in max(0, j - 8)...min(L - 1, j + 8) { for a in max(0, i - 8)...min(L - 1, i + 8) { let dx = (Float(a) + 0.5) * cell - S / 2 - x, dz = (Float(b) + 0.5) * cell - S / 2 - z, r2 = dx * dx + dz * dz, k = max(0, 1 - r2 / 900); li[b * L + a] += 140 / pow(78 + r2, 1.5) * k * k } } } }
        for q in things where h.thingKinds[q.kind] == "lamp" { let i = Int((q.position.x + S / 2) / cell), j = Int((q.position.z + S / 2) / cell); for b in max(0, j - 9)...min(L - 1, j + 9) { for a in max(0, i - 9)...min(L - 1, i + 9) { let dx = (Float(a) + 0.5) * cell - S / 2 - q.position.x, dz = (Float(b) + 0.5) * cell - S / 2 - q.position.z, r2 = dx * dx + dz * dz, k = max(0, 1 - r2 / 620); li[b * L + a] += 39 / pow(11.5 + r2, 1.5) * k * k } } }
        let l16 = li.map { UInt16(min($0.squareRoot(), 1) * 65535) }; lamps = try tex(.r16Unorm, L, L, l16, L * 2)
    }
    /// How far the road is banked, `f` points along it: up to the right is positive. Kept with the kind of road, a third to one.
    func lean(at f: Float) -> Float { Self.lean(widths, f) }
    static func lean(_ w: [SIMD4<Float>], _ f: Float) -> Float { let f = min(max(f, 0), Float(w.count) - 1.001), i = Int(f), a = w[i].w - w[i].w.rounded(), b = w[i + 1].w - w[i + 1].w.rounded(); return (a + (b - a) * (f - Float(i))) / 3 }
    /// Ground height from the map, metres.
    func height(_ x: Float, _ z: Float) -> Float { let fx = min(max((x + size / 2) / 2 - 0.5, 0), Float(n) - 1.01), fz = min(max((z + size / 2) / 2 - 0.5, 0), Float(n) - 1.01), i = Int(fx), j = Int(fz), u = fx - Float(i), v = fz - Float(j), k = j * n + i; return ((Float(map[k]) * (1 - u) + Float(map[k + 1]) * u) * (1 - v) + (Float(map[k + n]) * (1 - u) + Float(map[k + n + 1]) * u) * v) / 65535 * 800 - 50 }

    /// The drive with its kerbs and verges: a row of 21 points for every metre. Thirteen numbers each: place, metres from the middle, normal, metres along, half width, metres to the nearest crossing, side path, part, metres along this stretch.
    static let across = 21
    func drive(_ route: Route, _ field: RoadField, exact: ([SIMD2<Float>]) -> [Float]) -> (vertices: [Float], indices: [UInt32]) {
        let rows = Int(route.length) + 1, A = Self.across, loop = route.isLoop, L = route.length, snow = snow, kerb: Float = 0.13; var pts = [SIMD3<Float>](), info = [(u: Float, hw: Float, cross: Float, open: Float, part: Float)](); pts.reserveCapacity(rows * A); info.reserveCapacity(rows * A); var ask: [SIMD2<Float>] = []
        func wave(_ x: Float, _ s: Float) -> Float { sin(x * 0.61 + s) * 0.35 + sin(x * 1.37 + s * 2.1) * 0.3 + sin(x * 2.9 + s * 3.7) * 0.22 + sin(x * 0.17 + s * 5) * 0.4 }
        let outer: [Float] = snow ? [-0.62, -0.32, -0.02, 0.28, 0.62, 1.0, 1.55] : [-0.36, 0, 0.018, 0.17, 0.42, 0.8, 1.25]
        for r in 0..<rows { let s = loop ? Double(r).truncatingRemainder(dividingBy: L) : min(Double(r), L), p = SIMD3<Float>(field.local(route.position(along: s))), t = route.tangent(along: s), h = simd_normalize(SIMD2(Float(t.x), Float(t.z))), f = Float(s / 4), k = min(Int(f), widths.count - 2), w = widths[k] + (widths[k + 1] - widths[k]) * (f - Float(k)), hw = w.x, lean = lean(at: f); let near = crossings.map { c -> Double in var d = s - c; if loop { if d > L / 2 { d -= L } else if d < -L / 2 { d += L } }; return d }.min { abs($0) < abs($1) } ?? 999
            func put(_ u: Float, _ up: Float, _ part: Float, _ open: Float, _ onGround: Bool = false) { let q = SIMD2(p.x, p.z) + SIMD2(-h.y, h.x) * u; pts.append([q.x, onGround ? .nan : p.y + Route.rise(lean, min(max(u, -hw), hw)) + up, q.y]); info.append((u, hw, min(max(Float(near), -60), 60) + (highway ? 200 * w.w.rounded() : 0), open, part)); if onGround { ask.append(q) } }
            func side(_ sg: Float) -> [(Float, Float, Float, Float, Bool)] { let open = sg < 0 ? w.y : w.z, K = kerb * (1 - open), x = Float(r) + (sg < 0 ? 400 : 0), bulk = (0.78 + 0.42 * wave(x, 1.3)) * (1 - open) * (near > -3 && near < 3 ? 0.12 : 1)
                if snow { let b: [Float] = [0, 0.13 + 0.05 * wave(x, 9), 0.30, 0.38 + 0.06 * wave(x, 4), 0.29, 0.13 + 0.04 * wave(x, 6)]; var o: [(Float, Float, Float, Float, Bool)] = []; let fat = max(bulk, 0.02); for i in 0..<7 { let rim = i == 0 || i == 6, wob: Float = rim ? 0 : 0.05 * wave(x * 1.7, Float(i)); var up: Float = i < 6 ? max(b[i], 0) * fat : 0; if i > 2, i < 6 { up += K * 0.6 }; o.append((hw + outer[i] + wob, up, i == 0 ? 0 : 2, open, i == 6)) }; return o }
                return [(hw + outer[0], 0, 0, open, false), (hw, 0, 0, open, false), (hw + outer[2], K, 1, open, false), (hw + outer[3], K + 0.004, 1, open, false), (hw + outer[4], K + 0.012, 2, open, false), (hw + outer[5], K + 0.02, 2, open, false), (hw + outer[6], 0, 2, open, true)] }
            for q in side(-1).reversed() { put(-q.0, q.1, q.2, q.3, q.4) }; for a: Float in [-0.72, -0.46, -0.22, 0, 0.22, 0.46, 0.72] { put(a * hw, 0, 0, 0) }; for q in side(1) { put(q.0, q.1, q.2, q.3, q.4) } }
        let hs = exact(ask); var a = 0; for i in pts.indices where pts[i].y.isNaN { pts[i].y = hs[a] + 0.02; a += 1 }
        var v: [Float] = []; v.reserveCapacity(pts.count * 13); for r in 0..<rows { for i in 0..<A { let k = r * A + i, up = pts[min(r + 1, rows - 1) * A + i] - pts[max(r - 1, 0) * A + i], hard = !snow && (i == 4 || i == 5 || i == 15 || i == 16), l = pts[r * A + max(i - 1, 0)], q = pts[r * A + min(i + 1, A - 1)], acr = hard ? SIMD3(q.x - l.x, 0, q.z - l.z) : q - l; var n = simd_normalize(simd_cross(acr, up)); if n.y < 0 { n = -n }; let z = info[k]; v += [pts[k].x, pts[k].y, pts[k].z, z.u, n.x, n.y, n.z, highway ? Float((roadStart + Double(r)).truncatingRemainder(dividingBy: 2048)) : Float(r), z.hw, z.cross, z.open, z.part, Float(r)] } }
        // Metres along the road start again every 2048, so that a pattern on it is the same whichever stretch it is drawn from, and stays sharp. The row where that happens is there twice.
        var again: [Int: UInt32] = [:]; if highway { for r in 1..<rows where Int(roadStart) % 2048 + r > 0 && (Int(roadStart) + r) % 2048 == 0 { again[r] = UInt32(v.count / 13); for i in 0..<A { var q = Array(v[(r * A + i) * 13..<(r * A + i + 1) * 13]); q[7] = 2048; v += q } } }
        var ix: [UInt32] = []; ix.reserveCapacity((rows - 1) * (A - 1) * 6); for r in 1..<rows { let top = again[r]; for i in 0..<A - 1 { let b = UInt32((r - 1) * A + i), o = top.map { $0 + UInt32(i) } ?? b + UInt32(A); ix += [b, b + 1, o, b + 1, o + 1, o] } }
        return (v, ix)
    }
}
