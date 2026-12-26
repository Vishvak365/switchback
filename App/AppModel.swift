import GroupRide
import Observation
import RideCore
import SensorKit
import ShareKit
import SwiftUI

/// What the rider picked for the next ride.
struct RidePlan { var route: Route; var workout: Workout?; var hour = 9.5, cloud = 0.3, wet = 0.0; var bunch = true, ghost = true; var season = Season.summer }
struct Preferences: Codable, Equatable {
    var goalDays = 3, view = RideView.Style.chase, hour: Double? = nil, cloud = 0.3, wet = 0.0, sound = true, volume = 0.7, bikeSound = 0.7, worldSound = 0.7, bunch = true, drinkEvery = 12.0, relay = "", restWeeks: [Date] = [], sensors = SensorMemory(), ride = RideSettings(), quality = "auto", friend: FriendWeek? = nil, allRoads = false, showPlaces = true, lookForUpdates = true
    /// The day picked for each real road. What isn't picked follows the calendar and the clock, or the road's own great day.
    struct Day: Codable, Equatable { var season: Season? = nil, hour: Double? = nil }
    var days: [String: Day] = [:]
    struct FriendWeek: Codable, Equatable { var name: String; var week: WeekSummary }
    init() {}
    init(from d: Decoder) throws { let c = try d.container(keyedBy: CodingKeys.self); func g<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decode(T.self, forKey: k) { v = x } }; g(.goalDays, &goalDays); g(.view, &view); g(.hour, &hour); g(.cloud, &cloud); g(.wet, &wet); g(.sound, &sound); g(.volume, &volume); g(.bikeSound, &bikeSound); g(.worldSound, &worldSound); g(.bunch, &bunch); g(.drinkEvery, &drinkEvery); g(.relay, &relay); g(.restWeeks, &restWeeks); g(.sensors, &sensors); g(.ride, &ride); g(.quality, &quality); g(.friend, &friend); g(.allRoads, &allRoads); g(.showPlaces, &showPlaces); g(.lookForUpdates, &lookForUpdates); g(.days, &days); for (k, d) in days { if let h = d.hour, !(0...24).contains(h) { days[k]?.hour = nil } } }
}
enum Screen: Hashable { case home, atlas, real, workouts, garage, history, settings }

@MainActor @Observable final class AppModel {
    var screen = Screen.home; /// The road picked for the next ride. Nil means today's road.
    var road: Route?; var ride: RideModel?; var finished: Finished?; var showSensors = false; var problem: String?
    var profile: RiderProfile { didSet { save(profile, "profile"); hub.profile = profile; store.profile = profile } }
    var prefs: Preferences { didSet { save(prefs, "preferences") } }
    func season(_ r: Route) -> Season { prefs.days[r.id]?.season ?? (r.greatDay ?? Season.now().season) }; func hour(_ r: Route) -> Double { prefs.days[r.id]?.hour ?? r.day(season(r)).start ?? Season.now().hour }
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
    private static func places() -> [URL] { if let h = ProcessInfo.processInfo.environment["SWITCHBACK_HOME"] { return [URL(fileURLWithPath: h)] }; return [URL.applicationSupportDirectory.appending(path: "Switchback"), URL.documentsDirectory.appending(path: "Switchback")] }
    init() {
        let opened = RideStore.open(Self.places()); store = opened.store; let falls = store.startAttempt()
        let p: RiderProfile = store.setting("profile") ?? { var p = RiderProfile(); p.name = AppModel.firstName; return p }(), f: Preferences = store.setting("preferences") ?? .init(); profile = p; prefs = f; store.profile = p; let d = UserDefaults.standard; riderID = ProcessInfo.processInfo.environment["SWITCHBACK_RIDER"] ?? d.string(forKey: "rider") ?? { let i = UUID().uuidString; d.set(i, forKey: "rider"); return i }()
        hub = SensorHub(profile: p, memory: f.sensors, clock: { ProcessInfo.processInfo.systemUptime * Rehearsal.rate + Rehearsal.skipped }); radio = BluetoothScanner(hub: hub); wired = NetworkScanner(hub: hub); hub.onMemoryChange = { [weak self] m in self?.prefs.sensors = m }
        var words = [opened.problem].compactMap { $0 }
        if falls >= 2 { careful = true; words.append("Switchback closed by itself while it was opening. This time it left your imported roads, your own workouts and unfinished rides alone. Nothing was deleted, and it will look at them again next time.") }
        else { ownRoutes = store.importedRoutes(); let r = store.recoverJournals { [ownRoutes] i in ownRoutes.first { $0.id == i } ?? RouteLibrary.find(i) }; recovered = r.rides
            if r.waiting > 0 { words.append("An unfinished ride couldn't be saved yet. It is still there, and Switchback tries again each time it opens.") }; if let k = r.kept.first { words.append("The notes of an unfinished ride couldn't be read. They are kept in \(k.deletingLastPathComponent().path).") } }
        if !words.isEmpty { let all = words.joined(separator: "\n\n"); Task { @MainActor [weak self] in try? await Task.sleep(for: .seconds(1)); guard let self else { return }; self.problem = [all, self.problem].compactMap { $0 }.joined(separator: "\n\n") } } // Said once there is a window to say it in.
        reload(); Task { [store] in try? await Task.sleep(for: .seconds(8)); store.startWorked() }
        #if os(macOS)
        Keeper.app = self; if ProcessInfo.processInfo.environment["SWITCHBACK_LISTEN"] != nil { Task { Film.listen(self) } }
        #endif
        if ProcessInfo.processInfo.environment["SWITCHBACK_DEMO"] == nil { radio.isScanning = true; wired.start() }
    }
    @ObservationIgnored private var saidSettings = false; @ObservationIgnored private var careful = false; @ObservationIgnored private var climb: (id: UUID, shape: [UInt8])?
    private func save<T: Encodable>(_ v: T, _ n: String) { do { try store.keep(v, as: n); saidSettings = false } catch { if !saidSettings { saidSettings = true; problem = "Your settings can't be saved: \(error.localizedDescription)" } } }

    // MARK: Keeping rides
    /// Rides brought back when the app opened, and rides the disk hasn't taken yet.
    var recovered: [RideRecord] = []; private(set) var unsaved: [Unsaved] = []; @ObservationIgnored private var retry: Timer?
    /// Writes a finished ride. If that fails it is held in memory and tried again until it works.
    func keep(_ u: Unsaved) -> Bool {
        do { try store.save(u.record, samples: u.samples, laps: u.laps, profile: u.profile, route: u.route); u.journal.close(discard: true); unsaved.removeAll { $0.id == u.id }; return true }
        catch { u.journal.flush(); var u = u; u.why = error.localizedDescription.trimmingCharacters(in: CharacterSet(charactersIn: ". ")); if let i = unsaved.firstIndex(where: { $0.id == u.id }) { unsaved[i] = u } else { unsaved.append(u) }
            if retry == nil { retry = .scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.saveWaiting() } } }; return false }
    }
    func saveWaiting() { guard !unsaved.isEmpty else { return }; var done = false; for u in unsaved where keep(u) { done = true; if finished?.record.id == u.id { finished?.fit = store.fit(u.record, route: u.route) } }; if unsaved.isEmpty { retry?.invalidate(); retry = nil }; if done { reload() } }
    /// The app is closing. The journals stay, and become rides the next time it opens.
    func letGo() { unsaved.forEach { $0.journal.close(discard: false) } }
    /// Opens a past ride, even when its road is gone.
    func show(_ r: RideRecord) { let s = store.samples(r.id), road = route(r.routeID); finished = .init(record: r, samples: s, route: road ?? .trace(s, name: r.routeName), fit: store.fit(r, route: road), news: []) }
    func change(_ id: UUID, _ f: (inout RideRecord) -> Void) { do { let r = try store.change(id, f); if finished?.record.id == id { finished?.record = r }; if let i = rides.firstIndex(where: { $0.id == id }) { rides[i] = r } } catch { if let i = unsaved.firstIndex(where: { $0.id == id }) { f(&unsaved[i].record) } else { problem = "That couldn't be saved: \(error.localizedDescription)" } } }
    func delete(_ id: UUID) { do { try store.delete(id) } catch { problem = "The ride couldn't be deleted: \(error.localizedDescription)" }; reload() }
    func reload() { rides = store.loadAll().sorted { $0.date > $1.date }; if !careful { ownWorkouts = store.workouts(); ownRoutes = store.importedRoutes() }; drawAtlas() }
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
    var thisWeek: WeekSummary { WeekSummary(start: Calendar.current.week(of: .now), rides: rides) }
    var duel: Duel? { let me = thisWeek; if let f = prefs.friend, Calendar.current.isDate(f.week.start, equalTo: me.start, toGranularity: .weekOfYear) { return Duel(you: me, them: f.week, opponent: f.name) }; return Duel.pastYou(rides).map { Duel(you: me, them: $0.0, opponent: $0.1) } }
    /// One session for the time you have and how you feel. How hard "hard" is depends on your form.
    func suggest(minutes: Double, feel: Int) -> (Workout, String) {
        let f = form, day = UInt64(Date.now.timeIntervalSince1970 / 86400), kinds: [WorkoutCategory] = feel == 0 ? [.recovery, .endurance] : feel == 1 ? [.endurance, .heartRate, .tempo] : [.threshold, .vo2, .tempo]; var k = kinds[Int(day) % kinds.count], why = ""
        let recentHard = rides.first { $0.intensity > 0.85 && Date.now.timeIntervalSince($0.date) < 36 * 3600 }
        if feel == 2, f.form < -25 { k = .tempo; why = "Eased back a step: you are carrying a lot of tiredness." } else if feel == 2, recentHard != nil { k = .tempo; why = "Eased back a step: you rode hard in the last day and a half." }
        if why.isEmpty { why = [WorkoutCategory.recovery: "Loosens the legs and costs nothing.", .endurance: "Builds the base everything else stands on.", .heartRate: "Your heart sets the load, so heat and tiredness are allowed for.", .tempo: "Strong but sustainable. You could speak in short sentences.", .threshold: "Close to the power you could hold for an hour.", .vo2: "A few minutes at a time, near your limit."][k] ?? "" }
        return (WorkoutLibrary.make(minutes: minutes, focus: k, variation: day), why)
    }
    func start(_ p: RidePlan, group: GroupSession? = nil, at: Double = 0) { finished = nil; if let old = ride { _ = old.close(leaving: group == nil); reload() } // A ride under way is always saved before another begins.
        ride = RideModel(app: self, plan: p, group: group, at: at) }
    func finish(_ r: RideModel) {
        let old = rides; guard let s = r.close() else { if ride === r { ride = nil }; return }; ride = nil; reload(); finished = .init(record: s.0, samples: s.1, route: r.plan.route, fit: s.2, news: news(s.0, before: old))
    }
    private func news(_ r: RideRecord, before: [RideRecord]) -> [String] {
        var o: [String] = []; let was = Atlas(rides: before, everythingOpen: prefs.allRoads), now = Atlas(rides: before + [r], everythingOpen: prefs.allRoads); for s in Atlas.spots where !was.isOpen(s.id) && now.isOpen(s.id) { o.append("New road open: \(RouteLibrary.find(s.id)?.name ?? s.id)") }
        let recent = before.filter { r.date.timeIntervalSince($0.date) < 90 * 86400 }; for (d, name) in [(300, "5 minutes"), (1200, "20 minutes"), (60, "1 minute"), (3600, "an hour")] { if let w = r.curve[d], let b = recent.compactMap({ $0.curve[d] }).max(), w > b { o.append("Best \(name) in 90 days: \(Int(w)) W, up \(Int((w - b).rounded(.up))) W"); break } }
        let j = Journey.grandesAlpes, km = before.reduce(0) { $0 + $1.distance } / 1000, a = j.standing(totalKm: km), b = j.standing(totalKm: km + r.distance / 1000); if a.last != b.last { o.append("You reached \(b.last.name), \(b.last.height) m") } else { o.append("\(Int(b.toNext.rounded(.up))) km to \(b.next.name)") }
        if let c = r.onTarget, c > 0.9 { o.append("\(Int(c * 100))% of the workout on target") }; return Array(o.prefix(4))
    }
    /// The three jerseys drawn from rides. Nil until there is a ride to draw.
    func earned(_ p: KitPattern) -> [UInt8]? {
        switch p { case .climb: guard let r = rides.max(by: { $0.ascent < $1.ascent }), r.ascent > 50 else { return nil }; if climb?.id != r.id { let v = store.samples(r.id); climb = (r.id, KitStyle.series(from: stride(from: 0, to: v.count, by: 20).map { v[$0].elevation })) }; return climb.flatMap { $0.shape.isEmpty ? nil : $0.shape }
        case .power: let d = [5, 15, 30, 60, 120, 300, 600, 1200, 1800, 3600], v = d.compactMap { k in rides.compactMap { $0.curve[k] }.max() }; return v.count > 3 ? KitStyle.series(from: v.map { log($0) }) : nil
        case .weeks: let c = Calendar.current, w = c.week(of: .now), v = (0..<12).reversed().map { WeekSummary(start: c.days(-7 * $0, after: w), rides: rides).seconds }, m = v.max() ?? 0; return m > 0 && v.filter({ $0 > 0 }).count > 1 ? v.map { UInt8($0 / m * 255) } : nil
        default: return [] }
    }
}

/// Seconds a film has skipped, so that the sensors believe the time has passed.
enum Rehearsal { nonisolated(unsafe) static var skipped = 0.0, rate = 1.0, spin = 0.0 }
