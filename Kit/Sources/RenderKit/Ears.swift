import Foundation
import RideCore
import WorldKit
import simd

/// What can be heard at one spot of the world as it is drawn: how thick the woods are, where the water is, whether rock or houses stand close, and whether the road hangs in the air. Directions are the rider's: x to the right, y ahead.
public struct Surroundings: Sendable { public var trees: Float = 0, walls: Float = 0, isBridge = false, water: SIMD2<Float>?, left = Voices(), right = Voices()
    public init() {}
    /// People on one side: where the noise comes from, and how many talk and cheer, near ones counting more.
    public struct Voices: Sendable { public var at = SIMD2<Float>(), talk: Float = 0, cheer: Float = 0 } }
/// A car as it is heard.
public struct HeardCar: Sendable { public var id: Int, at: SIMD2<Float>, speed: Float, isBig: Bool }

/// A coarse map of one stretch: how many trees and whether there is water in each square of sixteen metres.
final class SoundMap { static let cell: Float = 16; let size: Float, n: Int; private(set) var trees: [UInt8], wet: [Bool]
    init(_ l: Landscape) { size = l.field.size; let n = max(Int(size / Self.cell), 1), half = l.field.size / 2; self.n = n; trees = .init(repeating: 0, count: n * n); wet = .init(repeating: false, count: n * n)
        let t = l.trees.contents(); for i in 0..<min(l.treeCount, l.trees.length / 16) { let x = t.load(fromByteOffset: i * 16, as: Float.self), z = t.load(fromByteOffset: i * 16 + 8, as: Float.self), a = (x + half) / Self.cell, b = (z + half) / Self.cell; if a >= 0, b >= 0, a < Float(n), b < Float(n) { let k = Int(b) * n + Int(a); if trees[k] < 255 { trees[k] += 1 } } }
        if let p = l.park, !p.highway { let w = p.water.contents(); for i in 0..<p.water.length / 12 { let x = w.load(fromByteOffset: i * 12, as: Float.self) - p.center.x, z = w.load(fromByteOffset: i * 12 + 8, as: Float.self) - p.center.z, a = (x + half) / Self.cell, b = (z + half) / Self.cell; if a >= 0, b >= 0, a < Float(n), b < Float(n) { wet[Int(b) * n + Int(a)] = true } } } }
    func each(_ p: SIMD2<Float>, _ reach: Int, _ f: (Int, SIMD2<Float>) -> Void) { let i = Int((p.x + size / 2) / Self.cell), j = Int((p.y + size / 2) / Self.cell); for b in (j - reach)...(j + reach) where b >= 0 && b < n { for a in (i - reach)...(i + reach) where a >= 0 && a < n { f(b * n + a, [(Float(a) + 0.5) * Self.cell - size / 2, (Float(b) + 0.5) * Self.cell - size / 2] - p) } } }
}

extension Renderer {
    /// Look around with closed eyes. Cheap enough for a few times a second.
    public func surroundings(at p: SIMD3<Double>, forward: SIMD3<Double>, time: Double, hour: Double, wet: Double) -> Surroundings {
        guard let l = heard() else { return .init() }; let map = l.map, land = l.land, me = SIMD2(Float(p.x), Float(p.z)), f = simd_normalize(SIMD2(Float(forward.x), Float(forward.z)) + [1e-6, 0]), r = SIMD2(-f.y, f.x); var o = Surroundings(); func turn(_ d: SIMD2<Float>) -> SIMD2<Float> { [simd_dot(d, r), simd_dot(d, f)] }
        var near: Float = 0; map.each(me, 3) { k, d in near += Float(map.trees[k]) * exp(-simd_length_squared(d) / 1100) }; o.trees = min(near / 24, 1)
        // The nearest water.
        var best: Float = 280; map.each(me, 11) { k, d in if map.wet[k] { let q = max(simd_length(d) - 6, 1); if q < best { best = q; o.water = turn(d) } } }
        let level: Float = land.park.map { $0.highway ? $0.waterLevel : -1e4 } ?? land.look.sea ?? land.look.lake ?? -1e4; if level > -1000 { for a in 0..<20 { let u = Float(a) / 20 * 2 * .pi, d = SIMD2(cos(u), sin(u)); for m: Float in [12, 22, 36, 55, 80, 120, 170, 240] where m < best { let q = me + d * m; if land.height(q.x, q.y) < level + 0.1 { best = m; o.water = turn(d * m); break } } } }
        // A slope that rises beside the road throws the sound back. Air under both sides makes it a bridge.
        let y = Float(p.y); func rise(_ m: Float) -> Float { let q = me + r * m; return land.height(q.x, q.y) - y }; let sides = [-1, 1].map { (s: Float) in max(rise(14 * s) / 9, rise(30 * s) / 22) }; o.walls = min(max(max(sides[0], sides[1]) + 0.4 * min(sides[0], sides[1]) - 0.15, 0), 1); o.isBridge = rise(-9) < -2.6 && rise(9) < -2.6
        if land.park != nil { func add(_ doing: String, _ talk: Float, _ cheer: Float) { for q in people(doing, time: time, hour: hour, wet: wet) { let d = SIMD2(q.position.x, q.position.z) - me, m = simd_length_squared(d); guard m < 3600 else { continue }; let w = 1 / (1 + m / 70), t = turn(d); func to(_ v: inout Surroundings.Voices) { let was = v.talk + v.cheer, now = (talk + cheer) * w; v.at = (v.at * was + t * now) / max(was + now, 1e-6); v.talk += talk * w; v.cheer += cheer * w }; if t.x < 0 { to(&o.left) } else { to(&o.right) } } }
            for (d, t, c) in [("cheer", 0.02, 0.30), ("shout", 0.03, 0.34), ("clap", 0.03, 0.22), ("wave", 0.06, 0.12), ("stand", 0.13, 0.01), ("hand", 0.10, 0.04), ("sit", 0.09, 0), ("walk", 0.10, 0), ("stroll", 0.12, 0)] as [(String, Float, Float)] { add(d, t, c) } }
        return o
    }
    /// The cars that matter to the ear, nearest first.
    public func heardCars(at p: SIMD3<Double>, forward: SIMD3<Double>, speed: Double) -> [HeardCar] {
        guard let c = roadCars, !c.cars.isEmpty else { return [] }; let me = SIMD2(Float(p.x), Float(p.z)), f = simd_normalize(SIMD2(Float(forward.x), Float(forward.z)) + [1e-6, 0]), r = SIMD2(-f.y, f.x)
        return c.cars.map { q in let a = c.place(q.s, q.u), b = c.place(q.s + 2 * q.way, q.u), d = SIMD2(a.x, a.z) - me, w = SIMD2(b.x - a.x, b.z - a.z); return HeardCar(id: q.id, at: [simd_dot(d, r), simd_dot(d, f)], speed: simd_dot(simd_normalize(w + [1e-6, 0]), f) * q.v - Float(speed), isBig: q.kind >= 8) }.sorted { simd_length_squared($0.at) < simd_length_squared($1.at) }
    }
}
