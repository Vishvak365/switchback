import Foundation
import Metal
import RideCore
import simd
import Testing
@testable import RenderKit
@testable import WorldKit

/// The park and the people in it.
@Suite(.serialized) struct ParkTests {
    static let device = MTLCreateSystemDefaultDevice(); let route = RouteLibrary.centralPark

    @Test func everySeasonLoadsAndDraws() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least), t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 640, height: 400, mipmapped: false); t.usage = [.renderTarget, .shaderRead]; t.storageMode = .private; let out = try #require(d.makeTexture(descriptor: t))
        for s in Season.allCases { try r.load(route, season: s); let p = r.local(route.position(along: 1700)); var day = Daylight(hour: s.sunset); day.season = s; for k in 0..<3 { r.draw(SceneFrame(camera: .init(position: p + [0, 2, 0], target: p + [8, 1, 0], fov: 50), riders: [], daylight: day, time: Double(k), dt: 1 / 60, focus: p), to: out, wait: true) }; #expect(r.skipped == 0) }
        #expect(r.trees > 30_000); try r.load(RouteLibrary.all[0]); #expect(r.people("run", time: 0, hour: 9, wet: 0).isEmpty)
    }
    /// Lamps, benches and bins stand beside the drive, never on it, and trees keep off it too.
    @Test func theDriveIsClear() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least); try r.load(route); let p = try #require(r.land?.park), field = try #require(r.land).field.points, t = p.trees.contents().assumingMemoryBound(to: Float.self)
        let all = p.things.map { (p.thingKinds[$0.kind], $0.position.x, $0.position.z) } + (0..<p.treeCount).map { ("tree", t[$0 * 4], t[$0 * 4 + 2]) }; #expect(p.thingKinds.contains("obelisk") && p.thingKinds.contains("panther"))
        var cells: [SIMD2<Int32>: [(SIMD4<Float>, Float)]] = [:]; for (q, w) in zip(field, p.widths) { cells[SIMD2(Int32((q.x / 16).rounded(.down)), Int32((q.z / 16).rounded(.down))), default: []].append((q, w.x)) }
        for (kind, x, z) in all { let c = SIMD2(Int32((x / 16).rounded(.down)), Int32((z / 16).rounded(.down))); for i in Int32(-1)...1 { for j in Int32(-1)...1 { for (q, half) in cells[c &+ SIMD2(i, j)] ?? [] { let m = simd_distance(SIMD2(x, z), SIMD2(q.x, q.z)) - half; #expect(m > 0.2, "a \(kind) stands \(-m) m inside the kerb") } } } }
    }
    /// Feet on the ground, runners on the inside of the drive, and nobody on foot in the bike lane.
    @Test func peopleKeepToTheirPlaces() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least); try r.load(route, season: .autumn); let line = stride(from: 0.0, to: route.length, by: 4).map { s -> (SIMD3<Double>, SIMD3<Double>) in (r.local(route.position(along: s)), route.tangent(along: s)) }
        for clip in ["run", "jog"] { let l = r.people(clip, time: 5000, hour: 8, wet: 0); #expect(l.count > 40); for q in l { let p = SIMD3<Double>(q.position), n = line.min { simd_distance_squared($0.0, p) < simd_distance_squared($1.0, p) }!, f = simd_normalize(SIMD3(n.1.x, 0, n.1.z)), side = simd_dot(p - n.0, SIMD3(-f.z, 0, f.x)); #expect(side < -0.9 && side > -8, "\(clip) \(side) m from the middle"); #expect(abs(p.y - n.0.y) < 0.6) } }
        #expect(!r.people("carriage", time: 0, hour: 14, wet: 0).isEmpty); #expect(r.people("carriage", time: 0, hour: 3, wet: 0).isEmpty)
    }
    /// Other cyclists never ride through you or the people you ride with, and they don't jump about.
    @Test func trafficLeavesRoom() throws {
        var t = try #require(Traffic(route: route, season: .summer)); #expect(Traffic(route: RouteLibrary.all[0], season: .summer) == nil); var last: [Int: SIMD3<Double>] = [:], met = 0, dt = 1 / 30.0
        for i in 0..<18_000 { let time = Double(i) * dt, along = (time * 8.6).truncatingRemainder(dividingBy: route.length), mine = [(along, 0.3), (along - 3, 1.0)] as [(along: Double, lane: Double)]; let l = t.poses(time: time, dt: dt, hour: 18, wet: 0, along: along, others: mine, local: { $0 }); #expect(l.count <= 12)
            let f = route.tangent(along: along), right = simd_normalize(SIMD3(-f.z, 0, f.x)), me = route.position(along: along) + right * 0.3
            for q in l { if simd_distance(SIMD2(q.position.x, q.position.z), SIMD2(me.x, me.z)) < 1.6 { met += 1; let side = abs(simd_dot(q.position - me, right)); #expect(side > 0.55, "\(side) m at \(time) s") }; if let o = last[q.id] { let v = simd_distance(o, q.position) / dt; #expect(v < 14.5, "\(v) m/s") } }; last = Dictionary(uniqueKeysWithValues: l.map { ($0.id, $0.position) }) }
        #expect(met > 0); dt = 0
    }
}
