import Testing
import Foundation
import simd
@testable import RideCore

/// Whatever comes in, the app stays up.
@Suite struct SafetyTests {
    @Test func strangeNumbersBecomeIntegersQuietly() {
        for x in [Double.nan, .infinity, -.infinity, 1e300, -1e300] { _ = Int(x); _ = Int64(x); _ = UInt64(x); _ = UInt32(x); _ = UInt16(x); _ = UInt8(x); _ = Int8(x); _ = Int(Float(x)); _ = UInt8(Float(x)); _ = UInt32(Float(x)) }
        #expect(Int(Double.nan) == 0); #expect(Int(Double.infinity) + 10 > 1_000_000); #expect(Int(-Double.infinity) < 0); #expect(UInt64(-1.0) == 0); #expect(UInt8(300.0) == 255); #expect(UInt8(-4.0) == 0); #expect(Int(-7.9) == -7); #expect(Int(7.9) == 7); #expect([1.5, .nan].map { Int($0) } == [1, 0])
    }

    func noise(_ g: inout SplitMix64, _ n: Int) -> Data { Data((0..<n).map { _ in UInt8(truncatingIfNeeded: g.next()) }) }
    /// A good file with a few bytes changed gets further into a reader than plain noise.
    func bent(_ d: Data, _ g: inout SplitMix64) -> Data { var b = [UInt8](d); guard !b.isEmpty else { return d }; for _ in 0..<Int(g.range(1, 9)) { b[Int(g.next() % UInt64(b.count))] = UInt8(truncatingIfNeeded: g.next()) }; if g.next() % 4 == 0 { b.removeLast(Int(g.next() % UInt64(b.count))) }; return Data(b) }

    @Test func readersTakeAnything() throws {
        var g = SplitMix64(seed: 99); let road = RouteLibrary.all[0], x = (0..<40).map { RideSample(t: Double($0), power: 200, distance: Double($0) * 8) }
        let fit = FIT.encode(start: .now, samples: x, profile: .init()) { road.geoPoint(along: $0.distance) }, zwo = Data(WorkoutFile.zwo(WorkoutLibrary.all[3]).utf8), erg = Data("[COURSE HEADER]\nFTP = 200\nMINUTES WATTS\n[COURSE DATA]\n0 100\n5 200\n5 nan\n10 inf\n1e400 5\n[END COURSE DATA]".utf8)
        let gpx = Data(("<gpx><trk><name>R</name><trkseg>" + (0..<60).map { "<trkpt lat=\"\(46 + Double($0) * 0.0005)\" lon=\"7.\($0 + 10)\"><ele>\(500 + $0)</ele></trkpt>" }.joined() + "</trkseg></trk></gpx>").utf8)
        for i in 0..<1500 { let n = noise(&g, Int(g.next() % 300)); for d in [n, bent(fit, &g)] { _ = try? FIT.decode(d) }
            if i % 5 == 0 { for (d, f) in [(bent(zwo, &g), "a.zwo"), (bent(erg, &g), "a.erg"), (n, "a.zwo"), (n, "a.mrc")] { if let w = try? WorkoutFile.load(d, filename: f, ftp: 200) { _ = w.plannedLoad; _ = WorkoutFile.zwo(w) } }; if i % 50 == 0 { _ = try? RouteImport.gpx(bent(gpx, &g), name: "a", biome: .forest) } } }
    }
    @Test func workoutsFromOutsideAreCutToSize() throws {
        let w = try WorkoutFile.load(Data("<workout_file><workout><IntervalsT Repeat=\"1e18\" OnDuration=\"nan\" OffDuration=\"inf\" OnPower=\"nan\" OffPower=\"-1e300\" Cadence=\"1e99\"/><SteadyState Duration=\"1e300\" Power=\"nan\"/><SteadyState Duration=\"60\" Power=\"0.7\" Cadence=\"nan\"/></workout></workout_file>".utf8), filename: "x.zwo", ftp: 200)
        #expect(w.duration.isFinite && w.duration <= 86_400 && w.flattened.count <= 3000 && w.plannedLoad.tss.isFinite)
        let big = Workout(name: "x", category: .custom, blocks: [.init([.init(1, .free)], repeats: .max), .init([], repeats: 5)]); #expect(big.flattened.count == 500); #expect(WorkoutLibrary.all.allSatisfy { $0.sound == $0 })
    }
    @Test func roadsFromOutsideAreCheckedFirst() throws {
        func t(_ p: [(Double, Double, Double)]) throws -> Route { try RouteImport.route(points: p.map { (GeoPoint(lat: $0.0, lon: $0.1), $0.2) }, name: "x", biome: .coast) }
        let ok = (0..<50).map { (46 + Double($0) * 0.001, 7.0, 400.0) }
        #expect(throws: RouteImport.ImportError.self) { try t(ok + [(-46, 170, 0)]) }; #expect(throws: RouteImport.ImportError.self) { try t(ok.map { (.nan, $0.1, $0.2) }) }; #expect(throws: RouteImport.ImportError.self) { try t([]) }
        let r = try t([(.infinity, 0, 0)] + ok.enumerated().map { ($1.0, $1.1, $0 == 9 ? .nan : $0 == 12 ? 1e9 : $1.2) } + [(90, 0, 0)]); #expect(r.length > 4000 && r.ascent < 5 && r.positions.allSatisfy { simd_length($0).isFinite })
        for p in [[], [.zero], [.zero, .zero, .zero], [SIMD3(.nan, 0, 0), .zero]] as [[SIMD3<Double>]] { for loop in [true, false] { let r = Route(id: "x", name: "x", biome: .coast, seed: 1, isLoop: loop, path: p); for d in [0, -50, 1e9, .nan, .infinity] { #expect(simd_length(r.position(along: r.locate(d).along)).isFinite && simd_length(r.tangent(along: d)).isFinite); _ = r.grade(ridden: d); _ = r.geoPoint(along: d); _ = r.lap(d) }; _ = r.profile(samples: 9) } }
        #expect(Route.trace([], name: "x").length > 0)
    }
    @Test func aRideWithMadSensorsKeepsGoing() {
        var g = SplitMix64(seed: 12); let odd: [Double?] = [nil, .nan, .infinity, -.infinity, -1, 0, 1e300, 65535, 1e-300, 200, 90]; func p() -> Double? { odd[Int(g.next() % UInt64(odd.count))] }
        for w in [nil, WorkoutLibrary.all.first { $0.category == .heartRate }, WorkoutLibrary.all.first { $0.category == .vo2 }] {
            var q = RiderProfile(); q.ftp = .nan; q.weightKg = 0; q.wPrime = 0; q.maxHR = 0; let s = RideSession(route: RouteLibrary.all[1], profile: q, workout: w, startOffset: .nan); s.partners = [PacePartner(id: "p", name: "P", wattsPerKg: 3, distance: 6, lane: 1, kit: .init(), staysWithYou: true)]
            for i in 0..<6000 { s.tick([0.1, 0.016, 1, -1, 0, .nan, .infinity, 1e9][Int(g.next() % 8)], SensorFrame(power: p(), altPower: p(), cadence: p(), heartRate: p(), balance: p(), wheelKph: p()))
                switch g.next() % 60 { case 0: s.setMode(s.mode == .erg ? .slope : .erg); case 1: s.shift(Int(g.next() % 60) - 30); case 2: s.adjustTarget(p() ?? 5); case 3: s.skipStep(); case 4: s.previousStep(); case 5: s.markLap(); case 6: s.pause(); case 7: s.resume(); case 8: s.extendStep(p() ?? 30); case 9: s.others = [(p() ?? 0, p() ?? 0)]; default: break }
                if i % 500 == 0 { #expect(s.position.isFinite && s.speed.isFinite && s.metrics.tss.isFinite) } }
            if let b = s.samples.first(where: { $0 != $0.sound }) { Issue.record("\(b)") }; s.finish(); #expect(s.samples.count > 100 && s.samples.allSatisfy { $0 == $0.sound }); if case .erg(let w) = s.command { #expect(w.isFinite) }
            let r = RideRecord(date: .distantPast, title: "x", route: s.route, workoutID: nil, samples: s.samples, profile: q); _ = Atlas(rides: [r]); _ = Form(rides: [r]); _ = Rhythm(rides: [r], goal: 3); _ = Duel.pastYou([r]) }
    }
    /// Back to a heart-rate step after one in watts used to stop the app.
    @Test func backIntoAHeartRateStep() {
        let w = Workout(name: "x", category: .heartRate, blocks: [.init([.init(300, .heartRate(low: 0.6, high: 0.7)), .init(300, .power(0.6))])]), s = RideSession(route: RouteLibrary.all[0], profile: .init(), workout: w)
        func go(_ n: Int) { for _ in 0..<n { s.tick(0.1, SensorFrame(power: 120, cadence: 85, heartRate: 130)) } }; go(300); s.skipStep(); go(20); s.previousStep(); go(300); #expect(s.player?.index == 0 && s.heartSignal != nil && s.targetWatts != nil)
    }
}
