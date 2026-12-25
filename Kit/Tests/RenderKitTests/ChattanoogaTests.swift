import Foundation
import Metal
import RideCore
import simd
import Testing
@testable import RenderKit
@testable import WorldKit

/// The bike course of the river race, in eighteen packed stretches.
@Suite(.serialized) struct ChattanoogaTests {
    static let device = MTLCreateSystemDefaultDevice(); let route = RouteLibrary.chattanooga

    /// The numbers of the course as measured: arch to arch, up and down, and where it stands on the earth.
    @Test func theCourseIsAsMeasured() throws {
        #expect(abs(route.length - 91_460) < 30, "\(route.length)"); #expect(route.ascent > 640 && route.ascent < 860, "\(route.ascent)"); let y = route.positions.map(\.y); #expect(y.min()! > 195 && y.max()! < 302)
        let steep = stride(from: 0.0, to: route.length - 60, by: 10).map { ($0, (route.position(along: $0 + 60).y - route.position(along: $0).y) / 60) }.max { $0.1 < $1.1 }!; #expect(steep.1 > 0.08 && steep.1 < 0.16, "\(steep)")
        #expect(route.isReal && !route.isLoop && !route.isOutAndBack && route.greatDay == .spring && route.isRace(.spring) && !route.isRace(.summer) && !route.hasSnow(.winter)); #expect(!RouteLibrary.nineW.isRace(.spring) && RouteLibrary.nineW.hasSnow(.winter))
        let a = route.position(along: 0), b = route.position(along: route.length); #expect(hypot(a.x - b.x, a.z - b.z) < 60)
        let g = try #require(route.geo), n = g.first!; #expect(abs(n.lat - 35.0555) < 0.004 && abs(n.lon + 85.316) < 0.006, "\(n)")
        for (i, q) in route.stretches.enumerated().dropFirst() { #expect(q.from > route.stretches[i - 1].from) }
    }
    /// The sun over Tennessee in the middle of May, and the air at that height.
    @Test func raceMorning() {
        let d = route.day(.spring); #expect(abs(d.sunrise - 6.6) < 0.1 && abs(d.sunset - 20.65) < 0.15, "\(d.sunrise) \(d.sunset)"); #expect(d.start == 7.75 && d.temperature(hour: 7) < 18.5 && d.temperature(hour: 15) > 25); #expect(d.airDensity(hour: 8) < RealDay(.spring).airDensity(hour: 8))
        #expect(Season.allCases.allSatisfy { RouteLibrary.nineW.day($0).latitude == 40.78 })
    }
    /// Everybody rides alone and passes on the left; where the way home shares the street, the others come towards you.
    @Test func theFieldIsARace() throws {
        var t = try #require(Traffic(route: route, season: .spring)); var towards = 0, same = 0, most = 0
        for i in 0..<4500 { let time = Double(i) / 15, s = 3000 + time * 9.5, f = route.tangent(along: s), g = simd_normalize(SIMD3(f.x, 0, f.z)), right = SIMD3(-g.z, 0, g.x), me = route.position(along: s); let q = t.poses(time: time, dt: 1 / 15, hour: 8.5, wet: 0, along: s, others: [(s, 0)], local: { $0 }); most = max(most, q.count); for q in q { let h = q.position - me; guard abs(simd_dot(h, g)) < 3 else { continue }; let side = simd_dot(h, right), toMe = -sin(q.yaw) * g.x - cos(q.yaw) * g.z < 0; if toMe { towards += 1; #expect(side < -1.6, "\(side) at \(s)") } else { same += 1; #expect(abs(side) > 0.55, "\(side)") } } }
        #expect(towards > 20 && same > 20 && most <= 19, "\(towards) \(same) \(most)"); #expect(route.otherSide(30_000) == nil && route.otherSide(5000) != nil)
        #expect(Traffic.field(8) == 1 && Traffic.field(4) < 0.2 && Traffic.field(15) < 0.2)
    }
    /// No cars in town on race morning, a few out in the country, and all of them on any other day.
    @Test func theStreetsAreClosed() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least); try r.load(route, season: .spring, at: 3000); #expect(try #require(r.land?.park).race); var c = Cars(); let l = try #require(r.land); c.enter(l.field, l.park!); for _ in 0..<600 { c.step(dt: 1 / 30, hour: 10, me: 400, bikes: []) }; #expect(c.cars.isEmpty)
        try r.load(route, season: .summer, at: 3000); let m = try #require(r.land); #expect(!m.park!.race && m.park!.fans.isEmpty); c = Cars(); c.enter(m.field, m.park!); for _ in 0..<600 { c.step(dt: 1 / 30, hour: 10, me: 400, bikes: []) }; #expect(!c.cars.isEmpty)
    }
}

/// All eighteen stretches, three at a time.
@Suite struct ChattanoogaStretchTests {
    /// Where the road stands on a bridge, with a creek or a street below it.
    static let bridges = [4800.0, 5595, 13_410, 48_270, 51_310, 54_744, 56_410, 57_410, 73_300, 77_535, 85_410, 86_230]
    static let device = MTLCreateSystemDefaultDevice(); let route = RouteLibrary.chattanooga
    /// The rider is on the asphalt all the way, at the height of the ground, and nothing solid stands where bikes ride. Three tests at once, each every third stretch.
    @Test(arguments: 0..<3) func everyStretchCarriesTheRoad(_ part: Int) throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least), k = route.stretches; var off = 0, high = 0
        for i in Swift.stride(from: part, to: k.count, by: 3) {
            try r.load(route, season: .spring, at: k[i].from + 5); let land = try #require(r.land), p = try #require(land.park); #expect(r.stretch == k[i].index); let end = i + 1 < k.count ? k[i + 1].from : route.length
            for s in Swift.stride(from: k[i].from, to: end, by: 20) { let w = r.local(route.position(along: s)); guard let n = land.field.nearest(Float(w.x), Float(w.z)) else { Issue.record("no road at \(s)"); continue }; let j = min(Int(n.along / 4 + 0.5), p.widths.count - 1); if n.distance > p.widths[j].x + 0.6, !(91_195...91_385).contains(s) /* through transition */, !(73_530...73_550).contains(s) /* over the apron of a corner */ { off += 1; Issue.record("\(n.distance) m from the middle at \(s)") }; let y = r.groundHeight(x: w.x, z: w.z); let bridge = Self.bridges.contains { abs($0 - s) < 70 }; if y - w.y > 0.7 || (!bridge && y - w.y < -0.8) { high += 1; if high < 12 { Issue.record("ground \(y), rider \(w.y) at \(s)") } } }
            #expect(p.race && !p.fans.isEmpty && !p.snow && p.leaves == .summer && p.waterLevel > 190)
            for t in p.things { guard let n = land.field.nearest(t.position.x, t.position.z) else { continue }; let j = min(Int(n.along / 4 + 0.5), p.widths.count - 1), kind = p.thingKinds[t.kind]; if ["road_cone", "road_bottle", "road_timing", "road_mat", "road_spray", "road_arch", "road_mast", "road_wire"].contains(where: { kind.hasPrefix($0) }) || abs(t.position.y - land.field.points[min(Int(n.along / 4 + 0.5), land.field.points.count - 1)].y) > 3 { continue }; if n.distance < p.widths[j].x - 0.45 { Issue.record("\(kind) stands on the road, \(n.distance) of \(p.widths[j].x) m from the middle at \(n.along), stretch \(i)") } }
        }
    }
}
