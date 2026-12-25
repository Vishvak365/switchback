import Foundation
import Metal
import RideCore
import WorldKit
import simd

struct FrameU {
    var viewProj = matrix_identity_float4x4, viewProjFlat = matrix_identity_float4x4, prevViewProj = matrix_identity_float4x4, invViewProj = matrix_identity_float4x4
    var shadow = (matrix_identity_float4x4, matrix_identity_float4x4, matrix_identity_float4x4, matrix_identity_float4x4)
    var cam = SIMD4<Float>(), prevCam = SIMD4<Float>(), sunDir = SIMD4<Float>(0, 1, 0, 1), sunColor = SIMD4<Float>(), look0 = SIMD4<Float>(), look1 = SIMD4<Float>(), grassTint = SIMD4<Float>(1, 1, 1, 0), rockTint = SIMD4<Float>(1, 1, 1, 0), size = SIMD4<Float>(), world = SIMD4<Float>(), wind = SIMD4<Float>(), fog = SIMD4<Float>(), shadowInfo = SIMD4<Float>(), mood = SIMD4<Float>(), place = SIMD4<Float>()
    var clip = (SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>())
    var city = SIMD4<Float>(), cityMap = SIMD4<Float>(0, 0, 1, 1), shift = SIMD4<Float>()
}
struct TreeSpec { static let names = ["spruce1", "spruce2", "spruce3", "larch", "birch"], park = ["park_elm", "park_oak", "park_plane", "park_cherry", "park_pine"] }

/// The ground of one route on the GPU: exact heights everywhere, trees, and props.
final class Landscape {
    let field: RoadField, look: BiomeLook, device: MTLDevice; var f = FrameU()
    let road: MTLBuffer, starts: MTLBuffer, items: MTLBuffer, pads: MTLBuffer, residual: MTLTexture, base: MTLBuffer, trees: MTLBuffer, roadMesh: MTLBuffer, roadIndices: MTLBuffer
    let treeCount: Int, roadIndexCount: Int, props: [Prop], park: ParkWorld?
    /// Exact ground heights for many places at once. Slow: for planning, not for every frame.
    let exact: ([SIMD2<Float>]) -> [Float]
    static let baseN = 1024
    private let pipes: Pipelines, queue: MTLCommandQueue

    init(route: Route, season: Season = .summer, pipes: Pipelines, queue: MTLCommandQueue) throws {
        let d = pipes.device; device = d; self.pipes = pipes; self.queue = queue; field = RoadField(route: route, margin: route.id == "central-park" ? 1000 : 2600); look = BiomeLook.of(route.biome, route: route)
        func buf<T>(_ a: [T], _ min: Int = 16) throws -> MTLBuffer { let b = try need(d.makeBuffer(length: Swift.max(a.count * MemoryLayout<T>.stride, min)), "memory"); a.withUnsafeBytes { if $0.count > 0 { b.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) } }; return b }
        let pk = route.biome == .park ? try ParkWorld(route: route, field: field, season: season, device: d) : nil; park = pk; road = try buf(field.points + (pk?.widths ?? [])); starts = try buf(field.starts); items = try buf(field.items); let padBuf = try need(d.makeBuffer(length: 16 * 256), "memory"); pads = padBuf
        f.look0 = [look.relief, 1 / look.wavelength, look.treeline, look.snowline]; f.look1 = [look.forest, look.dryness, look.rockiness, look.sea ?? look.lake ?? -10000]; f.grassTint = SIMD4(look.grassTint, look.sea == nil ? 0 : 1); f.rockTint = SIMD4(look.rockTint, look.character); if route.biome == .volcanic { let e = field.points[field.points.count - 1], b = field.points[max(field.points.count - 40, 0)], o = simd_normalize(SIMD2(e.x - b.x, e.z - b.z) + SIMD2(1e-4, 0)) * 560; f.place = route.isLoop ? [0, 0, 2500, 0] : [e.x + o.x, e.z + o.y, 2700, 0] }; f.world = [field.size, Float(field.binsAcross), Float(route.seed % 977) * 1.37, 0]
        let n = Self.baseN, td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg32Float, width: n, height: n, mipmapped: false); td.storageMode = .shared; let rs = try pk?.ground ?? need(d.makeTexture(descriptor: td), "memory"), bs = try need(d.makeBuffer(length: n * n * 8), "memory"); residual = rs; base = bs
        let macro = try need(d.makeBuffer(length: n * n * 4), "memory"); var un = UInt32(n); let (rd, st, it) = (road, starts, items); var fu = f
        func go(_ name: String, _ w: Int, _ h: Int, _ more: (MTLComputeCommandEncoder) -> Void) { guard let c = queue.makeCommandBuffer(), let e = c.makeComputeCommandEncoder() else { return }; e.setBytes(&fu, length: MemoryLayout<FrameU>.stride, index: 0); e.setBuffer(rd, offset: 0, index: 1); e.setBuffer(st, offset: 0, index: 2); e.setBuffer(it, offset: 0, index: 3); e.setBuffer(padBuf, offset: 0, index: 4); e.setTexture(rs, index: 0); e.setTexture(pk?.rim ?? rs, index: 5); more(e); e.run(pipes.kernel(name), w, h); e.endEncoding(); c.commit(); c.waitUntilCompleted() }
        if let pk { f.place = [Float(field.points.count), pk.highway ? 1 : 0, pk.paint == nil ? 0 : pk.waterLevel, 0]; if pk.highway { f.shift = [Float(field.center.x), Float(field.center.y), pk.center.x, pk.center.z] }; f.city = [Float(pk.leaves.index), 0, pk.snow ? 1 : 0, 0]; f.cityMap = pk.box; fu = f } else {
        go("macroMap", n, n) { $0.setBuffer(macro, offset: 0, index: 5); $0.setBytes(&un, length: 4, index: 6) }
        let r = RoadResidual(field: field, macro: Array(UnsafeBufferPointer(start: macro.contents().assumingMemoryBound(to: Float.self), count: n * n)), n: n); r.values.withUnsafeBytes { rs.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: n * 8) } }
        let ground: ([SIMD2<Float>]) -> [Float] = { q in guard !q.isEmpty else { return [] }; guard let o = d.makeBuffer(length: q.count * 4), let i = try? buf(q) else { return .init(repeating: 0, count: q.count) }; go("queryHeights", q.count, 1) { $0.setBuffer(i, offset: 0, index: 5); $0.setBuffer(o, offset: 0, index: 6) }; return Array(UnsafeBufferPointer(start: o.contents().assumingMemoryBound(to: Float.self), count: q.count)) }
        pk?.settle(ground, field)
        exact = ground
        let plan = pk == nil ? PropPlan.make(field: field, look: look, ground: ground) : (props: [], pads: []); let p = Array(plan.pads.prefix(256)); if !p.isEmpty { p.withUnsafeBytes { padBuf.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) } }; f.world.w = Float(p.count); fu = f; props = plan.props
        go("baseMap", n, n) { $0.setBuffer(bs, offset: 0, index: 5); $0.setBytes(&un, length: 4, index: 6) }
        if let pk { trees = pk.trees; treeCount = pk.treeCount; let q = pk.drive(route, field, exact: ground); roadMesh = try buf(q.vertices); roadIndices = try buf(q.indices); roadIndexCount = q.indices.count; return }
        let cap = 1_300_000, tb = try need(d.makeBuffer(length: cap * 16), "memory"), cnt = try need(d.makeBuffer(length: 4), "memory"); cnt.contents().storeBytes(of: 0, as: UInt32.self); let step: Float = max(6, field.size * (min(1, look.forest + 0.25) / Float(cap)).squareRoot()); // Never more trees than fit.
        var u = SIMD4<Float>(step, look.species.x, look.species.y, Float(cap)); let m = Int(field.size / step)
        go("scatterTrees", m, m) { $0.setBuffer(tb, offset: 0, index: 5); $0.setBuffer(cnt, offset: 0, index: 6); $0.setBytes(&u, length: 16, index: 7); $0.setBuffer(bs, offset: 0, index: 8); $0.setBytes(&un, length: 4, index: 9) }
        trees = tb; treeCount = min(Int(cnt.contents().load(as: UInt32.self)), cap)
        // The road surface: nine points across, one row every two metres.
        let across: [Float] = [-4.3, -3.7, -3.0, -1.5, 0, 1.5, 3.0, 3.7, 4.3], rows = route.positions.count + (route.isLoop ? 1 : 0); var v: [Float] = [], ix: [UInt32] = []; v.reserveCapacity(rows * 72)
        for i in 0..<rows { let k = i % route.positions.count, q = field.local(route.positions[k]), t = route.tangents[k], h = simd_normalize(SIMD2(Float(t.x), Float(t.z))), right = SIMD3(-h.y, 0, h.x), n = simd_normalize(simd_cross(right, SIMD3<Float>(t))); for a in across { let w = SIMD3<Float>(q) + right * a - SIMD3(0, abs(a) * 0.015, 0); v += [w.x, w.y, w.z, a, n.x, n.y, n.z, Float(Double(i) * Route.spacing)] }
            if i > 0 { for a in 0..<8 { let o = UInt32(i * 9 + a), b = o - 9; ix += [b, b + 1, o, b + 1, o + 1, o] } } }
        roadMesh = try buf(v); roadIndices = try buf(ix); roadIndexCount = ix.count
    }
    func bind(_ e: MTLComputeCommandEncoder) { e.setBuffer(road, offset: 0, index: 1); e.setBuffer(starts, offset: 0, index: 2); e.setBuffer(items, offset: 0, index: 3); e.setBuffer(pads, offset: 0, index: 4); e.setTexture(residual, index: 0); e.setTexture(park?.rim ?? residual, index: 5) }
    /// Rough ground height for keeping cameras out of hills; exact enough 10 m from the road.
    func height(_ x: Float, _ z: Float) -> Float {
        if let park { return park.height(x, z) }
        let n = Self.baseN, c = field.size / Float(n), fx = min(max((x + field.size / 2) / c - 0.5, 0), Float(n) - 1.01), fz = min(max((z + field.size / 2) / c - 0.5, 0), Float(n) - 1.01), i = Int(fx), j = Int(fz), u = fx - Float(i), v = fz - Float(j), b = base.contents().assumingMemoryBound(to: SIMD2<Float>.self), k = j * n + i
        let h = (b[k].x * (1 - u) + b[k + 1].x * u) * (1 - v) + (b[k + n].x * (1 - u) + b[k + n + 1].x * u) * v; guard let r = field.nearest(x, z) else { return h }; let o = max(r.distance - 4.9, 0); return min(max(h, r.height - o * 0.62 - o * o * 0.022), r.height + o * 0.8 + o * o * 0.026)
    }
}
