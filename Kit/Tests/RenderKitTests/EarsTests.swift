import Metal
import simd
import RideCore
import WorldKit
import XCTest
@testable import RenderKit

/// What is heard must be what is there.
final class EarsTests: XCTestCase {
    private func listen(_ route: Route, _ season: Season, at metres: Double, hour: Double = 9) throws -> Surroundings {
        guard let d = MTLCreateSystemDefaultDevice() else { throw XCTSkip("No graphics chip") }; let r = try Renderer(device: d, quality: .light); let a = route.locate(metres).along; try r.load(route, season: season, at: a); _ = r.settle(at: a); for _ in 0..<200 where r.heard() == nil { Thread.sleep(forTimeInterval: 0.02) }; XCTAssertNotNil(r.heard())
        return r.surroundings(at: r.local(route.position(along: a)), forward: route.tangent(along: a), time: 100, hour: hour, wet: 0) }
    func testTheReservoirIsOnTheLeft() throws { let s = try listen(RouteLibrary.centralPark, .summer, at: 3150); let w = try XCTUnwrap(s.water); XCTAssertLessThan(w.x, 0); XCTAssertLessThan(simd_length(w), 90); XCTAssertGreaterThan(s.trees, 0.2) }
    func testTheCrowdStandsAtTheStart() throws { let s = try listen(RouteLibrary.chattanooga, .spring, at: 60), q = try listen(RouteLibrary.chattanooga, .summer, at: 60); XCTAssertGreaterThan(s.left.cheer + s.right.cheer + s.left.talk + s.right.talk, 0.3); XCTAssertEqual(q.left.cheer + q.right.cheer, 0, accuracy: 0.05) }
    func testWoodsAreThickerThanDesert() throws { func trees(_ b: Biome) throws -> Float { let r = try XCTUnwrap(RouteLibrary.all.first { $0.biome == b }); return try [0.3, 0.5, 0.7].map { try listen(r, .summer, at: r.length * $0).trees }.reduce(0, +) / 3 }; XCTAssertGreaterThan(try trees(.forest), try trees(.desert) + 0.2) }
}
