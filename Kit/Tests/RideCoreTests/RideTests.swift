import Testing
import Foundation
@testable import RideCore

@Suite struct RideTests {
    var profile: RiderProfile { var p = RiderProfile(); p.ftp = 174; p.weightKg = 78; p.maxHR = 195; p.restHR = 56; return p }
    func run(_ s: RideSession, _ seconds: Double, hz: Double = 30, _ f: (Double) -> SensorFrame) { for i in 0..<Int(seconds * hz) { s.tick(1 / hz, f(Double(i) / hz)) } }

    @Test func workoutRunsAndRecords() {
        let w = WorkoutLibrary.find("endurance-45")!
        let s = RideSession(route: RouteLibrary.find("millfield")!, profile: profile, workout: w)
        run(s, w.duration, hz: 10) { _ in SensorFrame(power: s.targetWatts ?? 100, cadence: 88, heartRate: 140) }
        #expect(s.player!.isFinished)
        #expect(abs(Double(s.samples.count) - w.duration) <= 2)
        #expect(abs(s.metrics.tss - w.plannedLoad.tss) < 4)
        #expect(s.distance > 15_000)
    }

    @Test func autoPauseStopsTheClockAndErgReturnsEasily() {
        let s = RideSession(route: RouteLibrary.find("millfield")!, profile: profile, workout: WorkoutLibrary.find("ss-3x12")!)
        run(s, 660) { _ in SensorFrame(power: 120, cadence: 88) }
        let before = s.player!.totalElapsed
        run(s, 60) { _ in SensorFrame(power: 0, cadence: 0) }
        #expect(s.isAutoPaused)
        #expect(s.player!.totalElapsed - before < 3.5)
        s.tick(0.03, SensorFrame(power: 20, cadence: 40))
        guard case .erg(let first) = s.command else { Issue.record("ERG should be on"); return }
        #expect(first < 80)
        run(s, 7) { _ in SensorFrame(power: 60, cadence: 75) }
        guard case .erg(let w) = s.command else { return }
        #expect(abs(w - 0.9 * 174) < 2, "back on target though the rider never exceeded 60 W")
    }

    @Test func togglingModesNeverGetsStuck() {
        let s = RideSession(route: RouteLibrary.find("harbour-loop")!, profile: profile)
        run(s, 20) { _ in SensorFrame(power: 151, cadence: 85) }
        s.setMode(.erg)
        #expect(s.manualTarget == 150)
        run(s, 8) { _ in SensorFrame(power: 70, cadence: 85) }
        #expect(s.command == .erg(watts: 150))
        s.setMode(.slope); s.tick(0.03, SensorFrame(power: 70, cadence: 85))
        if case .erg = s.command { Issue.record("slope mode must release ERG") }
    }

    @Test func manualShiftTurnsAutoOffAndChangesLoadThisFrame() {
        let s = RideSession(route: RouteLibrary.find("millfield")!, profile: profile)
        run(s, 5) { _ in SensorFrame(power: 150, cadence: 85) }
        guard case .simulation(let a, _, _) = s.command else { return }
        s.shift(2); s.tick(1 / 60, SensorFrame(power: 150, cadence: 85))
        guard case .simulation(let b, _, _) = s.command else { return }
        #expect(b > a); #expect(!s.settings.autoShift)
    }

    @Test func routesAreRideable() {
        for r in RouteLibrary.all + (0..<40).map({ RouteLibrary.generated(seed: 20260000 + $0) }) {
            let g = r.grades.map(abs).max()!
            #expect(g < 0.16, "\(r.name) hits \(g)")
            #expect(r.length > 3500)
            if r.isLoop { #expect(abs(r.positions[0].y - r.positions.last!.y) < 1) }
            let bend = stride(from: 0.0, to: r.length, by: 10).map { abs(r.curvature(along: $0)) }.max()!
            if bend >= 0.05 { Issue.record("\(r.id) \(r.name) bend \(bend)") }
        }
    }
    @Test func outAndBackTurnsRound() {
        let r = RouteLibrary.find("col-de-la-borne")!
        #expect(r.locate(r.length + 100).reversed)
        #expect(abs(r.locate(r.length + 100).along - (r.length - 100)) < 0.001)
        #expect(r.grade(ridden: r.length * 0.5) > 0); #expect(r.grade(ridden: r.length * 1.5) < 0)
    }
    @Test func dailyRouteIsSharedAndChanges() {
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(RouteLibrary.daily(d).positions == RouteLibrary.daily(d).positions)
        #expect(RouteLibrary.daily(d).id != RouteLibrary.daily(d.addingTimeInterval(86400)).id)
        #expect(RouteLibrary.find(RouteLibrary.daily(d).id)!.length == RouteLibrary.daily(d).length)
    }

    @Test func fitRoundTrip() throws {
        var s: [RideSample] = []
        for i in 0..<300 { s.append(.init(t: Double(i), power: Double(150 + i % 40), heartRate: 130, cadence: 88, speed: 9, distance: Double(i) * 9, elevation: 100 + Double(i) * 0.2, grade: 0.02, balance: 0.49)) }
        let d = Date(timeIntervalSince1970: 1_790_000_000)
        let a = try FIT.decode(FIT.encode(start: d, samples: s, laps: [0..<150, 150..<300], profile: profile))
        #expect(a.samples.count == 300); #expect(a.sport == 2); #expect(a.start == d)
        #expect(a.samples[77].power == s[77].power); #expect(a.samples[77].heartRate == 130)
        #expect(abs(a.samples[200].distance - 1800) < 0.01); #expect(abs(a.samples[200].elevation - 140) < 0.11)
    }
    /// The uploaded track must match the road: every recorded point within a metre, and
    /// the length measured on the map within 0.3 % of the distance shown in the app.
    @Test func mapMatchesTheRoad() throws {
        func haversine(_ a: GeoPoint, _ b: GeoPoint) -> Double {
            let k = GeoPoint.metresPerDegreeLat(a.lat), l = GeoPoint.metresPerDegreeLon(a.lat)
            return (pow((a.lat - b.lat) * k, 2) + pow((a.lon - b.lon) * l, 2)).squareRoot()
        }
        for r in RouteLibrary.all {
            let s = RideSession(route: r, profile: profile)
            run(s, 1500, hz: 5) { _ in SensorFrame(power: 220, cadence: 85) }
            let fit = try FIT.decode(FIT.encode(start: .now, samples: s.samples, profile: profile, geo: { r.geoPoint(along: r.locate($0.distance).along) }))
            var map = 0.0, worst = 0.0
            for i in fit.geo.indices {
                worst = max(worst, haversine(fit.geo[i]!, r.geoPoint(along: r.locate(s.samples[i].distance).along)))
                if i > 0 { map += haversine(fit.geo[i - 1]!, fit.geo[i]!) }
            }
            #expect(worst < 1)
            #expect(abs(map - s.samples.last!.distance) / map < 0.003, "\(r.name)")
        }
    }
    @Test func importedRoadKeepsRealCoordinates() throws {
        let pts = (0..<200).map { (GeoPoint(lat: 35.05 + Double($0) * 0.0002, lon: -85.31 + sin(Double($0) / 20) * 0.002), Optional(200.0)) }
        let r = try RouteImport.route(points: pts, name: "x", biome: .farmland)
        let mid = r.geoPoint(along: r.length / 2)
        #expect(pts.contains { abs($0.0.lat - mid.lat) < 0.0002 && abs($0.0.lon - mid.lon) < 0.0003 })
    }

    @Test func fitRejectsJunk() { #expect(throws: (any Error).self) { try FIT.decode(Data(repeating: 7, count: 99)) } }

    @Test func zwoRoundTrip() throws {
        let xml = """
        <workout_file><name>T &amp; D</name><description>d</description><workout>
        <Warmup Duration="600" PowerLow="0.4" PowerHigh="0.7"/>
        <IntervalsT Repeat="4" OnDuration="240" OffDuration="180" OnPower="1.1" OffPower="0.5" Cadence="95"><textevent timeoffset="0" message="Go"/></IntervalsT>
        <FreeRide Duration="60"/><Cooldown Duration="300" PowerLow="0.6" PowerHigh="0.4"/></workout></workout_file>
        """
        let w = try WorkoutFile.load(Data(xml.utf8), filename: "a.zwo", ftp: 200)
        #expect(w.name == "T & D"); #expect(w.duration == 600 + 4 * 420 + 60 + 300); #expect(w.flattened.count == 11)
        #expect(w.flattened.last!.target == .ramp(from: 0.6, to: 0.4)); #expect(w.flattened[1].note == "Go")
        let again = try WorkoutFile.load(Data(WorkoutFile.zwo(w).utf8), filename: "b.zwo", ftp: 200)
        #expect(again.duration == w.duration); #expect(again.flattened.map(\.target) == w.flattened.map(\.target))
    }
    @Test func ergAndMrc() throws {
        let erg = "[COURSE HEADER]\nFTP=250\nMINUTES WATTS\n[END COURSE HEADER]\n[COURSE DATA]\n0\t125\n5\t125\n5\t250\n10\t250\n[END COURSE DATA]"
        let w = try WorkoutFile.load(Data(erg.utf8), filename: "x.erg", ftp: 200)
        #expect(w.flattened.map(\.target) == [.power(0.5), .power(1.0)])
    }
    @Test func builtInWorkoutsAreSane() {
        #expect(Set(WorkoutLibrary.all.map(\.id)).count == WorkoutLibrary.all.count)
        for w in WorkoutLibrary.all { #expect((1200...6000).contains(w.duration), "\(w.name)"); #expect(w.plannedLoad.intensity < 1.1) }
        for m in stride(from: 20.0, through: 120, by: 10) { for c in WorkoutCategory.allCases where c != .custom && c != .test {
            let w = WorkoutLibrary.make(minutes: m, focus: c); #expect(abs(w.duration / 60 - m) < 1.1, "\(c) \(m) gave \(w.duration / 60)")
        } }
    }

    @Test func crashRecovery() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try RideStore(root: dir)
        let j = store.beginJournal(date: .now, title: "Ride", route: RouteLibrary.find("harbour-loop")!, workoutID: nil, profile: profile)
        for i in 0..<120 { j.append(.init(t: Double(i), power: 180, speed: 8, distance: Double(i) * 8)) }
        #expect(j.flush())
        // Simulate dying halfway through a write.
        let h = try FileHandle(forWritingTo: j.url); try h.seekToEnd(); try h.write(contentsOf: Data("{\"t\":120,\"pow".utf8)); try h.close(); j.close(discard: false)
        let r = store.recoverJournals(resolve: RouteLibrary.find).rides
        try #require(r.count == 1); #expect(r[0].seconds == 120)
        #expect(store.loadAll().count == 1); #expect(try FIT.decode(Data(contentsOf: store.fitURL(r[0].id))).samples.count == 120)
        #expect(store.recoverJournals(resolve: RouteLibrary.find).rides.isEmpty)
    }
    @Test func segmentsAreTimed() {
        let r = RouteLibrary.find("col-de-la-borne")!
        #expect(r.segments.contains { $0.kind == .climb })
        let s = RideSession(route: r, profile: profile, startOffset: r.segments.first { $0.kind == .climb }!.start - 50)
        run(s, 3600, hz: 5) { _ in SensorFrame(power: 320, cadence: 80) }
        #expect(s.segmentResults.count >= 1); #expect(abs((s.segmentResults.first?.watts ?? 0) - 320) < 0.5)
    }
    @Test func partnerWaits() {
        let s = RideSession(route: RouteLibrary.find("blackwood")!, profile: profile)
        s.partners = [PacePartner(id: "p", name: "P", wattsPerKg: 3, distance: 6, lane: 1.7, kit: .init(), staysWithYou: true)]
        run(s, 900, hz: 10) { _ in SensorFrame(power: 130, cadence: 80) }
        #expect(abs(s.partners[0].distance - s.position) < 45)
        #expect(s.draft < 1)
    }
    @Test func tickIsCheap() {
        let s = RideSession(route: RouteLibrary.find("river-and-ridge")!, profile: profile, workout: WorkoutLibrary.find("th-2x20")!)
        let c = ContinuousClock(); let n = 20_000
        let t = c.measure { for _ in 0..<n { s.tick(1 / 60, SensorFrame(power: 180, cadence: 88, heartRate: 150)) } }
        #expect(t / n < .microseconds(200))
    }
}
