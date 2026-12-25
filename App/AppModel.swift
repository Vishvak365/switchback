import GroupRide
import Observation
import RideCore
import SensorKit
import ShareKit
import SwiftUI

/// What the rider picked for the next ride.
struct RidePlan { var route: Route; var workout: Workout?; var hour = 9.5, cloud = 0.3, wet = 0.0; var bunch = true, ghost = true }
struct Preferences: Codable, Equatable {
    var goalDays = 3, view = RideView.Style.chase, hour: Double? = nil, cloud = 0.3, wet = 0.0, sound = true, volume = 0.7, bunch = true, drinkEvery = 12.0, relay = "", restWeeks: [Date] = [], sensors = SensorMemory(), ride = RideSettings(), quality = "auto", friend: FriendWeek? = nil, allRoads = false, showPlaces = true
    struct FriendWeek: Codable, Equatable { var name: String; var week: WeekSummary }
    init() {}
    init(from d: Decoder) throws { let c = try d.container(keyedBy: CodingKeys.self); func g<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decode(T.self, forKey: k) { v = x } }; g(.goalDays, &goalDays); g(.view, &view); g(.hour, &hour); g(.cloud, &cloud); g(.wet, &wet); g(.sound, &sound); g(.volume, &volume); g(.bunch, &bunch); g(.drinkEvery, &drinkEvery); g(.relay, &relay); g(.restWeeks, &restWeeks); g(.sensors, &sensors); g(.ride, &ride); g(.quality, &quality); g(.friend, &friend); g(.allRoads, &allRoads); g(.showPlaces, &showPlaces) }
}
enum Screen: Hashable { case home, atlas, workouts, garage, history, settings }

@MainActor @Observable final class AppModel {
    var screen = Screen.home; /// The road picked for the next ride. Nil means today's road.
    var road: Route?; var ride: RideModel?; var finished: Finished?; var showSensors = false; var problem: String?
    var profile: RiderProfile { didSet { save(profile, "profile"); hub.profile = profile } }
    var prefs: Preferences { didSet { save(prefs, "preferences") } }
    private(set) var atlas = Atlas(rides: [])
    private(set) var rides: [RideRecord] = []; private(set) var ownWorkouts: [Workout] = []; private(set) var ownRoutes: [Route] = []
    let store: RideStore, hub: SensorHub, riderID: String; @ObservationIgnored let radio: BluetoothScanner; @ObservationIgnored let wired: NetworkScanner; @ObservationIgnored var simulated: SimulatedTrainer?
    struct Finished { var record: RideRecord; var samples: [RideSample]; var route: Route; var fit: URL?; var news: [String] }

    /// What friends see until you type something else. Never leaves this device unless you ride with someone.
    private static var firstName: String {
        #if os(macOS)
        NSFullUserName().split(separator: " ").first.map(String.init) ?? "Rider"
        #else
        "Rider"
        #endif
    }
    init() {
        let base = ProcessInfo.processInfo.environment["SWITCHBACK_HOME"].map { URL(fileURLWithPath: $0) } ?? URL.applicationSupportDirectory.appending(path: "Switchback"); store = try! RideStore(root: base)
        func load<T: Decodable>(_ n: String) -> T? { (try? Data(contentsOf: base.appending(path: n + ".json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        let p: RiderProfile = load("profile") ?? { var p = RiderProfile(); p.name = AppModel.firstName; return p }(), f: Preferences = load("preferences") ?? .init(); profile = p; prefs = f; let d = UserDefaults.standard; riderID = ProcessInfo.processInfo.environment["SWITCHBACK_RIDER"] ?? d.string(forKey: "rider") ?? { let i = UUID().uuidString; d.set(i, forKey: "rider"); return i }()
        hub = SensorHub(profile: p, memory: f.sensors, clock: { ProcessInfo.processInfo.systemUptime * Rehearsal.rate + Rehearsal.skipped }); radio = BluetoothScanner(hub: hub); wired = NetworkScanner(hub: hub); hub.onMemoryChange = { [weak self] m in self?.prefs.sensors = m }
        _ = store.recoverJournals { RouteLibrary.find($0) }; reload(); if ProcessInfo.processInfo.environment["SWITCHBACK_DEMO"] == nil { radio.isScanning = true; wired.start() }
    }
    private func save<T: Encodable>(_ v: T, _ n: String) { try? JSONEncoder().encode(v).write(to: store.root.appending(path: n + ".json"), options: .atomic) }
    func reload() { rides = store.loadAll().sorted { $0.date > $1.date }; ownWorkouts = store.workouts(); ownRoutes = store.importedRoutes(); drawAtlas() }
    func drawAtlas() { atlas = Atlas(rides: rides, everythingOpen: prefs.allRoads) }
    func route(_ id: String?) -> Route? { id.flatMap { i in ownRoutes.first { $0.id == i } ?? RouteLibrary.find(i) } }
    func workout(_ id: String?) -> Workout? { id.flatMap { i in ownWorkouts.first { $0.id == i } ?? WorkoutLibrary.find(i) } }
    /// A trainer made of code, for trying the app without a bike.
    func useSimulatedTrainer() { guard simulated == nil else { return }; let s = SimulatedTrainer(profile: profile); simulated = s; hub.discovered(s, abilities: [.trainer, .power, .cadence, .heartRate]); hub.connect(s.id) }
    var isReady: Bool { hub.device(.trainer)?.state == .live || hub.device(.power)?.state == .live }

    // MARK: What today looks like
    var form: RideCore.Form { RideCore.Form(rides: rides) }
    var rhythm: Rhythm { Rhythm(rides: rides, goal: prefs.goalDays, rest: Set(prefs.restWeeks)) }
    var totalKm: Double { rides.reduce(0) { $0 + $1.distance } / 1000 }
    var thisWeek: WeekSummary { WeekSummary(start: Calendar.current.dateInterval(of: .weekOfYear, for: .now)!.start, rides: rides) }
    var duel: Duel? { let me = thisWeek; if let f = prefs.friend, Calendar.current.isDate(f.week.start, equalTo: me.start, toGranularity: .weekOfYear) { return Duel(you: me, them: f.week, opponent: f.name) }; return Duel.pastYou(rides).map { Duel(you: me, them: $0.0, opponent: $0.1) } }
    /// One session for the time you have and how you feel. How hard "hard" is depends on your form.
    func suggest(minutes: Double, feel: Int) -> (Workout, String) {
        let f = form, day = UInt64(Date.now.timeIntervalSince1970 / 86400), kinds: [WorkoutCategory] = feel == 0 ? [.recovery, .endurance] : feel == 1 ? [.endurance, .heartRate, .tempo] : [.threshold, .vo2, .tempo]; var k = kinds[Int(day) % kinds.count], why = ""
        let recentHard = rides.first { $0.intensity > 0.85 && Date.now.timeIntervalSince($0.date) < 36 * 3600 }
        if feel == 2, f.form < -25 { k = .tempo; why = "Eased back a step: you are carrying a lot of tiredness." } else if feel == 2, recentHard != nil { k = .tempo; why = "Eased back a step: you rode hard in the last day and a half." }
        if why.isEmpty { why = [WorkoutCategory.recovery: "Loosens the legs and costs nothing.", .endurance: "Builds the base everything else stands on.", .heartRate: "Your heart sets the load, so heat and tiredness are allowed for.", .tempo: "Strong but sustainable. You could speak in short sentences.", .threshold: "Close to the power you could hold for an hour.", .vo2: "A few minutes at a time, near your limit."][k] ?? "" }
        return (WorkoutLibrary.make(minutes: minutes, focus: k, variation: day), why)
    }
    func start(_ p: RidePlan, group: GroupSession? = nil, at: Double = 0) { finished = nil; ride = RideModel(app: self, plan: p, group: group, at: at) }
    func finish(_ r: RideModel) {
        guard let s = r.close() else { ride = nil; return }; let old = rides; ride = nil; reload(); finished = .init(record: s.0, samples: s.1, route: r.plan.route, fit: s.2, news: news(s.0, before: old))
    }
    private func news(_ r: RideRecord, before: [RideRecord]) -> [String] {
        var o: [String] = []; let was = Atlas(rides: before, everythingOpen: prefs.allRoads), now = Atlas(rides: before + [r], everythingOpen: prefs.allRoads); for s in Atlas.spots where !was.isOpen(s.id) && now.isOpen(s.id) { o.append("New road open: \(RouteLibrary.find(s.id)?.name ?? s.id)") }
        let recent = before.filter { r.date.timeIntervalSince($0.date) < 90 * 86400 }; for (d, name) in [(300, "5 minutes"), (1200, "20 minutes"), (60, "1 minute"), (3600, "an hour")] { if let w = r.curve[d], let b = recent.compactMap({ $0.curve[d] }).max(), w > b { o.append("Best \(name) in 90 days: \(Int(w)) W, up \(Int((w - b).rounded(.up))) W"); break } }
        let j = Journey.grandesAlpes, km = before.reduce(0) { $0 + $1.distance } / 1000, a = j.standing(totalKm: km), b = j.standing(totalKm: km + r.distance / 1000); if a.last != b.last { o.append("You reached \(b.last.name), \(b.last.height) m") } else { o.append("\(Int(b.toNext.rounded(.up))) km to \(b.next.name)") }
        if let c = r.onTarget, c > 0.9 { o.append("\(Int(c * 100))% of the workout on target") }; return Array(o.prefix(4))
    }
    /// The three jerseys drawn from rides. Nil until there is a ride to draw.
    func earned(_ p: KitPattern) -> [UInt8]? {
        switch p { case .climb: guard let r = rides.max(by: { $0.ascent < $1.ascent }), r.ascent > 50 else { return nil }; let s = KitStyle.series(from: stride(from: 0, to: store.samples(r.id).count, by: 20).map { store.samples(r.id)[$0].elevation }); return s.isEmpty ? nil : s
        case .power: let d = [5, 15, 30, 60, 120, 300, 600, 1200, 1800, 3600], v = d.compactMap { k in rides.compactMap { $0.curve[k] }.max() }; return v.count > 3 ? KitStyle.series(from: v.map { log($0) }) : nil
        case .weeks: let c = Calendar.current, w = c.dateInterval(of: .weekOfYear, for: .now)!.start, v = (0..<12).reversed().map { WeekSummary(start: c.date(byAdding: .day, value: -7 * $0, to: w)!, rides: rides).seconds }, m = v.max() ?? 0; return m > 0 && v.filter({ $0 > 0 }).count > 1 ? v.map { UInt8($0 / m * 255) } : nil
        default: return [] }
    }
}

/// Seconds a film has skipped, so that the sensors believe the time has passed.
enum Rehearsal { nonisolated(unsafe) static var skipped = 0.0, rate = 1.0, spin = 0.0 }
