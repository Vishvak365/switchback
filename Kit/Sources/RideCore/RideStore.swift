import Foundation

public struct RideRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var date: Date
    public var title: String
    public var routeID: String?
    public var routeName: String
    public var workoutID: String?
    public var source: String
    public var seconds: Double
    public var distance: Double
    public var ascent: Double
    public var averagePower: Double
    public var normalizedPower: Double
    public var maxPower: Double
    public var averageHR: Double?
    public var maxHR: Double?
    public var averageCadence: Double?
    public var kilojoules: Double
    public var tss: Double
    public var intensity: Double
    public var ftp: Double
    public var decoupling: Double?
    public var powerZones: [Double]
    public var hrZones: [Double]
    public var curve: [Int: Double]
    public var segments: [SegmentResult]
    public var feel: Int?
    public var notes: String?
    /// Where on the route the ride began, in metres.
    public var startOffset: Double?
    public var stravaID: Int64?
    /// Share of planned seconds ridden within 7% of the asked watts.
    public var onTarget: Double?
    /// Places found on this ride.
    public var found: [String]?

    public init(id: UUID = UUID(), date: Date, title: String, route: Route?, workoutID: String?, source: String = "Switchback", samples: [RideSample], profile: RiderProfile, segments: [SegmentResult] = []) {
        var m = LiveMetrics(profile: profile); samples.forEach { m.add($0) }
        self.id = id; self.date = date; self.title = title; routeID = route?.id; routeName = route?.name ?? title; self.workoutID = workoutID; self.source = source
        seconds = Double(samples.count); distance = (samples.last?.distance ?? 0) - (samples.first?.distance ?? 0); ascent = m.ascent
        averagePower = m.averagePower; normalizedPower = m.normalizedPower; maxPower = m.maxPower; averageHR = m.averageHR
        maxHR = m.maxHR > 0 ? m.maxHR : nil; averageCadence = m.averageCadence; kilojoules = m.kilojoules; tss = m.tss; intensity = m.intensityFactor
        ftp = profile.ftp; decoupling = Analysis.decoupling(samples); powerZones = m.powerZoneSeconds; hrZones = m.hrZoneSeconds
        curve = Analysis.powerCurve(samples.map(\.power)); self.segments = segments
        let asked = samples.filter { ($0.target ?? 0) > 30 }; if asked.count > 300 { onTarget = Double(asked.filter { abs($0.power - $0.target!) <= max($0.target! * 0.07, 8) }.count) / Double(asked.count) }
    }
}

/// Rides on disk: one folder each, holding a summary, the samples and a FIT file.
///
/// While you ride, every second is appended to a journal. If the app or the Mac goes
/// down mid-ride, `recoverJournals` turns what was written into a normal ride.
public final class RideStore: @unchecked Sendable {
    public let root: URL
    private let fm = FileManager.default
    private let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    private let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    public init(root: URL) throws {
        self.root = root
        for d in ["Rides", "Journals", "Ghosts", "Routes", "Workouts"] { try fm.createDirectory(at: root.appending(path: d), withIntermediateDirectories: true) }
    }

    public func folder(_ id: UUID) -> URL { root.appending(path: "Rides/\(id.uuidString)") }
    public func fitURL(_ id: UUID) -> URL { folder(id).appending(path: "ride.fit") }

    @discardableResult
    public func save(_ r: RideRecord, samples: [RideSample], laps: [Range<Int>], profile: RiderProfile, route: Route?) throws -> URL {
        let dir = folder(r.id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        // FIT first: it is the copy people care about most.
        let offset = r.startOffset ?? 0
        let geo: ((RideSample) -> GeoPoint?)? = route.map { road in { road.geoPoint(along: road.locate($0.distance + offset).along) } }
        try FIT.encode(start: r.date, samples: samples, laps: laps, profile: profile, geo: geo).write(to: fitURL(r.id), options: .atomic)
        try encoder.encode(samples).write(to: dir.appending(path: "samples.json"), options: .atomic)
        try encoder.encode(r).write(to: dir.appending(path: "ride.json"), options: .atomic)
        return dir
    }
    public func update(_ r: RideRecord) throws { try encoder.encode(r).write(to: folder(r.id).appending(path: "ride.json"), options: .atomic) }
    public func delete(_ id: UUID) throws { try fm.removeItem(at: folder(id)) }

    public func loadAll() -> [RideRecord] {
        let dirs = (try? fm.contentsOfDirectory(at: root.appending(path: "Rides"), includingPropertiesForKeys: nil)) ?? []
        return dirs.compactMap { try? decoder.decode(RideRecord.self, from: Data(contentsOf: $0.appending(path: "ride.json"))) }.sorted { $0.date > $1.date }
    }
    public func samples(_ id: UUID) -> [RideSample] {
        (try? decoder.decode([RideSample].self, from: Data(contentsOf: folder(id).appending(path: "samples.json")))) ?? []
    }

    // MARK: Ghosts

    public func ghost(route id: String) -> GhostTrace? { (try? Data(contentsOf: ghostURL(id))).flatMap { try? decoder.decode(GhostTrace.self, from: $0) } }
    private func ghostURL(_ id: String) -> URL { root.appending(path: "Ghosts/\(id).json") }
    /// Keeps the trace if it is the first complete lap here, or the fastest.
    @discardableResult public func offerGhost(_ t: GhostTrace, route: Route) -> Bool {
        let need = Int(route.length / GhostTrace.step)
        guard t.times.count >= need, need > 1 else { return false }
        let lap = GhostTrace(times: Array(t.times.prefix(need + 1)))
        if let old = ghost(route: route.id), let a = old.times.last, let b = lap.times.last, b >= a { return false }
        return (try? encoder.encode(lap).write(to: ghostURL(route.id), options: .atomic)) != nil
    }

    // MARK: User files

    public func saveWorkout(_ w: Workout) throws { try encoder.encode(w).write(to: root.appending(path: "Workouts/\(w.id).json"), options: .atomic) }
    public func deleteWorkout(_ id: String) { try? fm.removeItem(at: root.appending(path: "Workouts/\(id).json")) }
    public func workouts() -> [Workout] {
        ((try? fm.contentsOfDirectory(at: root.appending(path: "Workouts"), includingPropertiesForKeys: nil)) ?? [])
            .compactMap { try? decoder.decode(Workout.self, from: Data(contentsOf: $0)) }.sorted { $0.name < $1.name }
    }
    /// Imported tracks are kept in their original form so better importers can reread them.
    public func saveRouteFile(_ data: Data, name: String, ext: String, biome: Biome) throws { try data.write(to: root.appending(path: "Routes/\(name.replacingOccurrences(of: "/", with: "-")).\(biome.rawValue).\(ext)"), options: .atomic) }
    public func importedRoutes() -> [Route] {
        ((try? fm.contentsOfDirectory(at: root.appending(path: "Routes"), includingPropertiesForKeys: nil)) ?? []).compactMap { u in
            let ext = u.pathExtension.lowercased(), rest = u.deletingPathExtension()
            guard let b = Biome(rawValue: rest.pathExtension), let d = try? Data(contentsOf: u) else { return nil }
            let n = rest.deletingPathExtension().lastPathComponent
            return ext == "fit" ? try? RouteImport.fit(d, name: n, biome: b) : try? RouteImport.gpx(d, name: n, biome: b)
        }
    }

    // MARK: Journal

    struct JournalHeader: Codable { var id: UUID; var date: Date; var title: String; var routeID: String; var workoutID: String?; var profile: RiderProfile }

    public final class Journal {
        public let id: UUID
        public let url: URL
        private let handle: FileHandle
        private let encoder = JSONEncoder()
        init(url: URL, header: Data, id: UUID) throws {
            FileManager.default.createFile(atPath: url.path, contents: header + Data("\n".utf8))
            self.url = url; self.id = id
            handle = try FileHandle(forWritingTo: url); try handle.seekToEnd()
        }
        public func append(_ s: RideSample) { if let d = try? encoder.encode(s) { try? handle.write(contentsOf: d + Data("\n".utf8)) } }
        public func close(discard: Bool) { try? handle.close(); if discard { try? FileManager.default.removeItem(at: url) } }
    }

    public func beginJournal(date: Date, title: String, route: Route, workoutID: String?, profile: RiderProfile) throws -> Journal {
        let id = UUID()
        return try Journal(url: root.appending(path: "Journals/\(id.uuidString).jsonl"),
                           header: encoder.encode(JournalHeader(id: id, date: date, title: title, routeID: route.id, workoutID: workoutID, profile: profile)), id: id)
    }

    /// Rebuilds rides that were cut short. Rides under a minute are dropped.
    public func recoverJournals(resolve: (String) -> Route?) -> [RideRecord] {
        var out: [RideRecord] = []
        for u in (try? fm.contentsOfDirectory(at: root.appending(path: "Journals"), includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "jsonl" {
            guard let d = try? Data(contentsOf: u) else { continue }
            let lines = d.split(separator: 10)
            // A torn last line is expected after a crash; skip anything unreadable.
            let s = lines.dropFirst().compactMap { try? decoder.decode(RideSample.self, from: $0) }
            if let h = lines.first.flatMap({ try? decoder.decode(JournalHeader.self, from: $0) }), s.count >= 60 {
                let route = resolve(h.routeID)
                let r = RideRecord(id: h.id, date: h.date, title: h.title + " (recovered)", route: route, workoutID: h.workoutID, samples: s, profile: h.profile)
                guard (try? save(r, samples: s, laps: [], profile: h.profile, route: route)) != nil else { continue }
                out.append(r)
            }
            try? fm.removeItem(at: u)
        }
        return out
    }
}
