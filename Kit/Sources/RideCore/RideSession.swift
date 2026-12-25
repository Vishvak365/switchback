import Foundation

/// The latest readings from whatever is connected.
public struct SensorFrame: Sendable, Equatable {
    public var power: Double?
    public var altPower: Double?
    public var cadence: Double?
    public var heartRate: Double?
    public var balance: Double?
    /// Speed of the trainer's own wheel, which gives away the gear. Not the speed on the road.
    public var wheelKph: Double?
    public init(power: Double? = nil, altPower: Double? = nil, cadence: Double? = nil, heartRate: Double? = nil, balance: Double? = nil, wheelKph: Double? = nil) {
        self.wheelKph = wheelKph
        self.power = power; self.altPower = altPower; self.cadence = cadence; self.heartRate = heartRate; self.balance = balance
    }
    /// Without the readings that no rider and no trainer can make.
    public var sound: SensorFrame {
        func o(_ v: Double?, _ r: ClosedRange<Double>) -> Double? { v.flatMap { $0.isFinite && r.contains($0) ? $0 : nil } }
        return SensorFrame(power: o(power, 0...4000), altPower: o(altPower, 0...4000), cadence: o(cadence, 0...254), heartRate: o(heartRate, 1...254), balance: o(balance, 0...1), wheelKph: o(wheelKph, 0...250))
    }
}

/// What the trainer should do next.
public enum TrainerCommand: Equatable, Sendable {
    case erg(watts: Double)
    case simulation(grade: Double, crr: Double, windCoefficient: Double)
}

public struct RideSettings: Codable, Equatable, Sendable {
    /// Share of the real gradient sent to the trainer. Speed always uses the real one.
    public var hillFeel = 0.6
    /// Never let a descent feel lighter than this grade, so the pedals keep some load.
    public var descentFloor = -0.02
    public var virtualShifting = true
    public var autoShift = true
    public var preferredCadence = 85.0
    public var physicalRatio = 34.0 / 14.0
    public var autoPause = true
    public var drafting = true
    public init() {}
    /// Settings saved by another version of the app keep everything both of them know.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), p = RideSettings(); hillFeel = c.value(.hillFeel, or: p.hillFeel).held(0...1, or: p.hillFeel); descentFloor = c.value(.descentFloor, or: p.descentFloor).held(-0.2...0, or: p.descentFloor); virtualShifting = c.value(.virtualShifting, or: true); autoShift = c.value(.autoShift, or: true)
        preferredCadence = c.value(.preferredCadence, or: p.preferredCadence).held(40...130, or: p.preferredCadence); physicalRatio = c.value(.physicalRatio, or: p.physicalRatio).held(0.5...6, or: p.physicalRatio); autoPause = c.value(.autoPause, or: true); drafting = c.value(.drafting, or: true)
    }
}

/// Best earlier attempt at a route: seconds elapsed at each 25 m.
public struct GhostTrace: Codable, Equatable, Sendable {
    public static let step = 25.0
    public var times: [Double]
    public init(times: [Double] = []) { self.times = times }
    public func time(at distance: Double) -> Double? {
        let f = distance / Self.step, i = Int(f)
        guard f >= 0, i + 1 < times.count else { return nil }
        return times[i] + (times[i + 1] - times[i]) * (f - Double(i))
    }
    public func distance(at time: Double) -> Double? {
        guard let last = times.last, time <= last, times.count > 1 else { return nil }
        var lo = 0, hi = times.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if times[m] <= time { lo = m } else { hi = m } }
        return (Double(lo) + (time - times[lo]) / max(times[hi] - times[lo], 1e-6)) * Self.step
    }
}

public struct SegmentResult: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var segment: String
    public var name: String
    public var seconds: Double
    public var watts: Double
}

/// A simulated rider. Always labelled as one on screen.
public struct PacePartner: Identifiable, Sendable {
    public let id: String
    public var name: String
    public var wattsPerKg: Double
    public var weight: Double
    public var distance: Double
    public var speed = 7.0
    public var lane: Double
    public var kit: KitStyle
    /// Rides around you at your speed instead of at its own power.
    public var staysWithYou: Bool
    public private(set) var power = 0.0
    public private(set) var cadence = 88.0
    private var physics: RidePhysics
    private var phase: Double, slot: Double?

    public init(id: String, name: String, wattsPerKg: Double, weight: Double = 72, distance: Double, lane: Double, kit: KitStyle, staysWithYou: Bool, phase: Double = 0) {
        self.id = id; self.name = name; self.wattsPerKg = wattsPerKg; self.weight = weight; self.distance = distance; self.lane = lane; self.kit = kit
        self.staysWithYou = staysWithYou; self.phase = phase
        physics = RidePhysics(riderKg: weight, heightCm: 177, bikeKg: 8)
    }

    public mutating func update(route: Route, rider: Double, riderSpeed: Double = 0, time: Double, dt: Double) {
        let grade = route.grade(ridden: distance)
        if staysWithYou {
            // A bunch rides to a place around you, not to a number. The place drifts, and climbs stretch it out.
            let home = slot ?? (distance - rider); slot = home
            let eager = wattsPerKg * 2 * max(sin(time / 97 + phase * 1.7), 0) * (grade > 0.035 ? 2 : 0.6)
            let place = home + 3.5 * sin(time / 31 + phase) + eager, off = place - (distance - rider)
            let want = max(riderSpeed + min(max(off * 0.09, -1.8), 2.2), riderSpeed < 0.3 ? 0 : 0.5), a = min(max((want - speed) * 1.1, -1.6), 0.9)
            speed = max(0, speed + a * dt); distance += speed * dt
            let need = (physics.resistance(speed: speed, grade: grade, draft: distance > rider ? 0.92 : 0.72) + physics.mass * a) * speed / physics.drivetrainEfficiency
            power += (min(max(need, 0), wattsPerKg * weight * 2.4) - power) * min(1, dt / 1.2)
            cadence += ((power < 15 ? 0 : grade > 0.05 ? 74 : 89) - cadence) * min(1, dt / 1.5); return
        }
        // People push on climbs and ease on descents.
        let p = wattsPerKg * weight * (1 + min(max(grade * 3, -0.45), 0.22)) * (1 + 0.04 * sin(time / 23 + phase))
        power += (p - power) * min(1, dt / 1.5)
        speed = physics.step(speed: speed, power: power, grade: grade, draft: 0.9, dt: dt)
        distance += speed * dt
        cadence += ((grade > 0.05 ? 74 : 89) - cadence) * min(1, dt / 4)
    }
}

/// One ride, from the first pedal stroke to the last.
///
/// It owns no timers, sensors or views. Call `tick` with elapsed time and the latest
/// readings; it advances the world and says what the trainer should do. That makes a
/// whole ride testable in milliseconds.
public final class RideSession {
    public enum Mode: String, Sendable { case erg, slope }

    public let route: Route
    public let profile: RiderProfile
    public var settings: RideSettings { didSet { shifter.preferredCadence = settings.preferredCadence; gears.physicalRatio = settings.physicalRatio } }
    public private(set) var startOffset: Double
    /// Picks everyone up and sets them down elsewhere on the road, with the ride so far kept. For films and tests.
    public func move(to metres: Double) { let d = metres - position; position += d; startOffset += d; for i in partners.indices { partners[i].distance += d } }
    public let physics: RidePhysics

    public private(set) var speed = 0.0
    /// Metres ridden, measured from the route start (includes the start offset).
    public private(set) var position: Double
    public private(set) var movingTime = 0.0
    public private(set) var metrics: LiveMetrics
    public private(set) var samples: [RideSample] = []
    public private(set) var isPaused = false
    /// True when the clock stopped by itself because pedalling stopped.
    public private(set) var isAutoPaused = false
    public private(set) var mode: Mode
    public var player: WorkoutPlayer?
    public private(set) var erg = ErgController()
    public private(set) var gears = VirtualGears()
    public private(set) var draft = 1.0
    public private(set) var flow = Flow()
    public var gearSense = GearSense()
    /// Whether heart rate is steering the power now, and how well it can be read.
    public var heartSignal: HeartRateGovernor.Signal? { governor?.signal }
    public var heartSettling: Double? { governor?.settling }
    public private(set) var frame = SensorFrame()
    public private(set) var command: TrainerCommand = .simulation(grade: 0, crr: 0.004, windCoefficient: 0.19)
    /// Watts held in ERG when there is no workout.
    public private(set) var manualTarget: Double
    public private(set) var laps: [Range<Int>] = []
    public private(set) var segmentResults: [SegmentResult] = []
    public private(set) var activeSegment: (segment: Segment, elapsed: Double)?
    public private(set) var trace = GhostTrace(times: [0])
    public var ghost: GhostTrace?
    public var partners: [PacePartner] = []
    /// Ridden distance and lane of other people, for drafting.
    public var others: [(distance: Double, lateral: Double)] = []
    public var lane = 1.7
    /// Extra speed for riders behind when a group chooses to stay together.
    public var catchUp = 1.0
    /// Speed over the road, the pull of the group included. Distance is the sum of this.
    public var roadSpeed: Double { speed * catchUp }
    public var onSample: ((RideSample) -> Void)?
    /// Told where a lap ended, in seconds recorded.
    public var onLap: ((Int) -> Void)?

    private var shifter = AutoShifter()
    private var governor: HeartRateGovernor?
    private var governedStep: Int?
    private var idle = 0.0
    private var sampleClock = 0.0
    private var power1s = 0.0
    private var segmentStart: (Segment, Double, Double)?
    /// Counted every tick. The recorded total moves once a second, which is too coarse for a 30 s sprint.
    private var movingJoules = 0.0
    private var lapStart = 0

    public init(route: Route, profile: RiderProfile, workout: Workout? = nil, settings: RideSettings = .init(), startOffset: Double = 0, airDensity: Double? = nil) {
        let profile = profile.sound, startOffset = startOffset.held(-1e7...1e7, or: 0); self.route = route; self.profile = profile; self.settings = settings; self.startOffset = startOffset
        position = startOffset
        var p = RidePhysics(profile: profile); if let a = airDensity, (0.8...1.6).contains(a) { p.airDensity = a }; physics = p
        metrics = LiveMetrics(profile: profile)
        player = workout.map(WorkoutPlayer.init)
        mode = workout == nil ? .slope : .erg
        manualTarget = (profile.ftp * 0.6 / 5).rounded() * 5
        shifter.preferredCadence = settings.preferredCadence
        gears.physicalRatio = settings.physicalRatio
        if mode == .erg { erg.engage() }
    }

    // MARK: Controls

    public func pause() { isPaused = true }
    public func resume() { isPaused = false; isAutoPaused = false; idle = 0; if mode == .erg { erg.engage() } }

    /// Switch between fixed watts and feeling the road. Works at any power or cadence.
    public func setMode(_ m: Mode) {
        guard m != mode else { return }
        mode = m
        if m == .erg {
            if player == nil, power1s > 40 { manualTarget = (power1s / 5).rounded() * 5 }
            erg.engage()
        } else { erg.disengage() }
    }
    public func adjustTarget(_ watts: Double) {
        let watts = watts.held(-1000...1000, or: 0)
        if governor != nil { governor?.nudge(watts) }
        else if player != nil { player!.bias = min(max(player!.bias + watts / max(profile.ftp, 1), 0.5), 1.5) }
        else { manualTarget = min(max(manualTarget + watts, 40), 1200) }
    }
    public func setManualTarget(_ w: Double) { manualTarget = w.held(40...1200, or: manualTarget) }
    public func shift(_ by: Int) { gears.shift(by); settings.autoShift = false }
    public func setAutoShift(_ on: Bool) { settings.autoShift = on }
    public func skipStep() { player?.skip(); erg.engage() }
    public func previousStep() { player?.back(); erg.engage() }
    public func extendStep(_ s: Double) { guard s.isFinite, abs(s) < 86_400 else { return }; player?.extend(by: s) }
    public func markLap() { if samples.count > lapStart { laps.append(lapStart..<samples.count); lapStart = samples.count; onLap?(lapStart) } }
    public func finish() { if lapStart > 0 { markLap() } }

    // MARK: Reading

    /// Watts the rider is being asked for right now.
    public private(set) var targetWatts: Double?
    public var grade: Double { route.grade(ridden: position) }
    public var elevation: Double { route.elevation(along: route.locate(position).along) }
    public var distance: Double { position - startOffset }
    /// Seconds ahead (negative) or behind (positive) your best ride here.
    public var ghostGap: Double? { ghost?.time(at: distance).map { movingTime - $0 } }
    public var ghostDistance: Double? { ghost?.distance(at: movingTime) }

    // MARK: Advancing

    /// - Parameter dt: seconds since the last call. Any size is safe.
    public func tick(_ dt: Double, _ input: SensorFrame) {
        guard dt > 0, dt.isFinite else { return }; let dt = min(dt, 60), input = input.sound
        frame = input
        let power = max(input.power ?? 0, 0)
        power1s += (power - power1s) * min(1, dt)
        gearSense.update(speedKph: input.wheelKph, cadence: input.cadence, dt: dt); flow.update(power: power1s, target: targetWatts, dt: dt)
        let pedalling = power > 5 || (input.cadence ?? 0) > 20

        if pedalling { idle = 0; if isAutoPaused { resume() } } else { idle += dt }
        if settings.autoPause, idle > 3, !isPaused, !isAutoPaused { isAutoPaused = true }

        let clockRuns = !isPaused && !isAutoPaused
        if clockRuns, player != nil, player!.advance(dt) {
            markLap()
            if let c = player?.step?.cadence { erg.expect(cadence: Double(c)) }
        }
        updateCommand(dt, input, power)

        guard !isPaused else { return }
        advanceRoad(dt, power)
        guard clockRuns || speed > 0.5 else { return }
        record(dt, input, power)
    }

    private func updateCommand(_ dt: Double, _ input: SensorFrame, _ power: Double) {
        var wanted: Double?
        if let p = player, let step = p.step {
            if case .heartRate(let lo, let hi) = step.target {
                let z = HeartRateZones(profile)
                if governor == nil || governedStep != p.index { // It is also nil after going on to a step in watts and back again.
                    // Carry on from the last heart-rate block's finding rather than guess again.
                    let start = governor.map { min($0.watts, step.intensity(at: 0) * profile.ftp * 1.05) } ?? step.intensity(at: 0) * profile.ftp
                    governor = HeartRateGovernor(startWatts: start * p.bias, ftp: profile.ftp); governedStep = p.index
                }
                let running = !isPaused && !isAutoPaused && erg.phase != .ramping
                wanted = running ? governor!.update(bpm: input.heartRate, low: z.bpm(reserve: lo), high: z.bpm(reserve: hi), cadence: input.cadence, dt: dt) : governor!.watts
            } else {
                governor = nil
                wanted = p.targetWatts(ftp: profile.ftp)
            }
        } else if player == nil, mode == .erg { wanted = manualTarget }
        wanted = wanted.map { $0.held(0...2500, or: 0) }; targetWatts = wanted

        if mode == .erg, let wanted, !isPaused {
            if erg.phase == .off { erg.engage() }
            if let w = erg.update(target: wanted, cadence: input.cadence, power: power, dt: dt) { command = .erg(watts: w) }
            return
        }
        // Free steps, slope mode and finished workouts all ride the road.
        if erg.phase != .off { erg.disengage() }
        if settings.virtualShifting, settings.autoShift { gears.shift(shifter.update(cadence: input.cadence, dt: dt)) }
        command = isPaused ? .simulation(grade: 0, crr: 0.004, windCoefficient: 0.1) : slopeCommand(cadence: input.cadence)
    }

    private func slopeCommand(cadence: Double?) -> TrainerCommand {
        let g = max(grade * settings.hillFeel, settings.descentFloor)
        let k = 0.5 * physics.airDensity * physics.cda
        guard settings.virtualShifting else { return .simulation(grade: g, crr: physics.crr, windCoefficient: k) }
        return .simulation(grade: gears.trainerGrade(roadGrade: g, cadence: cadence ?? settings.preferredCadence, physics: physics), crr: physics.crr, windCoefficient: k)
    }

    private func advanceRoad(_ dt: Double, _ power: Double) {
        for i in partners.indices { partners[i].update(route: route, rider: position, riderSpeed: speed, time: movingTime, dt: dt) }
        if settings.drafting {
            var ahead = others.map { (distance: $0.distance - position, lateral: $0.lateral - lane) }
            ahead += partners.map { (distance: $0.distance - position, lateral: $0.lane - lane) }
            let f = Drafting.factor(ahead: ahead)
            draft += (f - draft) * min(1, dt / 0.8)
        } else { draft = 1 }
        // Nobody takes a hairpin at 80 km/h: hold sideways force to what tyres allow.
        let l = route.locate(position)
        let bend = max(abs(route.curvature(along: l.along + (l.reversed ? -1 : 1) * speed * 1.5)), abs(route.curvature(along: l.along)))
        let limit = bend > 0.004 ? (6.5 / bend).squareRoot() : 99
        speed = physics.step(speed: speed, power: power, grade: route.grade(ridden: position), draft: draft, braking: speed > limit ? min((speed - limit) * 1.5, 4) : 0, dt: dt)
        // Air drag at crawling speed is tiny; stop fully rather than creep for a minute.
        if power < 1, speed < 0.4 { speed = max(0, speed - 0.5 * dt) }
        if !speed.isFinite { speed = 0 }; if !draft.isFinite { draft = 1 }; if !catchUp.isFinite { catchUp = 1 }
        let before = position
        position += roadSpeed * dt
        if speed > 0.1 { movingTime += dt; movingJoules += power * dt }
        while Double(trace.times.count) * GhostTrace.step <= distance { trace.times.append(movingTime) }
        trackSegments(from: before, dt: dt, power: power)
    }

    private func trackSegments(from before: Double, dt: Double, power: Double) {
        let a = route.locate(before), b = route.locate(position)
        guard !b.reversed, !a.reversed else { segmentStart = nil; activeSegment = nil; return }
        // Lines are crossed part-way through a tick, so give back the part after the line.
        func overshoot(_ line: Double) -> Double { b.along > a.along ? min(1, max(0, (b.along - line) / (b.along - a.along))) * dt : 0 }
        if let (s, t, joules) = segmentStart {
            if a.along < s.end, b.along >= s.end {
                let late = overshoot(s.end), secs = movingTime - late - t
                segmentResults.append(.init(segment: s.id, name: s.name, seconds: secs, watts: (movingJoules - late * power - joules) / max(secs, 0.1)))
                segmentStart = nil; activeSegment = nil
            } else if b.along < s.start - 5 || b.along > s.end { segmentStart = nil; activeSegment = nil }
            else { activeSegment = (s, movingTime - t) }
        }
        if segmentStart == nil, let s = route.segments.first(where: { a.along < $0.start && b.along >= $0.start }) {
            let late = overshoot(s.start)
            segmentStart = (s, movingTime - late, movingJoules - late * power); activeSegment = (s, 0)
        }
    }

    private func record(_ dt: Double, _ input: SensorFrame, _ power: Double) {
        sampleClock += dt
        while sampleClock >= 1 {
            sampleClock -= 1
            let s = RideSample(t: Double(samples.count), power: power, heartRate: input.heartRate, cadence: input.cadence, speed: roadSpeed, distance: distance,
                               elevation: elevation, grade: grade, target: targetWatts, altPower: input.altPower, balance: input.balance)
            samples.append(s); metrics.add(s); onSample?(s)
        }
    }
}
