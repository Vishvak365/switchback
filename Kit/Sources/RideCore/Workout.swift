import Foundation

/// What a step asks of the rider. Power is a fraction of FTP so that a workout scales
/// to whoever rides it.
public enum StepTarget: Codable, Equatable, Hashable, Sendable {
    case power(Double)
    case ramp(from: Double, to: Double)
    /// Hold a band of heart-rate reserve; ERG power is steered to keep you there.
    case heartRate(low: Double, high: Double)
    case free
}

public struct WorkoutStep: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var seconds: Double
    public var target: StepTarget
    public var cadence: Int?
    public var note: String?
    public init(_ seconds: Double, _ target: StepTarget, cadence: Int? = nil, note: String? = nil) {
        self.seconds = seconds; self.target = target; self.cadence = cadence; self.note = note
    }

    var sound: WorkoutStep {
        var s = self; s.seconds = seconds.held(0...86_400, or: 0); s.cadence = cadence.map { min(max($0, 0), 250) }; s.note = note.map { String($0.prefix(400)) }; func p(_ v: Double) -> Double { v.held(0...10, or: 0.5) }; func h(_ v: Double) -> Double { v.held(0...1.2, or: 0.5) }
        switch target { case .power(let a): s.target = .power(p(a)); case .ramp(let a, let b): s.target = .ramp(from: p(a), to: p(b)); case .heartRate(let a, let b): s.target = .heartRate(low: min(h(a), h(b)), high: max(h(a), h(b))); case .free: break }; return s
    }
    /// Fraction of FTP at a point in the step. Heart-rate steps report the power you
    /// would expect at that heart rate, for drawing and for the starting guess.
    public func intensity(at t: Double) -> Double {
        switch target {
        case .power(let p): return p
        case .ramp(let a, let b): return a + (b - a) * min(max(t / max(seconds, 1), 0), 1)
        case .heartRate(let lo, let hi): return Self.powerGuess(reserve: (lo + hi) / 2)
        case .free: return 0.55
        }
    }
    /// %HRR tracks %VO2 reserve; FTP sits near 85 % of it.
    static func powerGuess(reserve: Double) -> Double { min(max((reserve - 0.12) / 0.75, 0.35), 1.05) }
}

/// A block in the editor: one step, or a set of steps repeated.
public struct WorkoutBlock: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var repeats: Int
    public var steps: [WorkoutStep]
    public init(_ steps: [WorkoutStep], repeats: Int = 1) { self.steps = steps; self.repeats = repeats }
}

public enum WorkoutCategory: String, Codable, CaseIterable, Sendable {
    case recovery = "Recovery", endurance = "Endurance", heartRate = "Heart rate", tempo = "Tempo & sweet spot"
    case threshold = "Threshold", vo2 = "VO2 max", sprint = "Sprint", race = "Race prep", test = "Tests", custom = "My workouts"
    /// As it reads in the middle of a name: "45 min by heart".
    var spoken: String { switch self { case .heartRate: "by heart"; case .vo2: "VO2 max"; case .tempo: "tempo"; default: rawValue.lowercased() } }
}

public struct Workout: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var category: WorkoutCategory
    public var blocks: [WorkoutBlock]

    public init(id: String = UUID().uuidString, name: String, summary: String = "", category: WorkoutCategory, blocks: [WorkoutBlock]) {
        self.id = id; self.name = name; self.summary = summary; self.category = category; self.blocks = blocks; self = sound
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); name = try c.decode(String.self, forKey: .name); blocks = try c.decode([WorkoutBlock].self, forKey: .blocks); id = c.value(.id, or: UUID().uuidString); summary = c.value(.summary, or: ""); category = c.value(.category, or: .custom); self = sound
    }
    /// The same workout inside what can be ridden: a day at most, every step a real length of time, every number a number. Files and friends can send anything.
    public var sound: Workout {
        var w = self, left = 86_400.0, count = 0; w.name = String(name.prefix(200)); w.summary = String(summary.prefix(4000)); w.blocks = []
        for b in blocks { var k = b; k.steps = b.steps.prefix(500).map(\.sound); let one = k.steps.reduce(0) { $0 + $1.seconds }; guard !k.steps.isEmpty else { continue }
            k.repeats = min(max(b.repeats, 1), 500, (3000 - count) / k.steps.count, one > 0 ? Int(left / one) : 1); guard k.repeats > 0 else { break }; left -= one * Double(k.repeats); count += k.steps.count * k.repeats; w.blocks.append(k) }
        return w
    }

    /// Steps in riding order with repeats expanded and fresh identities.
    public var flattened: [WorkoutStep] {
        blocks.flatMap { b in (0..<max(b.repeats, 1)).flatMap { _ in b.steps.map { var s = $0; s.id = UUID(); return s } } }
    }
    public var duration: Double { blocks.reduce(0) { $0 + Double(max($1.repeats, 1)) * $1.steps.reduce(0) { $0 + $1.seconds } } }

    /// Planned intensity factor and stress score, from 30 s smoothed power.
    public var plannedLoad: (intensity: Double, tss: Double) {
        let steps = flattened
        var ema = 0.0, sum = 0.0, n = 0.0
        for s in steps {
            var t = 0.0
            while t < s.seconds { ema += (s.intensity(at: t) - ema) * (n == 0 ? 1 : 5.0 / 30); sum += pow(ema, 4); n += 1; t += 5 }
        }
        guard n > 0 else { return (0, 0) }
        let f = pow(sum / n, 0.25)
        return (f, f * f * duration / 36)
    }
}

/// Moves through a workout. Pure state: feed it time, read the target.
public struct WorkoutPlayer: Sendable {
    public let workout: Workout
    public private(set) var steps: [WorkoutStep]
    public private(set) var index = 0
    public private(set) var stepElapsed = 0.0
    /// Scales every power target; 1.05 is 5 % harder.
    public var bias = 1.0
    public private(set) var isFinished = false

    public init(_ w: Workout) { workout = w; steps = w.flattened; isFinished = steps.isEmpty }

    public var step: WorkoutStep? { steps.indices.contains(index) && !isFinished ? steps[index] : nil }
    public var next: WorkoutStep? { steps.indices.contains(index + 1) ? steps[index + 1] : nil }
    public var stepRemaining: Double { step.map { max($0.seconds - stepElapsed, 0) } ?? 0 }
    public var totalDuration: Double { steps.reduce(0) { $0 + $1.seconds } }
    public var totalElapsed: Double { steps.prefix(index).reduce(0) { $0 + $1.seconds } + stepElapsed }

    /// Returns true when a new step began.
    @discardableResult public mutating func advance(_ dt: Double) -> Bool {
        guard !isFinished else { return false }
        guard dt.isFinite else { return false }; stepElapsed += dt
        var changed = false
        while let s = step, stepElapsed >= s.seconds - 1e-9 {
            let over = stepElapsed - s.seconds
            index += 1; stepElapsed = max(over, 0); changed = true
            if index >= steps.count { isFinished = true; stepElapsed = 0 }
        }
        return changed
    }
    public mutating func skip() { guard !isFinished else { return }; index += 1; stepElapsed = 0; if index >= steps.count { isFinished = true } }
    /// Restarts the step, or goes to the previous one when pressed near its start.
    public mutating func back() {
        if isFinished { isFinished = false; index = max(steps.count - 1, 0); stepElapsed = 0; return }
        if stepElapsed < 5 { index = max(0, index - 1) }
        stepElapsed = 0
    }
    public mutating func extend(by s: Double) { if steps.indices.contains(index) { steps[index].seconds = max(steps[index].seconds + s, stepElapsed + 1) } }
    public mutating func seek(step i: Int) { index = min(max(i, 0), steps.count - 1); stepElapsed = 0; isFinished = false }

    /// Target watts, or nil in free riding.
    public func targetWatts(ftp: Double) -> Double? {
        guard let s = step else { return nil }
        switch s.target {
        case .free: return nil
        case .heartRate: return s.intensity(at: 0) * ftp * bias
        default: return s.intensity(at: stepElapsed) * ftp * bias
        }
    }
}
