import Foundation
import RideCore

/// Plays a recording round and round. The end melts into the beginning, so there is no seam to notice.
struct Loop { private var at: Float = 0, step: Float = 1, gain = Glide(), clip: SoundBank.Clip?, data: UnsafeMutablePointer<Float>?; var want: Float = 0
    init() {}
    init(_ b: SoundBank, _ i: SoundBank.Bed, _ rate: Float, start: Float) { guard i.rawValue < b.beds.count, b.beds[i.rawValue].count > 100_000 else { return }; let c = b.beds[i.rawValue]; clip = c; data = b.data.advanced(by: c.at); step = c.rate / rate; at = start * Float(c.count) * 0.5 }
    var silent: Bool { clip == nil || want <= 0 && gain.v < 1e-5 }
    @inline(__always) mutating func next(_ k: Float) -> (Float, Float) {
        guard let c = clip, let d = data else { return (0, 0) }; let g = gain.to(want, k), fade: Float = 66_000, end = Float(c.count) - 2; at += step; if at >= end { at -= end - fade }; let i = Int(at), f = at - Float(i), n = c.channels
        @inline(__always) func rd(_ i: Int, _ f: Float, _ ch: Int) -> Float { let p = d + i * n + min(ch, n - 1); return p[0] * (1 - f) + p[n] * f }
        var l = rd(i, f, 0), r = n > 1 ? rd(i, f, 1) : l; let left = end - at; if left < fade { let u = left / fade, o = fade - left, j = Int(o), e = o - Float(j), a = u.squareRoot(), b = (1 - u).squareRoot(); l = l * a + rd(j, e, 0) * b; r = n > 1 ? r * a + rd(j, e, 1) * b : l }; return (l * g, r * g) }
}

/// A bird, a sheep, an elk: it stays where it is while you ride past, and calls when it likes.
struct Singer { var call = SoundBank.Call.robin, x: Float = 0, z: Float = -1e4, wait: Float = 0, pause: Float = 4, loud: Float = 0, clip: SoundBank.Clip?, at: Float = 0, step: Float = 1, send: Float = 0, busy = false, left = 0; var place: Placed }

/// Who lives here, how often they are heard, how far from the road they keep, how long they rest, and when.
private struct Kin { var call: SoundBank.Call, often: Float, near: Float, far: Float, rest: Float, loud: Float, from: Float = 5, to: Float = 21, seasons: UInt8 = 0b0111
    func isUp(_ h: Float, _ s: Season) -> Bool { let on = from <= to ? h >= from && h < to : h >= from || h < to; let k: UInt8 = switch s { case .spring: 1; case .summer: 2; case .autumn: 4; case .winter: 8 }; return on && seasons & k != 0 } }
private let all: UInt8 = 0b1111
/// Written as constants so that the audio thread only reads them.
private let fauna: [Biome: [Kin]] = [
    .alpine: [.init(call: .nutcracker, often: 1, near: 15, far: 60, rest: 9, loud: 0.6, seasons: all), .init(call: .thrush, often: 1.2, near: 10, far: 45, rest: 5, loud: 0.6), .init(call: .whitecrown, often: 1.4, near: 6, far: 30, rest: 6, loud: 0.5), .init(call: .raven, often: 0.7, near: 30, far: 110, rest: 7, loud: 1, seasons: all), .init(call: .solitaire, often: 0.8, near: 12, far: 50, rest: 3, loud: 0.45), .init(call: .sheep, often: 0.5, near: 15, far: 60, rest: 7, loud: 0.55)],
    .forest: [.init(call: .thrush, often: 1.5, near: 8, far: 40, rest: 5, loud: 0.65), .init(call: .robin, often: 1.3, near: 7, far: 35, rest: 3, loud: 0.6), .init(call: .vireo, often: 1.2, near: 6, far: 30, rest: 4, loud: 0.5), .init(call: .flycatcher, often: 1, near: 12, far: 50, rest: 6, loud: 0.6), .init(call: .jay, often: 0.6, near: 12, far: 50, rest: 9, loud: 0.6, seasons: all), .init(call: .flicker, often: 0.6, near: 15, far: 60, rest: 11, loud: 0.5), .init(call: .warbler, often: 1.2, near: 5, far: 28, rest: 5, loud: 0.45), .init(call: .raven, often: 0.3, near: 40, far: 120, rest: 8, loud: 0.9, seasons: all)],
    .autumn: [.init(call: .jay, often: 1.2, near: 10, far: 45, rest: 8, loud: 0.6, seasons: all), .init(call: .flicker, often: 0.8, near: 15, far: 60, rest: 11, loud: 0.5), .init(call: .robin, often: 0.8, near: 8, far: 35, rest: 4, loud: 0.55), .init(call: .crane, often: 0.4, near: 60, far: 140, rest: 14, loud: 1, seasons: all), .init(call: .elk, often: 0.6, near: 60, far: 150, rest: 22, loud: 1.1, from: 17, to: 9, seasons: all), .init(call: .raven, often: 0.5, near: 40, far: 120, rest: 8, loud: 0.9, seasons: all)],
    .coast: [.init(call: .osprey, often: 1, near: 25, far: 80, rest: 9, loud: 0.7), .init(call: .savannah, often: 1, near: 5, far: 25, rest: 6, loud: 0.45), .init(call: .blackbird, often: 1, near: 8, far: 35, rest: 5, loud: 0.55), .init(call: .sheep, often: 0.6, near: 15, far: 60, rest: 8, loud: 0.55, seasons: all)],
    .fjord: [.init(call: .osprey, often: 0.8, near: 30, far: 90, rest: 10, loud: 0.7), .init(call: .loon, often: 0.8, near: 60, far: 160, rest: 16, loud: 1, from: 18, to: 9), .init(call: .sheep, often: 1, near: 15, far: 70, rest: 7, loud: 0.6), .init(call: .raven, often: 0.9, near: 40, far: 130, rest: 8, loud: 1, seasons: all), .init(call: .blackbird, often: 0.7, near: 10, far: 40, rest: 5, loud: 0.5)],
    .highland: [.init(call: .sheep, often: 2, near: 10, far: 70, rest: 6, loud: 0.65, seasons: all), .init(call: .savannah, often: 1, near: 6, far: 30, rest: 6, loud: 0.45), .init(call: .raven, often: 0.9, near: 40, far: 130, rest: 8, loud: 1, seasons: all), .init(call: .elk, often: 0.3, near: 80, far: 170, rest: 25, loud: 1.1, from: 17, to: 9, seasons: 0b0100), .init(call: .crane, often: 0.3, near: 70, far: 150, rest: 16, loud: 0.9)],
    .farmland: [.init(call: .meadowlark, often: 1.8, near: 8, far: 45, rest: 6, loud: 0.65), .init(call: .savannah, often: 1.3, near: 5, far: 25, rest: 6, loud: 0.45), .init(call: .blackbird, often: 1.1, near: 8, far: 35, rest: 5, loud: 0.55), .init(call: .robin, often: 0.9, near: 8, far: 35, rest: 4, loud: 0.55), .init(call: .sheep, often: 0.9, near: 15, far: 70, rest: 8, loud: 0.6, seasons: all), .init(call: .crane, often: 0.25, near: 70, far: 150, rest: 16, loud: 0.9)],
    .desert: [.init(call: .raven, often: 1, near: 40, far: 140, rest: 9, loud: 1, seasons: all), .init(call: .meadowlark, often: 0.5, near: 15, far: 60, rest: 9, loud: 0.55, from: 5, to: 10), .init(call: .poorwill, often: 1.6, near: 15, far: 60, rest: 1.6, loud: 0.6, from: 20, to: 5), .init(call: .solitaire, often: 0.4, near: 20, far: 60, rest: 4, loud: 0.4)],
    .winter: [.init(call: .raven, often: 0.8, near: 40, far: 140, rest: 12, loud: 1, seasons: all), .init(call: .nutcracker, often: 0.5, near: 20, far: 70, rest: 14, loud: 0.55, seasons: all)],
    .volcanic: [.init(call: .sheep, often: 0.8, near: 20, far: 80, rest: 9, loud: 0.6), .init(call: .raven, often: 0.9, near: 40, far: 130, rest: 9, loud: 1, seasons: all), .init(call: .crane, often: 0.5, near: 60, far: 150, rest: 14, loud: 0.9), .init(call: .loon, often: 0.4, near: 70, far: 160, rest: 18, loud: 0.9, from: 18, to: 9)],
    .blossom: [.init(call: .blackbird, often: 1.6, near: 7, far: 35, rest: 5, loud: 0.6), .init(call: .warbler, often: 1.4, near: 5, far: 25, rest: 5, loud: 0.5), .init(call: .thrush, often: 0.8, near: 10, far: 45, rest: 6, loud: 0.6), .init(call: .vireo, often: 0.8, near: 6, far: 30, rest: 4, loud: 0.45)],
    .park: [.init(call: .robin, often: 1.6, near: 6, far: 30, rest: 3.5, loud: 0.55), .init(call: .jay, often: 0.7, near: 10, far: 45, rest: 9, loud: 0.55, seasons: all), .init(call: .warbler, often: 0.9, near: 5, far: 25, rest: 6, loud: 0.42), .init(call: .flicker, often: 0.5, near: 15, far: 50, rest: 12, loud: 0.45), .init(call: .yellowthroat, often: 0.6, near: 8, far: 35, rest: 6, loud: 0.4)]]

/// Everything around the bike.
struct WorldVoice {
    private let rate: Float, bank: SoundBank; private var n: Noise, m: Noise, singers: [Singer], loops: [Loop], shore: Placed, brook: Placed, crowdL: Placed, crowdR: Placed, cheerL: Placed, cheerR: Placed, tower: Placed, cars: [CarVoice], thunder: Singer
    private var clapL = (Modes(), Knock()), clapR = (Modes(), Knock()), cowbell = Modes(), cowHit = Knock(), cowWait: Float = 1, cowRun = 0, cowSide = false, bell = Modes(), strike = Knock(rough: 0.1), bellWait: Float = 3
    private var ears = (Slope(), Slope(), Slope(), Slope()), rush = (Band(), Band()), slow = (Slope(), Slope(), Slope()), whistle = Band(), leafL = Slope(), leafR = Slope(), leafTopL = Slope(), leafTopR = Slope(), drops = Modes(), dropHit = Knock(), rainL = Slope(), rainR = Slope(), rainTopL = Slope(), rainTopR = Slope(), city = (Slope(), Slope(), Slope(), Slope()), puddle = Modes(), puddleHit = Knock()
    private var airLoud = Glide(), leafLoud = Glide(), rainLoud = Glide(), cityLoud = Glide(), gust: Float = 1, k: Float = 0; private(set) var s = SoundScene(), sung = 0
    init(_ rate: Float, _ bank: SoundBank, seed: UInt32) {
        self.rate = rate; self.bank = bank; n = Noise(seed &+ 1); m = Noise(seed &+ 2); singers = (0..<7).map { _ in Singer(place: Placed(rate)) }; thunder = Singer(call: .thunder, place: Placed(rate)); cars = (0..<4).map { CarVoice(rate, seed: seed &+ 10 &+ UInt32($0)) }
        var g = Noise(seed &+ 5); loops = SoundBank.Bed.allCases.map { Loop(bank, $0, rate, start: g.unit()) }; shore = Placed(rate); brook = Placed(rate); crowdL = Placed(rate); crowdR = Placed(rate); cheerL = Placed(rate); cheerR = Placed(rate); tower = Placed(rate); k = 1 / (0.6 * rate)
        clapL.0 = Modes([(980, 5, 1), (1450, 4, 0.9), (2200, 2.5, 0.5), (640, 5, 0.4)], rate); clapR.0 = Modes([(1100, 5, 1), (1620, 4, 0.8), (2450, 2.5, 0.5), (700, 5, 0.4)], rate); cowbell = Modes([(562, 90, 1), (845, 120, 0.9), (1510, 60, 0.6), (2240, 45, 0.45), (3320, 30, 0.3), (4650, 18, 0.2)], rate)
        // A church bell: the hum an octave below, the strike note, and the minor third that makes it a bell.
        bell = Modes([(131, 3800, 0.5), (262, 2300, 0.8), (314, 1900, 0.85), (393, 1200, 0.35), (524, 1500, 1), (786, 700, 0.45), (1052, 420, 0.4), (1420, 230, 0.25)], rate); drops = Modes([(1250, 3.5, 1), (1900, 2.6, 0.8), (2900, 1.8, 0.5), (720, 5, 0.6)], rate); puddle = Modes([(1650, 7, 0.7), (2350, 5, 0.6), (3300, 4, 0.35)], rate)
        slow = (Slope(0.35, rate), Slope(1.7, rate), Slope(0.09, rate)); rainL.set(1700, rate); rainR.set(1600, rate); rainTopL.set(7600, rate); rainTopR.set(7300, rate); city = (Slope(130, rate), Slope(120, rate), Slope(520, rate), Slope(480, rate))
    }
    func free() { singers.forEach { $0.place.free() }; thunder.place.free(); cars.forEach { $0.place.free() }; [shore, brook, crowdL, crowdR, cheerL, cheerR, tower].forEach { $0.free() } }

    private func bump(_ x: Float, _ at: Float, _ wide: Float) -> Float { let d = (x - at) / wide; return exp(-d * d) }
    /// New numbers, once per block of sound. `dt` is how long that block lasts.
    mutating func set(_ scene: SoundScene, dt: Float) {
        s = scene; let h = s.hour, night = h < 5 || h > 20.8, warm = s.season != .winter && s.biome != .winter, rain = s.wet > 0.25 ? s.wet : 0, wind = 0.35 + 0.25 * abs(s.headwind) / 5 + 0.3 * rain
        let woods = s.trees; func bed(_ b: SoundBank.Bed, _ g: Float) { loops[b.rawValue].want = s.paused ? g * 0.6 : g }
        // The air of the place
        bed(.windTrees, woods * 0.30 * wind + (s.biome == .winter ? 0.05 : 0.015)); let dawn = bump(h, 5.9, 1.3) + 0.35 * bump(h, 19.6, 1.0); let singing = warm && s.biome != .desert && s.biome != .volcanic && s.season != .autumn
        bed(.dawn, singing ? min(dawn, 1) * (0.05 + 0.20 * woods + (s.biome == .park ? 0.05 : 0)) * (1 - rain) : 0); bed(.crickets, night && warm && s.season != .spring ? 0.16 * (1 - rain) * (s.biome == .fjord || s.biome == .alpine ? 0.35 : 1) : 0)
        bed(.frogs, night && s.season == .spring && s.shore > 0.05 ? 0.16 * s.shore : 0); bed(.marsh, warm && s.shore > 0.05 && s.biome != .coast && s.biome != .fjord && (h < 9 || h > 18) ? 0.12 * s.shore : 0)
        bed(.cicadas, s.season == .summer && h > 10 && h < 19 && (s.biome == .desert || s.biome == .blossom || s.isRace || s.biome == .coast) ? (s.biome == .desert ? 0.05 : 0.075) * (1 - rain) : 0)
        let sea = s.biome == .coast || s.biome == .fjord; bed(.waves, sea ? 0.62 * s.shore : 0.13 * s.shore); bed(.stream, 0.55 * s.stream); shore.move(x: s.shoreX, z: s.shoreZ, gain: 1, near: 60); brook.move(x: s.streamX, z: s.streamZ, gain: 1, near: 12)
        let talk = max(s.left.talk, s.right.talk), cheer = max(s.left.cheer, s.right.cheer); bed(.crowdTalk, talk > 0.01 ? 0.5 : 0); bed(.crowdStreet, talk > 0.01 ? 0.4 : 0); bed(.crowdLoud, cheer > 0.01 ? 0.5 : 0)
        crowdL.move(x: s.left.x, z: s.left.z, gain: min(s.left.talk, 1.5), near: 9); crowdR.move(x: s.right.x, z: s.right.z, gain: min(s.right.talk, 1.5), near: 9); cheerL.move(x: s.left.x, z: s.left.z, gain: min(s.left.cheer, 1.5), near: 11); cheerR.move(x: s.right.x, z: s.right.z, gain: min(s.right.cheer, 1.5), near: 11)
        // Wind in the ears, from the speed of the air and not of the bike
        let air = max(s.speed + s.headwind, 0) * (0.35 + 0.65 * s.draft), w = air / 11, cap: Float = s.helmet == .aero ? 0.72 : 1; airLoud.v += (min(w * w, 5) * cap - airLoud.v) * min(dt * 3, 1); let f = 60 + 24 * air; ears.0.set(f, rate); ears.1.set(f * 1.9, rate); ears.2.set(f * 0.95, rate); ears.3.set(f * 1.8, rate)
        rush.0.set(360 + 38 * air, q: 0.7, rate); rush.1.set(390 + 36 * air, q: 0.7, rate); whistle.set(880 + 46 * air, q: 6, rate); leafL.set(900, rate); leafR.set(860, rate); leafTopL.set(4800, rate); leafTopR.set(5100, rate)
        leaf = woods * (0.010 + 0.016 * wind); rainWant = rain; cityWant = s.biome == .park ? 0.10 * (0.5 + 0.5 * Cityhum(h)) : 0
        // Creatures
        let step = s.speed * dt; let list = fauna[s.biome] ?? []; let quiet = rain > 0.3
        for i in singers.indices { singers[i].z -= step; if singers[i].z < -90 - Float(i) * 8 || singers[i].loud == 0 { settle(i, list, quiet) }; sing(i, dt) }
        // Thunder, far away and seldom
        thunder.wait -= dt; if s.wet > 0.6, thunder.wait < 0, !thunder.busy, bank.calls.count > SoundBank.Call.thunder.rawValue, let c = bank.calls[SoundBank.Call.thunder.rawValue].first { thunder.clip = c; thunder.at = 0; thunder.step = c.rate / rate * (0.8 + 0.3 * m.unit()); thunder.busy = true; thunder.loud = 0.25 + 0.35 * m.unit(); thunder.x = m.next() * 300; thunder.z = 200 * m.next(); thunder.wait = 45 + 90 * m.unit(); thunder.place.jump() }; thunder.place.move(x: thunder.x, z: thunder.z, gain: thunder.loud, near: 260, dull: 0.35)
        withUnsafeBytes(of: s.cars) { _ in }; cars[0].set(s.cars.0, wet: s.wet); cars[1].set(s.cars.1, wet: s.wet); cars[2].set(s.cars.2, wet: s.wet); cars[3].set(s.cars.3, wet: s.wet)
        bellWait -= dt; if s.bellTower < 420, bellWait < 0 { strike.strike(1, 1.4, rate); bellWait = 2.7 }; tower.move(x: s.bellTowerX, z: s.bellTowerZ, gain: s.bellTower < 420 ? 0.5 : 0, near: 60, dull: 0.4)
        clap = (s.left.cheer, s.right.cheer); if s.isRace, cheer > 0.05 { cowWait -= dt; if cowWait < 0 { cowHit.strike(0.5 + 0.5 * m.unit(), 0.35, rate); cowRun -= 1; if cowRun <= 0 { cowRun = 6 + Int(m.unit() * 14); cowWait = 0.8 + 3 * m.unit(); cowSide = m.next() * (s.right.cheer - s.left.cheer + 0.2) > 0 } else { cowWait = 0.13 + 0.05 * m.unit() } } }
    }
    private func Cityhum(_ h: Float) -> Float { 0.25 + 0.75 * max(bump(h, 9, 3), bump(h, 17.5, 4)) }
    private var leaf: Float = 0, rainWant: Float = 0, cityWant: Float = 0, clap: (Float, Float) = (0, 0)
    /// Finds somebody new for a place ahead.
    private mutating func settle(_ i: Int, _ list: [Kin], _ quiet: Bool) {
        var sum: Float = 0; for q in list where q.isUp(s.hour, s.season) && has(q.call) { sum += q.often }; guard sum > 0, !quiet else { singers[i].loud = 0; return }; var pick = m.unit() * max(sum, 2.2); for q in list where q.isUp(s.hour, s.season) && has(q.call) { pick -= q.often; if pick < 0 {
            let first = singers[i].loud == 0 && singers[i].z < -9000, side: Float = m.next() < 0 ? -1 : 1; singers[i].call = q.call; singers[i].x = side * (q.near + (q.far - q.near) * m.unit()); singers[i].z = first ? 120 * m.unit() - 20 : 90 + 130 * m.unit(); singers[i].pause = q.rest; singers[i].wait = m.unit() * q.rest; singers[i].loud = q.loud; singers[i].left = q.rest > 7 ? 2 : 6; singers[i].busy = false; singers[i].place.jump(); return } }
        singers[i].loud = 1e-6; singers[i].z = 60 + 200 * m.unit(); singers[i].left = 0 }
    private func has(_ c: SoundBank.Call) -> Bool { c.rawValue < bank.calls.count && !bank.calls[c.rawValue].isEmpty }
    private mutating func sing(_ i: Int, _ dt: Float) {
        let near: Float = 9; singers[i].place.move(x: singers[i].x, z: singers[i].z, gain: singers[i].loud * 0.55, near: near); let d = (singers[i].x * singers[i].x + singers[i].z * singers[i].z).squareRoot(); singers[i].send = min(0.10 + d / 160, 0.7) * near / max(d, near) * singers[i].loud * 0.55
        guard !singers[i].busy, singers[i].left > 0, singers[i].loud > 0.01 else { return }; singers[i].wait -= dt; guard singers[i].wait < 0 else { return }; let l = bank.calls[singers[i].call.rawValue], c = l[min(Int(m.unit() * Float(l.count)), l.count - 1)]; singers[i].clip = c; singers[i].at = 0; singers[i].step = c.rate / rate * (0.965 + 0.07 * m.unit()); singers[i].busy = true; singers[i].left -= 1; singers[i].wait = singers[i].pause * (0.5 + m.unit()); sung &+= 1 }

    /// One moment of everything around. `echo` is what the woods and the walls give back.
    @inline(__always) mutating func next(_ L: inout Float, _ R: inout Float, _ echo: inout Float) {
        let a = n.next(), b = n.next(), c = n.next(), v = airLoud.v
        // Gusts on three time scales: air is never even.
        let g = 1 + 26 * slow.0.low(b) + 9 * slow.1.low(c) + 34 * slow.2.low(a); gust += (min(max(g, 0.35), 2.2) - gust) * 0.001
        let e = v * gust, common = (a + b) * 0.35, lo = ears.1.low(ears.0.low(common + b * 0.65)), hi = ears.3.low(ears.2.low(common + c * 0.65)); L += lo * e * 0.68; R += hi * e * 0.68; let ru = v * max(v, 0.2).squareRoot() * gust * 0.036; L += rush.0.next(b) * ru; R += rush.1.next(c) * ru; if v > 1.4 { let q = whistle.next(a) * (v - 1.4) * 0.010 * gust; L += q; R += q }
        let lf = leafLoud.to(leaf * gust, k); if lf > 1e-5 { L += leafTopL.low(leafL.high(b)) * lf; R += leafTopR.low(leafR.high(c)) * lf }
        // Rain: the hiss of the field, single drops on the helmet, and drops in puddles
        let rn = rainLoud.to(rainWant, k); if rn > 1e-3 { L += rainTopL.low(rainL.high(b)) * rn * 0.075; R += rainTopR.low(rainR.high(c)) * rn * 0.075; let u = n.unit(); if u < rn * 34 / rate { dropHit.strike(n.hit() * 0.5, 0.25, rate) } else if u < rn * 90 / rate { puddleHit.strike(n.hit() * 0.22, 0.3, rate) }; let d = drops.next(dropHit.next(a)) * 0.045, p = puddle.next(puddleHit.next(a)) * 0.04; L += d * 0.95 + p * (a > 0 ? 1.1 : 0.8); R += d * 1.05 + p }
        let ct = cityLoud.to(cityWant, k); if ct > 1e-4 { L += (city.0.low(b) * 1.5 + city.2.low(b) * 0.16) * ct; R += (city.1.low(c) * 1.5 + city.3.low(c) * 0.16) * ct }
        // Recordings
        @inline(__always) func bed(_ i: SoundBank.Bed) -> (Float, Float) { loops[i.rawValue].silent ? (0, 0) : loops[i.rawValue].next(k) }
        for i in [SoundBank.Bed.windTrees, .dawn, .crickets, .frogs, .marsh, .cicadas] as StaticFew { let q = bed(i); L += q.0; R += q.1 }
        let wv = bed(.waves), st = bed(.stream); if !loops[SoundBank.Bed.waves.rawValue].silent { shore.next((wv.0 + wv.1) * 0.6, &L, &R); L += wv.0 * 0.25; R += wv.1 * 0.25 }; if !loops[SoundBank.Bed.stream.rawValue].silent { brook.next((st.0 + st.1) * 0.7, &L, &R) }
        let t1 = bed(.crowdTalk), t2 = bed(.crowdStreet), ch = bed(.crowdLoud); if !loops[SoundBank.Bed.crowdTalk.rawValue].silent { crowdL.next(t1.0 + t2.1, &L, &R); crowdR.next(t1.1 + t2.0, &L, &R) }
        if !loops[SoundBank.Bed.crowdLoud.rawValue].silent || clap.0 + clap.1 > 0 { let p = n.unit() * rate; if p < clap.0 * 26 { clapL.1.strike(n.hit() * 0.4, 0.3, rate) } else if p > rate - clap.1 * 26 { clapR.1.strike(n.hit() * 0.4, 0.3, rate) }; let cow = cowbell.next(cowHit.next(a)) * 0.16; let l = ch.0 + clapL.0.next(clapL.1.next(a)) * 0.13 + (cowSide ? 0 : cow), r = ch.1 + clapR.0.next(clapR.1.next(b)) * 0.13 + (cowSide ? cow : 0); cheerL.next(l, &L, &R); cheerR.next(r, &L, &R); echo += (l + r) * 0.03 }
        for i in singers.indices where singers[i].busy { let x = play(&singers[i]); singers[i].place.next(x, &L, &R); echo += x * singers[i].send }
        for i in singers.indices where !singers[i].busy && singers[i].loud > 0.01 { singers[i].place.next(0, &L, &R) }
        if thunder.busy { let x = play(&thunder); thunder.place.next(x, &L, &R); echo += x * 0.2 }; for i in cars.indices where cars[i].on { cars[i].next(&L, &R) }
        if s.bellTower < 420 || bellWait > -20 { let q = bell.next(strike.next(a)) * 0.22; tower.next(q, &L, &R); echo += q * 0.1 }
    }
    @inline(__always) private func play(_ s: inout Singer) -> Float { guard let c = s.clip else { s.busy = false; return 0 }; let i = Int(s.at), f = s.at - Float(i); guard i + 1 < c.count else { s.busy = false; return 0 }; s.at += s.step; let p = bank.data + c.at + i * c.channels; return p[0] * (1 - f) + p[c.channels] * f }
    typealias StaticFew = Few
}
/// Six things in a row without asking for memory.
struct Few: ExpressibleByArrayLiteral, Sequence, IteratorProtocol { private var v: (SoundBank.Bed, SoundBank.Bed, SoundBank.Bed, SoundBank.Bed, SoundBank.Bed, SoundBank.Bed), i = 0
    init(arrayLiteral e: SoundBank.Bed...) { v = (e[0], e[1], e[2], e[3], e[4], e[5]) }
    mutating func next() -> SoundBank.Bed? { defer { i += 1 }; switch i { case 0: return v.0; case 1: return v.1; case 2: return v.2; case 3: return v.3; case 4: return v.4; case 5: return v.5; default: return nil } } }

/// A car on the road: mostly its tyres, a little engine, and the pitch that drops as it goes by.
struct CarVoice { private let rate: Float; var place: Placed; private var n: Noise, roar = Band(), body = Slope(), wash = Slope(), phase: Float = 0, pitch: Float = 40, loud = Glide(), want: Float = 0, id = 0, wet: Float = 0, big: Float = 1; private(set) var on = false
    init(_ rate: Float, seed: UInt32) { self.rate = rate; place = Placed(rate); n = Noise(seed) }
    mutating func set(_ c: SoundScene.Car, wet w: Float) {
        let d = (c.x * c.x + c.z * c.z).squareRoot(); if c.id != id { id = c.id; if d < 400 { place.jump(); loud.v = 0 } }; on = d < 320 || loud.v > 1e-4; want = d < 320 ? min(max(abs(c.speed), 3) / 16, 1.8) : 0; guard on else { return }; wet = w; big = c.big ? 1.35 : 1
        // Speed towards you, seen from where you are: `speed` is how fast it moves along the road past you.
        let towards = -c.speed * c.z / max(d, 1), dop = 340 / max(340 - towards, 200); roar.set((640 + 14 * abs(c.speed)) * dop / big, q: 0.75, rate); body.set(150 * dop, rate); wash.set(2500, rate); pitch = (38 + 1.6 * abs(c.speed)) * dop / big; place.move(x: c.x, z: c.z, gain: 0.52 * big, near: 4, dull: 0.8) }
    @inline(__always) mutating func next(_ L: inout Float, _ R: inout Float) { let g = loud.to(want, 1 / (0.4 * rate)), a = n.next(); phase += pitch / rate; if phase > 1 { phase -= 1 }; let p = phase * 6.2832, engine = (sin(p) + 0.5 * sin(2 * p) + 0.3 * sin(3 * p)) * 0.030; let x = roar.next(a) * 0.34 * g * g.squareRoot() + body.low(a) * 0.5 * g + engine * (0.5 + 0.5 * g) + wash.high(a) * 0.07 * wet * g * g; place.next(x * min(g * 3, 1), &L, &R) } }
