import Testing
import Foundation
@testable import RideCore

/// A ride is somebody's hours. Each of these is a way to lose one, and none of them may.
@Suite struct KeepingTests {
    let road = RouteLibrary.all[0], fm = FileManager.default
    func home() -> URL { fm.temporaryDirectory.appending(path: "keeping-\(UUID().uuidString)") }
    func ride(_ n: Int, from: Int = 0) -> [RideSample] { (from..<from + n).map { RideSample(t: Double($0), power: 150 + Double($0 % 40), heartRate: 130, cadence: 88, speed: 8, distance: Double($0) * 8, elevation: 100 + Double($0 % 90)) } }
    func with(_ f: (RideStore, URL) throws -> Void) throws { let u = home(); defer { try? fm.removeItem(at: u) }; try f(RideStore(root: u), u) }
    func begin(_ s: RideStore, _ date: Date = .now, at: Double = 0) -> RideStore.Journal { s.beginJournal(date: date, title: "Hours", route: road, workoutID: nil, profile: .init(), startOffset: at) }
    func journals(_ u: URL) -> [URL] { ((try? fm.contentsOfDirectory(at: u.appending(path: "Journals"), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jsonl" } }

    @Test func recoveryBringsBackEverythingNotOnlySeconds() throws { try with { s, u in
        let when = Date(timeIntervalSince1970: 1_780_000_000), j = begin(s, when, at: 1200)
        for (i, x) in ride(300).enumerated() { j.append(x); if i == 99 { j.lap(at: 100); j.found("lighthouse") } }; j.segment(.init(segment: "a", name: "Climb", seconds: 60, watts: 250)); j.close(discard: false)
        let r = try #require(s.recoverJournals(resolve: RouteLibrary.find).rides.first); #expect(r.id == j.id && r.date == when && r.seconds == 300 && r.startOffset == 1200 && r.found == ["lighthouse"] && r.segments.count == 1 && r.routeID == road.id)
        #expect(s.samples(r.id).count == 300); #expect(journals(u).isEmpty); #expect(fm.fileExists(atPath: s.fitURL(r.id).path)) } }

    @Test func aRideBeingRiddenIsLeftAlone() throws { try with { s, u in
        let j = begin(s); ride(120).forEach(j.append); j.flush(); let other = try RideStore(root: u)
        #expect(other.recoverJournals(resolve: RouteLibrary.find).rides.isEmpty); #expect(journals(u).count == 1); j.close(discard: false); #expect(other.recoverJournals(resolve: RouteLibrary.find).rides.count == 1) } }

    @Test func damageCostsOnlyWhatItTouched() throws { try with { s, u in
        // The first line gone, rubbish in the middle, a torn end.
        let j = begin(s); ride(200).forEach(j.append); j.close(discard: false); var l = try Data(contentsOf: j.url).split(separator: 10).map { Data($0) }; l[0] = Data("{\"id\":\"9".utf8); l[50] = Data([0, 255, 1, 7]); l[51] = Data(); l[200] = l[200].prefix(20)
        try Data(l.joined(separator: [10])).write(to: j.url); let r = try #require(s.recoverJournals(resolve: RouteLibrary.find).rides.first); #expect(r.seconds == 197); #expect(r.id == j.id); #expect(s.samples(r.id).last?.t == 198) } }

    @Test func whatCannotBeReadIsKept() throws { try with { s, u in
        var g = SplitMix64(seed: 4); let junk = Data((0..<20_000).map { _ in UInt8(truncatingIfNeeded: g.next()) }); try junk.write(to: u.appending(path: "Journals/\(UUID().uuidString).jsonl")); try Data().write(to: u.appending(path: "Journals/\(UUID().uuidString).jsonl"))
        let r = s.recoverJournals(resolve: RouteLibrary.find); #expect(r.rides.isEmpty && r.kept.count == 1); #expect(try Data(contentsOf: r.kept[0]) == junk) } }

    @Test func aSavedRideDoesNotComeBackTwice() throws { try with { s, u in
        let when = Date(timeIntervalSince1970: 1_780_000_000), j = begin(s, when), x = ride(100); x.forEach(j.append); j.close(discard: false); try s.save(.init(id: j.id, date: when, title: "Hours", route: road, workoutID: nil, samples: x, profile: .init()), samples: x, laps: [], profile: .init(), route: road)
        #expect(s.recoverJournals(resolve: RouteLibrary.find).rides.isEmpty); #expect(s.loadAll().count == 1 && journals(u).isEmpty) } }

    @Test func aJournalThatCrashesTheAppIsSetAsideNotRetriedForEver() throws { try with { s, u in
        let j = begin(s); ride(100).forEach(j.append); j.close(discard: false); try "1".write(to: j.url.appendingPathExtension("tried"), atomically: true, encoding: .utf8); let a = s.recoverJournals(resolve: { _ in Issue.record("asked for the road again"); return nil }); #expect(a.rides.count == 1 && a.rides[0].routeID == road.id)
        let k = begin(s, .now.addingTimeInterval(500)); ride(100).forEach(k.append); k.close(discard: false); try "2".write(to: k.url.appendingPathExtension("tried"), atomically: true, encoding: .utf8); #expect(s.recoverJournals(resolve: RouteLibrary.find).kept.count == 1) } }

    @Test func theJournalOutlivesItsOwnFile() throws { try with { s, u in
        let j = begin(s); ride(80).forEach(j.append); j.flush(); try fm.removeItem(at: u.appending(path: "Journals")); ride(80, from: 80).forEach(j.append); #expect(j.flush()); j.close(discard: false); #expect(s.recoverJournals(resolve: RouteLibrary.find).rides.first?.seconds == 160) } }

    @Test func aFolderThatRefusesIsToldAndTriedAgain() throws { try with { s, u in
        let dir = u.appending(path: "Journals"), said = Said(); try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path); let j = begin(s); j.onTrouble = { said.add($0) }; ride(90).forEach(j.append); #expect(!j.flush()); #expect(said.all.count == 1 && said.all[0] != nil)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path); #expect(j.flush()); #expect(said.all.last == .some(nil)); j.close(discard: false); #expect(s.recoverJournals(resolve: RouteLibrary.find).rides.first?.seconds == 90) } }
    final class Said: @unchecked Sendable { private let l = NSLock(); private var v: [String?] = []; func add(_ s: String?) { l.withLock { v.append(s) } }; var all: [String?] { l.withLock { v } } }

    @Test func aRideWithoutItsSummaryIsRebuilt() throws { try with { s, u in
        func make(_ k: Double) throws -> UUID { let x = ride(400), r = RideRecord(date: Date(timeIntervalSince1970: 1_780_000_000 + k), title: "R", route: road, workoutID: nil, samples: x, profile: .init()); try s.save(r, samples: x, laps: [], profile: .init(), route: road); return r.id }
        let a = try make(0), b = try make(9000), c = try make(18_000); try Data("{\"id\":".utf8).write(to: s.folder(a).appending(path: "ride.json")); try fm.removeItem(at: s.folder(b).appending(path: "ride.json")); try fm.removeItem(at: s.folder(b).appending(path: "samples.json")); try Data([1, 2]).write(to: s.folder(c).appending(path: "samples.json"))
        let all = s.loadAll(); #expect(all.count == 3); for id in [a, b, c] { #expect(all.first { $0.id == id }?.seconds == 400); #expect(s.samples(id).count == 400) }
        #expect(try fm.contentsOfDirectory(atPath: s.folder(a).path).contains { $0.hasPrefix("ride-damaged") }) } }

    @Test func impossibleNumbersNeverStopASave() throws { try with { s, _ in
        var x = ride(100); x[5].power = .nan; x[6].heartRate = .infinity; x[7].speed = -.infinity; x[8].elevation = 1e300; x[9].distance = .nan; x[10].grade = .nan; x[11].cadence = -5; var r = RideRecord(date: .now, title: "R", route: road, workoutID: nil, samples: x, profile: .init()); r.decoupling = .nan; r.tss = .infinity
        try s.save(r, samples: x, laps: [90..<500, 3..<3], profile: .init(), route: road); let b = try #require(s.loadAll().first); #expect(b.tss.isFinite && b.decoupling == nil && s.samples(r.id).count == 100); #expect(s.fit(b, route: road) != nil) } }

    @Test func aRideFromAnotherVersionStillOpens() throws { try with { s, u in
        let id = UUID(), d = u.appending(path: "Rides/\(id.uuidString)"); try fm.createDirectory(at: d, withIntermediateDirectories: true); try Data("{\"id\":\"\(id.uuidString)\",\"date\":\"2026-12-01T09:00:00Z\",\"title\":\"Old\",\"seconds\":3600,\"powerZones\":[1],\"curve\":\"?\",\"new\":{}}".utf8).write(to: d.appending(path: "ride.json"))
        let r = try #require(s.loadAll().first); #expect(r.title == "Old" && r.seconds == 3600 && r.powerZones.count == 7) } }

    @Test func settingsSurviveDamageAndNewFields() throws { try with { s, u in
        var p = RiderProfile(); p.ftp = 243; p.name = "Kim"; try s.keep(p, as: "profile"); #expect((s.setting("profile") as RiderProfile?)?.ftp == 243); try Data("{\"name\":".utf8).write(to: u.appending(path: "profile.json")); #expect((s.setting("profile") as RiderProfile?) == p); #expect(fm.fileExists(atPath: u.appending(path: "Kept/profile.json").path))
        let old = try JSONDecoder().decode(RiderProfile.self, from: Data("{\"name\":\"Kim\",\"ftp\":243,\"wPrime\":0,\"weightKg\":-4}".utf8)); #expect(old.name == "Kim" && old.ftp == 243 && old.wPrime >= 1000 && old.weightKg == 25)
        #expect(try JSONDecoder().decode(RideSettings.self, from: Data("{\"hillFeel\":0.3}".utf8)).hillFeel == 0.3) } }

    @Test func thereIsAlwaysSomewhereToKeepRides() throws {
        let no = home(), yes = home(); try Data().write(to: no); defer { try? fm.removeItem(at: no); try? fm.removeItem(at: yes) }
        let a = RideStore.open([no, yes]); #expect(a.store.root == yes && a.problem != nil); #expect(RideStore.open([yes]).problem == nil); let b = RideStore.open([no]); #expect(b.problem != nil); try? fm.removeItem(at: b.store.root)
    }
    @Test func namesFromOutsideStayInTheirFolder() throws { try with { s, u in
        for n in ["../../evil", "/etc/x", "..", "", String(repeating: "é", count: 900), "a\u{0}b"] { try s.saveWorkout(.init(id: n, name: "W", category: .custom, blocks: [.init([.init(60, .power(0.5))])])); try s.saveRouteFile(Data("x".utf8), name: n, ext: "gpx", biome: .alpine) }
        #expect(try Set(fm.contentsOfDirectory(atPath: u.path)).subtracting(["Rides", "Journals", "Ghosts", "Routes", "Workouts"]).isEmpty); #expect(s.workouts().count >= 5); #expect(s.importedRoutes().isEmpty) } }
    @Test func twoChangesToOneRideBothStay() throws { try with { s, _ in
        let x = ride(100), r = RideRecord(date: .now, title: "R", route: road, workoutID: nil, samples: x, profile: .init()); try s.save(r, samples: x, laps: [], profile: .init(), route: road); try s.change(r.id) { $0.feel = 4 }; try s.change(r.id) { $0.stravaID = 77 }; let b = s.record(r.id); #expect(b?.feel == 4 && b?.stravaID == 77) } }
    /// Eight hours in the saddle, cut off at the end, all of it back.
    @Test func aVeryLongRideComesBackWhole() throws { try with { s, u in
        let j = begin(s), r = RideSession(route: road, profile: .init()); r.onSample = { j.append($0) }; r.onLap = { j.lap(at: $0) }; for i in 0..<(8 * 3600 * 2) { r.tick(0.5, SensorFrame(power: 160 + Double(i % 50), cadence: 88, heartRate: 135)); if i % 7200 == 7199 { r.markLap() } }; j.close(discard: false)
        let t = Date(), b = try #require(s.recoverJournals(resolve: RouteLibrary.find).rides.first); #expect(b.seconds >= 8 * 3600 - 1); #expect(s.samples(b.id).count == r.samples.count && Date().timeIntervalSince(t) < 20); #expect(try FIT.decode(Data(contentsOf: s.fitURL(b.id))).samples.count == r.samples.count) } }
}
