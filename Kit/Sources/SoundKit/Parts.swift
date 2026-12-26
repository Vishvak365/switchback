import Foundation
import RideCore

// The small parts that everything is built from. Once the sound runs, no part of it waits for a lock, a file or (except when a bike changes) memory.

struct Noise {
    private var s: UInt32
    init(_ seed: UInt32) { s = seed &* 2654435769 | 1 }
    /// −1 to 1.
    @inline(__always) mutating func next() -> Float { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return Float(Int32(bitPattern: s)) * (1 / 2147483648) }
    /// 0 to 1.
    @inline(__always) mutating func unit() -> Float { next() * 0.5 + 0.5 }
    /// Mostly small, now and then big: how hard stones and drops really hit.
    @inline(__always) mutating func hit() -> Float { let u = unit(); return 0.25 + 0.55 * u + 1.9 * u * u * u * u * u * u }
}

/// One-pole low-pass.
struct Slope { var y: Float = 0, k: Float = 1
    init() {}; init(_ hz: Float, _ rate: Float) { set(hz, rate) }
    @inline(__always) mutating func set(_ hz: Float, _ rate: Float) { k = 1 - exp(-6.2832 * min(max(hz, 1), rate * 0.45) / rate) }
    @inline(__always) mutating func low(_ x: Float) -> Float { y += (x - y) * k; return y }
    @inline(__always) mutating func high(_ x: Float) -> Float { y += (x - y) * k; return x - y } }

/// State-variable filter: stays calm while its pitch moves.
struct Band { private var a: Float = 0, b: Float = 0, g: Float = 0.1, r: Float = 1, h: Float = 1; private(set) var low: Float = 0
    mutating func set(_ hz: Float, q: Float, _ rate: Float) { g = tan(.pi * min(max(hz, 15), rate * 0.42) / rate); r = 1 / max(q, 0.3); h = 1 / (1 + g * (g + r)) }
    /// The band around the pitch, about as loud as what comes in there.
    @inline(__always) mutating func next(_ x: Float) -> Float { let v = h * (a + g * (x - b)), w = b + g * v; a = 2 * v - a; b = 2 * w - b; low = w; return v * r } }

/// Eight ringing tones struck together: how a piece of metal, carbon or rubber answers a knock.
struct Modes { private var a1 = SIMD8<Float>(), a2 = SIMD8<Float>(), b = SIMD8<Float>(), y1 = SIMD8<Float>(), y2 = SIMD8<Float>()
    init() {}
    /// Pitch in Hz, time to fade to a third in milliseconds, loudness.
    init(_ m: [(Float, Float, Float)], _ rate: Float) { for (i, t) in m.prefix(8).enumerated() where t.0 < rate * 0.45 { let r = exp(-1000 / (max(t.1, 0.05) * rate)), w = 6.2832 * t.0 / rate; a1[i] = 2 * r * cos(w); a2[i] = r * r; b[i] = sin(w) * t.2 } }
    @inline(__always) mutating func next(_ x: Float) -> Float { let y = a1 * y1 - a2 * y2 + b * (x + 1e-18); y2 = y1; y1 = y; return y.sum() } }

/// A knock: a very short push whose length says how hard the thing is. Metal on metal is rough, so the push is partly noise and no two are the same.
struct Knock { private var e: Float = 0, k: Float = 0; var rough: Float = 0.8
    init(rough: Float = 0.8) { self.rough = rough }
    /// Time is how long it takes to fade to a third.
    @inline(__always) mutating func strike(_ s: Float, _ ms: Float, _ rate: Float) { let t = max(ms * rate / 1000, 1); k = exp(-1 / t); e = min(e, 0.5) + s * min(10 / t, 3) }
    @inline(__always) mutating func next(_ noise: Float) -> Float { guard e > 1e-5 else { return 0 }; let v = e * (1 - rough + rough * 1.7 * noise); e *= k; return v } }

/// Follows a target without steps.
struct Glide { var v: Float = 0
    @inline(__always) mutating func to(_ t: Float, _ k: Float) -> Float { v += (t - v) * k; return v } }

/// Puts a sound at a place around your head. The far ear hears it later, softer and duller, and distance takes the treble: that is all the brain needs.
struct Placed { static let size = 128
    private let line: UnsafeMutablePointer<Float>, rate: Float; private var at = 0, gl = Glide(), gr = Glide(), dl = Glide(), dr = Glide(), sl = Slope(), sr = Slope(), air = Slope(); private var tl: Float = 0, tr: Float = 0, el: Float = 0, er: Float = 0, k: Float = 0.002, fresh = true
    init(_ rate: Float) { self.rate = rate; line = .allocate(capacity: Self.size); line.initialize(repeating: 0, count: Self.size); k = 1 / (0.02 * rate) }
    func free() { line.deallocate() }
    /// `near` is the distance within which it gets no louder. Called once per block.
    mutating func move(x: Float, z: Float, gain: Float, near: Float = 3, dull: Float = 1) {
        let d = max((x * x + z * z + 0.6).squareRoot(), 0.8), s = x / d, back = z < 0 ? -z / d : 0, g = gain * near / max(near, d); tl = g * (0.72 - 0.42 * s) * (1 - 0.12 * back); tr = g * (0.72 + 0.42 * s) * (1 - 0.12 * back); let itd: Float = 0.00062 * rate; el = max(s, 0) * itd; er = max(-s, 0) * itd
        let top = 17000 * exp(-d * dull / 130) + 700; air.set(top, rate); sl.set((s > 0 ? 17000 - 13500 * s : 17000) * (1 - 0.45 * back), rate); sr.set((s < 0 ? 17000 + 13500 * s : 17000) * (1 - 0.45 * back), rate); if fresh { gl.v = tl; gr.v = tr; dl.v = el; dr.v = er; fresh = false } }
    mutating func jump() { fresh = true; for i in 0..<Self.size { line[i] = 0 } }
    @inline(__always) private func tap(_ d: Float) -> Float { let i = Int(d), f = d - Float(i), m = Self.size - 1; return line[(at - i) & m] * (1 - f) + line[(at - i - 1) & m] * f }
    @inline(__always) mutating func next(_ x: Float, _ L: inout Float, _ R: inout Float) { at = (at + 1) & (Self.size - 1); line[at] = air.low(x); let a = tap(dl.to(el, k)), b = tap(dr.to(er, k)); L += sl.low(a) * gl.to(tl, k); R += sr.low(b) * gr.to(tr, k) } }

/// The space around: many soft echoes that lose their treble. Four lines feed each other.
struct Space { private let m: UnsafeMutablePointer<Float>; private let n = (1423, 1777, 2137, 2713), cap = 8192; private var i = 0, damp = (Slope(), Slope(), Slope(), Slope()); private var back: Float = 0.6, slapAt = 0; private let slap: UnsafeMutablePointer<Float>, slapSize = 65536; private var slapGain: Float = 0, slapLag = 20000, hush = (Slope(), Slope()); private let scale: Float
    init(_ rate: Float) { m = .allocate(capacity: 8192 * 4); m.initialize(repeating: 0, count: 8192 * 4); slap = .allocate(capacity: 65536); slap.initialize(repeating: 0, count: 65536); scale = min(rate / 44100, 2.9); set(tail: 1, bright: 3000, echo: 0, lag: 0.4, rate) }
    func free() { m.deallocate(); slap.deallocate() }
    /// Seconds until it is gone, the treble that is left, and one clear echo from a far wall.
    mutating func set(tail: Float, bright: Float, echo: Float, lag: Float, _ rate: Float) { back = min(pow(0.001, 2000 * scale / rate / max(tail, 0.05)), 0.93); damp.0.set(bright, rate); damp.1.set(bright * 0.9, rate); damp.2.set(bright * 0.8, rate); damp.3.set(bright * 0.7, rate); slapGain = echo; slapLag = min(max(Int(lag * rate), 100), slapSize - 1); hush.0.set(2100, rate); hush.1.set(1700, rate) }
    @inline(__always) mutating func next(_ x: Float, _ L: inout Float, _ R: inout Float) {
        slapAt = (slapAt + 1) & (slapSize - 1); let e = slap[(slapAt - slapLag) & (slapSize - 1)]; slap[slapAt] = x + e * 0.22; let far = hush.0.low(e) * slapGain
        let c = cap - 1; i = (i + 1) & c; @inline(__always) func rd(_ k: Int, _ d: Int) -> Float { m[k * cap + ((i - Int(Float(d) * scale)) & c)] }
        let a = damp.0.low(rd(0, n.0)), b = damp.1.low(rd(1, n.1)), p = damp.2.low(rd(2, n.2)), q = damp.3.low(rd(3, n.3)), h = (a + b + p + q) * 0.5, s = x + far * 0.4
        m[i] = s + (a - h) * back; m[cap + i] = s + (b - h) * back; m[2 * cap + i] = s + (p - h) * back; m[3 * cap + i] = s + (q - h) * back; L += (a + p) * 0.5 + far; R += (b + q) * 0.5 + hush.1.low(e) * slapGain } }

/// The recordings, read once into plain memory.
public final class SoundBank: @unchecked Sendable {
    struct Clip { var at, count, channels: Int; var rate: Float }
    enum Bed: Int, CaseIterable { case windTrees, dawn, frogs, marsh, crickets, cicadas, stream, waves, crowdTalk, crowdLoud, crowdStreet; var file: String { ["wind-trees", "dawn", "frogs", "marsh", "crickets", "cicadas", "stream", "waves", "crowd-talk", "crowd-loud", "crowd-street"][rawValue] } }
    enum Call: Int, CaseIterable { case robin, thrush, meadowlark, savannah, whitecrown, vireo, yellowthroat, solitaire, flycatcher, warbler, blackbird, raven, jay, flicker, osprey, nutcracker, loon, poorwill, crane, elk, sheep, thunder }
    let data: UnsafeMutablePointer<Float>, beds: [Clip], calls: [[Clip]]; public let isEmpty: Bool; public let seconds: Double
    init(_ all: [(samples: [Float], channels: Int, rate: Float)?], bedCount: Int, callSizes: [Int]) {
        let room = UnsafeMutablePointer<Float>.allocate(capacity: max(all.reduce(0) { $0 + ($1?.samples.count ?? 0) }, 1) + 8); data = room; var at = 0, c: [Clip] = [], s = 0.0
        for a in all { let n = a?.samples.count ?? 0; if let a, n > 0 { a.samples.withUnsafeBufferPointer { room.advanced(by: at).initialize(from: $0.baseAddress!, count: n) }; s += Double(n / a.channels) / Double(a.rate) }; c.append(Clip(at: at, count: n / max(a?.channels ?? 1, 1), channels: a?.channels ?? 1, rate: a?.rate ?? 44100)); at += n }
        let clips = c; beds = Array(clips.prefix(bedCount)); var i = bedCount, found: [[Clip]] = []; for n in callSizes { found.append(Array(clips[i..<i + n]).filter { $0.count > 200 }); i += n }; calls = found; isEmpty = at == 0; seconds = s }
    deinit { data.deallocate() }
    /// Nothing recorded: the bike still sounds.
    public static let empty = SoundBank([], bedCount: 0, callSizes: [])
}
