import Foundation
import Metal
import RideCore
import simd
import Testing
@testable import RenderKit
@testable import WorldKit

/// The long road that comes in stretches, and the cars on it.
@Suite(.serialized) struct NineWTests {
    static let device = MTLCreateSystemDefaultDevice(); let route = RouteLibrary.nineW

    /// The rider is on the asphalt all the way, at the height of the ground, and nothing solid stands on the road.
    @Test func everyStretchCarriesTheRoad() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least); let k = route.stretches
        for (i, q) in k.enumerated() where i <= 6 {
            try r.load(route, at: q.from + 5); let land = try #require(r.land), p = try #require(land.park); #expect(r.stretch == q.index); let ends = [i + 1, 2 * 6 - i + 1].map { $0 < k.count ? k[$0].from : route.length }, starts = [q.from, i == 6 ? q.from : k[2 * 6 - i].from]
            for (a, b) in zip(starts, ends) { for s in stride(from: a, to: b, by: 20) { let w = r.local(route.position(along: s)), n = land.field.nearest(Float(w.x), Float(w.z)); guard let n else { #expect(s < 260 || s > route.length - 260, "no road at \(s)"); continue }; let j = min(Int(n.along / 4 + 0.5), p.widths.count - 1); let lot = p.widths[j].w < 0.5; if !lot { #expect(n.distance < p.widths[j].x + 0.6, "\(n.distance) m from the middle at \(s)") }; let y = r.groundHeight(x: w.x, z: w.z); let deck = [(330.0, 500.0), (64_800, 65_030)].contains { $0.0 < s && s < $0.1 }; #expect(y - w.y < 0.7 && (deck || y - w.y > -0.8) || abs(s - 47_578) < 15, "ground \(y), rider \(w.y) at \(s)") } }
            for t in p.things { let n = land.field.nearest(t.position.x, t.position.z); if let n { let j = min(Int(n.along / 4 + 0.5), p.widths.count - 1), kind = p.thingKinds[t.kind]; if n.distance < p.widths[j].x - (Cars.kinds.contains(kind) ? 2.6 : 0.1) { Issue.record("\(kind) stands on the road, \(n.distance) m from the middle, stretch \(q.index)") } } }
        }
    }
    /// Riding over a seam moves the middle of the world, and the picture goes on from there.
    @Test func aSeamKeepsEverythingInPlace() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least), seam = route.stretches[1].from; try r.load(route, season: .autumn, at: seam - 200); let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 640, height: 400, mipmapped: false); t.usage = [.renderTarget, .shaderRead]; t.storageMode = .private; let out = try #require(d.makeTexture(descriptor: t))
        func draw(_ s: Double) { let p = r.local(route.position(along: s)); var day = Daylight(hour: 10); day.season = .autumn; r.draw(SceneFrame(camera: .init(position: p + [0, 2, 0], target: p + [8, 1, 0], fov: 50), riders: [], daylight: day, time: s, dt: 1 / 60, focus: p), to: out, wait: true) }
        #expect(r.move(to: seam - 200) == .zero && r.stretch == 0); draw(seam - 4); let x = route.position(along: seam + 40), before = r.local(x), cars = r.driven.count, by = r.settle(at: seam + 1); #expect(r.stretch == 1 && by != .zero); #expect(simd_distance(before + by, r.local(x)) < 1e-3); #expect(r.driven.count == cars); for k in 0..<4 { draw(seam + Double(k)) }; #expect(r.skipped == 0)
    }
    /// Twelve minutes in the Saturday rush: cars leave a cyclist more than a metre, never touch each other and never leave the road.
    @Test func carsBehave() throws {
        guard let d = Self.device else { return }; let r = try Renderer(device: d, quality: .least); try r.load(route, at: 12_000); let land = try #require(r.land), p = try #require(land.park); var c = Cars(); c.enter(land.field, p); var me: Float = 1200, passed = 0, before: [Int: Float] = [:], slow = 0
        for i in 0..<21_600 { let v: Float = 7.5, dt: Float = 1 / 30; me += v * dt; if me > Float(land.field.points.count) * 4 - 700 { break }; let w = p.widths[Int(me / 4)], u = min(w.x - 1.15, 4.2); c.step(dt: dt, hour: 9, me: me, bikes: [.init(s: me, u: u, v: v)])
            for a in c.cars { let gap = a.s - me; if a.way > 0, abs(gap) < 3.4 { let side = u - a.u - 0.95 - 0.25; #expect(side > 0.95, "\(side) m at \(i)") }; if a.way > 0, let b = before[a.id], b < 0, gap >= 0 { passed += 1 }; before[a.id] = gap; #expect(abs(a.u) + 0.9 < p.widths[min(Int(a.s / 4), p.widths.count - 1)].x + 0.5, "\(a.u) of \(p.widths[Int(a.s / 4)])"); #expect(a.v < 25); if a.way > 0, gap < -6, gap > -30, a.v < 9 { slow += 1 }
                for b in c.cars where b.id > a.id && abs(b.s - a.s) < 4.4 && abs(b.u - a.u) < 1.8 { Issue.record("two cars in one place, \(a.way) \(b.way), \(a.s) \(b.s), \(a.u) \(b.u)") } } }
        #expect(passed > 20, "\(passed) cars came past, \(slow) waited")
    }
    /// On a road that exists the sun comes up in the east, stands in the south and goes down in the west.
    @Test func theSunKnowsTheWay() { for s in Season.allCases { var d = Daylight(hour: s.sunrise + 1); d.season = s; #expect(d.sun.x > 0.5); d.hour = s.noon; #expect(abs(d.sun.x) < 0.02 && d.sun.z > 0.2); d.hour = s.sunset - 1; #expect(d.sun.x < -0.5) } }
    /// Others come towards you here, on their own side, and the ones in front of you keep off the yellow line.
    @Test func cyclistsKeepRight() throws {
        var t = try #require(Traffic(route: route, season: .summer)); var towards = 0, same = 0
        for i in 0..<9000 { let time = Double(i) / 15, s = 9000 + time * 9.5, f = route.tangent(along: s), g = simd_normalize(SIMD3(f.x, 0, f.z)), right = SIMD3(-g.z, 0, g.x), me = route.position(along: s); for q in t.poses(time: time, dt: 1 / 15, hour: 10, wet: 0, along: s, others: [(s, 0)], local: { $0 }) { let h = q.position - me; guard abs(simd_dot(h, g)) < 3 else { continue }; let side = simd_dot(h, right), toMe = -sin(q.yaw) * g.x - cos(q.yaw) * g.z < 0; if toMe { towards += 1; #expect(side < -3, "\(side)") } else { same += 1; #expect(abs(side) > 0.55 && abs(side) < 2.3, "\(side)") } } }
        #expect(towards > 30 && same > 0, "\(towards) \(same)")
    }
}
