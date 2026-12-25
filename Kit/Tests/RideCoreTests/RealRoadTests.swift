import Foundation
import Testing
import simd
@testable import RideCore

/// Real roads have to be right, not only pretty.
@Suite struct RealRoadTests {
    let park = RouteLibrary.centralPark
    func metres(_ a: GeoPoint, _ b: GeoPoint) -> Double { let r = Double.pi / 180, h = pow(sin((b.lat - a.lat) * r / 2), 2) + cos(a.lat * r) * cos(b.lat * r) * pow(sin((b.lon - a.lon) * r / 2), 2); return 2 * 6_371_008.8 * asin(sqrt(h)) }

    /// 6.1 miles is what signs, clubs and bike computers say. Climbing on the club sheet is about 100 m.
    @Test func parkHasItsRealLengthAndClimbing() {
        #expect(abs(park.length / 1609.344 - 6.07) < 0.03); #expect((95...112).contains(park.ascent)); #expect(park.isLoop && park.isReal)
        let g = park.geo!, along = zip(g, g.dropFirst() + [g[0]]).reduce(0) { $0 + metres($1.0, $1.1) }; #expect(abs(along - park.length) < park.length * 0.004, "\(along) m on the globe")
        #expect(abs(park.grades.map(abs).max()! - 0.055) < 0.012)
        func rise(_ id: String) -> (Double, Double) { let s = park.segments.first { $0.id == id }!; let up = park.elevation(along: s.end) - park.elevation(along: s.start); return (up, up / (s.end - s.start)) }
        let cat = rise("central-park-cat"), harlem = rise("central-park-harlem"); #expect((14...20).contains(cat.0) && (0.034...0.048).contains(cat.1), "Cat Hill \(cat)"); #expect((18...26).contains(harlem.0) && (0.034...0.050).contains(harlem.1), "Harlem Hill \(harlem)")
        for i in park.positions.indices { let a = park.positions[i], b = park.positions[(i + 1) % park.positions.count]; #expect(simd_distance(a, b) < Route.spacing * 1.2) }
    }
    /// One lap at a steady 200 W: every joule that goes in must come out as air, tyres, chain or speed, and distance must be the road that passed.
    @Test func aLapKeepsItsEnergy() {
        var p = RiderProfile(); p.weightKg = 72; let s = RideSession(route: park, profile: p, airDensity: Season.summer.airDensity(hour: 9)), ph = s.physics; var time = 0.0, air = 0.0, roll = 0.0, v2 = 0.0
        while s.distance < park.length, time < 3000 { let v = s.speed; s.tick(1 / 60, SensorFrame(power: 200, cadence: 90)); time += 1 / 60; let g = atan(park.grade(ridden: s.position)); air += 0.5 * ph.airDensity * ph.cda * v * v * v / 60; roll += ph.crr * ph.mass * 9.81 * cos(g) * v / 60; v2 = v }
        let work = 200 * time * ph.drivetrainEfficiency, kinetic = 0.5 * (ph.mass + ph.wheelInertiaMass) * v2 * v2, out = air + roll + kinetic; #expect(abs(out - work) < work * 0.025, "in \(work), out \(out)")
        #expect((1000...1200).contains(time), "\(time) s"); #expect(abs(s.distance - park.length) < 1)
    }
    /// Cold air is heavier, so the same watts give a little less speed. The sun rises when the almanac says.
    @Test func seasonsFollowTheAlmanac() {
        #expect(abs(Season.winter.airDensity(hour: 11) - 1.29) < 0.02 && abs(Season.summer.airDensity(hour: 15) - 1.165) < 0.02)
        let known: [Season: (Double, Double)] = [.spring: (6.2, 19.65), .summer: (5.55, 20.47), .autumn: (6.58, 16.75), .winter: (7.15, 17.12)]; for (s, (up, down)) in known { #expect(abs(s.sunrise - up) < 0.1 && abs(s.sunset - down) < 0.1, "\(s) \(s.sunrise) \(s.sunset)"); #expect(s.lookHours == s.lookHours.sorted()) }
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; let d = c.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 3))!; #expect(Season.now(d).season == .winter && abs(Season.now(d).hour - 22) < 0.01)
    }
    /// The ride from the car park at the bridge to Nyack Beach and back. Watches on this road say 65 km and about 600 m.
    @Test func nineWIsTheRealRide() {
        let r = RouteLibrary.nineW, g = r.geo!; #expect(abs(r.length - 65_360) < 60); #expect((560...660).contains(r.ascent), "\(r.ascent) m"); #expect(r.isLoop && r.isReal && r.isOutAndBack); #expect(r.grades.map(abs).max()! < 0.10)
        #expect(metres(g[0], GeoPoint(lat: 40.8509, lon: -73.9629)) < 250, "starts at Fort Lee Historic Park"); let top = g.max { $0.lat < $1.lat }!; #expect(metres(top, GeoPoint(lat: 41.1205, lon: -73.9115)) < 400, "turns at Nyack Beach")
        let along = zip(g, g.dropFirst() + [g[0]]).reduce(0) { $0 + metres($1.0, $1.1) }; #expect(abs(along - r.length) < r.length * 0.004, "\(along) m on the globe")
        for i in r.positions.indices { let a = r.positions[i], b = r.positions[(i + 1) % r.positions.count]; #expect(simd_distance(a, b) < Route.spacing * 1.2) }
        // The stretches follow each other out and home again, and every metre has one.
        let k = r.stretches; #expect(k.first!.from == 0 && k.first!.index == 0 && k.last!.index == 0); for (a, b) in zip(k, k.dropFirst()) { #expect(a.from < b.from && abs(a.index - b.index) == 1) }; #expect(r.stretch(at: r.length + 10) == 0 && r.stretch(at: 32_600) == 6)
        for p in r.places { #expect((0..<1).contains(p.at)) }; for q in r.segments where q.kind == .climb { #expect(r.elevation(along: q.end) - r.elevation(along: q.start) > 18, "\(q.name)") }; #expect(Set(RouteLibrary.real.flatMap(\.places).map(\.id)).count == RouteLibrary.real.flatMap(\.places).count)
    }
}
