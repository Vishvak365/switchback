import Foundation
import Testing
@testable import RideCore

/// A person: heart rate follows power with a delay, a time constant and slow drift.
struct Person {
    var gain = 0.40, tau = 65.0, delay = 12, drift = 7.0, rest = 70.0, noise = 1.0, x = 0.0, t = 0.0, queue: [Double] = [], rng = SplitMix64(seed: 5)
    mutating func beat(_ w: Double) -> Double { queue.append(w); let u = queue.count > delay ? queue.removeFirst() : 0; x += (gain * u - x) / tau; t += 1; return (rest + x + drift * t / 3600 + rng.range(-noise, noise)).rounded() }
}
@Suite struct HeartTests {
    @Test(arguments: [(0.28, 50.0), (0.40, 65.0), (0.40, 95.0), (0.55, 65.0), (0.62, 80.0)]) func settlesWithoutSwinging(gain: Double, tau: Double) {
        var p = Person(gain: gain, tau: tau), g = HeartRateGovernor(startWatts: 120, ftp: 174); var hr: [Double] = [], w: [Double] = []
        for _ in 0..<2700 { let b = p.beat(g.watts); hr.append(b); w.append(g.update(bpm: b, low: 139, high: 149, dt: 1)) }
        let late = hr[720...]; #expect(late.filter { $0 >= 137 && $0 <= 151 }.count > Int(Double(late.count) * 0.95) || w.max()! >= 174 * 1.049); #expect(hr.max()! <= 154)
        let tail = Array(w[900...]); #expect(tail.max()! - tail.min()! < 45)   // It drifts down with the heart; it does not hunt.
        let steps = zip(tail, tail.dropFirst()).map { abs($1 - $0) }; #expect(steps.max()! < 1.3)
    }
    @Test func badSignalNeverMovesTheLoad() {
        var g = HeartRateGovernor(startWatts: 130, ftp: 174); for _ in 0..<200 { _ = g.update(bpm: 140, low: 135, high: 145, dt: 1) }; let w = g.watts
        for _ in 0..<60 { _ = g.update(bpm: nil, low: 135, high: 145, dt: 1) }; #expect(g.watts == w); #expect(g.signal == .missing)
        for _ in 0..<8 { _ = g.update(bpm: 88, low: 135, high: 145, cadence: 88, dt: 1) }; #expect(abs(g.watts - w) < 0.5); #expect(g.signal == .doubtful)
        for _ in 0..<30 { _ = g.update(bpm: 141, low: 135, high: 145, dt: 1) }; #expect(abs(g.watts - w) < 4)
    }
    @Test func gearsAreFoundFromSpeedAndCadence() {
        var s = GearSense(); func ride(_ r: Double, _ c: Double, _ k: Double) { for _ in 0..<Int(k * 4) { s.update(speedKph: r * c / 60 * 2.1 * 3.6, cadence: c, dt: 0.25) } }
        ride(48.0 / 17, 88, 3); #expect(s.gear?.text == "48×17"); ride(48.0 / 15, 84, 3); #expect(s.gear?.text == "48×15"); ride(35.0 / 28, 75, 3); #expect(s.gear?.text == "35×28")
        s.update(speedKph: 30, cadence: 0, dt: 1); #expect(s.gear?.text == "35×28")
    }
}
@Suite struct GameTests {
    let cal = { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }(), now = ISO8601DateFormatter().date(from: "2026-12-24T18:00:00Z")!
    func ride(_ daysAgo: Int, minutes: Int = 60, watts: Double = 130) -> RideRecord { var p = RiderProfile(); p.ftp = 174; return RideRecord(date: now.addingTimeInterval(-Double(daysAgo) * 86400), title: "t", route: nil, workoutID: nil, samples: (0..<minutes * 60).map { RideSample(t: Double($0), power: watts, speed: 8, distance: Double($0) * 8, elevation: 0, grade: 0, target: watts) }, profile: p) }
    // Thursday 24 December. This week started on the 21st.
    @Test func streakCountsWeeksAndCanBeMended() {
        let kept = [1, 2, 3, 8, 9, 10, 15, 16, 17].map { ride($0, minutes: 6) }; #expect(Rhythm(rides: kept, goal: 3, now: now, calendar: cal).count == 3)
        let short = [15, 16, 17, 8, 9].map { ride($0, minutes: 6) }, r = Rhythm(rides: short, goal: 3, now: now, calendar: cal); #expect(r.mendWith == 4); #expect(r.count == 1)
        let mended = short + [0, 1, 2, 3].map { ride($0, minutes: 6) }, m = Rhythm(rides: mended, goal: 3, now: now, calendar: cal); #expect(m.weeks.contains(.mended)); #expect(m.count == 3)
        let rested = [1, 2, 3, 15, 16, 17].map { ride($0, minutes: 6) }, week = cal.date(byAdding: .day, value: -7, to: cal.dateInterval(of: .weekOfYear, for: now)!.start)!; #expect(Rhythm(rides: rested, goal: 3, rest: [week], now: now, calendar: cal).count == 2)
    }
    @Test func duelIsAgainstYourOwnBestNotRawWatts() {
        let strong = WeekSummary(start: cal.dateInterval(of: .weekOfYear, for: now)!.start, rides: [ride(1, watts: 290), ride(30, watts: 300)], calendar: cal), light = WeekSummary(start: strong.start, rides: [ride(1, watts: 120), ride(30, watts: 100)], calendar: cal)
        let d = Duel(you: light, them: strong, opponent: "Friend"); #expect(d.rounds.first { $0.id == "punch" }!.side == .you); #expect(d.rounds.first { $0.id == "days" }!.side == .level); #expect(d.rounds.first { $0.id == "days" }!.need != nil)
        #expect(Duel.pastYou([ride(9), ride(16)], now: now, calendar: cal) != nil); #expect(Duel.pastYou([ride(1)], now: now, calendar: cal) == nil)
    }
    @Test func journeyFindsWhereYouAre() { let j = Journey.grandesAlpes, s = j.standing(totalKm: 340); #expect(s.last.name == "Col du Télégraphe" && s.next.name == "Col du Galibier"); #expect(j.standing(totalKm: 700 + 5).trip == 2); #expect(j.standing(totalKm: 0).last.name == "Thonon-les-Bains") }
    @Test func bunchIsQuiet() { var b = Bunch(seed: 3); #expect(b.say(.hello, at: 0) != nil); #expect(b.say(.strong, at: 60) == nil); #expect(b.say(.strong, at: 160) != nil) }
    @Test func oldKitFilesStillLoad() throws { let k = try JSONDecoder().decode(KitStyle.self, from: Data(#"{"jersey":255,"pattern":99,"legs":9}"#.utf8)); #expect(k.jersey == 255 && k.pattern == .classic && k.legs == 2) }
}
