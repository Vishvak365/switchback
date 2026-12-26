import Foundation
import RideCore
import os

/// Turns the state of the ride into sound. It knows nothing about loudspeakers: ask it for the next samples from an audio callback, a test or a film.
public final class RideMixer: @unchecked Sendable {
    public struct Levels: Sendable, Equatable { public var bike: Float = 1, world: Float = 1
        /// Drivetrain and tyres apart, for listening to one part at a time.
        public var drive: Float = 1, tyres: Float = 1; public init(bike: Float = 1, world: Float = 1) { self.bike = bike; self.world = world } }
    private let rate: Float, lock: UnsafeMutablePointer<os_unfair_lock>; private var box = SoundScene(), levels = Levels()
    private var s = SoundScene(), lv = Levels(), bike: BikeVoice, mates: [(voice: BikeVoice, place: Placed)], world: WorldVoice, room: Space, left = 0, rung = -1, since: Float = 9, voiceIn = Band(), voiceIn2 = Band(), voiceOut = Band(), voiceOut2 = Band(), n = Noise(99), breath: Float = 0, effort = Glide(), pan = Slope(), pan2 = Slope(), out = Glide(), gb = Glide(), gw = Glide(), told = Biome.forest, sunk: Float = 1; private static let block = 256
    /// How many times the hub has clicked, and how many calls were heard. For tests.
    public var clicks: Int { bike.clicks }; public var calls: Int { world.sung }
    public init(rate: Double, bank: SoundBank = .empty, seed: UInt32 = 1) {
        self.rate = Float(rate); lock = .allocate(capacity: 1); lock.initialize(to: os_unfair_lock()); let r = Float(rate); bike = BikeVoice(r, seed: seed); mates = (0..<3).map { (BikeVoice(r, seed: seed &+ 31 &* UInt32($0 + 1)), Placed(r)) }; world = WorldVoice(r, bank, seed: seed); room = Space(r); voiceIn.set(1150, q: 1.6, r); voiceIn2.set(2700, q: 2, r); voiceOut.set(520, q: 1.3, r); voiceOut2.set(1500, q: 1.6, r); pan.set(5200, r); pan2.set(5600, r); gb.v = 1; gw.v = 1; echoes(.forest, 1) }
    deinit { world.free(); room.free(); mates.forEach { $0.place.free() }; lock.deallocate() }
    /// Tell it what is going on. Any thread, any time.
    public func set(_ scene: SoundScene) { let c = scene.safe; os_unfair_lock_lock(lock); box = c; os_unfair_lock_unlock(lock) }
    public func set(_ l: Levels) { var c = Levels(bike: l.bike.isFinite ? min(max(l.bike, 0), 2) : 1, world: l.world.isFinite ? min(max(l.world, 0), 2) : 1); c.drive = l.drive > 0 ? 1 : 0; c.tyres = l.tyres > 0 ? 1 : 0; os_unfair_lock_lock(lock); levels = c; os_unfair_lock_unlock(lock) }

    private func echoes(_ b: Biome, _ walls: Float) {
        let (tail, bright, echo, lag): (Float, Float, Float, Float) = switch b { case .forest, .autumn: (0.9, 2600, 0, 0.3); case .blossom, .park: (0.6, 2400, 0, 0.3); case .alpine: (1.5, 2300, 0.10, 0.62); case .fjord: (2.1, 2000, 0.16, 0.85); case .desert: (1.1, 3000, 0.20, 0.48); case .volcanic: (0.9, 1900, 0.08, 0.7); case .winter: (0.45, 1300, 0, 0.3); case .coast, .farmland, .highland: (0.45, 1800, 0, 0.3) }; room.set(tail: tail, bright: bright, echo: echo * (0.4 + 0.6 * walls), lag: lag, rate) }
    private func news() {
        if os_unfair_lock_trylock(lock) { s = box; lv = levels; os_unfair_lock_unlock(lock) }; let dt = Float(Self.block) / rate, still = s.paused
        bike.set(kind: s.bike, speed: still ? 0 : s.speed, cadence: still ? 0 : s.cadence, power: s.power, surface: s.surface, wet: s.wet, bridge: s.bridge, braking: s.braking, dirt: s.dirt, shifts: s.shifts, crank: still ? -1 : s.crank)
        func mate(_ i: Int, _ m: SoundScene.Mate) { let d = abs(m.z); mates[i].voice.set(kind: m.bike, speed: d < 45 ? m.speed : 0, cadence: d < 45 ? m.cadence : 0, power: m.power, surface: s.surface, wet: s.wet, bridge: s.bridge, braking: 0, dirt: 0, shifts: 0); mates[i].place.move(x: m.x, z: m.z, gain: d < 45 ? 0.85 : 0, near: 1.6, dull: 1.3) }; mate(0, s.mates.0); mate(1, s.mates.1); mate(2, s.mates.2)
        var w = s; if still { w.speed = 0; w.headwind = 0 }; world.set(w, dt: dt); if s.biome != told { told = s.biome; echoes(s.biome, 1) }; if rung < 0 { rung = s.rings } else if rung != s.rings { rung = s.rings; since = 0 } }

    public func render(_ L: UnsafeMutablePointer<Float>, _ R: UnsafeMutablePointer<Float>, count: Int) {
        for i in 0..<count {
            if left == 0 { news(); left = Self.block }; left -= 1; var l: Float = 0, r: Float = 0, echo: Float = 0; let kb = gb.to(lv.bike, 0.0002), kw = gw.to(lv.world, 0.0002)
            world.next(&l, &r, &echo); l *= kw; r *= kw; echo *= kw
            // Your own bike is below and in front of you: the drivetrain a little to the right, the tyres everywhere.
            var b = bike.next(); b.bike *= lv.drive; b.road *= lv.tyres; l += (b.bike * 0.86 + b.road * 0.98) * kb; r += (b.bike * 1.14 + b.road * 1.02) * kb; echo += (b.bike + b.road * 0.3) * kb * (0.02 + 0.10 * s.walls + 0.03 * s.trees)
            for k in 0..<3 { let on = k == 0 ? s.mates.0.z : k == 1 ? s.mates.1.z : s.mates.2.z; if abs(on) < 60 { let m = mates[k].voice.next(); var a: Float = 0, c: Float = 0; mates[k].place.next(m.bike * 1.2 + m.road * 0.55, &a, &c); l += a * kw; r += c * kw } }
            // Breath follows the heart, not the watts, so it comes and goes slowly.
            let e = effort.to(min(max((s.heart - 118) / 62, 0), 1.15), 1 / (6 * rate)); if e > 0.02 { breath += (0.30 + 0.42 * e) / rate; if breath > 1 { breath -= 1 }; let a = n.next(), inn = breath < 0.40, u = inn ? breath / 0.40 : (breath - 0.40) / 0.60, sh = inn ? sin(u * 3.1416) : sin(pow(u, 0.6) * 3.1416), q = inn ? voiceIn.next(a) * 0.55 + voiceIn2.next(a) * 0.45 : voiceOut.next(a) * 0.9 + voiceOut2.next(a) * 0.4; let y = q * max(sh, 0) * e * e * 0.085 * kb; l += y; r += y }
            // The bell on the handlebar
            if since < 3 { since += 1 / rate; var q: Float = 0; for k in 0..<2 { let u = since - Float(k) * 0.17; if u > 0 { q += (sin(u * 14954) * exp(-u * 3.2) + 0.55 * sin(u * 15023) * exp(-u * 3.0) + 0.42 * sin(u * 38893) * exp(-u * 7) + 0.20 * sin(u * 71000) * exp(-u * 14)) * min(u * 2500, 1) } }; l += q * 0.075; r += q * 0.066; echo += q * 0.04 }
            room.next(echo, &l, &r)
            // Loud things push the rest down for a moment, the way ears do, and nothing ever clips.
            let peak = max(abs(l), abs(r)); let need = peak > 0.55 ? 0.55 / peak : 1; sunk += (need - sunk) * (need < sunk ? 0.02 : 0.00002); let g = out.to(1, 1 / (0.35 * rate)) * sunk; l = tanh(l * g * 1.6); r = tanh(r * g * 1.6); L[i] = l.isFinite ? l : 0; R[i] = r.isFinite ? r : 0 }
    }
}
