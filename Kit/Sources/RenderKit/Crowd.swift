import Foundation
import Metal
import RideCore
import WorldKit
import simd

/// Everybody else in the park: people who run and walk, sit on the benches, and drive the horse carriages. Where they are depends only on the clock, so nothing has to be remembered.
final class Crowd {
    struct Clip: Decodable { var at, frames: Int; var stride: Float
        /// Frames a second, for what people do on the spot.
        var rate: Float? }
    private struct Header: Decodable { struct Person: Decodable { var name: String; var clips: [String: Clip] }; var bones: Int; var people: [Person] }
    /// What the shader needs to know of one of them, and where they were a frame ago.
    struct Instance { var place, before, step, look: SIMD4<Float> }  // xyz and compass turn; first matrix, frames, frame, earlier frame; picture, clothes, slope, size.
    private enum Way { case drive(lane: Float, back: Bool), path(Int, side: Float), seat(SIMD3<Float>, Float), carriage, spot(SIMD3<Float>, Float) }
    /// What people beside a race do, numbered as the world files number it.
    static let doings = ["stand", "cheer", "shout", "clap", "wave", "phone", "hand", "sit"]
    private struct Actor { var who: Int, clip: String, way: Way, speed, start, taste, chance: Float; var size: Float = 1, busy = 0 }
    /// Their bodies, clothes and ways of moving. The same everywhere, so they are read once.
    final class Cast { let meshes: [Mesh], people: [[String: Clip]], clips: MTLBuffer, pictures: MTLTexture, colors: MTLBuffer
        init(_ d: MTLDevice) throws {
        let u = AssetFolder.url.appendingPathComponent("models/people.clips"); guard let f = try? Data(contentsOf: u, options: .mappedIfSafe), f.count > 8, f.prefix(4) == Data("SBC1".utf8) else { throw RenderError.missing("people.clips") }; let n = Int(f.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }); guard n > 0, 8 + n < f.count else { throw RenderError.broken("people.clips") }
            let h = try JSONDecoder().decode(Header.self, from: f[8..<8 + n]), body = f.subdata(in: (8 + n)..<f.count); people = h.people.map(\.clips); guard h.bones == 22, h.people.count == 14, people.allSatisfy({ $0.values.allSatisfy { $0.at >= 0 && $0.frames > 0 && ($0.at + $0.frames * 22) * 48 <= body.count } }) else { throw RenderError.broken("people.clips") }
            clips = try need(body.withUnsafeBytes { d.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }, "memory"); pictures = try TextureFile.load("people_color", d); meshes = try (0..<14).map { try Mesh(String(format: "person_%02d", $0), d) }
            // Coat (from a picture), hair, leather, brass, plume, paint, cushions, spokes, iron, hood, lamps, flowers: colour and roughness.
            let c: [SIMD4<Float>] = [[1, 1, 1, 0.5], [0.018, 0.013, 0.010, 0.6], [0.016, 0.014, 0.013, 0.5], [0.62, 0.42, 0.14, 0.3], [0.46, 0.012, 0.020, 0.8], [0.66, 0.64, 0.59, 0.28], [0.30, 0.012, 0.018, 0.5], [0.62, 0.60, 0.54, 0.35], [0.025, 0.026, 0.027, 0.5], [0.020, 0.020, 0.022, 0.65], [0.80, 0.70, 0.50, 0.3], [0.52, 0.030, 0.075, 0.7]]
            colors = try need(d.makeBuffer(bytes: c, length: c.count * 16), "memory")
        }
    }
    private let cast: Cast, actors: [Actor], season: Season, park: ParkWorld, line: [SIMD4<Float>], length: Float, circuit: Float; private var meshes: [Mesh] { cast.meshes }; private var people: [[String: Clip]] { cast.people }
    var clips: MTLBuffer { cast.clips }; var pictures: MTLTexture { cast.pictures }; var colors: MTLBuffer { cast.colors }; static let most = 900, horse = 12, wagon = 13
    private let buffers: [MTLBuffer]

    init(_ p: ParkWorld, field: RoadField, cast k: Cast, device d: MTLDevice) throws {
        cast = k; let people = k.people; buffers = try (0..<3).map { _ in try need(d.makeBuffer(length: Self.most * 64), "memory") }
        park = p; season = p.season; line = field.points; length = Float(field.route.length); circuit = Float(p.circuit.count) * 2
        // Who is there. The same people every time, so that friends who ride together see the same ones.
        var g = Seeded(seed: 1857), a: [Actor] = []; func r(_ lo: Float, _ hi: Float) -> Float { Float.random(in: lo...hi, using: &g) }; let cold = p.snow || season == .winter
        let runners = cold ? [0, 1, 2, 3, 2, 1] : season == .summer ? [0, 1, 0, 1, 0, 1, 2] : [0, 1, 0, 1, 2, 1, 0, 3], walkers = cold ? [2, 3, 4, 6, 7, 8, 7, 8, 3] : [4, 5, 6, 7, 8, 9, 10, 5, 9, 10, 3]
        func pick(_ l: [Int]) -> Int { l[Int.random(in: 0..<l.count, using: &g)] }
        if !p.highway {
        for _ in 0..<360 { let jog = r(0, 1) < 0.5, w = pick(runners), k = people[w][jog ? "jog" : "run"]!, base = k.stride / Float(k.frames) * 30; a.append(Actor(who: w, clip: jog ? "jog" : "run", way: .drive(lane: r(1.55, 2.95), back: r(0, 1) < 0.24), speed: base * r(0.95, 1.10), start: r(0, length), taste: r(0, 1), chance: r(0, 1), size: r(0.96, 1.05))) }
        for _ in 0..<70 { let w = pick(walkers), s = r(0, length), v = r(1.15, 1.45), back = r(0, 1) < 0.35, pair = r(0, 1) < 0.45; for j in 0..<(pair ? 2 : 1) { a.append(Actor(who: j == 0 ? w : pick(walkers.filter { $0 != w }), clip: "walk", way: .drive(lane: 0.55 + Float(j) * 0.72, back: back), speed: v, start: s + Float(j) * 0.15, taste: r(0, 1), chance: Float(a.count % 97) / 97, size: r(0.95, 1.05))); if pair { a[a.count - 1].chance = r(0, 1) * 0 + Float(Int(s) % 97) / 97 } } }
        }
        for (i, w) in p.walks.enumerated() where w.count > 14 { for _ in 0..<(p.highway ? Int((Float(w.count) / 34 + r(0, 1)).rounded(.down)) : max(1, w.count / 26)) { let q = pick(walkers), pair = r(0, 1) < 0.4, s = r(0, Float(w.count) * 6), v = r(0.85, 1.35), c = r(0, 1); for j in 0..<(pair ? 2 : 1) { let k = j == 0 ? q : pick(walkers.filter { $0 != q }); a.append(Actor(who: k, clip: v < 1.05 ? "stroll" : "walk", way: .path(i, side: pair ? Float(j) * 0.76 - 0.38 : r(-0.4, 0.4)), speed: v, start: s, taste: r(0, 1), chance: c, size: r(0.95, 1.05))) } } }
        for b in p.things where p.thingKinds[b.kind] == "bench" { if r(0, 1) < 0.10 { let f = SIMD3<Float>(-sin(b.yaw), 0, -cos(b.yaw)), x = SIMD3<Float>(cos(b.yaw), 0, -sin(b.yaw)); a.append(Actor(who: pick(walkers), clip: "sit", way: .seat(b.position + x * r(-0.55, 0.55) + f * 0.02, b.yaw), speed: 0, start: 0, taste: r(0, 1), chance: r(0, 1))) } }
        for f in p.fans where Self.doings.indices.contains(f.clip) && (0..<12).contains(f.who) { a.append(Actor(who: f.who, clip: Self.doings[f.clip], way: .spot(f.position, f.yaw), speed: 0, start: 0, taste: f.taste, chance: 0, size: f.size)) }
        for i in 0..<(circuit > 0 ? 16 : 0) { a.append(Actor(who: Self.wagon, clip: "walk", way: .carriage, speed: 1.72, start: Float(i) / 16 * circuit + r(-40, 40), taste: r(0, 1), chance: r(0, 1), busy: Int.random(in: 0..<4, using: &g))) }
        actors = a
    }
    /// How many of them are out: 0 to 1, for people and for carriages.
    static func share(hour: Double, season: Season, wet: Double) -> (people: Float, carriages: Float) {
        let h = hour, bumps = 0.10 + 0.85 * exp(-pow((h - 7.6) / 1.9, 2)) + 0.62 * exp(-pow((h - 13) / 3.6, 2)) + 0.95 * exp(-pow((h - 18) / 2.0, 2)), night = h < 5 || h > 22.5 ? 0.25 : 1, s: Double = season == .winter ? 0.50 : season == .summer ? 0.95 : 1
        let c = h >= 10 && h <= 22.5 ? (season == .winter ? 0.55 : 0.9) : 0; return (Float(min(bumps, 1) * night * s * (1 - 0.6 * wet)), Float(c * (1 - 0.9 * wet)))
    }
    private func smooth(_ x: Float) -> Float { let t = min(max(x, 0), 1); return t * t * (3 - 2 * t) }
    /// A place on the drive, metres to the right of the middle, with the way it runs and its slope.
    private func onDrive(_ s: Float) -> (SIMD3<Float>, SIMD3<Float>, Float) {
        var s = s.truncatingRemainder(dividingBy: length); if s < 0 { s += length }; let n = line.count, f = min(s / 4, Float(n) - 1.001), i = Int(f), j = min(i + 1, n - 1), u = f - Float(i), a = line[i], b = line[j], p = a + (b - a) * u; let a0 = line[max(i - 1, 0)], b1 = line[min(j + 1, n - 1)], t0 = b - a0, t1 = b1 - a, t = simd_normalize(SIMD3(t0.x, t0.y, t0.z) * (1 - u) + SIMD3(t1.x, t1.y, t1.z) * u); return (SIMD3(p.x, p.y, p.z), t, park.widths[i].x * (1 - u) + park.widths[j].x * u)
    }
    private func onCircuit(_ s: Float) -> (SIMD3<Float>, SIMD3<Float>) {
        let c = park.circuit, n = c.count; var s = s.truncatingRemainder(dividingBy: circuit); if s < 0 { s += circuit }; let f = s / 2, i = Int(f) % n, u = f - floor(f), a = c[(i + n - 1) % n], b = c[i], d = c[(i + 1) % n], e = c[(i + 2) % n]; let h0 = (d - a) * (1 - u) + (e - b) * u; return (b + (d - b) * u, simd_normalize(h0))
    }
    private func turn(_ f: SIMD3<Float>) -> Float { atan2(-f.x, -f.z) }
    /// Where someone is, which way they face, the slope, and how far they have come.
    private func spot(_ a: Actor, _ t: Double) -> (SIMD3<Float>, Float, Float, Float)? {
        let far = Double(a.speed) * t
        switch a.way {
        case .drive(let lane, let back):
            let s = Float((Double(a.start) + (back ? -far : far)).truncatingRemainder(dividingBy: Double(length))), (p, f, hw) = onDrive(s), wander = 0.16 * sin(Float(far.truncatingRemainder(dividingBy: 6283)) * 0.043 + a.taste * 40), u = -hw + lane + wander, r = simd_normalize(SIMD3(-f.z, 0, f.x)); return (p + r * u + [0, Route.rise(park.lean(at: s / 4), u), 0], turn(back ? -f : f), 0, Float(far.truncatingRemainder(dividingBy: 10_000)))
        case .path(let i, let side):
            let w = park.walks[i], L = Float(w.count - 1) * 3, d = Float((Double(a.start) + far).truncatingRemainder(dividingBy: Double(2 * L))), back = d > L, s = min(max(back ? 2 * L - d : d, 0), L - 0.01), k = min(Int(s / 3), w.count - 2), u = s / 3 - Float(k), p = w[k] + (w[k + 1] - w[k]) * u, t0 = w[min(k + 1, w.count - 1)] - w[max(k - 1, 0)], t1 = w[min(k + 2, w.count - 1)] - w[k]; var f = t0 * (1 - u) + t1 * u; f.y = 0; f = simd_normalize(f) * (back ? -1 : 1); let end = min(d, abs(d - L), 2 * L - d); guard end > 0.7 else { return nil }; let q = p + SIMD3(-f.z, 0, f.x) * side; return (SIMD3(q.x, park.height(q.x, q.z), q.z), turn(f), 0, Float(far.truncatingRemainder(dividingBy: 10_000)))
        case .seat(let p, let yaw), .spot(let p, let yaw): return (p, yaw, 0, Float(t.truncatingRemainder(dividingBy: 3600)))
        case .carriage: let s = Float((Double(a.start) + far).truncatingRemainder(dividingBy: Double(circuit))), (p, f) = onCircuit(s); return (p, turn(f), asin(min(max(f.y, -0.3), 0.3)), Float(far.truncatingRemainder(dividingBy: Double(circuit) * 40)))
        }
    }
    /// Works out who can be seen, and writes them down for the graphics chip. Gives back what to draw: whose body, how fine, how many, from which on.
    func gather(time: Double, dt: Double, hour: Double, wet: Double, camera: SIMD3<Float>, forward: SIMD3<Float>, detail: Float, slot: Int) -> [(Mesh, Int, Int, Int)] {
        let (many, drives) = Self.share(hour: hour, season: season, wet: wet), R: Float = 250 / max(detail, 0.5); var found: [[[Instance]]] = Array(repeating: [[], [], []], count: 14); var total = 0
        func put(_ who: Int, _ clip: String, _ p: SIMD3<Float>, _ yaw: Float, _ slope: Float, _ gone: Float, _ p0: SIMD3<Float>, _ yaw0: Float, _ gone0: Float, _ taste: Float, _ size: Float, _ seat: Bool = false) {
            guard total < Self.most, let c = people[who][clip] ?? people[who]["sit"] else { return }; let d = p - camera, z = simd_length(d); guard z < R, z < 14 || simd_dot(d, forward) > -6 else { return }; func frame(_ g: Float) -> Float { let own = taste - floor(taste), n = Float(c.frames); if let r = c.rate { return (g * r * (0.88 + 0.24 * own) + own * n * 7).truncatingRemainder(dividingBy: n) }; return c.stride > 0.001 ? (g / (c.stride * size) + own).truncatingRemainder(dividingBy: 1) * n : 0 }
            let q = z * detail, lod = who == Self.wagon || who == Self.horse ? (q < 14 ? 0 : q < 48 ? 1 : 2) : (q < 11 ? 0 : q < 38 ? 1 : 2); found[who][lod].append(Instance(place: SIMD4(p, yaw), before: SIMD4(p0, yaw0), step: [Float(c.at), Float(c.frames), frame(gone), frame(gone0)], look: [Float(who), taste, slope, size])); total += 1
        }
        for a in actors {
            if case .carriage = a.way {
                guard a.chance < drives, let (p, yaw, slope, gone) = spot(a, time), simd_distance(p, camera) < R + 8, let (p0, yaw0, _, gone0) = spot(a, time - dt) else { continue }; put(Self.wagon, "walk", p, yaw, slope, gone, p0, yaw0, gone0, a.taste, 1)
                func ahead(_ m: Float, _ t: Double) -> (SIMD3<Float>, Float, Float) { let (q, f) = onCircuit(Float((Double(a.start) + Double(a.speed) * t).truncatingRemainder(dividingBy: Double(circuit))) + m); return (q, turn(f), asin(min(max(f.y, -0.3), 0.3))) }; let h = ahead(3.1, time), h0 = ahead(3.1, time - dt); put(Self.horse, "walk", h.0, h.1, h.2, gone, h0.0, h0.1, gone0, a.taste, 1)
                func aboard(_ who: Int, _ clip: String, _ at: SIMD3<Float>, _ face: Float, _ taste: Float) { func w(_ p: SIMD3<Float>, _ y: Float) -> SIMD3<Float> { let c = cos(y), s = sin(y), v = SIMD3(at.x, at.y * cos(slope) - at.z * sin(slope), at.y * sin(slope) + at.z * cos(slope)); return p + SIMD3(v.x * c + v.z * s, v.y, v.z * c - v.x * s) }; put(who, clip, w(p, yaw), yaw + face, slope, 0, w(p0, yaw0), yaw0 + face, 0, taste, 1) }
                aboard(11, "reins", [0, 0.90, -1.10], 0, 0); let set = season == .winter ? [(7, 6), (8, 4), (8, 7), (4, 2)] : [(9, 5), (7, 4), (10, 6), (8, 5)], who = set[a.busy % 4]; if a.taste < 0.88 { aboard(who.0, "sit", [-0.27, 0.465, 0.73], 0, a.taste); aboard(who.1, "sit", [0.27, 0.465, 0.73], 0, 1 - a.taste); if a.busy == 2 { aboard(season == .winter ? 6 : 9, "sit", [0.1, 0.465, -0.58], .pi, 0.3) } }
                continue
            }
            var share = many; if case .spot = a.way { share = 1 }; if case .seat = a.way { share = season == .winter ? many * 0.25 : many }; guard a.chance < share, let (p, yaw, slope, gone) = spot(a, time), simd_distance_squared(p, camera) < R * R, let (p0, yaw0, _, gone0) = spot(a, time - dt) else { continue }
            put(a.who, a.clip, p, yaw, slope, gone, p0, yaw0, gone0, a.taste, a.size)
        }
        var out: [(Mesh, Int, Int, Int)] = [], at = 0; let b = buffers[slot].contents().assumingMemoryBound(to: Instance.self); for w in 0..<14 { for l in 0..<3 where !found[w][l].isEmpty { let s = at; for i in found[w][l] { b[at] = i; at += 1 }; out.append((meshes[w], l, s, at - s)) } }; return out
    }
    /// Everybody of one sort who is out now, and where: for pictures and tests.
    func who(_ clip: String, time: Double, hour: Double, wet: Double) -> [(who: Int, position: SIMD3<Float>, yaw: Float)] {
        let (many, drives) = Self.share(hour: hour, season: season, wet: wet); return actors.compactMap { a in var c = a.clip, lots = many; if case .carriage = a.way { c = "carriage"; lots = drives }; if case .seat = a.way, season == .winter { lots *= 0.25 }; guard c == clip, a.chance < lots, let s = spot(a, time) else { return nil }; return (a.who, s.0, s.1) }
    }
    func buffer(_ slot: Int) -> MTLBuffer { buffers[slot] }
}
/// The same row of random numbers for the same seed, on every machine.
struct Seeded: RandomNumberGenerator { var state: UInt64; init(seed: UInt64) { state = seed }; mutating func next() -> UInt64 { state &+= 0x9E37_79B9_7F4A_7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) } }
