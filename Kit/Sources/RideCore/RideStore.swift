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

    /// Only the id and the date are essential. Anything else a damaged or older file lacks gets a plain value, because half a summary is better than no ride.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); id = try c.decode(UUID.self, forKey: .id); date = try c.decode(Date.self, forKey: .date)
        title = c.value(.title, or: "Ride"); routeID = c.value(.routeID, or: nil); routeName = c.value(.routeName, or: title); workoutID = c.value(.workoutID, or: nil); source = c.value(.source, or: "Switchback")
        func n(_ k: CodingKeys) -> Double { let v: Double = c.value(k, or: 0); return v.isFinite ? v : 0 }; func o(_ k: CodingKeys) -> Double? { let v: Double? = c.value(k, or: nil); return v.flatMap { $0.isFinite ? $0 : nil } }
        seconds = max(n(.seconds), 0); distance = max(n(.distance), 0); ascent = n(.ascent); averagePower = n(.averagePower); normalizedPower = n(.normalizedPower); maxPower = n(.maxPower); averageHR = o(.averageHR); maxHR = o(.maxHR); averageCadence = o(.averageCadence)
        kilojoules = n(.kilojoules); tss = n(.tss); intensity = n(.intensity); ftp = n(.ftp); decoupling = o(.decoupling); onTarget = o(.onTarget); startOffset = o(.startOffset)
        func bars(_ k: CodingKeys, _ count: Int) -> [Double] { let v: [Double] = c.value(k, or: []); return v.count == count ? v.map { $0.isFinite ? max($0, 0) : 0 } : .init(repeating: 0, count: count) }; powerZones = bars(.powerZones, 7); hrZones = bars(.hrZones, 6)
        curve = (c.value(.curve, or: [:]) as [Int: Double]).filter { $0.value.isFinite }; segments = c.value(.segments, or: []); feel = c.value(.feel, or: nil); notes = c.value(.notes, or: nil); stravaID = c.value(.stravaID, or: nil); found = c.value(.found, or: nil)
    }
}

extension KeyedDecodingContainer {
    /// The value if it is there and makes sense, or this one.
    func value<T: Decodable>(_ k: Key, or otherwise: T) -> T { (try? decodeIfPresent(T.self, forKey: k)) ?? otherwise }
}

public extension RideSample {
    /// The same second with anything impossible taken out, so that it can always be written, read and drawn.
    var sound: RideSample {
        func o(_ v: Double?, _ r: ClosedRange<Double>) -> Double? { v.flatMap { $0.isFinite && r.contains($0) ? $0 : nil } }
        return RideSample(t: t.held(0...1e7, or: 0), power: power.held(0...4000, or: 0), heartRate: o(heartRate, 0...254), cadence: o(cadence, 0...254), speed: speed.held(0...60, or: 0), distance: distance.held(0...1e8, or: 0),
                          elevation: elevation.held(-1000...12_000, or: 0), grade: grade.held(-1...1, or: 0), target: o(target, 0...4000), altPower: o(altPower, 0...4000), balance: o(balance, 0...1))
    }
}

/// Rides on disk: one folder each, holding a summary, the samples and a FIT file.
///
/// A ride is somebody's hours, so nothing here throws one away:
/// - While you ride, every second goes into a journal (see `Journal`). If the app or the Mac goes down, `recoverJournals` makes a normal ride of it.
/// - The journal goes only after the ride has been written and read back.
/// - Files that can't be read are set aside in `Kept`, never deleted, and a ride with one damaged file is rebuilt from the others.
/// - Deleting a ride moves it to the Trash.
public final class RideStore: @unchecked Sendable {
    public let root: URL
    /// Used to work out zones when a ride has to be rebuilt.
    public var profile = RiderProfile()
    private let fm = FileManager.default
    private let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan"); return e }()
    private let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; d.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan"); return d }()
    public enum StoreError: LocalizedError { case notReadBack; public var errorDescription: String? { "What was written could not be read back" } }

    public init(root: URL) throws {
        self.root = root
        for d in ["Rides", "Journals", "Ghosts", "Routes", "Workouts"] { try fm.createDirectory(at: root.appending(path: d), withIntermediateDirectories: true) }
    }
    /// The first of these places that can be written to. The last resort is a temporary folder, so there is always one.
    public static func open(_ places: [URL]) -> (store: RideStore, problem: String?) {
        var why: String?
        for (i, u) in places.enumerated() {
            do { let s = try RideStore(root: u), test = u.appending(path: ".test-\(UUID().uuidString)"); try Data("ok".utf8).write(to: test); try? FileManager.default.removeItem(at: test); return (s, i == 0 ? nil : "Switchback can't use its own folder (\(why ?? "unknown")). Your rides are being kept in \(u.path) instead.") } catch { if why == nil { why = error.localizedDescription } }
        }
        let u = FileManager.default.temporaryDirectory.appending(path: "Switchback-\(UUID().uuidString)"); if let s = try? RideStore(root: u) { return (s, "Switchback can't write to this disk (\(why ?? "unknown")). Rides are kept in a temporary folder, \(u.path). Copy them before you restart.") }
        return (RideStore(unwritable: u), "Switchback can't write to this disk at all (\(why ?? "unknown")). You can ride, but nothing can be saved until there is room.")
    }
    private init(unwritable: URL) { root = unwritable }

    public func folder(_ id: UUID) -> URL { root.appending(path: "Rides/\(id.uuidString)") }
    public func fitURL(_ id: UUID) -> URL { folder(id).appending(path: "ride.fit") }

    /// Writes a file so that either the old one or the whole new one is there, even if the power goes in the middle.
    static func commit(_ d: Data, to u: URL) throws {
        let t = u.deletingLastPathComponent().appending(path: ".\(u.lastPathComponent)-\(UUID().uuidString.prefix(8))")
        do {
            try d.write(to: t); let h = try FileHandle(forWritingTo: t); let synced = fcntl(h.fileDescriptor, F_FULLFSYNC) == 0 || fsync(h.fileDescriptor) == 0; let why = errno; try h.close()
            guard synced || why == ENOTSUP || why == EINVAL else { throw POSIXError(POSIXErrorCode(rawValue: why) ?? .EIO) }
            guard rename(t.path, u.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        } catch { try? FileManager.default.removeItem(at: t); throw error }
    }

    /// Writes a ride and reads it back. When this returns, the ride is on the disk.
    /// The FIT file is made from the other two, so trouble with it is not trouble with the ride.
    @discardableResult
    public func save(_ r: RideRecord, samples: [RideSample], laps: [Range<Int>], profile: RiderProfile, route: Route?, fit: Bool = true) throws -> URL {
        let dir = folder(r.id), s = samples.map(\.sound)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try Self.commit(encoder.encode(s), to: dir.appending(path: "samples.json"))
        try Self.commit(encoder.encode(r), to: dir.appending(path: "ride.json"))
        guard let back = readSamples(dir), back.count == s.count, back.last == s.last, readRecord(dir)?.id == r.id else { throw StoreError.notReadBack }
        if fit { try? writeFIT(r, s, laps, profile, route) }
        return dir
    }
    private func writeFIT(_ r: RideRecord, _ s: [RideSample], _ laps: [Range<Int>], _ profile: RiderProfile, _ route: Route?) throws {
        let offset = r.startOffset ?? 0, laps = laps.map { $0.clamped(to: 0..<s.count) }.filter { !$0.isEmpty }
        let geo: ((RideSample) -> GeoPoint?)? = route.map { road in { road.geoPoint(along: road.locate($0.distance + offset).along) } }
        try Self.commit(FIT.encode(start: r.date, samples: s, laps: laps, profile: profile, geo: geo), to: fitURL(r.id))
    }
    /// The ride's FIT file, made again if it is missing.
    public func fit(_ r: RideRecord, route: Route?) -> URL? {
        let u = fitURL(r.id); if fm.fileExists(atPath: u.path) { return u }
        guard let s = readSamples(folder(r.id)), !s.isEmpty else { return nil }; try? writeFIT(r, s, [], profile, route); return fm.fileExists(atPath: u.path) ? u : nil
    }
    public func record(_ id: UUID) -> RideRecord? { readRecord(folder(id)) }
    /// Changes one thing about a ride, starting from what is on disk now so that two changes can't undo each other.
    @discardableResult public func change(_ id: UUID, _ f: (inout RideRecord) -> Void) throws -> RideRecord { guard var r = record(id) else { throw CocoaError(.fileReadCorruptFile) }; f(&r); try Self.commit(encoder.encode(r), to: folder(id).appending(path: "ride.json")); return r }

    /// Moves a ride to the Trash, or to a `Deleted` folder where there is no Trash.
    public func delete(_ id: UUID) throws {
        #if os(macOS)
        if (try? fm.trashItem(at: folder(id), resultingItemURL: nil)) != nil { return }
        #endif
        try setAside(folder(id), in: "Deleted")
    }
    /// Moves a file or folder out of the way without ever writing over another.
    @discardableResult private func setAside(_ u: URL, in name: String) throws -> URL {
        let dir = root.appending(path: name); try fm.createDirectory(at: dir, withIntermediateDirectories: true); var to = dir.appending(path: u.lastPathComponent), n = 2
        while fm.fileExists(atPath: to.path) { to = dir.appending(path: "\(n)-\(u.lastPathComponent)"); n += 1 }; try fm.moveItem(at: u, to: to); return to
    }

    private func readRecord(_ dir: URL) -> RideRecord? {
        guard let d = try? Data(contentsOf: dir.appending(path: "ride.json")), var r = try? decoder.decode(RideRecord.self, from: d) else { return nil }
        if let id = UUID(uuidString: dir.lastPathComponent) { r.id = id }; return r // The folder decides, or a copied folder would show the same ride twice.
    }
    private func readSamples(_ dir: URL) -> [RideSample]? { (try? Data(contentsOf: dir.appending(path: "samples.json"))).flatMap { try? decoder.decode([RideSample].self, from: $0) } }

    public func loadAll() -> [RideRecord] {
        let dirs = (try? fm.contentsOfDirectory(at: root.appending(path: "Rides"), includingPropertiesForKeys: nil)) ?? []
        return dirs.compactMap { u in readRecord(u) ?? rebuild(u) }.sorted { $0.date > $1.date }
    }
    /// A ride whose summary is lost or damaged, worked out again from its samples or its FIT file.
    private func rebuild(_ dir: URL) -> RideRecord? {
        guard let id = UUID(uuidString: dir.lastPathComponent) else { return nil }; let f = (try? Data(contentsOf: dir.appending(path: "ride.fit"))).flatMap { try? FIT.decode($0) }, s = readSamples(dir) ?? f?.samples ?? []; guard s.count >= 30 else { return nil }
        let summary = dir.appending(path: "ride.json"), made = (try? fm.attributesOfItem(atPath: dir.path)[.creationDate] as? Date) ?? .now
        let r = RideRecord(id: id, date: f?.start ?? made, title: "Ride (repaired)", route: nil, workoutID: nil, samples: s.map(\.sound), profile: profile)
        if fm.fileExists(atPath: summary.path) { try? fm.moveItem(at: summary, to: dir.appending(path: "ride-damaged-\(UUID().uuidString.prefix(6)).json")) }
        if let d = try? encoder.encode(r) { try? Self.commit(d, to: summary) }; return r
    }
    public func samples(_ id: UUID) -> [RideSample] {
        readSamples(folder(id)) ?? (try? Data(contentsOf: fitURL(id))).flatMap { try? FIT.decode($0) }?.samples.map(\.sound) ?? []
    }

    // MARK: Starting

    private var startMark: URL { root.appending(path: ".starting") }
    /// Call first thing. Returns how many times in a row the app went down while opening.
    public func startAttempt() -> Int { let n = (try? String(contentsOf: startMark, encoding: .utf8)).flatMap { Int($0) } ?? 0; try? "\(n + 1)".write(to: startMark, atomically: true, encoding: .utf8); return n }
    /// Call once the app is up, or when it closes in the normal way.
    public func startWorked() { try? fm.removeItem(at: startMark) }

    // MARK: Settings

    /// Reads a small file such as the profile. One that can't be read is set aside, and the last good copy takes its place.
    public func setting<T: Decodable>(_ name: String) -> T? {
        let u = root.appending(path: name + ".json"), spare = root.appending(path: name + ".last-good.json"), plain = JSONDecoder()
        if let d = try? Data(contentsOf: u) { if let v = try? plain.decode(T.self, from: d) { if (try? Data(contentsOf: spare)) != d { try? d.write(to: spare, options: .atomic) }; return v }; _ = try? setAside(u, in: "Kept") }
        return (try? Data(contentsOf: spare)).flatMap { try? plain.decode(T.self, from: $0) }
    }
    public func keep<T: Encodable>(_ v: T, as name: String) throws { let e = JSONEncoder(); e.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan"); try e.encode(v).write(to: root.appending(path: name + ".json"), options: .atomic) }

    // MARK: Ghosts

    public func ghost(route id: String) -> GhostTrace? { (try? Data(contentsOf: ghostURL(id))).flatMap { try? decoder.decode(GhostTrace.self, from: $0) }.flatMap { g in g.times.allSatisfy(\.isFinite) ? g : nil } }
    private func ghostURL(_ id: String) -> URL { root.appending(path: "Ghosts/\(Self.fileName(id)).json") }
    /// Keeps the trace if it is the first complete lap here, or the fastest.
    @discardableResult public func offerGhost(_ t: GhostTrace, route: Route) -> Bool {
        let need = Int(route.length / GhostTrace.step)
        guard t.times.count >= need, need > 1 else { return false }
        let lap = GhostTrace(times: Array(t.times.prefix(need + 1)))
        if let old = ghost(route: route.id), let a = old.times.last, let b = lap.times.last, b >= a { return false }
        return (try? encoder.encode(lap).write(to: ghostURL(route.id), options: .atomic)) != nil
    }

    // MARK: User files

    /// A name from outside, made harmless as a file name.
    static func fileName(_ s: String) -> String { let bad = CharacterSet(charactersIn: "/:\\\0").union(.controlCharacters).union(.newlines); let t = s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: CharacterSet(charactersIn: ". ")); var o = ""; for c in t { if o.utf8.count + String(c).utf8.count > 160 { break }; o.append(c) }; return o.isEmpty ? "untitled" : o }
    public func saveWorkout(_ w: Workout) throws { try encoder.encode(w).write(to: root.appending(path: "Workouts/\(Self.fileName(w.id)).json"), options: .atomic) }
    public func deleteWorkout(_ id: String) { _ = try? setAside(root.appending(path: "Workouts/\(Self.fileName(id)).json"), in: "Deleted") }
    public func workouts() -> [Workout] {
        ((try? fm.contentsOfDirectory(at: root.appending(path: "Workouts"), includingPropertiesForKeys: nil)) ?? [])
            .compactMap { try? decoder.decode(Workout.self, from: Data(contentsOf: $0)) }.sorted { $0.name < $1.name }
    }
    /// Imported tracks are kept in their original form so better importers can reread them.
    public func saveRouteFile(_ data: Data, name: String, ext: String, biome: Biome) throws { try data.write(to: root.appending(path: "Routes/\(Self.fileName(name)).\(biome.rawValue).\(ext)"), options: .atomic) }
    public func importedRoutes() -> [Route] {
        ((try? fm.contentsOfDirectory(at: root.appending(path: "Routes"), includingPropertiesForKeys: nil)) ?? []).compactMap { u in
            let ext = u.pathExtension.lowercased(), rest = u.deletingPathExtension()
            guard let b = Biome(rawValue: rest.pathExtension), let d = try? Data(contentsOf: u) else { return nil }
            let n = rest.deletingPathExtension().lastPathComponent
            return ext == "fit" ? try? RouteImport.fit(d, name: n, biome: b) : try? RouteImport.gpx(d, name: n, biome: b)
        }
    }

    // MARK: Journal

    struct JournalHeader: Codable { var id: UUID?; var date: Date?; var title: String?; var routeID: String?; var routeName: String?; var workoutID: String?; var profile: RiderProfile?; var startOffset: Double?
        init(id: UUID, date: Date, title: String, route: Route, workoutID: String?, profile: RiderProfile, startOffset: Double) { self.id = id; self.date = date; self.title = title; routeID = route.id; routeName = route.name; self.workoutID = workoutID; self.profile = profile; self.startOffset = startOffset }
        init(from d: Decoder) throws { let c = try d.container(keyedBy: CodingKeys.self); guard c.contains(.title) || c.contains(.routeID) else { throw CocoaError(.coderReadCorrupt) }; id = c.value(.id, or: nil); date = c.value(.date, or: nil); title = c.value(.title, or: nil); routeID = c.value(.routeID, or: nil); routeName = c.value(.routeName, or: nil); workoutID = c.value(.workoutID, or: nil); profile = c.value(.profile, or: nil); startOffset = c.value(.startOffset, or: nil) }
    }
    /// Things that happen now and then, on lines of their own.
    struct JournalEvent: Codable { var event: Kind; enum Kind: Codable { case lap(at: Int), found(String), segment(SegmentResult) } }

    /// Every second of the ride under way, written as it happens.
    ///
    /// It never fails and never makes the ride wait. All lines also stay in memory, so whatever the disk could not take (it was full, it was
    /// unplugged, somebody emptied the folder) is written as soon as it can be.
    public final class Journal: @unchecked Sendable {
        public let id: UUID, url: URL
        /// Told when writing starts to fail, with the reason, and with nil when all is well again. Called on a background queue.
        public var onTrouble: (@Sendable (String?) -> Void)?
        private let queue = DispatchQueue(label: "app.switchback.journal", qos: .utility), encoder: JSONEncoder
        private var lines: [Data] = [], written = 0, end: off_t = 0, file: Int32 = -1, synced = Date.distantPast, trouble: String?, closed = false

        init(url: URL, header: Data, id: UUID, encoder: JSONEncoder) { self.url = url; self.id = id; self.encoder = encoder; add(header) }
        deinit { if file >= 0 { Darwin.close(file) } }

        public func append(_ s: RideSample) { if let d = try? encoder.encode(s.sound) { add(d) } }
        public func lap(at n: Int) { note(.lap(at: n)) }
        public func found(_ place: String) { note(.found(place)) }
        public func segment(_ r: SegmentResult) { note(.segment(r)) }
        private func note(_ k: JournalEvent.Kind) { if let d = try? encoder.encode(JournalEvent(event: k)) { add(d) } }
        private func add(_ d: Data) { queue.async { [self] in guard !closed else { return }; lines.append(d + Data([10])); write() } }

        /// Waits until everything so far is written. True if it was.
        @discardableResult public func flush() -> Bool { queue.sync { write(); sync(); return written == lines.count && trouble == nil } }
        /// Ends the journal. Only throw it away once the ride has been saved.
        public func close(discard: Bool) { queue.sync { guard !closed else { return }; if !discard { write(); sync() }; closed = true; if discard { unlink(url.path) }; if file >= 0 { Darwin.close(file); file = -1 } } }

        private func write() {
            if file >= 0 { var s = stat(); if fstat(file, &s) != 0 || s.st_nlink == 0 || !FileManager.default.fileExists(atPath: url.path) { Darwin.close(file); file = -1 } }
            if file < 0 {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true); file = Darwin.open(url.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644); guard file >= 0 else { return fail(errno) }
                flock(file, LOCK_EX | LOCK_NB); written = 0; end = 0 // Another copy of the app that starts now sees the lock and leaves this ride alone.
            }
            guard written < lines.count else { return }
            let d = lines[written...].reduce(into: Data()) { $0 += $1 }
            let bad: Int32 = d.withUnsafeBytes { p in var o = 0; while o < p.count { let n = pwrite(file, p.baseAddress! + o, p.count - o, end + off_t(o)); if n < 0 { if errno == EINTR { continue }; return errno }; if n == 0 { return ENOSPC }; o += n }; return 0 }
            guard bad == 0 else { ftruncate(file, end); return fail(bad) } // No half lines: the next try starts again from the last whole one.
            end += off_t(d.count); written = lines.count; if trouble != nil { trouble = nil; onTrouble?(nil) }
            if Date.now.timeIntervalSince(synced) > 10 { sync() }
        }
        /// Asks the disk itself to finish, for the day the power goes.
        private func sync() { guard file >= 0 else { return }; if fcntl(file, F_FULLFSYNC) != 0 { fsync(file) }; synced = .now }
        private func fail(_ e: Int32) { let t = String(cString: strerror(e)); if t != trouble { trouble = t; onTrouble?(t) } }
    }

    public func beginJournal(id: UUID = UUID(), date: Date, title: String, route: Route, workoutID: String?, profile: RiderProfile, startOffset: Double = 0) -> Journal {
        let h = try? encoder.encode(JournalHeader(id: id, date: date, title: title, route: route, workoutID: workoutID, profile: profile, startOffset: startOffset))
        return Journal(url: root.appending(path: "Journals/\(id.uuidString).jsonl"), header: h ?? Data("{\"title\":\"Ride\"}".utf8), id: id, encoder: encoder)
    }

    public struct Recovery: Sendable { public var rides: [RideRecord] = []; /// Journals that could not be read, set aside.
        public var kept: [URL] = []; /// Journals that could be read but not saved yet, for example because the disk is full.
        public var waiting = 0; public init() {} }

    /// Rebuilds rides that were cut short. Rides under a minute are dropped; everything else ends up as a ride or in `Kept`.
    public func recoverJournals(resolve: (String) -> Route?) -> Recovery {
        var out = Recovery(); let all = ((try? fm.contentsOfDirectory(at: root.appending(path: "Journals"), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jsonl" }; guard !all.isEmpty else { return out }
        var have = loadAll()
        for u in all {
            let f = Darwin.open(u.path, O_RDONLY | O_CLOEXEC); guard f >= 0 else { out.waiting += 1; continue }; defer { Darwin.close(f) }
            if flock(f, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK { continue } // Somebody is riding it.
            // If the app went down while recovering this one, do less each time: first without its road, then not at all.
            let mark = u.appendingPathExtension("tried"), tries = (try? String(contentsOf: mark, encoding: .utf8)).flatMap { Int($0) } ?? 0; try? "\(tries + 1)".write(to: mark, atomically: true, encoding: .utf8); defer { try? fm.removeItem(at: mark) }
            func keep() { if let k = try? setAside(u, in: "Kept") { out.kept.append(k) } else { out.waiting += 1 } }
            guard tries < 2 else { keep(); continue }; guard let d = try? Data(contentsOf: u) else { out.waiting += 1; continue }
            let j = read(d); if j.samples.count < 60 { if j.unreadable > 1 { keep() } else { try? fm.removeItem(at: u) }; continue }
            let h = j.header, id = h?.id ?? UUID(uuidString: u.deletingPathExtension().lastPathComponent) ?? UUID(), date = h?.date ?? (try? fm.attributesOfItem(atPath: u.path)[.creationDate] as? Date) ?? .now, count = Double(j.samples.count)
            // Saved already, and the app went down just before the journal was thrown away.
            if have.contains(where: { ($0.id == id || abs($0.date.timeIntervalSince(date)) < 1.5) && $0.seconds >= count }) { try? fm.removeItem(at: u); continue }
            let route = tries == 0 ? h?.routeID.flatMap(resolve) : nil, p = (h?.profile ?? profile).sound
            var r = RideRecord(id: id, date: date, title: (h?.title ?? "Ride") + " (recovered)", route: route, workoutID: h?.workoutID, samples: j.samples, profile: p, segments: j.segments)
            if route == nil { r.routeID = h?.routeID; r.routeName = h?.routeName ?? r.routeName }; r.startOffset = h?.startOffset; r.found = j.found.isEmpty ? nil : j.found
            do { try save(r, samples: j.samples, laps: j.laps, profile: p, route: route, fit: tries == 0); try? fm.removeItem(at: u); out.rides.append(r); have.append(r) } catch { out.waiting += 1 }
        }
        return out
    }
    private func read(_ d: Data) -> (header: JournalHeader?, samples: [RideSample], laps: [Range<Int>], found: [String], segments: [SegmentResult], unreadable: Int) {
        var h: JournalHeader?, s: [RideSample] = [], cuts: [Int] = [], found: [String] = [], seg: [SegmentResult] = [], bad = 0
        for l in d.split(separator: 10) { // A torn last line is expected after a crash. Whatever can't be read is stepped over.
            if let x = try? decoder.decode(RideSample.self, from: l) { s.append(x.sound) }
            else if let e = try? decoder.decode(JournalEvent.self, from: l) { switch e.event { case .lap(let n): cuts.append(min(max(n, 0), 10_000_000)); case .found(let p): found.append(p); case .segment(let r): seg.append(r) } }
            else if h == nil, let x = try? decoder.decode(JournalHeader.self, from: l) { h = x } else { bad += 1 }
        }
        var laps: [Range<Int>] = [], from = 0; for c in cuts.sorted() where c > from && c <= s.count { laps.append(from..<c); from = c }; if from > 0, from < s.count { laps.append(from..<s.count) }
        return (h, s, laps, found, seg, bad)
    }
}
