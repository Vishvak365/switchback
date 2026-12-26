import Foundation
import RideCore

/// How one kind of bike is built, as far as the ear can tell.
struct Build {
    /// Teeth in the freehub's ratchet, and springs that click over them. Two rings of 54 teeth buzz; two pawls over 24 teeth tick.
    var teeth: Int, pawls: Int, spread: Float, hub: [(Float, Float, Float)], loud: Float, hard: Float
    /// Links meeting the chainring and the cogs.
    var ring: Int, chain: [(Float, Float, Float)], chainLoud: Float, grind: Float
    /// The wheel as a drum, and the tyre on the road.
    var hollow: Float, hollowLoud: Float, hiss: Float, tone: Float, rumble: Float, knob: Float, soft: Float, thump: [(Float, Float, Float)]
    /// How much of the bare click gets out: a sealed hub full of grease keeps it in.
    var sharp: Float = 1.3
    static func of(_ b: BikeKind) -> Build {
        switch b {
        // Star ratchet in a deep carbon wheel: a hard, high buzz, and the rim makes it bigger.
        case .aero: Build(teeth: 54, pawls: 1, spread: 0, hub: [(3150, 0.9, 0.7), (4480, 0.7, 0.8), (5600, 0.6, 0.9), (8000, 0.5, 0.9), (11100, 0.4, 0.8), (640, 4.5, 0.10), (1180, 2.8, 0.12), (1900, 1.4, 0.25)], loud: 1, hard: 0.75, ring: 52, chain: [(1500, 0.92, 0.6), (2700, 0.76, 0.8), (4300, 0.5, 0.6), (6100, 0.34, 0.35), (820, 1.8, 0.35)], chainLoud: 0.8, grind: 0.5, hollow: 330, hollowLoud: 0.55, hiss: 0.85, tone: 1, rumble: 0.9, knob: 0, soft: 0, thump: [(118, 9.8, 1), (330, 6.3, 0.6), (760, 2.8, 0.35), (1500, 1.4, 0.2)])
        // Lighter ratchet with fewer teeth, shallow rims: drier and thinner.
        case .climber: Build(teeth: 36, pawls: 1, spread: 0, hub: [(3420, 0.9, 0.7), (4540, 0.8, 0.8), (6300, 0.6, 0.9), (9150, 0.5, 1), (12600, 0.4, 0.9), (930, 2.4, 0.08), (2350, 1.2, 0.25)], loud: 0.8, hard: 0.8, ring: 50, chain: [(1700, 0.84, 0.6), (3000, 0.67, 0.8), (4700, 0.46, 0.6), (6600, 0.34, 0.35)], chainLoud: 0.75, grind: 0.5, hollow: 460, hollowLoud: 0.18, hiss: 0.95, tone: 1.1, rumble: 0.8, knob: 0, soft: 0, thump: [(135, 7.7, 1), (420, 4.9, 0.5), (980, 2.1, 0.3), (1900, 1.4, 0.2)])
        // A disc is a drum: everything that touches it booms.
        case .tri: Build(teeth: 54, pawls: 1, spread: 0, hub: [(212, 15, 0.09), (388, 12, 0.13), (655, 7, 0.15), (1090, 4, 0.17), (1950, 1.6, 0.3), (3250, 0.9, 0.6), (5000, 0.7, 0.7), (8200, 0.5, 0.6)], loud: 1, hard: 0.8, ring: 54, chain: [(390, 8, 0.35), (1090, 3, 0.4), (2500, 0.76, 0.6), (4100, 0.5, 0.5), (6000, 0.34, 0.3)], chainLoud: 0.7, grind: 0.35, hollow: 205, hollowLoud: 1.25, hiss: 0.8, tone: 0.9, rumble: 1.2, knob: 0, soft: 0, thump: [(92, 17, 1), (205, 14, 0.9), (390, 8.4, 0.5), (900, 2.8, 0.25)])
        // Six greased springs in a wide wheel: a low purr. Knobs hum on tarmac.
        case .gravel: Build(teeth: 66, pawls: 2, spread: 0.35, hub: [(1480, 1.6, 0.5), (2550, 1.1, 0.9), (3900, 0.8, 0.8), (5600, 0.6, 0.45), (610, 3, 0.15), (980, 2, 0.2)], loud: 0.55, hard: 1.1, ring: 42, chain: [(1200, 1.2, 0.7), (2300, 0.63, 0.8), (3700, 0.42, 0.5), (5200, 0.29, 0.25)], chainLoud: 0.85, grind: 0.9, hollow: 185, hollowLoud: 0.3, hiss: 0.7, tone: 0.72, rumble: 1.35, knob: 0.0165, soft: 0.6, thump: [(74, 13, 1), (185, 7, 0.45), (430, 2.8, 0.2)], sharp: 0.35)
        // Two pawls in a polished steel hub: slow, bright and separate ticks, and a chain that is a little loose.
        case .steel: Build(teeth: 24, pawls: 2, spread: 0.07, hub: [(3423, 1.6, 0.7), (4543, 1.4, 0.8), (5469, 1.2, 0.9), (8064, 0.9, 1), (11121, 0.7, 1), (12629, 0.6, 0.8), (2357, 1.6, 0.25)], loud: 0.75, hard: 0.85, ring: 48, chain: [(2050, 1.3, 0.7), (3300, 1.1, 0.9), (5200, 0.76, 0.7), (7600, 0.46, 0.35), (1100, 1.8, 0.3)], chainLoud: 1.05, grind: 0.8, hollow: 560, hollowLoud: 0.14, hiss: 1.05, tone: 1.25, rumble: 0.75, knob: 0, soft: 0, thump: [(150, 7.7, 1), (560, 5.6, 0.5), (1320, 3.5, 0.35), (2650, 2.8, 0.22)])
        }
    }
}
/// What the road itself does. Stones per metre, how far between cracks, and how much of each.
struct Grit { var hiss, tone, rumble, stones, stone, cracks, crack: Float
    static func of(_ s: Surface) -> Grit { switch s {
        case .smooth: Grit(hiss: 0.75, tone: 1.1, rumble: 0.7, stones: 14, stone: 0.10, cracks: 62, crack: 0.30)
        case .coarse: Grit(hiss: 1.25, tone: 0.85, rumble: 1.35, stones: 58, stone: 0.22, cracks: 48, crack: 0.40)
        case .patched: Grit(hiss: 1, tone: 1, rumble: 1.05, stones: 26, stone: 0.16, cracks: 19, crack: 0.75)
        case .concrete: Grit(hiss: 0.95, tone: 1.3, rumble: 0.85, stones: 18, stone: 0.10, cracks: 5.2, crack: 0.55)
        case .snow: Grit(hiss: 0.40, tone: 0.42, rumble: 0.8, stones: 150, stone: 0.12, cracks: 40, crack: 0.2)
        case .gravel: Grit(hiss: 0.8, tone: 0.8, rumble: 1.7, stones: 190, stone: 0.42, cracks: 7, crack: 0.6) } } }

// How loud each part is against the others, set by measuring them one by one.
private let HUB: Float = 0.072, LINK: Float = 0.048, CLUNK: Float = 0.05, STONE: Float = 0.05, BUMP: Float = 0.035, DECK: Float = 0.03

/// One bike and its rider, sounding from the road speed and the cranks. Nothing here loops: every click is one tooth.
struct BikeVoice {
    private let rate: Float; private var kind = BikeKind.aero, b = Build.of(.aero), road = Grit.of(.smooth), n: Noise
    private var hub = Modes(), chainBody = Modes(), tyre = Modes(), frame = Modes(), pebble = Modes(), deck = Modes(), hubHit = Knock(rough: 0.97), pawl = Knock(rough: 0.97), link = Knock(), bump = Knock(rough: 0.35), clunk = Knock(rough: 0.6), stone = Knock(), joint = Knock(rough: 0.3)
    private var v = Glide(), cad = Glide(), torque = Glide(), wetness = Glide(), freeing = Glide(), hum = Band(), tread = Band(), low = Slope(), spray = Slope(), spray2 = Slope(), rub = Band(), rubHigh = Slope(), snowTop = Slope(), hubTop = Slope(), linkTop = Slope(), brakeTone = Band(), stoneTop = Slope(), loadLow = Slope()
    private var wheel: Float = 0, crank: Float = 0, tooth = 0, toothPhase: Float = 0, late: Float = 0, linkPhase: Float = 0, odd = false, crackIn: Float = 9, rearIn: Float = -1, rearSize: Float = 0, jointIn: Float = 20, jointRear: Float = -1, knobPhase: Float = 0, shiftLeft: Float = 0, hitsLeft = 0, coasting = false, ks: Float = 0, kf: Float = 0, blockHiss: Float = 0, stoneChance: Float = 0
    private var mill: (SIMD32<Float>, SIMD32<Float>, SIMD32<Float>); private(set) var clicks = 0
    init(_ rate: Float, seed: UInt32) { self.rate = rate; n = Noise(seed); var m = Noise(seed &+ 77); func r() -> SIMD32<Float> { var x = SIMD32<Float>(); for i in 0..<32 { x[i] = 0.80 + 0.40 * m.unit() }; return x }; mill = (r(), r(), r()); ks = 1 / (0.09 * rate); kf = 1 / (0.012 * rate); build(.aero) }
    /// No two teeth are cut quite alike, so a hub has a pattern that comes round with the wheel. You hear it without knowing it.
    @inline(__always) private func cut(_ i: Int) -> Float { let j = i & 31; switch (i >> 5) % 3 { case 0: return mill.0[j]; case 1: return mill.1[j]; default: return mill.2[j] } }
    private mutating func build(_ k: BikeKind) { kind = k; b = Build.of(k); hub = Modes(b.hub, rate); chainBody = Modes(b.chain, rate); tyre = Modes(b.thump, rate); frame = Modes([(165, 12, 1), (410, 9, 0.7), (1250, 5, 0.5), (2600, 3, 0.45), (4100, 2, 0.3)], rate); pebble = Modes(k == .gravel ? [(520, 2.5, 1), (1100, 1.6, 0.7), (2100, 1, 0.3)] : [(900, 2, 1), (1900, 1.4, 0.8), (3600, 0.9, 0.45), (5600, 0.6, 0.2)], rate); deck = Modes([(58, 60, 1), (97, 48, 0.8), (171, 30, 0.5), (390, 14, 0.25)], rate) }
    private var shifts = -1, brake: Float = 0, dirt: Float = 0, bridge = false, isSnow = false, spin: Float = 0, load: Float = 0

    /// New numbers, once per block of sound.
    mutating func set(kind k: BikeKind, speed: Float, cadence: Float, power: Float, surface: Surface, wet: Float, bridge br: Bool, braking: Float, dirt d: Float, shifts s: Int, crank seen: Float = -1) {
        if seen >= 0 { var e = seen / 6.2832 - crank; e -= e.rounded(); crank += e * 0.25; crank -= crank.rounded(.down) }
        if k != kind { build(k) }; road = Grit.of(surface); isSnow = surface == .snow; spin = speed; load = cadence > 12 ? min(power / max(cadence, 40) * 0.42, 3) : 0; bridge = br; brake = braking; dirt = d; target = (speed, cadence, wet)
        // The wheel overtakes the cranks: the hub begins to click. The other way round it catches with a knock.
        let c = speed > 0.8 && (cadence < 14 || power < 4 && cadence < 45); if c != coasting { coasting = c; if !c, speed > 1 { clunk.strike(0.5 + min(power / 500, 0.7), 0.7, rate) } }
        if shifts >= 0, s != shifts { hitsLeft = min(abs(s - shifts), 3) * 2; shiftLeft = 0.01 }; shifts = s; let u = v.v
        tread.set((430 + 62 * u) * b.tone * road.tone * (isSnow ? 0.8 : 1), q: 0.62, rate); hum.set(b.hollow * (1 + 0.0035 * u), q: kind == .tri ? 5 : 3.2, rate); low.set(46 + 7 * u, rate); spray.set(2600, rate); spray2.set(7200, rate); rub.set(2900 + 700 * b.grind, q: 0.9, rate); rubHigh.set(5200, rate); snowTop.set(1500 + 60 * u, rate); brakeTone.set(kind == .steel ? 1050 : 2350, q: kind == .steel ? 1.2 : 5, rate); stoneTop.set(isSnow ? 1700 : 9000, rate); loadLow.set(190, rate); hubTop.set(kind == .gravel ? 1800 : 6000, rate); linkTop.set(2400, rate)
        let w = min(u / 11, 1.7); blockHiss = w.squareRoot() * w * road.hiss * b.hiss; stoneChance = road.stones * u / rate }
    private var target: (Float, Float, Float) = (0, 0, 0)

    @inline(__always) mutating func next() -> (bike: Float, road: Float) {
        let u = v.to(target.0, ks), c = cad.to(target.1, ks), wt = wetness.to(target.2, ks), w = min(u / 11, 1.7), a = n.next(), dt = 1 / rate; let push = torque.to(load, ks)
        crank += c / 60 * dt; if crank > 1 { crank -= 1 }; wheel += u * dt / 2.105; if wheel > 1 { wheel -= 1 }
        // Two legs, two pushes a turn.
        let legs = sin(crank * 6.2832), stroke = 0.30 + 0.70 * legs * legs, f = freeing.to(coasting ? 1 : 0, kf)

        // Freehub
        var bike: Float = 0
        if f > 0.002 { toothPhase += u * dt / 2.105 * Float(b.teeth); let size = b.loud * f * (0.42 + 0.58 * min(u / 9, 1)) * (1 - 0.25 * wt)
            if toothPhase >= 1 { toothPhase -= 1 + 0.05 * n.next(); tooth = (tooth + 1) % b.teeth; clicks &+= 1; hubHit.strike(size * cut(tooth) * (0.94 + 0.12 * n.unit()), b.hard, rate); if b.pawls > 1 { late = b.spread } }
            if late > 0, toothPhase >= late { late = 0; pawl.strike(size * 0.62 * cut(tooth + 13), b.hard, rate) } }
        let click = hubHit.next(a) + pawl.next(a); bike += (hub.next(click) + hubTop.high(click) * b.sharp) * HUB

        // Chain: one knock per link, every other link wider, louder when the leg pushes.
        let going = 1 - f
        if c > 8 { linkPhase += c / 60 * dt * Float(b.ring); if linkPhase >= 1 { linkPhase -= 1 + 0.12 * n.next(); odd.toggle(); link.strike((0.16 + 0.62 * min(push, 1.6) * stroke) * (odd ? 1 : 0.66) * (0.8 + 0.4 * n.unit()) * b.chainLoud * (1 + 0.5 * dirt), 0.16, rate) } }
        let tick = link.next(a); bike += (chainBody.next(tick) + linkTop.high(tick) * 0.6) * LINK * going; let mesh = linkPhase < 0.35 ? Float(1) : 0.35; bike += rubHigh.low(rub.next(a)) * mesh * b.grind * (0.005 + 0.024 * min(push, 1.5) * stroke) * (1 + 0.8 * dirt + 0.3 * wt) * going * min(c / 60, 1.3)
        // Changing gear: the arm moves, the chain climbs over and settles.
        if hitsLeft > 0 { shiftLeft -= dt; if shiftLeft <= 0 { hitsLeft -= 1; shiftLeft = 0.055 + 0.03 * n.unit(); clunk.strike(hitsLeft & 1 == 1 ? 0.42 : 0.75, 0.32, rate) } }
        bike += frame.next(clunk.next(a)) * CLUNK
        if brake > 0.02 { bike += brakeTone.next(n.next()) * min(brake, 1) * (0.045 + 0.05 * wt) * min(u / 5, 1) * (0.8 + 0.2 * sin(wheel * 6.2832)) }

        // Tyres
        var r: Float = tread.next(a) * blockHiss * 0.105; if isSnow { r = snowTop.low(r) * 1.4 }; let deep = low.low(n.next()); r += deep * w * road.rumble * b.rumble * 0.42
        let turn = 1 + 0.22 * sin(wheel * 6.2832) * (kind == .tri ? 1.6 : 0.6); r += hum.next(a) * blockHiss * b.hollowLoud * 0.10 * turn * (1 + (kind == .tri || kind == .aero ? 1.5 : 0.3) * min(push, 1.5) * stroke)
        if b.knob > 0, u > 1 { knobPhase += u * dt / b.knob; if knobPhase > 1 { knobPhase -= 1 }; r += sin(knobPhase * 6.2832) * 0.0085 * w * (1 + 0.6 * deep) }
        if n.unit() < stoneChance { stone.strike(road.stone * n.hit() * (0.5 + 0.5 * w), isSnow ? 0.7 : 0.14, rate) }; r += stoneTop.low(pebble.next(stone.next(a))) * STONE * (1 - 0.4 * b.soft)
        // Cracks and joins: the front wheel, then the back one, a metre later.
        crackIn -= u * dt; if crackIn < 0 { crackIn = road.cracks * (kind == .steel || road.cracks > 6 ? 0.2 + 1.7 * n.unit() : 1); let s = road.crack * n.hit() * min(u / 8, 1.3) * (1 - 0.45 * b.soft); bump.strike(s, 1.1 + 1.4 * b.soft, rate); rearIn = 0.99; rearSize = s * 1.15; if bridge { joint.strike(s, 2, rate) } }
        if rearIn > 0 { rearIn -= u * dt; if rearIn <= 0 { bump.strike(rearSize, 1.3 + 1.4 * b.soft, rate) } }; r += tyre.next(bump.next(a)) * BUMP
        if bridge { jointIn -= u * dt; if jointIn < 0 { jointIn = 24; joint.strike(0.9 * min(u / 8, 1.2), 2.4, rate); jointRear = 0.99 }; if jointRear > 0 { jointRear -= u * dt; if jointRear <= 0 { joint.strike(min(u / 8, 1.2), 2.4, rate) } } }; r += deck.next(joint.next(a)) * DECK + (bridge ? deep * w * 0.35 : 0)
        // Water off the road: a hiss that grows with the square of the speed.
        if wt > 0.02 { r += (spray2.low(spray.high(a)) * 0.10 + tread.low * 0.03) * wt * w * w }
        // Legs make the whole bike breathe a little.
        r += loadLow.low(a) * min(push, 1.6) * legs * legs * 0.05 * w; return (bike, r) }
}
