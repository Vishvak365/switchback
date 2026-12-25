import Foundation

// The game. Everything is worked out from rides on this device, so it is the same with a friend, alone, or offline.
// Two rules: points come only from things that are good for you, and nothing is ever taken away.

public extension Calendar {
    /// The first moment of the week that this date is in.
    func week(of d: Date) -> Date { dateInterval(of: .weekOfYear, for: d)?.start ?? startOfDay(for: d) }
    func days(_ n: Int, after d: Date) -> Date { date(byAdding: .day, value: n, to: d) ?? d.addingTimeInterval(Double(n) * 86_400) }
}

/// One week of riding, small enough to send to a friend. Each number is measured against yourself.
public struct WeekSummary: Codable, Equatable, Sendable {
    public var start: Date, seconds = 0.0, ascent = 0.0, days = 0
    /// Best five minutes as a share of your best in the 90 days before.
    public var punch = 0.0
    /// Share of planned seconds ridden on target.
    public var control: Double?
    public init(start: Date) { self.start = start }
    public init(start: Date, rides: [RideRecord], calendar: Calendar = .current) {
        self.start = start; let end = calendar.days(7, after: start), mine = rides.filter { $0.date >= start && $0.date < end }
        seconds = mine.reduce(0) { $0 + $1.seconds }; ascent = mine.reduce(0) { $0 + $1.ascent }; days = Set(mine.map { calendar.startOfDay(for: $0.date) }).count
        let from = calendar.days(-90, after: start), best = rides.filter { $0.date >= from && $0.date < start }.compactMap { $0.curve[300] }.max(), now = mine.compactMap { $0.curve[300] }.max() ?? 0
        punch = best.map { $0 > 0 ? now / $0 : 0 } ?? (now > 0 ? 1 : 0)
        let planned = mine.filter { $0.onTarget != nil }, t = planned.reduce(0) { $0 + $1.seconds }; control = t > 0 ? planned.reduce(0) { $0 + ($1.onTarget ?? 0) * $1.seconds } / t : nil
    }
}

/// Best of five, once a week, against a friend or against one of your own recent weeks.
public struct Duel: Equatable, Sendable {
    public enum Side: Sendable { case you, them, level }
    public struct Round: Identifiable, Equatable, Sendable { public let id: String; public var title: String, you: String, them: String, side: Side
        /// What would win this round, in words. Nil once it is won.
        public var need: String? }
    public var opponent: String, rounds: [Round]
    public var yours: Int { rounds.filter { $0.side == .you }.count }
    public var theirs: Int { rounds.filter { $0.side == .them }.count }
    public init(you a: WeekSummary, them b: WeekSummary, opponent: String) {
        self.opponent = opponent; func h(_ s: Double) -> String { let m = Int((s / 60).rounded()); return m >= 60 ? "\(m / 60) h \(String(format: "%02d", m % 60))" : "\(m) min" }
        func side(_ x: Double, _ y: Double, _ tie: Double) -> Side { abs(x - y) <= tie ? .level : x > y ? .you : .them }
        func pct(_ v: Double?) -> String { v.map { "\(Int(($0 * 100).rounded()))%" } ?? "–" }
        // Days stop counting at five and time at ten hours, so that a duel never pays for skipping rest.
        let da = Double(min(a.days, 5)), db = Double(min(b.days, 5)), ta = min(a.seconds, 36_000), tb = min(b.seconds, 36_000); var r: [Round] = []
        r.append(.init(id: "days", title: "Days ridden", you: "\(a.days)", them: "\(b.days)", side: side(da, db, 0), need: da > db || db >= 5 ? nil : "Ride on \(Int(db - da) + 1) more \(Int(db - da) == 0 ? "day" : "days")"))
        r.append(.init(id: "time", title: "Time", you: h(a.seconds), them: h(b.seconds), side: side(ta, tb, 60), need: ta > tb + 60 || tb >= 36_000 ? nil : "\(h(tb - ta + 120)) more"))
        r.append(.init(id: "climb", title: "Climbing", you: "\(Int(a.ascent)) m", them: "\(Int(b.ascent)) m", side: side(a.ascent, b.ascent, 5), need: a.ascent > b.ascent + 5 ? nil : "\(Int(b.ascent - a.ascent) + 10) m more"))
        r.append(.init(id: "punch", title: "Best 5 minutes, against your own best", you: pct(a.punch), them: pct(b.punch), side: side(a.punch, b.punch, 0.005), need: a.punch > b.punch + 0.005 ? nil : "Reach \(Int((b.punch * 100).rounded()) + 1)% of your best"))
        r.append(.init(id: "control", title: "On target in workouts", you: pct(a.control), them: pct(b.control), side: side(a.control ?? 0, b.control ?? 0, 0.005), need: (a.control ?? 0) > (b.control ?? 0) + 0.005 ? nil : b.control == nil ? "Ride one workout to the end" : "One steady workout above \(pct(b.control))")); rounds = r
    }
    /// A fair opponent when you ride alone: the middle one of your last six weeks that had riding in them.
    public static func pastYou(_ rides: [RideRecord], now: Date = .now, calendar: Calendar = .current) -> (WeekSummary, String)? {
        let this = calendar.week(of: now); let past = (1...6).compactMap { k -> WeekSummary? in let s = calendar.days(-7 * k, after: this), w = WeekSummary(start: s, rides: rides, calendar: calendar); return w.days > 0 ? w : nil }.sorted { $0.seconds < $1.seconds }
        guard !past.isEmpty else { return nil }; let w = past[past.count / 2]; return (w, "your week of \(w.start.formatted(.dateTime.day().month(.abbreviated)))")
    }
}

/// A streak of weeks, not days. Rest days are part of training, and one bad week can be mended.
public struct Rhythm: Equatable, Sendable {
    public enum Week: Equatable, Sendable { case kept, mended, open, missed, rest }
    public var weeks: [Week], count: Int, goal: Int, done: Int
    /// Rides this week that would mend last week, if it can be mended.
    public var mendWith: Int?
    /// - Parameter rest: weeks (their first day) planned as rest. They neither count nor break anything.
    public init(rides: [RideRecord], goal: Int, rest: Set<Date> = [], now: Date = .now, calendar: Calendar = .current) {
        self.goal = max(goal, 1); let this = calendar.week(of: now); let first = max(rides.map(\.date).min().map { calendar.week(of: $0) } ?? this, calendar.days(-7 * 520, after: this)) // Ten years at most: a wrong clock once must not make the app count from 1970.
        var starts: [Date] = [], s = first; while s <= this { starts.append(s); s = calendar.days(7, after: s) }
        let days = starts.map { WeekSummary(start: $0, rides: rides, calendar: calendar).days }; done = days.last ?? 0; var out: [Week] = []
        for (i, d) in days.enumerated() {
            if rest.contains(starts[i]) { out.append(.rest); continue }
            if d >= self.goal { out.append(.kept) } else if i == days.count - 1 { out.append(.open) } else { // Short by some rides: the next week can carry them.
                let next = days[i + 1], owed = self.goal - d; out.append(d > 0 && next >= self.goal + owed ? .mended : .missed) }
        }
        if days.count > 1, out[days.count - 2] == .missed, days[days.count - 2] > 0 { mendWith = self.goal + self.goal - days[days.count - 2] - done }
        weeks = out; var n = 0, i = out.count - 1; if i >= 0, out[i] == .open { i -= 1; if i >= 0, out[i] == .missed, mendWith != nil { i -= 1 } }
        while i >= 0, out[i] != .missed { if out[i] != .rest { n += 1 }; i -= 1 }; count = n
    }
}

/// Every kilometre moves you along a real road. Distances between places are approximate.
public struct Journey: Equatable, Sendable {
    public struct Place: Equatable, Sendable { public var name: String, km: Double, height: Int, lat: Double, lon: Double }
    public var name: String, places: [Place]; public var length: Double { places.last!.km }
    public static let grandesAlpes = Journey(name: "Route des Grandes Alpes", places: [
        .init(name: "Thonon-les-Bains", km: 0, height: 420, lat: 46.37, lon: 6.48), .init(name: "Morzine", km: 33, height: 980, lat: 46.18, lon: 6.71), .init(name: "Cluses", km: 62, height: 485, lat: 46.06, lon: 6.58), .init(name: "Col de la Colombière", km: 82, height: 1613, lat: 45.99, lon: 6.48),
        .init(name: "Col des Aravis", km: 107, height: 1486, lat: 45.87, lon: 6.46), .init(name: "Beaufort", km: 150, height: 740, lat: 45.72, lon: 6.57), .init(name: "Cormet de Roselend", km: 170, height: 1968, lat: 45.69, lon: 6.69), .init(name: "Bourg-Saint-Maurice", km: 190, height: 813, lat: 45.62, lon: 6.77),
        .init(name: "Val d’Isère", km: 221, height: 1850, lat: 45.45, lon: 6.98), .init(name: "Col de l’Iseran", km: 237, height: 2764, lat: 45.42, lon: 7.03), .init(name: "Modane", km: 294, height: 1058, lat: 45.20, lon: 6.67), .init(name: "Col du Télégraphe", km: 323, height: 1566, lat: 45.20, lon: 6.44),
        .init(name: "Col du Galibier", km: 346, height: 2642, lat: 45.06, lon: 6.41), .init(name: "Briançon", km: 381, height: 1326, lat: 44.90, lon: 6.64), .init(name: "Col d’Izoard", km: 401, height: 2360, lat: 44.82, lon: 6.73), .init(name: "Guillestre", km: 432, height: 1000, lat: 44.66, lon: 6.65),
        .init(name: "Col de Vars", km: 451, height: 2108, lat: 44.54, lon: 6.70), .init(name: "Barcelonnette", km: 484, height: 1135, lat: 44.39, lon: 6.65), .init(name: "Col de la Cayolle", km: 514, height: 2326, lat: 44.26, lon: 6.74), .init(name: "Valberg", km: 567, height: 1700, lat: 44.09, lon: 6.93),
        .init(name: "Saint-Sauveur-sur-Tinée", km: 594, height: 500, lat: 44.09, lon: 7.10), .init(name: "Col de Turini", km: 648, height: 1607, lat: 43.98, lon: 7.39), .init(name: "Menton", km: 700, height: 5, lat: 43.77, lon: 7.50)])
    public struct Standing: Equatable, Sendable { public var trip: Int, km: Double, last: Place, next: Place, toNext: Double, fraction: Double }
    public func standing(totalKm: Double) -> Standing { let trip = Int(totalKm / length), km = totalKm - Double(trip) * length, i = max(1, places.firstIndex { $0.km > km } ?? places.count - 1); return .init(trip: trip + 1, km: km, last: places[i - 1], next: places[i], toNext: places[i].km - km, fraction: km / length) }
}

/// Form in plain words, with the numbers behind it.
public struct Form: Equatable, Sendable {
    public var fitness: Double, fatigue: Double, history: [Double]; public var form: Double { fitness - fatigue }
    public var word: String { fitness < 5 ? "Just starting" : form > 12 ? "Very fresh" : form > 3 ? "Fresh" : form > -10 ? "Steady" : form > -25 ? "Building" : "Worn down" }
    public var advice: String { fitness < 5 ? "A few rides will show where you stand." : form > 12 ? "Good for a test or a race." : form > 3 ? "Ready for a hard day." : form > -10 ? "Any session fits." : form > -25 ? "Hard work is going in. Keep the easy days easy." : "Take it easy for a day or two." }
    public init(rides: [RideRecord], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now), n = 180; var load = [Double](repeating: 0, count: n); for r in rides { let k = calendar.dateComponents([.day], from: calendar.startOfDay(for: r.date), to: today).day ?? -1; if k >= 0, k < n { load[n - 1 - k] += r.tss } }
        let t = Analysis.trainingLoad(daily: load); fitness = t.last?.fitness ?? 0; fatigue = t.last?.fatigue ?? 0; history = t.suffix(90).map(\.fitness)
    }
}

/// How steadily you hold what was asked, 0 to 1, over the last half minute. Drives the light in the world.
public struct Flow: Sendable {
    public private(set) var value = 0.5; public private(set) var streak = 0.0
    public init() {}
    public mutating func update(power: Double, target: Double?, dt: Double) {
        guard let target, target > 30 else { value += (0.5 - value) * min(1, dt / 20); streak = 0; return }
        let off = abs(power - target) / target, good = max(0, 1 - max(0, off - 0.03) / 0.12); value += (good - value) * min(1, dt / 12); streak = off < 0.07 ? streak + dt : max(0, streak - dt * 4)
    }
}

/// What the simulated riders say. Short, rare and about the ride. They are always marked as simulated.
public struct Bunch: Sendable {
    public enum Cue: Sendable { case hello, climbStarts, halfway, strong, fading, lastMinute, summit, drink }
    private var last = -200.0, used: Set<String> = [], rng: SplitMix64
    public init(seed: UInt64) { rng = SplitMix64(seed: seed) }
    private static let lines: [Cue: [String]] = [.hello: ["Morning. Easy start, yes?", "Legs awake yet? Mine neither.", "Good road today. Let's go."], .climbStarts: ["Here it comes. Find your own rhythm.", "Up we go. Sit in and breathe.", "I'll take the front for a bit."], .halfway: ["Half of it's gone.", "Halfway. The nice half is next."], .strong: ["You're smooth today.", "Nice and even. Keep that.", "I'm hanging on to you, for once."], .fading: ["Shake out the shoulders. Still here.", "Nobody's counting. Just this minute.", "Easy. I'll wait."], .lastMinute: ["One more minute. Don't save anything.", "Last bit. Eyes up."], .summit: ["Look at that view.", "Top. That one was yours."], .drink: ["Bottle. I'm having some too."]]
    /// Nothing for at least 100 s after the last line, and never the same line twice in a ride.
    public mutating func say(_ cue: Cue, at time: Double) -> String? { guard time - last > 100, let l = Self.lines[cue]?.filter({ !used.contains($0) }).randomElement(using: &rng) else { return nil }; last = time; used.insert(l); return l }
}
