import GroupRide
import Metal
import Observation
import QuartzCore
import RenderKit
import RideCore
import SensorKit
import SoundKit
import SwiftUI
import simd

/// One ride as the app sees it: feeds the session, moves the bodies and the camera, and hands calm numbers to the screen.
@MainActor @Observable final class RideModel {
    /// What the screen shows, refreshed eight times a second so that figures can be read.
    struct Shown: Equatable { var power = 0.0, target: Double?, heart: Double?, cadence: Double?, speed = 0.0, grade = 0.0, distance = 0.0, time = 0.0, height = 0.0, gear = "", ghost: Double?, draft = 1.0, wBalance = 1.0, ahead: Double?, aheadKnown: String?, step: WorkoutStep?, next: WorkoutStep?, stepLeft = 0.0, progress = 0.0, along = 0.0, back = false, paused = false, autoPaused = false, ergPhase = ErgController.Phase.off, mode = RideSession.Mode.slope, segment: String?, segmentTime = 0.0, flow = 0.5, signal: HeartRateGovernor.Signal?, trainer = true, zoneSeconds = [Double](repeating: 0, count: 7), kilojoules = 0.0, average = 0.0, normalized = 0.0, load = 0.0 }
    struct Neighbour: Identifiable, Equatable { var id: String, name: String, seconds: Double, watts: Double, simulated: Bool, isYou = false }
    struct Notice: Equatable, Identifiable { var id = UUID(); var title: String, detail: String; var speaker: String?; /// A postcard to show with it.
        var picture: String? }
    struct Callout: Identifiable { var id: String, anchor: CGPoint, label: String, value: String }

    let app: AppModel, plan: RidePlan, session: RideSession, group: GroupSession?, started = Date.now
    /// Why the ride can't be written down as it happens. Shown until it can.
    private(set) var diskTrouble: String?
    private(set) var shown = Shown(); private(set) var neighbours: [Neighbour] = []; private(set) var notice: Notice?; private(set) var trail: [(p: Double, h: Double?, t: Double?)] = []; private(set) var loading = true; private(set) var failure: String?; private(set) var remoteURL: URL?
    var view: RideView.Style { didSet { app.prefs.view = view; shotLeft = 0 } }; var hour: Double; var cloud: Double; var wet: Double; var hideHUD = false
    @ObservationIgnored private(set) var callouts: [Callout] = []; @ObservationIgnored var renderer: Renderer?
    /// Other people out on a real road. Scenery, not company.
    @ObservationIgnored private var traffic: Traffic?
    @ObservationIgnored private var motion = RiderMotion(seed: 7); @ObservationIgnored private var others: [String: RiderMotion] = [:]; @ObservationIgnored private let journal: RideStore.Journal; @ObservationIgnored private var last = 0.0; @ObservationIgnored private var clock = 0.0; @ObservationIgnored private var hudClock = 1.0; @ObservationIgnored private var noticeLeft = 0.0; @ObservationIgnored private var queue: [Notice] = []; @ObservationIgnored private var bunch: Bunch; @ObservationIgnored private var eye = SIMD3<Double>(); @ObservationIgnored private var gaze = SIMD3<Double>(); @ObservationIgnored private var shot = Shot.chase; @ObservationIgnored private var shotLeft = 0.0; @ObservationIgnored private var shotAge = 0.0; @ObservationIgnored private var shotAt = 0.0; @ObservationIgnored private var rng = SystemRandomNumberGenerator(); @ObservationIgnored private var remote: PhoneRemote?; @ObservationIgnored private var sound: RideSound?; @ObservationIgnored private var fatigue = 0.0; @ObservationIgnored private var soak = 0.0; @ObservationIgnored private var dirt = 0.0; @ObservationIgnored private var drinkIn: Double; @ObservationIgnored private var results = 0; @ObservationIgnored private var climbSaid = false; @ObservationIgnored private var halfway = false; @ObservationIgnored private var minuteSaid = -1; @ObservationIgnored private var dirtyLight = Daylight(); @ObservationIgnored private var cadenceHold = 0.0
    private enum Shot: String, CaseIterable { case chase, bike, front, drone, wheel, roadside, glance }
    /// SWITCHBACK_SHOT=bike keeps the TV view on one camera, for pictures.
    private static let pinned = ProcessInfo.processInfo.environment["SWITCHBACK_SHOT"].flatMap(Shot.init)

    init(app: AppModel, plan: RidePlan, group: GroupSession?, at: Double = 0) {
        self.app = app; self.plan = plan; self.group = group; view = app.prefs.view; hour = plan.hour; cloud = plan.cloud; wet = plan.wet; bunch = Bunch(seed: UInt64(Date.now.timeIntervalSince1970)); drinkIn = app.prefs.drinkEvery * 60
        session = RideSession(route: plan.route, profile: app.profile, workout: plan.workout, settings: app.prefs.ride, startOffset: at, airDensity: plan.route.isReal ? plan.route.day(plan.season).airDensity(hour: plan.hour) : nil); traffic = Traffic(route: plan.route, season: plan.season); if plan.ghost { session.ghost = app.store.ghost(route: plan.route.id) }
        if plan.bunch, group == nil { let level = (plan.workout?.plannedLoad.intensity ?? 0.65) * app.profile.wattsPerKg; let k: [(String, UInt32, UInt32, BikeKind, Bool)] = [("Ines", 0xC9472E, 0xF2EFE6, .climber, true), ("Tomas", 0x3B6E8F, 0x1B2A33, .steel, false), ("Aiko", 0x4F8A5B, 0x20312A, .aero, true)]; session.partners = k.enumerated().map { i, q in var s = KitStyle(); s.jersey = q.1; s.accent = q.2; s.bikeKind = q.3; s.femaleBody = q.4; s.ponytail = q.4; s.bike = q.2; s.fade = q.1; s.pattern = [.solid, .hoops, .fade][i]; s.skin = [0xC08A6B, 0x8B5E45, 0xD3A184][i]; return PacePartner(id: "sim\(i)", name: q.0, wattsPerKg: max(level, 1.2) * [1.0, 0.98, 1.03][i], distance: at + [9.0, 14, -6][i], lane: [0.8, 1.9, 1.1][i], kit: s, staysWithYou: true, phase: Double(i) * 2.1) } }
        journal = app.store.beginJournal(date: started, title: plan.workout?.name ?? plan.route.name, route: plan.route, workoutID: plan.workout?.id, profile: app.profile, startOffset: at); let journal = journal; session.onSample = { [weak self] s in self?.sampled(s) }; session.onLap = { journal.lap(at: $0) }; journal.onTrouble = { [weak self] t in Task { @MainActor in self?.diskTrouble = t } }
        app.hub.onButton = { [weak self] b in self?.button(b) }; if app.prefs.sound { sound = RideSound(volume: app.prefs.volume, bike: app.prefs.bikeSound, world: app.prefs.worldSound) }
        Task { [weak self] in try? await Task.sleep(for: .seconds(4)); self?.startPulse() } // Even if no picture ever comes.
    }
    /// The ride goes on without the road.
    func withoutPicture(_ why: String) { if renderer == nil, failure == nil { failure = why }; loading = false; startPulse() }
    func rideOn() { failure = nil }
    func flush() { journal.flush() }
    var isWorthKeeping: Bool { session.samples.count >= 60 }
    func prepare(_ device: MTLDevice) {
        guard renderer == nil, failure == nil else { return }; defer { startPulse() }; level = device.recommendedMaxWorkingSetSize > 9_000_000_000 ? 0 : 1; let q: Quality = app.prefs.quality == "auto" ? (level == 0 ? .high : .balanced) : app.prefs.quality == "high" ? .high : app.prefs.quality == "balanced" ? .balanced : .light
        do { let r = try Renderer(device: device, quality: q); try r.load(plan.route, season: plan.season, at: plan.route.locate(session.position).along); sites = r.sites; renderer = r } catch { failure = error.localizedDescription }; loading = false
    }

    // MARK: Controls
    func toggleMode() { session.setMode(session.mode == .erg ? .slope : .erg); app.hub.send(session.command, urgent: true) }
    func nudge(_ up: Bool) { if session.mode == .erg { session.adjustTarget(up ? 5 : -5) } else { session.shift(up ? 1 : -1) }; app.hub.send(session.command, urgent: true) }
    func togglePause() { session.isPaused || session.isAutoPaused ? session.resume() : session.pause() }
    func wave() { motion.waveHello(); group?.say("👋") }
    private func button(_ b: ControllerButton) { switch b { case .shiftUp, .right, .up, .a: nudge(true); case .shiftDown, .left, .down, .b: nudge(false); case .y: toggleMode(); case .z: session.markLap(); case .power: togglePause() } }
    func startRemote() async { guard remote == nil else { return }; let r = PhoneRemote(); r.onPress = { [weak self] p in Task { @MainActor in self?.press(p) } }; do { let port = try await r.start(); remote = r; remoteURL = r.url(port: port); if remoteURL == nil { app.problem = "This device isn't on a network that your phone can reach." } } catch { app.problem = "The phone shifter couldn't start: \(error.localizedDescription)" } }
    private func press(_ p: PhoneRemote.Press) { switch p { case .up, .harder: nudge(true); case .down, .easier: nudge(false); case .mode: toggleMode(); case .skip: session.skipStep(); case .lap: session.markLap(); case .pause: togglePause(); case .wave: wave() } }
    /// Ends and saves the ride. Nil when there was nothing worth keeping.
    func close(leaving: Bool = true) -> (RideRecord, [RideSample], URL?)? {
        guard !over else { return nil }; over = true; pulse?.invalidate(); session.finish(); app.hub.send(.simulation(grade: 0, crr: 0.004, windCoefficient: 0.1), urgent: true); app.hub.onButton = nil; remote?.stop(); sound?.stop(); if leaving { group?.leave() }; guard isWorthKeeping else { journal.close(discard: true); return nil }
        var r = RideRecord(id: journal.id, date: started, title: plan.workout?.name ?? plan.route.name, route: plan.route, workoutID: plan.workout?.id, samples: session.samples, profile: app.profile, segments: group == nil ? session.segmentResults : []); r.startOffset = session.startOffset; r.found = found.isEmpty ? nil : found
        if group == nil, plan.workout == nil || plan.ghost { app.store.offerGhost(session.trace, route: plan.route) }
        let kept = app.keep(Unsaved(record: r, samples: session.samples, laps: session.laps, profile: app.profile, route: plan.route, journal: journal, why: "")); return (r, session.samples, kept ? app.store.fit(r, route: plan.route) : nil)
    }

    // MARK: Places
    @ObservationIgnored private(set) var found: [String] = []; @ObservationIgnored private var sites: [(place: Place, position: SIMD3<Double>)] = []; @ObservationIgnored private var glance: (place: Place, position: SIMD3<Double>)?; @ObservationIgnored private var glanced: Set<String> = []
    /// Metres to the next place you could see right now, and its name if you have been there.
    private func lookOut() -> (Double, Place)? { let rt = plan.route, l = rt.locate(session.position); return rt.places.compactMap { p -> (Double, Place)? in guard p.when.matches(hour: hour, wet: wet), !found.contains(p.id) else { return nil }; var d = p.at * rt.length - l.along; if l.reversed { d = -d } else if rt.isLoop, d < -20 { d += rt.length }; return d > -20 ? (d, p) : nil }.min { $0.0 < $1.0 } }
    private func explore() {
        guard clock > 4, let (d, p) = lookOut() else { return }
        if d < 14 { found.append(p.id); journal.found(p.id); let before = app.atlas.found[p.id]; post(.init(title: before == nil ? "Found: \(p.name)" : p.name, detail: p.note, picture: p.id)); sound?.chime() }
        if app.prefs.showPlaces, view == .chase || view == .director, d < max(session.speed * 2.2, 16), !glanced.contains(p.id), let s = sites.first(where: { $0.place.id == p.id }) { glanced.insert(p.id); glance = s; shot = .glance; shotLeft = 7; shotAge = 0; eye = .zero }
    }

    @ObservationIgnored private var over = false
    // MARK: Smoothness
    /// True when this machine is happier with a steady 30 frames a second.
    @ObservationIgnored private(set) var calm = false; @ObservationIgnored private var level = 0; @ObservationIgnored private var seen = 0; @ObservationIgnored private var late = 0; @ObservationIgnored private var work = 0.0
    /// Watches for missed frames and gives up a little detail when the graphics chip is the reason. It never goes back up during a ride, so the picture doesn't pump.
    private func pace(_ r: Renderer, _ dt: Double) {
        guard app.prefs.quality == "auto", !calm, clock > 1 else { return }; seen += 1; work += r.gpuMilliseconds; if dt > 0.0215 { late += 1 }; guard seen >= 90 else { return }
        let slow = Double(late) / Double(seen) > 0.10 && work / Double(seen) > 11 || ProcessInfo.processInfo.thermalState == .critical; if ProcessInfo.processInfo.environment["SWITCHBACK_PACE"] != nil { NSLog("pace: level %d, %d of %d late, %.1f ms", level, late, seen, work / Double(seen)) }; seen = 0; late = 0; work = 0; guard slow else { return }
        let steps: [Quality] = [.high, .balanced, .light, .least]; if level < steps.count - 1 { level += 1; r.quality = steps[level] } else { calm = true; r.quality = .light }
    }

    // MARK: Every frame
    func frame(_ out: MTLTexture, _ drawable: CAMetalDrawable?, now: Double) {
        startPulse(); let dt = catchUp(to: now); guard let r = renderer else { return }; if r.skipped > missed + 90 { missed = r.skipped; r.quality = .least }; pace(r, dt); // The chip is out of room: ask for less.
        draw(r, out, drawable, min(dt, 0.25))
    }
    /// The ride must go on when nothing is drawn: a covered window, a hidden app, a display that sleeps. This beat takes over whenever frames stop coming.
    @ObservationIgnored private var pulse: Timer?; @ObservationIgnored private(set) var beats = 0
    @ObservationIgnored private var missed = 0
    private func startPulse() { guard pulse == nil, !over else { return }; let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] t in MainActor.assumeIsolated { guard let self, !self.over else { t.invalidate(); return }; let now = CACurrentMediaTime(); if now - self.last > 0.15 { self.beats += 1; self.catchUp(to: now) } } }; RunLoop.main.add(t, forMode: .common); pulse = t }
    /// Rides up to this moment in small steps. After a long gap (the Mac slept) only the last seconds count.
    @discardableResult private func catchUp(to now: Double) -> Double { guard !over else { return 1 / 60 }
        let gap = last == 0 ? 1 / 60 : min(max(now - last, 0.001), 5) * Rehearsal.rate; last = now; let n = max(Int((gap / 0.1).rounded(.up)), 1); for _ in 0..<n { advance(gap / Double(n)) }; return gap
    }
    private func advance(_ dt: Double) {
        clock += dt; if plan.route.isReal { hour = min(hour + dt / 3600, 23.99) }; app.simulated?.advance(dt); app.hub.tick(); let input = app.hub.frame()
        if let g = group { g.tick(dt, me: RiderState(distance: session.position, speed: session.roadSpeed, power: input.power ?? 0, heartRate: input.heartRate, cadence: input.cadence ?? 0, lane: session.lane, isPaused: session.isPaused)); session.others = g.riders.map { ($0.distance, $0.lane) }; if g.plan.rules == "together", !g.riders.isEmpty { // Everyone is drawn to a shared middle, two abreast, whatever their watts. The leader gives as much as the last one gets.
                let ids = (g.riders.map(\.card.id) + [app.riderID]).sorted(), mine = ids.firstIndex(of: app.riderID) ?? 0, n = Double(ids.count), middle = (g.riders.reduce(session.position) { $0 + $1.distance }) / n
                let place = (Double((ids.count - 1) / 2) / 2 - Double(mine / 2)) * 2.8 + (mine % 2 == 0 ? 0.45 : -0.45), off = middle + place - session.position; session.catchUp = 1 + min(max(off / 7, -0.4), 1.2) * min(clock / 6, 1); let want = mine % 2 == 0 ? 0.95 : 2.15; session.lane += (want - session.lane) * min(1, dt * 0.8)
            } else { session.catchUp = 1 } }
        session.tick(dt, input); app.hub.send(session.command); let live = !session.isPaused; if live { animate(dt, input) } else { motion.step(.init(intensity: 0, cadence: 0, speed: 0, grade: session.grade, heart: nil), dt: dt, bike: app.profile.kit.bikeKind) }; listen(dt, input); hudClock += dt; if hudClock > 0.125 { hudClock = 0; refresh(input) }; tellStories(dt)
    }
    private struct Spot { var p: SIMD3<Double>, f: SIMD3<Double>, right: SIMD3<Double>, lift: Double }
    private func spot(_ d: Double, _ lane: Double, _ r: Renderer) -> Spot { let lane = lane - inside; let rt = plan.route, l = rt.locate(max(d, 0)), s = l.reversed ? -1.0 : 1.0, t = rt.tangent(along: l.along) * s, f = simd_normalize(SIMD3(t.x, 0, t.z)), right = SIMD3(-f.z, 0, f.x); return Spot(p: r.local(rt.position(along: l.along)) + right * lane - [0, rt.fall(lane, along: l.along), 0], f: f, right: right, lift: atan(rt.grade(ridden: max(d, 0)))) }
    private func animate(_ dt: Double, _ i: SensorFrame) {
        let p = app.profile; let worn: Double = min(1, session.metrics.tss / 110) * (1.15 - 0.5 * session.metrics.wBalanceFraction), heat: Double = max((i.power ?? 0) / max(p.ftp, 1) - 0.35, -0.1); fatigue += (worn - fatigue) * min(1, dt / 20); soak = min(max(soak + dt * heat / 1500, 0), 1); if wet > 0.3 { dirt = min(1, dirt + session.speed * dt / 14_000) }
        cadenceHold = i.cadence ?? ((i.power ?? 0) > 15 ? 85 : 0)
        let bend: Double = plan.route.bend(ridden: session.position), soon: Double = plan.route.bend(ridden: session.position + max(session.speed * 1.6, 5)); let beat: Double? = i.heartRate.map { ($0 - p.restHR) / max(p.maxHR - p.restHR, 1) }, hard: Double = (i.power ?? 0) / max(p.ftp, 1)
        motion.step(RiderMotion.Input(intensity: hard, cadence: cadenceHold, speed: session.roadSpeed, grade: session.grade, heart: beat, bend: bend, bendAhead: soon, fatigue: fatigue), dt: dt, bike: p.kit.bikeKind)
        func move(_ id: String, _ d: Double, _ v: Double, _ w: Double, _ c: Double, _ k: BikeKind) { var m = others[id] ?? RiderMotion(seed: UInt64(bitPattern: Int64(id.hashValue))); let now: Double = plan.route.bend(ridden: max(d, 0)), soon: Double = plan.route.bend(ridden: max(d + max(v * 1.6, 5), 0)); let up: Double = plan.route.grade(ridden: max(d, 0)); m.step(RiderMotion.Input(intensity: w, cadence: c, speed: v, grade: up, bend: now, bendAhead: soon), dt: dt, bike: k); others[id] = m }
        for q in session.partners { move(q.id, q.distance, q.speed, q.power / (q.weight * 3.4), q.cadence, q.kit.bikeKind) }; for q in group?.riders ?? [] { move("g\(q.id)", q.distance, q.latest?.speed ?? 0, (q.latest?.power ?? 0) / max(q.card.ftp, 1), q.latest?.cadence ?? 0, q.card.kit.bikeKind) }
        drinkIn -= session.speed > 1 ? dt : 0; if drinkIn < 0, app.prefs.drinkEvery > 0 { drinkIn = app.prefs.drinkEvery * 60; motion.takeDrink(); if let s = bunch.say(.drink, at: clock), let n = session.partners.first?.name { post(.init(title: s, detail: "", speaker: n)) } }
    }
    // MARK: Ears
    @ObservationIgnored private var around = Surroundings(); @ObservationIgnored private var lookAgain = 0.0; @ObservationIgnored private var pace0 = 0.0; @ObservationIgnored private var slowing = 0.0; @ObservationIgnored private var gear = -1; @ObservationIgnored private var strangers: [Int: (p: SIMD3<Double>, crank: Double, v: Double, rpm: Double, kind: BikeKind)] = [:]
    /// SWITCHBACK_EARS=1 writes down what is heard, once a second.
    private static let tellsEars = ProcessInfo.processInfo.environment["SWITCHBACK_EARS"] != nil
    /// Collects what can be heard right now and hands it to the sound.
    private func listen(_ dt: Double, _ i: SensorFrame) {
        guard let sound else { return }; var s = sound.scene; let route = plan.route, k = app.profile.kit, v = session.speed; s.paused = session.isPaused || session.isAutoPaused; s.bike = k.bikeKind; s.helmet = k.helmetShape
        // Slowing down faster than the air could do it means brakes.
        let drop = dt > 0 ? (pace0 - v) / dt : 0; pace0 = v; slowing += (max(drop - 0.9, 0) - slowing) * min(1, dt * 6); s.speed = Float(v); s.cadence = Float(cadenceHold); s.power = Float(i.power ?? 0); s.draft = Float(session.draft); s.headwind = 0.5; s.braking = v > 2 ? Float(min(slowing / 2.5, 1)) : 0; s.dirt = Float(dirt); s.crank = Float(max(motion.pedals, 0).truncatingRemainder(dividingBy: 2 * .pi)); s.heart = Float(i.heartRate ?? 0)
        if gear >= 0, gear != session.gears.index { s.shifts += abs(gear - session.gears.index) }; gear = session.gears.index
        s.wet = Float(wet); s.surface = route.surface(season: plan.season); s.biome = route.biome; s.season = route.isReal ? plan.season : .summer; s.hour = Float(hour); s.isRace = route.isRace(plan.season)
        if let r = renderer { let me = spot(session.position, session.lane, r); lookAgain -= dt
            if lookAgain < 0 { lookAgain = 0.3; around = r.surroundings(at: me.p, forward: me.f, time: clock + 100, hour: hour, wet: wet) }
            func give(_ o: inout Float, _ x: Float) { o += (x - o) * Float(min(1, dt * 2.5)) }
            give(&s.trees, around.trees); give(&s.walls, around.walls); s.bridge = around.isBridge; if let w = around.water { let d = simd_length(w); give(&s.shore, max(0, 1 - d / 280)); give(&s.shoreX, w.x); give(&s.shoreZ, w.y) } else { give(&s.shore, 0) }
            func voices(_ v: Surroundings.Voices) -> SoundScene.Crowd { .init(x: v.at.x, z: v.at.y, talk: min(v.talk, 1.4), cheer: min(v.cheer, 1.6)) }; s.left = voices(around.left); s.right = voices(around.right)
            // Brooks and bells stand where their places stand.
            s.stream = 0; s.bellTower = 1e4; for (p, at) in murmuring(r) { let d = at - me.p, m = Float(simd_length(SIMD2(d.x, d.z))), x = Float(simd_dot(d, me.right)), z = Float(simd_dot(d, me.f)); if Route.murmurs(p), m < 170 { s.stream = 1 - m / 170; s.streamX = x; s.streamZ = z }; if Route.rings(p), m < s.bellTower { s.bellTower = m; s.bellTowerX = x; s.bellTowerZ = z } }
            let c = r.heardCars(at: me.p, forward: me.f, speed: session.roadSpeed).prefix(4).map { SoundScene.Car(id: $0.id, x: $0.at.x, z: $0.at.y, speed: $0.speed, big: $0.isBig) } + Array(repeating: SoundScene.Car(), count: 4)
            // A car keeps its place in the list for as long as it is near, so that its sound never jumps from one to another.
            var free = Array(c.prefix(4)).filter { $0.id != 0 }, held = [s.cars.0, s.cars.1, s.cars.2, s.cars.3]; for n in 0..<4 { if let h = free.firstIndex(where: { $0.id == held[n].id }) { held[n] = free.remove(at: h) } else { held[n] = .init() } }; for n in 0..<4 where held[n].id == 0 && !free.isEmpty { held[n] = free.removeFirst() }; s.cars = (held[0], held[1], held[2], held[3])
            var m = session.partners.map { SoundScene.Mate(x: Float($0.lane - session.lane), z: Float($0.distance - session.position), speed: Float($0.speed), cadence: Float($0.cadence), power: Float($0.power), bike: $0.kit.bikeKind) }
            m += (group?.riders ?? []).map { .init(x: Float($0.lane - session.lane), z: Float($0.distance - session.position), speed: Float($0.latest?.speed ?? 0), cadence: Float($0.latest?.cadence ?? 0), power: Float($0.latest?.power ?? 0), bike: $0.card.kit.bikeKind) }
            m += strangers.values.map { let d = $0.p - me.p; return .init(x: Float(simd_dot(d, me.right)), z: Float(simd_dot(d, me.f)), speed: Float($0.v), cadence: Float($0.rpm), power: 170, bike: $0.kind) }; m.sort { abs($0.z) + abs($0.x) < abs($1.z) + abs($1.x) }; m += Array(repeating: .init(), count: 3); s.mates = (m[0], m[1], m[2]) }
        sound.scene = s; sound.send(); if Self.tellsEars, Int(clock) != Int(clock - dt) { NSLog("ears: %@ %.1f m/s, %.0f rpm, %@, trees %.2f, walls %.2f, bridge %d, shore %.2f, stream %.2f, talk %.2f, cheer %.2f, cars %@, mates %@", s.bike.rawValue, s.speed, s.cadence, "\(s.surface)", s.trees, s.walls, s.bridge ? 1 : 0, s.shore, s.stream, s.left.talk + s.right.talk, s.left.cheer + s.right.cheer, [s.cars.0, s.cars.1].map { String(format: "%.0f/%.0f", $0.x, $0.z) }.joined(separator: " "), [s.mates.0, s.mates.1].map { String(format: "%.1f/%.1f %.0frpm", $0.x, $0.z, $0.cadence) }.joined(separator: " ")) }
    }
    /// The brooks and towers of this road. Those of real places are part of the ground, so they are found by their metre.
    private func murmuring(_ r: Renderer) -> [(Place, SIMD3<Double>)] {
        if speaking == nil { let rt = plan.route; speaking = rt.places.filter { Route.murmurs($0) || Route.rings($0) }.map { p in if let q = sites.first(where: { $0.place.id == p.id }) { return (p, q.position, true) }; let a = p.at * rt.length, t = rt.tangent(along: a), f = simd_normalize(SIMD3(t.x, 0, t.z)); return (p, rt.position(along: a) + SIMD3(-f.z, 0, f.x) * p.away, false) } }
        return speaking!.map { ($0.0, $0.2 ? $0.1 : r.local($0.1)) } }
    @ObservationIgnored private var speaking: [(Place, SIMD3<Double>, Bool)]?
    /// How fast the strangers near you ride and pedal, read off their bikes as they are drawn.
    private func note(_ poses: [RiderPose], _ dt: Double) { guard sound != nil, dt > 0.001 else { return }; var o = strangers; o.removeAll(keepingCapacity: true); for q in poses { let w = strangers[q.id]; var turn = (q.crank - (w?.crank ?? q.crank)).truncatingRemainder(dividingBy: 2 * .pi); if turn < 0 { turn += 2 * .pi }; let rpm = turn > 3 ? 0 : turn / (2 * .pi) / dt * 60; o[q.id] = (q.position, q.crank, q.speed, w.map { $0.rpm + (rpm - $0.rpm) * min(1, dt * 5) } ?? 80, q.style.kit.bikeKind) }; strangers = o }
    /// The bike lane of the park runs down the middle of the drive, not along its right edge.
    private var inside: Double { plan.route.inside }
    /// Nobody rides in shorts through the snow.
    private func dressed(_ k: KitStyle) -> KitStyle { guard plan.route.isReal else { return k }; let t = plan.route.day(plan.season).temperature(hour: hour); var k = k; if t < 16 { k.longSleeves = true }; if t < 11 { k.legs = 2 } else if t < 16 { k.legs = max(k.legs, 1) }; if t < 8 { k.glovesOn = true }; return k }
    @ObservationIgnored private(set) var drawn = 0
    private func draw(_ r: Renderer, _ out: MTLTexture, _ drawable: CAMetalDrawable?, _ dt: Double) {
        drawn += 1; let by = r.move(to: plan.route.locate(session.position).along); if by != .zero { if eye != .zero { eye += by; gaze += by }; glance = nil } // A long road: the world's middle moved on.
        let me = spot(session.position, session.lane, r); var look = RiderLook(dressed(app.profile.kit)); look.sweat = soak; look.wet = wet; look.dirt = dirt; var riders = [motion.pose(id: 1, position: me.p, yaw: atan2(-me.f.x, -me.f.z), lift: me.lift, speed: session.roadSpeed, fatigue: fatigue, style: look)]
        func add(_ id: Int, _ key: String, _ d: Double, _ lane: Double, _ v: Double, _ k: KitStyle, _ alpha: Float) { guard let m = others[key], abs(d - session.position) < 400, d > 0 else { return }; let q = spot(d, lane, r); var l = RiderLook(dressed(k)); l.wet = wet; var p = m.pose(id: id, position: q.p, yaw: atan2(-q.f.x, -q.f.z), lift: q.lift, speed: v, fatigue: 0.2, style: l); p.alpha = alpha; riders.append(p) }
        for (i, p) in session.partners.enumerated() { add(100 + i, p.id, p.distance, p.lane, p.speed, p.kit, 1) }; for p in group?.riders ?? [] { add(1000 + p.id, "g\(p.id)", p.distance, p.lane, p.latest?.speed ?? 0, p.card.kit, p.isFading ? 0.4 : 1) }
        if let g = session.ghostDistance, abs(g - session.distance) > 2.5, abs(g - session.distance) < 400 { let q = spot(g + session.startOffset, 0.9, r); var l = RiderLook(app.profile.kit); l.kit.jersey = 0xBFE0F5; l.kit.accent = 0xBFE0F5; l.kit.trim = 0xEAF6FF; l.kit.bike = 0xBFE0F5; l.kit.fade = 0xBFE0F5; l.kit.pattern = .solid; var p = motion.pose(id: 2, position: q.p, yaw: atan2(-q.f.x, -q.f.z), lift: q.lift, speed: session.speed, fatigue: 0, style: l); p.alpha = 0.42; p.tail = 0; riders.append(p) }
        if traffic != nil { let near = [(session.position, session.lane)] + session.partners.map { ($0.distance, $0.lane) } + (group?.riders ?? []).map { ($0.distance, $0.lane) }; let out = traffic!.poses(time: clock + 100, dt: dt, hour: hour, wet: wet, along: plan.route.locate(session.position).along, others: near.map { (plan.route.locate(max($0.0, 0)).along, $0.1 - inside) }, local: r.local); note(out, dt); riders += out }
        var cam = camera(r, me, dt); var day = Daylight(hour: hour, cloud: cloud, wet: wet, haze: 1 + wet); if plan.route.isReal { day.day = plan.route.day(plan.season) }; if clock < 5.5 { let k = 1 - min(max((clock - 0.8) / 4.4, 0), 1), e = k * k * (3 - 2 * k); let hi = me.p - me.f * 64 + me.right * 30 + [0, 50, 0]; cam.position += (hi - cam.position) * e; cam.position.y = max(cam.position.y, r.groundHeight(x: cam.position.x, z: cam.position.z) + 1); cam.fov += (24 - cam.fov) * e; cam.tilt = e } // It opens as a model on a table, then you drop into it.
        var sf = SceneFrame(camera: cam, riders: riders, daylight: day, time: clock + 100, dt: dt, focus: me.p); sf.glow = session.targetWatts == nil ? 0.5 : session.flow.value; sf.fade = max(0, 1 - clock / 0.7); r.draw(sf, to: out, present: drawable)
        callouts = view == .director && shot != .chase && clock > 6 ? marks(cam, me, Double(out.width) / Double(out.height)) : []
    }
    // MARK: Filming
    /// Rides on quickly without a picture until this spot, so that a film opens with a real past: a graph, a tired body, a warm heart.
    func rehearse(to metres: Double, seconds: Double) { let sum = app.prefs.showPlaces; app.prefs.showPlaces = false; rehearsing = true; for _ in 0..<Int(seconds * 20) { Rehearsal.skipped += 0.05; advance(0.05) }; let back = min(600, metres / 2); session.move(to: metres - back); for _ in 0..<6000 where session.position < metres { Rehearsal.skipped += 0.05; advance(0.05) }; rehearsing = false; app.prefs.showPlaces = sum; last = 0; eye = .zero }
    func roll(intro: Bool) { clock = intro ? 0 : 30; queue = []; notice = nil; noticeLeft = 0; bunchQuiet = 14 }
    func tapeSound(_ u: URL?) { sound?.tape(u) }
    func cut(_ name: String) { shot = ["chase": .chase, "bike": .bike, "front": .front, "drone": .drone, "wheel": .wheel, "roadside": .roadside][name] ?? .chase; shotLeft = 1e9; shotAge = 0; shotAt = session.position + max(session.speed * 2.6, 16); eye = .zero }
    private func camera(_ r: Renderer, _ me: Spot, _ dt: Double) -> Camera {
        shotAge += dt; shotLeft -= dt; if shotLeft <= 0 { switch view { case .chase: shot = .chase; case .director: shot = Self.pinned ?? Shot.allCases.filter { $0 != shot && $0 != .glance }.randomElement(using: &rng) ?? .chase; case .side: shot = .bike; case .front: shot = .front; case .drone: shot = .drone }; shotLeft = view == .director ? Double.random(in: 9...15) : 1e9; shotAge = 0; shotAt = session.position + max(session.speed * 4.5, 24); eye = .zero }
        let t = shotAge; var e = me.p, g = me.p, fov = 50.0
        /// Metres to the right, forward and up of a point on the road.
        func off(_ s: Spot, _ right: Double, _ ahead: Double, _ up: Double) -> SIMD3<Double> { var v = s.p; v += s.right * right; v += s.f * ahead; v.y += up; return v }
        switch shot {
        case .chase: e = off(spot(session.position - 4.7, session.lane, r), 0.55, 0, 1.95); g = off(spot(session.position + 7, session.lane * 0.6, r), 0, 0, 1.05); fov = 52 + min(session.speed, 18) * 0.35
        case .bike: e = off(me, 3.1 + 0.4 * sin(t * 0.2), 1.2 - 0.9 * cos(t * 0.13), 1.15); g = off(me, 0, 0.15, 0.9); fov = 42
        case .front: e = off(spot(session.position + 5.6 - min(t * 0.12, 1.4), session.lane + 0.9, r), 0, 0, 1.25); g = off(me, 0, 0, 1.0); fov = 38
        case .drone: let a = t * 0.05 + 2.6; e = off(me, sin(a) * 21, cos(a) * 21, 12 + 2 * sin(t * 0.2)); g = off(me, 0, 4, 0.6); fov = 42
        case .wheel: e = off(me, 0.95, -1.75, 0.42); g = off(me, 0, 2.2, 0.85); fov = 58
        case .glance: guard let s = glance else { shotLeft = 0; break } // You, and what you came to see behind you.
            var v = s.position - me.p; v.y = 0; let far = simd_length(v), rel = simd_dot(v, me.f) / max(far, 1); if s.place.away == 0 || far < 4 { v = me.f } else if rel < -0.55 { shotLeft = min(shotLeft, 0.3) }; v = simd_normalize(v); let side = simd_normalize(simd_cross(v, [0, 1, 0])); e = me.p - v * 6.6 + side * 1.9 + [0, 1.85, 0]; g = me.p + v * 12 - side * 0.5 + [0, 0.15 + min((s.position.y - me.p.y + 5) / max(far, 14) * 12, 5), 0]; fov = 56
        case .roadside: e = off(spot(shotAt, 3.9, r), 0, 0, 1.5); g = off(me, 0, 0, 1.0); fov = min(46, max(9, 180 / max(simd_distance(e, g), 3.5))); if session.position > shotAt + 22 { shotLeft = 0 } }
        if eye == .zero { eye = e; gaze = g } else { // Follow the road's motion exactly and only smooth what is left, so nothing lags at speed.
            let step = me.f * (session.roadSpeed * dt), slow = exp(-dt * 9), fast = exp(-dt * 12); if shot == .roadside { eye = e } else { eye += step; eye = e + (eye - e) * slow }; gaze += step; gaze = g + (gaze - g) * fast }
        var p = eye; p.y = max(p.y, r.groundHeight(x: p.x, z: p.z) + 0.35); return Camera(position: p, target: gaze, fov: fov)
    }
    /// Television call-outs: a line from the body to the number it makes.
    private func marks(_ c: Camera, _ me: Spot, _ aspect: Double) -> [Callout] {
        let f = simd_normalize(c.target - c.position), rt = simd_normalize(simd_cross(f, [0, 1, 0])), u = simd_cross(rt, f), h = tan(c.fov * .pi / 360); func at(_ w: SIMD3<Double>) -> CGPoint? { let d = w - c.position, z = simd_dot(d, f); guard z > 0.3 else { return nil }; let q = CGPoint(x: 0.5 + simd_dot(d, rt) / z / h / aspect / 2, y: 0.5 - simd_dot(d, u) / z / h / 2); return (0.02...0.98).contains(q.x) && (0.02...0.9).contains(q.y) ? q : nil }
        var o: [Callout] = []; if let h = shown.heart, let a = at(me.p + [0, 1.28, 0] + me.f * 0.2) { o.append(.init(id: "heart", anchor: a, label: "Heart rate", value: "\(Int(h))")) }; if let a = at(me.p + [0, 0.62, 0]) { o.append(.init(id: "power", anchor: a, label: "Watts", value: "\(Int(shown.power))")) }; if let a = at(me.p + me.f * 0.6 + [0, 0.34, 0]) { o.append(.init(id: "speed", anchor: a, label: app.profile.units == .metric ? "km/h" : "mph", value: Say.speed(shown.speed, app.profile.units))) }; return o
    }

    // MARK: The screen
    private func refresh(_ i: SensorFrame) {
        var s = shown; let k = 0.35; s.power += ((i.power ?? 0) - s.power) * k; s.heart = i.heartRate; s.cadence = i.cadence; s.speed = session.roadSpeed; s.grade += (session.grade * 100 - s.grade) * 0.25; s.distance = session.distance; let a = lookOut(); s.ahead = a.flatMap { $0.0 < 1500 ? max($0.0, 0) : nil }; s.aheadKnown = a.flatMap { app.atlas.found[$0.1.id] == nil ? nil : $0.1.name }; s.time = session.movingTime; s.height = session.elevation; s.target = session.targetWatts; s.mode = session.mode; s.ergPhase = session.erg.phase; s.paused = session.isPaused; s.autoPaused = session.isAutoPaused; s.draft = session.draft; s.flow = session.flow.value; s.signal = session.heartSignal; s.ghost = session.ghostGap; s.wBalance = session.metrics.wBalanceFraction; s.trainer = app.hub.device(.trainer)?.state == .live
        s.gear = session.settings.virtualShifting ? "\(session.gears.index + 1)" : session.gearSense.gear?.text ?? "–"; s.step = session.player?.step; s.next = session.player?.next; s.stepLeft = session.player?.stepRemaining ?? 0; s.progress = session.player.map { $0.totalElapsed / max($0.totalDuration, 1) } ?? 0; let l = plan.route.locate(session.position); s.along = l.along / plan.route.length; s.back = l.reversed; s.segment = session.activeSegment?.segment.name; s.segmentTime = session.activeSegment?.elapsed ?? 0
        let m = session.metrics; s.zoneSeconds = m.powerZoneSeconds; s.kilojoules = m.kilojoules; s.average = m.averagePower; s.normalized = m.normalizedPower; s.load = m.tss; if s != shown { shown = s }
        let v = max(session.speed, 3); var n = session.partners.map { Neighbour(id: $0.id, name: $0.name, seconds: ($0.distance - session.position) / v, watts: $0.power, simulated: true) }; n += (group?.riders ?? []).map { Neighbour(id: "g\($0.id)", name: $0.card.name, seconds: ($0.distance - session.position) / v, watts: $0.latest?.power ?? 0, simulated: false) }; if !n.isEmpty { n.append(.init(id: "me", name: "You", seconds: 0, watts: s.power, simulated: false, isYou: true)) }; n.sort { $0.seconds > $1.seconds }; if n != neighbours { neighbours = n }
        remote?.set(.init(gear: s.gear, watts: Int(s.power), heart: s.heart.map { Int($0) }, target: s.target.map { Int($0) }, mode: s.mode.rawValue, step: s.step?.note))
    }
    private func sampled(_ s: RideSample) { journal.append(s); trail.append((s.power, s.heartRate, s.target)); if trail.count > 600 { trail.removeFirst(trail.count - 600) } }
    func post(_ n: Notice) { queue.append(n) }
    @ObservationIgnored private var rehearsing = false; @ObservationIgnored private var bunchQuiet = 0.0
    private func tellStories(_ dt: Double) {
        guard !rehearsing else { return }; bunchQuiet -= dt
        explore()
        noticeLeft -= dt; if noticeLeft <= 0 { if !queue.isEmpty { notice = queue.removeFirst(); noticeLeft = notice?.picture == nil ? 5.5 : 8 } else if notice != nil { notice = nil } }
        if session.segmentResults.count > results, let r = session.segmentResults.last { session.segmentResults[results...].forEach { journal.segment($0) }; results = session.segmentResults.count; let best = app.rides.flatMap(\.segments).filter { $0.segment == r.segment }.map(\.seconds).min(); post(.init(title: r.name, detail: "\(Say.clock(r.seconds)) at \(Int(r.watts)) W" + (best.map { r.seconds < $0 ? ", your best by \(Say.clock($0 - r.seconds))" : ", \(Say.clock(r.seconds - $0)) off your best" } ?? ", first time"))); if let l = bunch.say(.summit, at: clock) { talk(l) } }
        guard clock > 8 else { return }; if let l = bunch.say(.hello, at: clock > 9 ? -1000 : clock) { talk(l) }; if session.activeSegment?.segment.kind == .climb, !climbSaid { climbSaid = true; if let l = bunch.say(.climbStarts, at: clock) { talk(l) } } else if session.activeSegment == nil { climbSaid = false }
        if !halfway, shown.progress > 0.5 { halfway = true; if let l = bunch.say(.halfway, at: clock) { talk(l) } }; if session.flow.streak > 90, let l = bunch.say(.strong, at: clock) { talk(l) }; if let p = session.player, let s = p.step, s.intensity(at: 0) > 0.9, p.stepRemaining < 60, p.stepRemaining > 55, minuteSaid != p.index { minuteSaid = p.index; if let l = bunch.say(.lastMinute, at: clock) { talk(l) } }
    }
    private func talk(_ s: String) { guard bunchQuiet <= 0, let n = session.partners.min(by: { abs($0.distance - session.position) < abs($1.distance - session.position) })?.name else { return }; post(.init(title: s, detail: "", speaker: n)) }
}
