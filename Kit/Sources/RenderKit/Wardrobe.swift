import Foundation
import Metal
import RideCore
import simd

/// Bodies, helmets, hair and bikes, loaded when first worn, and the numbers that colour them.
final class Wardrobe {
    struct Part {
        let mesh: Mesh, rest: MTLBuffer?, dummy: MTLBuffer, info: SIMD4<Float>, mats: [SIMD4<Float>]
        func bind(_ e: MTLRenderCommandEncoder, fragment: Bool) { var i = info; e.setVertexBuffer(rest ?? dummy, offset: 0, index: 5); e.setVertexBytes(&i, length: 16, index: 6); if fragment { e.setFragmentBytes(mats, length: mats.count * 16, index: 5) } }
    }
    private let d: MTLDevice, dummy: MTLBuffer; private var meshes: [String: Mesh] = [:], rests: [String: MTLBuffer] = [:], textures: [String: [MTLTexture]] = [:], rigs: [String: RiderRig] = [:]
    init(_ d: MTLDevice) throws { self.d = d; dummy = try need(d.makeBuffer(length: 16), "memory"); for b in ["m", "f"] { let m = try Mesh("rider_" + b, d); meshes["rider_" + b] = m; rigs[b] = try RiderRig(m); for n in ["rider_" + b, "head_" + b] { rests[n] = try Self.rest(n, d) }; textures[b] = try ["rider_\(b)_color", "rider_\(b)_mask", "rider_\(b)_normal", "head_\(b)_color", "head_\(b)_normal"].map { try TextureFile.load($0, d) } } }
    private static func rest(_ b: String, _ d: MTLDevice) throws -> MTLBuffer { let u = AssetFolder.url.appendingPathComponent("models/\(b).rest"); guard let x = try? Data(contentsOf: u), !x.isEmpty, let o = x.withUnsafeBytes({ p in p.baseAddress.flatMap { d.makeBuffer(bytes: $0, length: x.count) } }) else { throw RenderError.missing(u.lastPathComponent) }; return o }
    private func mesh(_ n: String) -> Mesh? { if let m = meshes[n] { return m }; let m = try? Mesh(n, d); meshes[n] = m; return m }
    func rig(_ p: RiderPose) -> RiderRig { rigs[p.style.bodyName]! }
    func bindTextures(_ e: MTLRenderCommandEncoder, _ p: RiderPose) { for (i, t) in textures[p.style.bodyName]!.enumerated() { e.setFragmentTexture(t, index: i) } }
    func parts(_ p: RiderPose) -> [Part] {
        let k = p.style.kit, b = p.style.bodyName, v = Float(p.speed), time = Float(p.time.truncatingRemainder(dividingBy: 1000)); var o: [Part] = []
        for (name, body) in [("rider_" + b, true), ("head_" + b, true), ("helmet_\(k.helmetShape.rawValue)_\(b)", false), ("bike_" + k.bikeKind.rawValue, false)] + [("hair_\(k.ponytail ? "long" : "short")_\(b)", false)] { guard let m = mesh(name) else { continue }; o.append(Part(mesh: m, rest: body ? rests[name] : nil, dummy: dummy, info: [body ? 1 : 0, Float(k.build) * 0.010, min(v * v * 0.000012, 0.0032), time], mats: Self.materials(m, p))) }
        return o
    }
    /// Two vectors per material: colour + roughness, then metal, kind, lamp, spare. Kinds: 1 body, 2 chain, 3 lamp, 4 paint, 5 hair cards, 6 hidden, 7 solid hair, 8 eye, 9 lens, 10 face, 11 helmet shell.
    private static func materials(_ m: Mesh, _ p: RiderPose) -> [SIMD4<Float>] {
        let k = p.style.kit, L = RiderLook.linear; return m.header.materials.flatMap { q -> [SIMD4<Float>] in
            var c = SIMD3(q.color?[0] ?? 0.5, q.color?[1] ?? 0.5, q.color?[2] ?? 0.5), rough = q.roughness ?? 0.5, metal = q.metallic ?? 0, kind: Float = 0, lamp: Float = 0
            switch q.name { case "paint": c = L(k.bike); kind = 4; (rough, metal) = k.finish == .gloss ? (0.20, 0) : k.finish == .matte ? (0.58, 0) : (0.30, 0.75); case "accent": c = L(k.jersey); case "shell": c = L(k.helmet); kind = 11; case "shoe": c = L(k.shoes); case "tape": c = L(k.tape); case "lens": c = L(k.lens); kind = k.glasses ? 9 : 6; case "frame": if !k.glasses { kind = 6 }; case "hair": c = L(k.hair); kind = 5; case "haircore": c = L(k.hair); kind = 7; case "eye": kind = 8; case "rider": kind = 1; case "face": kind = 10; case "chain": kind = 2; case "light": kind = 3; lamp = p.tail; default: break }
            return [SIMD4(c, rough), [metal, kind, lamp, 0]] }
    }
    /// The part of RiderU after the bones.
    static func uniforms(_ p: RiderPose) -> [SIMD4<Float>] {
        let s = p.style, k = s.kit, L = RiderLook.linear, base = SIMD3<Float>(0.46, 0.25, 0.17); var o: [SIMD4<Float>] = [SIMD4(L(k.jersey), Float(k.pattern.isEarned && k.series.count < 2 ? 1 : k.pattern.rawValue)), SIMD4(L(k.accent), Float(min(k.series.count, 48))), SIMD4(L(k.trim), k.longSleeves ? 1 : 0), SIMD4(L(k.skin) / base, p.alpha), SIMD4(L(k.shorts), Float(k.legs)), SIMD4(L(k.socks), 0.11 + 0.17 * Float(k.sockHeight)), SIMD4(L(k.gloves), k.glovesOn ? 1 : 0), SIMD4(L(k.fade), k.finish == .metallic ? 1 : 0), [Float(s.sweat), Float(s.wet), Float(s.dirt), Float(max(0, p.effort - 0.5) * 2)], SIMD4(L(k.hair), 0), .zero, .zero]
        let v = k.series.map { Float($0) / 255 } + [Float](repeating: 0, count: 48 - min(48, k.series.count)); for i in 0..<12 { o.append([v[i * 4], v[i * 4 + 1], v[i * 4 + 2], v[i * 4 + 3]]) }; return o
    }
}
