import Testing
import RideCore
@testable import WorldKit
import simd

@Test func nearestRoadIsFoundOnBothSides() throws {
    let r = RouteLibrary.find("col-de-la-borne")!, f = RoadField(route: r)
    for s in stride(from: 50.0, to: r.length - 50, by: 731) {
        let p = f.local(r.position(along: s)), t = r.tangent(along: s), h = simd_normalize(SIMD2(t.x, t.z)), right = SIMD2(-h.y, h.x), q = SIMD2(p.x, p.z) + right * 6
        let n = try #require(f.nearest(Float(q.x), Float(q.y)))
        #expect(abs(n.distance - 6) < 0.25); #expect(abs(n.height - Float(p.y)) < 0.8); #expect(n.side > 0)
    }
}
@Test func residualBringsTheGroundToTheRoad() {
    let r = RouteLibrary.find("col-de-la-borne")!, f = RoadField(route: r), n = 256
    let q = RoadResidual(field: f, macro: [Float](repeating: 500, count: n * n), n: n), cell = f.size / Float(n)
    var worst: Float = 0
    for p in f.points { let i = Int((p.x + f.size / 2) / cell), j = Int((p.z + f.size / 2) / cell); worst = max(worst, abs(500 + q.values[j * n + i].x - p.y)); #expect(q.values[j * n + i].y < cell) }
    #expect(worst < 8)
    #expect(q.values.allSatisfy { $0.x.isFinite && $0.y.isFinite })
}
