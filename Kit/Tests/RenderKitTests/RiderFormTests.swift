import Testing
import Metal
import simd
import RideCore
@testable import RenderKit

/// The body has to sit, hold and pedal as a cyclist does, in every position and for both bodies.
@Suite struct RiderFormTests {
    static let device = MTLCreateSystemDefaultDevice()
    func rigs() throws -> [(String, RiderRig)] { guard let d = Self.device else { return [] }; return try ["m", "f"].map { ($0, try RiderRig(Mesh("rider_" + $0, d))) } }
    func pose(_ b: String, _ crank: Double, _ change: (inout RiderPose) -> Void = { _ in }) -> RiderPose { var k = KitStyle(); k.femaleBody = b == "f"; var p = RiderPose(id: 1, position: .zero, yaw: 0, pitch: 0, lean: 0, crank: crank, wheel: 0, style: RiderLook(k)); p.effort = 0.9; change(&p); return p }
    func at(_ m: simd_float4x4, _ v: SIMD3<Float>) -> SIMD3<Float> { let q = m * SIMD4(v, 1); return [q.x, q.y, q.z] }
    func angle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) -> Float { acos(min(max(simd_dot(simd_normalize(a - b), simd_normalize(c - b)), -1), 1)) * 180 / .pi }
    let turn = stride(from: 0.0, to: 2 * .pi, by: .pi / 18)

    @Test func hipsStayStillInTheSaddle() throws {
        for (b, r) in try rigs() { let i = r.index["pelvis"]!, side = r.head[r.index["thigh.L"]!], hips = turn.map { c in let m = r.bones(pose(b, c))[i]; return (at(m, r.head[i]), at(m, side)) }
            for h in hips { #expect(simd_distance(h.0, hips[0].0) < 0.001, "\(b) hips slide"); #expect(simd_distance(h.1, hips[0].1) < 0.001, "\(b) hips rock") } }
    }
    @Test func kneeAnglesMatchABikeFit() throws {
        for (b, r) in try rigs() { let t = r.index["thigh.R"]!, s = r.index["shank.R"]!, f = r.index["foot.R"]!; let a = turn.map { c in let m = r.bones(pose(b, c)); return angle(at(m[t], r.head[t]), at(m[s], r.head[s]), at(m[f], r.head[f])) }
            #expect((136...150).contains(a.max()!), "\(b) knee opens to \(a.max()!)"); #expect((62...80).contains(a.min()!), "\(b) knee closes to \(a.min()!)") }
    }
    @Test func handsHoldTheBarsWithSoftElbows() throws {
        let ways: [(String, (inout RiderPose) -> Void)] = [("hoods", { _ in }), ("drops", { $0.drops = 1 }), ("tops", { $0.tops = 1 }), ("tuck", { $0.drops = 1; $0.tuck = 1 }), ("standing", { $0.stand = 1 }), ("stopped", { $0.rest = 1; $0.coast = 1 }), ("braking", { $0.brake = 1; $0.coast = 1 })]
        for (b, r) in try rigs() { for (n, w) in ways { for c in turn { let m = r.bones(pose(b, c, w)); for s in [".L", ".R"] {
            let u = r.index["uparm" + s]!, f = r.index["forearm" + s]!, h = r.index["hand" + s]!, wrist = at(m[h], r.head[h]), reach = simd_distance(at(m[u], r.head[u]), wrist), arm = simd_distance(r.head[u], r.head[f]) + simd_distance(r.head[f], r.head[h])
            #expect(reach < arm * 0.984, "\(b) \(n)\(s) arm is straight or the hand floats"); #expect(simd_distance(at(m[f], r.head[h]), wrist) < 0.004, "\(b) \(n)\(s) wrist comes apart") } } } }
    }
    @Test func feetStayOnThePedals() throws {
        for (b, r) in try rigs() { for up in [0.0, 1] { for c in turn { let m = r.bones(pose(b, c) { $0.stand = up }); for s in ["L", "R"] { let k = r.index["shank." + s]!, f = r.index["foot." + s]!; #expect(simd_distance(at(m[k], r.head[f]), at(m[f], r.head[f])) < 0.004, "\(b) ankle \(s) comes apart, standing \(up)") } } } }
    }
    /// Which way a road turns is worked out here from where it goes, not from the number the rider gets, so a wrong sign can't hide.
    @Test func everybodyLeansSteersAndLooksIntoTheBend() throws {
        guard let r = try rigs().first?.1 else { return }; let v = 8.0, hd = r.index["head"]!, st = r.index["wheelF"]!; var lefts = 0, rights = 0
        for route in RouteLibrary.all + RouteLibrary.real { for way in route.isLoop ? [0.0] : [0, route.length] { for d in stride(from: way + 40, to: way + route.length - 40, by: max(route.length / 400, 12)) {
            func place(_ d: Double) -> SIMD3<Double> { route.position(along: route.locate(d).along) }
            let a = place(d - 6), p = place(d), b = place(d + 6), f = simd_normalize(SIMD3(p.x - a.x, 0, p.z - a.z)), right = SIMD3(-f.z, 0, f.x), g = simd_normalize(SIMD3(b.x - p.x, 0, b.z - p.z)), off = simd_dot(g, right); guard abs(off) > 0.12 else { continue }
            let bend = route.bend(ridden: d), side = off > 0 ? 1.0 : -1.0; if off > 0 { rights += 1 } else { lefts += 1 }
            var m = RiderMotion(seed: 4); for _ in 0..<40 { m.step(.init(intensity: 0.6, cadence: 85, speed: v, grade: 0, bend: bend, bendAhead: bend), dt: 0.1, bike: .aero) }
            let q = m.pose(id: 1, position: .zero, yaw: atan2(-f.x, -f.z), lift: 0, speed: v, fatigue: 0, style: RiderLook(KitStyle())), w = RiderRig.model(q, from: .zero), bones = r.bones(q); func turned(_ i: Int, _ x: SIMD3<Float>) -> Double { simd_dot(SIMD3<Double>(at(w * bones[i], r.head[i] + x) - at(w * bones[i], r.head[i])), right) }
            let up = SIMD3<Double>(at(w, [0, 1, 0]) - at(w, .zero)), lean = atan2(simd_dot(up, right), up.y)
            #expect(lean * side > 0, "\(route.id) at \(Int(d)) m leans out of the bend"); #expect(abs(lean - min(max(atan(v * v * bend / 9.81), -0.62), 0.62)) < 0.01, "\(route.id) at \(Int(d)) m leans \(lean)")
            let axle = SIMD3<Double>(at(w * bones[st], r.head[st] + [1, 0, 0]) - at(w * bones[st], r.head[st])); #expect(simd_dot(axle, f) * side < 0, "\(route.id) at \(Int(d)) m steers out of the bend")
            #expect(turned(hd, [0, 0, -1]) * side > 0, "\(route.id) at \(Int(d)) m looks out of the bend")
        } } }
        #expect(lefts > 50 && rights > 50)
    }
}
