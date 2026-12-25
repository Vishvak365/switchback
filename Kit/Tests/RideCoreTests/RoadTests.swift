import Foundation
import Testing
import simd
@testable import RideCore
@Suite struct RoadTests {
    @Test(arguments: RouteLibrary.all.map(\.id)) func everyRoadIsRideable(id: String) {
        let r = RouteLibrary.find(id)!, steep = r.grades.map(abs).max()!; #expect(steep < 0.135, "\(id) \(steep)"); #expect(r.length > 3000)
        // No two stretches of road may touch, or the ground between them cannot exist.
        let p = stride(from: 0, to: r.positions.count, by: 8).map { r.positions[$0] }; var near = 1e9; for i in p.indices { for j in p.indices where j > i + 9 { if r.isLoop, i + p.count - j < 10 { continue }; near = min(near, simd_length(SIMD2(p[i].x - p[j].x, p[i].z - p[j].z))) } }; #expect(near > 34, "\(id) comes within \(near) m of itself")
        #expect(!r.places.isEmpty && r.places.allSatisfy { $0.at >= 0 && $0.at <= 1 })
    }
    @Test func atlasIsCompleteAndReachable() {
        #expect(Set(Atlas.spots.map(\.id)) == Set(RouteLibrary.all.map(\.id))); #expect(Set(Atlas.places.map(\.place.id)).count == Atlas.places.count)
        var open = Atlas.start; for _ in 0..<30 { for s in Atlas.spots where open.contains(s.id) { open.formUnion(s.opens) } }; #expect(open.count == Atlas.spots.count, "cut off: \(Set(Atlas.spots.map(\.id)).subtracting(open))")
        #expect(Set(RouteLibrary.all.map(\.biome)) == Set(Biome.allCases))
    }
    @Test func ridingOpensTheNextRoad() {
        let route = RouteLibrary.find("harbour-loop")!; func ride(_ share: Double) -> RideRecord { let n = 1200; return RideRecord(date: .now, title: "t", route: route, workoutID: nil, samples: (0..<n).map { RideSample(t: Double($0), power: 150, speed: 8, distance: Double($0) / Double(n) * route.length * share) }, profile: .init()) }
        #expect(!Atlas(rides: []).isOpen("corniche")); #expect(!Atlas(rides: [ride(0.3)]).isOpen("corniche")); #expect(Atlas(rides: [ride(0.7)]).isOpen("corniche")); #expect(abs(Atlas(rides: [ride(0.5)]).seen["harbour-loop"]! - 0.5) < 0.05); #expect(Atlas(rides: []).hunt().count == 3); #expect(Atlas(rides: [], everythingOpen: true).isOpen("orchard-line"))
    }
}
