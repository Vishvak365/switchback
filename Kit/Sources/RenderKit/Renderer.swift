import Foundation
import Metal
import RideCore
import WorldKit
import simd
#if canImport(MetalFX)
import MetalFX
#endif

public struct Quality: Equatable, Sendable {
    /// Share of the output resolution that is really drawn; MetalFX rebuilds the rest from earlier frames.
    public var scale = 0.66, detail = 1.0, treeDistance = 4200.0, grass = 260, cloudTiles = 2
    public static let high = Quality(), balanced = Quality(scale: 0.58, detail: 1.25, treeDistance: 3400, grass: 200, cloudTiles: 1), light = Quality(scale: 0.5, detail: 1.7, treeDistance: 2400, grass: 130, cloudTiles: 1), least = Quality(scale: 0.42, detail: 2.2, treeDistance: 1700, grass: 90, cloudTiles: 1), still = Quality(scale: 1, detail: 0.6, treeDistance: 6000, grass: 320, cloudTiles: 64)
}
public struct SceneFrame: Sendable {
    public var camera: Camera, riders: [RiderPose], daylight: Daylight, time: Double, dt: Double, focus: SIMD3<Double>
    /// 0 to 1: how well the rider is on target. The world brightens and dulls with it, gently.
    /// Show places that would otherwise wait for the right hour or weather.
    public var showAll = false
    public var glow: Double = 0.5, fade: Double = 0, motionBlur: Double = 0.35
    /// A camera that is nowhere, or that looks at itself, has no picture.
    var isSound: Bool { let c = camera; return simd_length(c.position).isFinite && simd_length(c.target).isFinite && simd_length(focus).isFinite && simd_distance(c.position, c.target) > 1e-6 && c.fov > 0.1 && c.fov < 179 && time.isFinite && dt.isFinite && daylight.hour.isFinite }
    public init(camera: Camera, riders: [RiderPose], daylight: Daylight, time: Double, dt: Double, focus: SIMD3<Double>) { self.camera = camera; self.riders = riders; self.daylight = daylight; self.time = time; self.dt = dt; self.focus = focus }
}
private struct CullU { var planes = (SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>(), SIMD4<Float>()), lod = SIMD4<Float>(), shadowC = SIMD4<Float>(), n = SIMD4<UInt32>(); var lists = [SIMD4<UInt32>](repeating: .zero, count: 39), species = [SIMD4<Float>](repeating: .zero, count: 6)
    var bytes: [UInt8] { var o = [UInt8](); withUnsafeBytes(of: planes) { o += $0 }; withUnsafeBytes(of: lod) { o += $0 }; withUnsafeBytes(of: shadowC) { o += $0 }; withUnsafeBytes(of: n) { o += $0 }; lists.withUnsafeBytes { o += $0 }; species.withUnsafeBytes { o += $0 }; return o } }

/// Counts the frames the graphics chip still has in hand. It belongs to those frames as much as to the renderer, so either can go first.
///
/// It starts at zero and is then filled. A semaphore that is thrown away holding less than it started with stops the whole app, and that is
/// what used to happen when somebody left the Garage while a frame was still being drawn.
final class FrameGate: @unchecked Sendable {
    private let free = DispatchSemaphore(value: 0)
    init(_ n: Int) { for _ in 0..<n { free.signal() } }
    /// False when the chip has not finished anything in that time. The caller goes without a picture, and the ride goes on.
    func enter(within seconds: Double) -> Bool { free.wait(timeout: .now() + seconds) == .success }
    func leave() { free.signal() }
}

/// Draws the world. One instance per window; not thread safe.
public final class Renderer {
    public let device: MTLDevice, queue: MTLCommandQueue; public var quality: Quality; public private(set) var gpuMilliseconds = 0.0; public var trees: Int { land?.treeCount ?? 0 }
    let pipes: Pipelines; private(set) var land: Landscape?
    private let slots = 3; private var slot = 0; private let gate = FrameGate(3)
    private let ground, detail, leaf, leafN: MTLTexture; private let wardrobe: Wardrobe, treeMeshes: [Mesh], grassMeshes: [Mesh], propMeshes: [Prop.Kind: Mesh]
    private let heights, normals, sunVis, shadowMap, trans, multi, sky, noise3: MTLTexture; private var clouds: [MTLTexture]; private var cloudFront = 0, cloudTile = 0
    private var heldShadow: [(simd_float4x4, SIMD3<Double>)?] = [nil, nil]
    private var capColor, capNormal: MTLTexture; private let sh, exposure, args, visTrees, visGrass, quad, propMats, resetArgs: MTLBuffer; private var species = [SIMD4<Float>](repeating: .zero, count: 6); private var lists = [SIMD4<UInt32>](repeating: .zero, count: 39)
    private var frameBuf, sceneBuf, riderBuf, propBuf: [MTLBuffer]
    private var pso: [String: MTLRenderPipelineState] = [:]; private let depthWrite, depthEqual, depthShadow, depthNone: MTLDepthStencilState
    private var targets: Targets?; private var clipCenter = [SIMD2<Int>?](repeating: nil, count: 9), lastSun = SIMD3<Float>(), lastCam: SIMD3<Double>?, lastLook = SIMD3<Double>(), lastFlat = matrix_identity_float4x4, prevBones: [Int: [simd_float4x4]] = [:], frame = 0, skyReady = false
    public static var jitterSign = SIMD2<Float>(1, 1)
    public static let hdr = MTLPixelFormat.rgba16Float

    public init(device d: MTLDevice, quality: Quality = .high, output: MTLPixelFormat = .bgra8Unorm) throws {
        device = d; self.quality = quality; queue = try need(d.makeCommandQueue(), "queue"); pipes = try Pipelines(d)
        ground = try TextureFile.load("ground_color", d); detail = try TextureFile.load("ground_detail", d); leaf = try TextureFile.load("foliage_color", d); leafN = try TextureFile.load("foliage_normal", d)
        wardrobe = try Wardrobe(d); treeMeshes = try TreeSpec.names.map { try Mesh($0, d) }; grassMeshes = try ["grass1", "grass2", "flowers"].map { try Mesh($0, d) }; var pm: [Prop.Kind: Mesh] = [:]; for k in Prop.Kind.allCases { pm[k] = try Mesh("\(k)", d) }; propMeshes = pm
        func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ usage: MTLTextureUsage = [.shaderRead, .shaderWrite], layers: Int = 1, depth: Int = 1, mips: Bool = false, array: Bool = false) throws -> MTLTexture { let t = MTLTextureDescriptor(); t.pixelFormat = f; t.width = w; t.height = h; t.usage = usage; t.storageMode = .private; if layers > 1 || array { t.textureType = .type2DArray; t.arrayLength = layers }; if depth > 1 { t.textureType = .type3D; t.depth = depth }; if mips { t.mipmapLevelCount = Int(log2(Double(max(w, h)))) + 1 }; return try need(d.makeTexture(descriptor: t), "texture") }
        heights = try tex(.rg32Float, 512, 512, layers: 9); normals = try tex(.rgba8Snorm, 512, 512, layers: 9); sunVis = try tex(.rg8Unorm, 1024, 1024); shadowMap = try tex(.depth32Float, 2048, 2048, [.renderTarget, .shaderRead], layers: 4); trans = try tex(.rgba16Float, 256, 64); multi = try tex(.rgba16Float, 32, 32); sky = try tex(.rgba16Float, 384, 256); noise3 = try tex(.rgba8Unorm, 96, 96, depth: 96); clouds = try (0..<2).map { _ in try tex(.rgba16Float, 1536, 768, [.shaderRead, .shaderWrite, .pixelFormatView], mips: true) }
        capColor = try tex(.rgba8Unorm_srgb, 256, 512, [.renderTarget, .shaderRead], layers: 40, mips: true); capNormal = try tex(.rgba8Unorm, 256, 512, [.renderTarget, .shaderRead], layers: 40, mips: true)
        sh = try need(d.makeBuffer(length: 256), "memory"); exposure = try need(d.makeBuffer(length: 16), "memory"); args = try need(d.makeBuffer(length: 39 * 20), "memory"); quad = try need(d.makeBuffer(bytes: [0, 1, 2, 2, 1, 3] as [UInt32], length: 24), "memory")
        // List sizes: per kind of tree three detail levels, then near shadows, far pictures, picture shadows, grass.
        var at: UInt32 = 0; for s in 0..<5 { for (l, c) in [UInt32(160), 1600, 6500].enumerated() { lists[s * 3 + l] = [at, c, 0, 0]; at += c } }; for s in 0..<5 { lists[15 + s] = [at, 2200, 0, 0]; at += 2200 }; lists[20] = [at, 260_000, 0, 0]; at += 260_000; lists[21] = [at, 24_000, 0, 0]; at += 24_000; for s in 0..<5 { lists[34 + s] = [at, 5000, 0, 0]; at += 5000 }; visTrees = try need(d.makeBuffer(length: Int(at) * 16, options: .storageModePrivate), "memory")
        at = 0; for g in 0..<3 { for (l, c) in [UInt32(6000), 34_000].enumerated() { lists[22 + g * 2 + l] = [at, c, 0, 0]; at += c } }; visGrass = try need(d.makeBuffer(length: Int(at) * 32, options: .storageModePrivate), "memory")
        var a = [UInt32](repeating: 0, count: 39 * 5); func arg(_ i: Int, _ m: Mesh, _ l: Int) { let q = m.header.lods[min(l, m.header.lods.count - 1)]; a[i * 5] = UInt32(q.indexCount); a[i * 5 + 2] = UInt32(q.indexStart); a[i * 5 + 3] = UInt32(q.vertexStart) }
        for s in 0..<5 { for l in 0..<3 { arg(s * 3 + l, treeMeshes[s], l) }; arg(15 + s, treeMeshes[s], 1); arg(34 + s, treeMeshes[s], 2) }; a[100] = 6; a[105] = 6; for g in 0..<3 { for l in 0..<2 { arg(22 + g * 2 + l, grassMeshes[g], l) } }; for i in 0..<39 { a[i * 5 + 4] = lists[i].x }; resetArgs = try need(d.makeBuffer(bytes: a, length: a.count * 4), "memory")
        for (i, m) in treeMeshes.enumerated() { let l = m.header.lods[0]; var w: Float = 0, h: Float = 0; for v in 0..<l.vertexCount { let p = (m.vertices.contents() + (l.vertexStart + v) * 48).assumingMemoryBound(to: Float.self); w = max(w, (p[0] * p[0] + p[2] * p[2]).squareRoot()); h = max(h, p[1]) }; species[i] = [w, h, 0, 0] }
        // Building and furniture materials: colour, roughness, texture layer, tile size, metal, triplanar.
        let table: [String: (SIMD3<Float>, Float, Float, Float, Float, Float)] = ["rock": ([1.75, 1.72, 1.66], 0.9, 3, 2.6, 0, 1), "grass": ([0.07, 0.13, 0.03], 0.7, -1, 1, 0, 0), "wood": ([0.95, 0.90, 0.85], 0.8, 14, 1, 0, 0), "plaster": ([1.25, 1.22, 1.15], 0.9, 10, 1, 0, 0), "stone": ([0.9, 0.9, 0.9], 0.9, 11, 1, 0, 0), "roof": ([0.62, 0.56, 0.54], 0.8, 12, 1, 0, 0), "steel": ([0.42, 0.43, 0.45], 0.48, -1, 1, 0.75, 0), "white": ([0.74, 0.74, 0.72], 0.55, -1, 1, 0, 0), "red": ([0.48, 0.045, 0.035], 0.5, -1, 1, 0, 0), "black": ([0.02, 0.02, 0.02], 0.6, -1, 1, 0, 0), "glass": ([0.02, 0.025, 0.03], 0.05, -1, 1, 0, 0), "petal": ([0.75, 0.42, 0.05], 0.6, -1, 1, 0, 0), "brand": ([0.80, 0.42, 0.025], 0.55, -1, 1, 0, 0), "brand2": ([0.022, 0.04, 0.085], 0.55, -1, 1, 0, 0), "vermilion": ([0.56, 0.075, 0.018], 0.55, -1, 1, 0, 0), "copper": ([0.17, 0.38, 0.30], 0.6, -1, 1, 0, 0), "sail2": ([0.72, 0.66, 0.52], 0.85, -1, 1, 0, 0), "ice": ([0.66, 0.72, 0.78], 0.4, -1, 1, 0, 0)]
        let names = pm.values.map { $0.header.materials.map(\.name) }.max { $0.count < $1.count }!; var pmat: [SIMD4<Float>] = []; for n in names { let t = table[n] ?? ([0.5, 0.5, 0.5], 0.7, -1, 1, 0, 0); pmat += [SIMD4(t.0, t.1), SIMD4(t.2, t.3, t.4, t.5)] }; propMats = try need(d.makeBuffer(bytes: pmat, length: pmat.count * 16), "memory")
        frameBuf = try (0..<3).map { _ in try need(d.makeBuffer(length: 8192), "memory") }; sceneBuf = try (0..<3).map { _ in try need(d.makeBuffer(length: 256), "memory") }; riderBuf = try (0..<3).map { _ in try need(d.makeBuffer(length: 24 * 8192), "memory") }; propBuf = try (0..<3).map { _ in try need(d.makeBuffer(length: 9000 * 48), "memory") }
        let main = [Self.hdr, .rg16Float]; for (v, f) in [("terrainVertex", "terrainFragment"), ("roadVertex", "roadFragment"), ("riderVertex", "riderFragment"), ("propVertex", "propFragment"), ("treeVertex", "treeFragment"), ("impostorVertex", "impostorFragment"), ("grassVertex", "grassFragment"), ("fullVertex", "skyFragment"), ("seaVertex", "seaFragment")] { pso[f] = try pipes.render(v, f, color: main) }
        for (v, f) in [("riderShadow", nil), ("propShadow", nil), ("treeShadow", "leafShadow"), ("impostorShadow", "impostorShadowFragment")] as [(String, String?)] { pso[v] = try pipes.render(v, f, color: []) }; pso["capture"] = try pipes.render("captureVertex", "captureFragment", color: [.rgba8Unorm_srgb, .rgba8Unorm]); pso["final"] = try pipes.render("fullVertex", "finalFragment", color: [output], depth: .invalid)
        func ds(_ c: MTLCompareFunction, _ w: Bool) throws -> MTLDepthStencilState { let q = MTLDepthStencilDescriptor(); q.depthCompareFunction = c; q.isDepthWriteEnabled = w; return try need(d.makeDepthStencilState(descriptor: q), "depth") }; depthWrite = try ds(.greaterEqual, true); depthEqual = try ds(.greaterEqual, false); depthShadow = try ds(.lessEqual, true); depthNone = try ds(.always, false)
        let ground = (0..<64).flatMap { z in (0..<64).flatMap { x in let a = UInt16(z * 65 + x), b = a + 65; return [a, b, a + 1, a + 1, b, b + 1] } }; patch = try need(d.makeBuffer(bytes: ground, length: ground.count * 2), "memory")
        try captureTrees()
    }

    /// Photographs every tree from eight sides for use far away.
    private func captureTrees() throws {
        let c = try need(queue.makeCommandBuffer(), "queue"), dt = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 256, height: 512, mipmapped: false); dt.usage = .renderTarget; dt.storageMode = .private; let depth = try need(device.makeTexture(descriptor: dt), "texture")
        for s in 0..<5 { for k in 0..<8 {
            let r = MTLRenderPassDescriptor(); for (i, t) in [capColor, capNormal].enumerated() { r.colorAttachments[i].texture = t; r.colorAttachments[i].slice = s * 8 + k; r.colorAttachments[i].loadAction = .clear; r.colorAttachments[i].clearColor = MTLClearColorMake(0, 0, 0, 0); r.colorAttachments[i].storeAction = .store }; r.depthAttachment.texture = depth; r.depthAttachment.clearDepth = 1
            let e = try need(c.makeRenderCommandEncoder(descriptor: r), "pass"), a = Float(k) * .pi / 4, f = SIMD3<Float>(sin(a), 0, cos(a)), q = SIMD3<Float>(f.z, 0, -f.x), w = species[s].x, h = species[s].y; var m = simd_float4x4(rows: [SIMD4(q / w, 0), [0, 2 / h, 0, -1], SIMD4(-f / (4 * w), 0.5), [0, 0, 0, 1]])
            e.setRenderPipelineState(pso["capture"]!); e.setDepthStencilState(depthShadow); e.setVertexBytes(&m, length: 64, index: 0); e.setFragmentTexture(ground, index: 0); e.setFragmentTexture(leaf, index: 1); treeMeshes[s].draw(e, lod: 0); e.endEncoding()
        } }
        let b = try need(c.makeBlitCommandEncoder(), "pass"); b.generateMipmaps(for: capColor); b.generateMipmaps(for: capNormal); b.endEncoding(); let e = try need(c.makeComputeCommandEncoder(), "pass"); e.setTexture(noise3, index: 0); e.run(pipes.kernel("noiseVolume"), 96, 96, 96); e.endEncoding(); c.commit(); c.waitUntilCompleted()
    }

    /// Builds the world for a route. Takes about a second; call it off the main thread, before drawing.
    public func load(_ route: Route) throws { let l = try Landscape(route: route, pipes: pipes, queue: queue); var held = 0; for _ in 0..<slots where gate.enter(within: 2) { held += 1 }; defer { for _ in 0..<held { gate.leave() } }; land = l; clipCenter = .init(repeating: nil, count: 9); lastCam = nil; prevBones = [:]; skyReady = false; lastSun = .zero; exposure.contents().storeBytes(of: 0, toByteOffset: 4, as: Float.self) }
    /// Where a place stands, and roughly how big it is.
    public func site(_ id: String) -> (position: SIMD3<Double>, kind: Prop.Kind, yaw: Double)? { land?.props.first { $0.place?.id == id }.map { (SIMD3<Double>($0.position), $0.kind, Double($0.yaw)) } }
    public var waterLevel: Double { Double(land?.look.sea ?? land?.look.lake ?? -1e4) }
    /// The ground or the water, whichever is higher.
    public func surface(x: Double, z: Double) -> Double { guard let l = land else { return 0 }; return Double(max(l.exact([[Float(x), Float(z)]])[0], l.look.sea ?? l.look.lake ?? -1e4)) }
    /// Everything there is to find on this road, as it stands in the world.
    public var sites: [(place: Place, position: SIMD3<Double>)] { var seen = Set<String>(); return (land?.props ?? []).compactMap { p in p.place.flatMap { seen.insert($0.id).inserted ? ($0, SIMD3<Double>(p.position)) : nil } } }
    public func groundHeight(x: Double, z: Double) -> Double { Double(land?.height(Float(x), Float(z)) ?? 0) }
    public func local(_ p: SIMD3<Double>) -> SIMD3<Double> { land?.field.local(p) ?? p }

    private final class Targets {
        let w, h, W, H: Int; let color, motion, depth, ao, lit, full: MTLTexture; var bloom: [MTLTexture] = [], up: [MTLTexture] = []
        #if canImport(MetalFX)
        var scaler: MTLFXTemporalScaler?
        #endif
        init(_ d: MTLDevice, _ W: Int, _ H: Int, _ s: Double) throws {
            self.W = W; self.H = H; w = max(64, Int(Double(W) * s)) & ~1; h = max(64, Int(Double(H) * s)) & ~1
            func t(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ u: MTLTextureUsage) throws -> MTLTexture { let q = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(1, w), height: max(1, h), mipmapped: false); q.usage = u; q.storageMode = .private; return try need(d.makeTexture(descriptor: q), "texture") }
            color = try t(Renderer.hdr, w, h, [.renderTarget, .shaderRead]); motion = try t(.rg16Float, w, h, [.renderTarget, .shaderRead]); depth = try t(.depth32Float, w, h, [.renderTarget, .shaderRead]); ao = try t(.r8Unorm, w / 2, h / 2, [.shaderRead, .shaderWrite]); lit = try t(Renderer.hdr, w, h, [.shaderRead, .shaderWrite, .renderTarget]); full = try t(Renderer.hdr, W, H, [.shaderRead, .shaderWrite, .renderTarget]); for i in 1...6 { bloom.append(try t(Renderer.hdr, W >> i, H >> i, [.shaderRead, .shaderWrite])); up.append(try t(Renderer.hdr, W >> i, H >> i, [.shaderRead, .shaderWrite])) }
            #if canImport(MetalFX)
            let q = MTLFXTemporalScalerDescriptor(); q.colorTextureFormat = Renderer.hdr; q.depthTextureFormat = .depth32Float; q.motionTextureFormat = .rg16Float; q.outputTextureFormat = Renderer.hdr; q.inputWidth = w; q.inputHeight = h; q.outputWidth = W; q.outputHeight = H; q.isAutoExposureEnabled = true
            if MTLFXTemporalScalerDescriptor.supportsDevice(d) { scaler = q.makeTemporalScaler(device: d); scaler?.isDepthReversed = true; scaler?.motionVectorScaleX = Float(w); scaler?.motionVectorScaleY = Float(h) }
            #endif
        }
    }
    private static func halton(_ i: Int, _ b: Int) -> Float { var f: Float = 1, r: Float = 0, i = i; while i > 0 { f /= Float(b); r += f * Float(i % b); i /= b }; return r }

    /// Frames that were given up because the graphics chip was stuck or out of memory. The ride does not depend on them.
    public private(set) var skipped = 0
    /// Draws one frame into `out`. Presents `drawable` if given.
    public func draw(_ s: SceneFrame, to out: MTLTexture, present drawable: MTLDrawable? = nil, wait: Bool = false) {
        let W = out.width, H = out.height; guard let land, W >= 16, H >= 16, s.isSound else { return }; guard gate.enter(within: 0.25) else { skipped += 1; return }
        var sent = false; defer { if !sent { skipped += 1; gate.leave() } } // Whatever happens below, the place in the queue is given back exactly once.
        slot = (slot + 1) % slots; frame += 1; if targets == nil || targets!.W != W || targets!.H != H || targets!.w != max(64, Int(Double(W) * quality.scale)) & ~1 { targets = nil; targets = try? Targets(device, W, H, quality.scale); lastCam = nil }; guard let T = targets, let cmd = queue.makeCommandBuffer() else { return }; let reset = lastCam == nil || simd_distance(lastCam!, s.camera.position) > max(3, 70 * s.dt) || simd_dot(lastLook, simd_normalize(s.camera.target - s.camera.position)) < 0.90
        var f = land.f; let cam = s.camera.position, near: Float = 0.12, dl = s.daylight
        // Camera, always at the origin.
        let fwd = simd_normalize(SIMD3<Float>(s.camera.target - cam)); var right = simd_normalize(simd_cross(fwd, [0, 1, 0])), up = simd_cross(right, fwd); if s.camera.roll != 0 { let q = simd_quatf(angle: Float(s.camera.roll), axis: fwd); right = q.act(right); up = q.act(up) }
        let view = simd_float4x4(rows: [SIMD4(right, 0), SIMD4(up, 0), SIMD4(-fwd, 0), [0, 0, 0, 1]]), k = 1 / tan(Float(s.camera.fov) * .pi / 360), asp = Float(W) / Float(H), proj = simd_float4x4(columns: ([k / asp, 0, 0, 0], [0, k, 0, 0], [0, 0, 0, -1], [0, 0, near, 0])), flat = proj * view
        let ji = frame % 32 + 1, jx = Self.halton(ji, 2) - 0.5, jy = Self.halton(ji, 3) - 0.5; var jm = matrix_identity_float4x4; jm.columns.3 = [2 * jx / Float(T.w), -2 * jy / Float(T.h), 0, 0]; let jit = simd_float4x4(columns: (jm.columns.0, jm.columns.1, jm.columns.2, SIMD4(jm.columns.3.x, jm.columns.3.y, 0, 1)))
        f.viewProjFlat = flat; f.viewProj = jit * flat; f.invViewProj = flat.inverse; f.prevViewProj = reset ? flat : lastFlat; f.cam = SIMD4(SIMD3<Float>(cam), Float(s.time.truncatingRemainder(dividingBy: 4000))); f.prevCam = SIMD4(SIMD3<Float>(reset ? cam : lastCam!), Float(s.dt)); f.size = [Float(T.w), Float(T.h), 1 / Float(T.w), 1 / Float(T.h)]
        var sun = dl.sun; let E: Float = 14, km = max(cam.y, 10) / 1000; var light = Daylight.through(height: km, mu: Double(sun.y), haze: dl.haze) * E, night = false; let sun0 = Double(sun.y); if sun.y < -0.05 { night = true; sun = simd_normalize([-sun.x, max(0.35, -sun.y), -sun.z]); light = SIMD3(0.55, 0.72, 1.0) * 0.05 }
        f.sunDir = SIMD4(sun, night ? 0.045 : E); f.sunColor = SIMD4(light, Float(0.35 + 0.6 * dl.cloud)); f.fog = [Float(4.6e-5 * (0.5 + dl.haze) * (1 + dl.wet * 3)), 1 / 1500, Float(land.field.points[0].y), Float(dl.haze)]; f.wind = [0.8, 0.6, Float(dl.wind), Float(min(max((-sun0 - 0.02) / 0.14, 0), 1))]; f.place.w = land.look.aurora * f.wind.w * Float(1 - dl.cloud * 0.8); f.mood = [1, Float(0.12 + dl.cloud * 0.62), Float(dl.wet), Float(frame % 4096)]
        // Ground levels that need to follow the camera.
        var redo: [Int] = []; withUnsafeMutablePointer(to: &f.clip) { p in p.withMemoryRebound(to: SIMD4<Float>.self, capacity: 10) { c in for l in 0..<9 { let t = 0.5 * Float(1 << l), snap = t * 16, q = SIMD2(Int((Float(cam.x) / snap).rounded()), Int((Float(cam.z) / snap).rounded())); if clipCenter[l] != q { clipCenter[l] = q; redo.append(l) }; c[l] = [Float(q.x) * snap - 256 * t, Float(q.y) * snap - 256 * t, t, Float(l)] } } }
        // Shadow boxes: the rider, then ever larger areas ahead.
        let radii: [Float] = [3.2, 24, 105, 460]; f.shadowInfo = SIMD4(radii.map { $0 * 2 / 2048 }); let lr = simd_normalize(simd_cross(sun, abs(sun.y) > 0.95 ? [1, 0, 0] : [0, 1, 0])), lu = simd_cross(lr, sun); var far = SIMD3<Float>()
        withUnsafeMutablePointer(to: &f.shadow) { p in p.withMemoryRebound(to: simd_float4x4.self, capacity: 4) { m in for c in 0..<4 { let r = radii[c]; var o = c == 0 ? SIMD3<Float>(s.focus + [0, 0.9, 0] - cam) : SIMD3(fwd.x, fwd.y * 0.3, fwd.z) * r * 0.72; let t = r * 2 / 2048; func snap(_ a: SIMD3<Float>) -> Float { let v = simd_dot(SIMD3<Double>(a), cam) + Double(simd_dot(a, o)); return Float((v / Double(t)).rounded() * Double(t) - simd_dot(SIMD3<Double>(a), cam)) }; let x = snap(lr), y = snap(lu), z = simd_dot(sun, o), deep = r + (c == 0 ? 8 : 160); o = lr * x + lu * y + sun * z; if c == 3 { far = o }; m[c] = simd_float4x4(rows: [SIMD4(lr / r, -x / r), SIMD4(lu / r, -y / r), SIMD4(-sun / (2 * deep), 0.5 + z / (2 * deep)), [0, 0, 0, 1]]) } } }
        // The two far maps take turns: nothing out there moves faster than that. The one that waits keeps its box, carried along with the camera.
        let fresh = [true, true, reset || frame % 2 == 0, reset || frame % 2 == 1]
        withUnsafeMutablePointer(to: &f.shadow) { p in p.withMemoryRebound(to: simd_float4x4.self, capacity: 4) { m in for c in 2..<4 { if fresh[c] || heldShadow[c - 2] == nil { heldShadow[c - 2] = (m[c], cam) } else { let (o, at) = heldShadow[c - 2]!; m[c] = o * translation(SIMD3<Float>(cam - at)) } } } }
        let fb = frameBuf[slot]; fb.contents().copyMemory(from: &f, byteCount: MemoryLayout<FrameU>.stride)
        var cu = CullU(); let rows = flat.transpose; func pl(_ v: SIMD4<Float>) -> SIMD4<Float> { v / simd_length(SIMD3(v.x, v.y, v.z)) }; cu.planes = (pl(rows.columns.3 + rows.columns.0), pl(rows.columns.3 - rows.columns.0), pl(rows.columns.3 + rows.columns.1), pl(rows.columns.3 - rows.columns.1), SIMD4(fwd, 0)); cu.lod = [Float(quality.detail) * tan(Float(s.camera.fov) * .pi / 360) / tan(0.48), 0, 0, Float(quality.treeDistance)]; cu.shadowC = SIMD4(far, radii[3]); cu.lists = lists; cu.species = species; cu.n = [fresh[2] ? 1 : 0, fresh[3] ? 1 : 0, 0, 0]; let cb = cu.bytes; fb.contents().advanced(by: 4096).copyMemory(from: cb, byteCount: cb.count)
        // Compute: sky, clouds, ground, visibility.
        guard let e = cmd.makeComputeCommandEncoder() else { return }; e.setBuffer(fb, offset: 0, index: 0); let sunMoved = simd_distance(lastSun, sun) > 0.004 || !skyReady; e.setTexture(trans, index: 0); if sunMoved { e.run(pipes.kernel("transmittanceLUT"), 256, 64) }; e.setTexture(trans, index: 1); if sunMoved { e.setTexture(multi, index: 0); e.run(pipes.kernel("multiLUT"), 32, 32) }; e.setTexture(sky, index: 0); e.setTexture(multi, index: 2); e.run(pipes.kernel("skyDome"), 384, 256)
        if sunMoved { var n = SIMD2<UInt32>(UInt32(Landscape.baseN), 0); e.setBuffer(land.base, offset: 0, index: 1); e.setBytes(&n, length: 8, index: 2); e.setTexture(sunVis, index: 0); e.run(pipes.kernel("sunMap"), 1024, 1024); lastSun = sun }
        let first = !skyReady; skyReady = true; if first { e.setTexture(sky, index: 0); e.setTexture(clouds[cloudFront], index: 1); e.setBuffer(sh, offset: 0, index: 1); e.run(pipes.kernel("projectSH"), 1) }
        e.setBuffer(sh, offset: 0, index: 1); e.setTexture(noise3, index: 1); e.setTexture(sky, index: 2); let back = 1 - cloudFront, tiles = 64; e.setTexture(clouds[back], index: 0); for _ in 0..<(first ? tiles : quality.cloudTiles) { var t = SIMD4<UInt32>(UInt32(cloudTile % 8) * 192, UInt32(cloudTile / 8) * 96, 0, 0); if t.y < 400 { e.setBytes(&t, length: 16, index: 2); e.run(pipes.kernel("cloudDome"), 192, 96) }; cloudTile += 1; if cloudTile == tiles { break } }
        land.bind(e); for l in redo { let t = 0.5 * Float(1 << l), c = clipCenter[l]!, o = SIMD2(Float(c.x), Float(c.y)) * t * 16 - 256 * t; var lv = SIMD4<Float>(o.x, o.y, t, Float(l)); e.setBytes(&lv, length: 16, index: 5); e.setTexture(land.residual, index: 0); e.setTexture(heights, index: 1); e.run(pipes.kernel("clipHeights"), 512, 512); e.setTexture(heights, index: 0); e.setTexture(normals, index: 1); e.run(pipes.kernel("clipNormals"), 512, 512) }
        e.endEncoding(); if cloudTile >= tiles { guard let b = cmd.makeBlitCommandEncoder() else { return }; b.generateMipmaps(for: clouds[back]); b.endEncoding(); cloudFront = back; cloudTile = 0 }
        guard let bl = cmd.makeBlitCommandEncoder() else { return }; bl.copy(from: resetArgs, sourceOffset: 0, to: args, destinationOffset: 0, size: args.length); bl.endEncoding()
        guard let g = cmd.makeComputeCommandEncoder() else { return }; g.setBuffer(fb, offset: 0, index: 0); g.setBuffer(sh, offset: 0, index: 1); g.setTexture(sky, index: 0); g.setTexture(clouds[cloudFront], index: 1); g.run(pipes.kernel("projectSH"), 1)
        g.setBuffer(land.trees, offset: 0, index: 0); g.setBuffer(visTrees, offset: 0, index: 1); g.setBuffer(args, offset: 0, index: 2); g.setBuffer(fb, offset: 4096, index: 3); g.setBuffer(fb, offset: 0, index: 4); if land.treeCount > 0 { g.run(pipes.kernel("cullTrees"), land.treeCount) }
        var gr = SIMD4<Float>(0.36, Float(quality.grass), 0, 0); g.setBuffer(visGrass, offset: 0, index: 1); g.setBytes(&gr, length: 16, index: 5); g.setTexture(heights, index: 0); g.setTexture(normals, index: 1); g.run(pipes.kernel("growGrass"), quality.grass, quality.grass); g.setBuffer(args, offset: 0, index: 0); g.setBuffer(fb, offset: 4096, index: 1); g.run(pipes.kernel("clampArgs"), 39); g.endEncoding()
        // Riders.
        let riders = Array(s.riders.filter { simd_length($0.position).isFinite }.prefix(24)), rb = riderBuf[slot]; var lodOf: [Int] = []; for (i, p) in riders.enumerated() {
            let base = rb.contents().advanced(by: i * 8192), now = wardrobe.rig(p).bones(p).map { [m = RiderRig.model(p, from: cam)] in m * $0 }; base.copyMemory(from: now, byteCount: 2048)
            let old = reset ? now : prevBones[p.id].map { o in let d = translation(SIMD3<Float>(-(lastCam ?? cam))); return o.map { d * $0 } } ?? now; base.advanced(by: 2048).copyMemory(from: old, byteCount: 2048); let abs = translation(SIMD3<Float>(cam)); prevBones[p.id] = now.map { abs * $0 }
            let kit = Wardrobe.uniforms(p); base.advanced(by: 4096).copyMemory(from: kit, byteCount: kit.count * 16); let z = Float(simd_distance(p.position, cam)) * cu.lod.x; lodOf.append(z < 11 ? 0 : z < 42 ? 1 : 2)
        }
        let parts = riders.map { wardrobe.parts($0) }
        // Props that can be seen or can throw a shadow into view.
        let pb = propBuf[slot].contents().assumingMemoryBound(to: SIMD4<Float>.self); var pc = 0, batches: [(Mesh, Int, Int, Int)] = []; let cf = SIMD3<Float>(cam); for kind in Prop.Kind.allCases { let mesh = propMeshes[kind]!, big = kind.isBig, reach: Float = (kind.reach > 20 ? 6000 : big ? 2600 : kind == .guardrail ? 900 : 420) / max(cu.lod.x, 0.4); for lod in 0..<2 { let start = pc; for p in land.props where p.kind == kind && pc < 8990 { if let pl = p.place, !s.showAll, !pl.when.matches(hour: dl.hour, wet: dl.wet) { continue }; let d = p.position - cf, z = simd_length(d), r: Float = kind.reach * max(1, p.scale); guard z < reach, (z * cu.lod.x > (big ? 70 : 24) ? 1 : 0) == lod, z < 40 || simd_dot(d, fwd) > -r else { continue }; let m = rotation(p.yaw, [0, 1, 0]) * rotation(p.pitch + p.spin * Float(s.time.truncatingRemainder(dividingBy: 6000)), [0, 0, 1]), q = p.scale, lift: Float = p.bob == 0 ? 0 : p.bob * sin(Float(s.time.truncatingRemainder(dividingBy: 6000)) * (p.bob > 1 ? 0.11 : 0.9)); for i in 0..<3 { pb[pc * 3 + i] = SIMD4(m.columns.0[i] * q, m.columns.1[i] * q, m.columns.2[i] * q, p.position[i] + (i == 1 ? lift : 0)) }; pc += 1 }; if pc > start { batches.append((mesh, lod, start, pc - start)) } } }
        for c in 0..<4 where fresh[c] { let r = MTLRenderPassDescriptor(); r.depthAttachment.texture = shadowMap; r.depthAttachment.slice = c; r.depthAttachment.clearDepth = 1; r.depthAttachment.loadAction = .clear; r.depthAttachment.storeAction = .store; guard let e = cmd.makeRenderCommandEncoder(descriptor: r) else { return }; e.setDepthStencilState(depthShadow); e.setDepthClipMode(.clamp); e.setDepthBias(1.0, slopeScale: 1.8, clamp: 0.01); e.setVertexBuffer(fb, offset: 0, index: 0); var ci = UInt32(c); e.setVertexBytes(&ci, length: 4, index: 4)
            if c < 3 { e.setRenderPipelineState(pso["riderShadow"]!); for i in riders.indices where riders[i].alpha > 0.4 { e.setVertexBuffer(rb, offset: i * 8192, index: 3); for x in parts[i] { x.bind(e, fragment: false); x.mesh.draw(e, lod: max(c, lodOf[i])) } } }
            if !batches.isEmpty { e.setRenderPipelineState(pso["propShadow"]!); e.setVertexBuffer(propBuf[slot], offset: 0, index: 3); for b in batches { b.0.draw(e, lod: max(b.1, c > 1 ? 1 : 0), instances: b.3, base: b.2) } }
            if c < 3 { e.setFragmentTexture(leaf, index: 0); e.setRenderPipelineState(pso["treeShadow"]!); e.setVertexBuffer(visTrees, offset: 0, index: 3); for q in 0..<5 { e.setVertexBuffer(treeMeshes[q].vertices, offset: 0, index: 1); e.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: treeMeshes[q].indices, indexBufferOffset: 0, indirectBuffer: args, indirectBufferOffset: ((c < 2 ? 15 : 34) + q) * 20) } }
            if c == 3 { e.setRenderPipelineState(pso["impostorShadow"]!); e.setVertexBuffer(fb, offset: 4096, index: 1); e.setFragmentTexture(capColor, index: 0); e.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: quad, indexBufferOffset: 0, indirectBuffer: args, indirectBufferOffset: 21 * 20) }; e.endEncoding() }
        let used = [sky, clouds[cloudFront], sunVis, shadowMap, ground, detail, heights, normals, noise3]; let sb = sceneBuf[slot].contents().assumingMemoryBound(to: MTLResourceID.self); for (i, t) in used.enumerated() { sb[i] = t.gpuResourceID }
        let r = MTLRenderPassDescriptor(); r.colorAttachments[0].texture = T.color; r.colorAttachments[0].loadAction = .dontCare; r.colorAttachments[0].storeAction = .store; r.colorAttachments[1].texture = T.motion; r.colorAttachments[1].loadAction = .dontCare; r.colorAttachments[1].storeAction = .store; r.depthAttachment.texture = T.depth; r.depthAttachment.clearDepth = 0; r.depthAttachment.loadAction = .clear; r.depthAttachment.storeAction = .store
        guard let q = cmd.makeRenderCommandEncoder(descriptor: r) else { return }; q.useResources(used, usage: .read, stages: .fragment); q.setDepthStencilState(depthWrite); q.setVertexBuffer(fb, offset: 0, index: 0); q.setFragmentBuffer(fb, offset: 0, index: 0); q.setFragmentBuffer(sceneBuf[slot], offset: 0, index: 1); q.setFragmentBuffer(sh, offset: 0, index: 2)
        q.setRenderPipelineState(pso["riderFragment"]!); for i in riders.indices { q.setVertexBuffer(rb, offset: i * 8192, index: 3); q.setFragmentBuffer(rb, offset: i * 8192, index: 3); wardrobe.bindTextures(q, riders[i]); for x in parts[i] { x.bind(q, fragment: true); x.mesh.draw(q, lod: lodOf[i]) } }
        if !batches.isEmpty { q.setRenderPipelineState(pso["propFragment"]!); q.setVertexBuffer(propBuf[slot], offset: 0, index: 3); q.setFragmentBuffer(propMats, offset: 0, index: 3); for b in batches { b.0.draw(q, lod: b.1, instances: b.3, base: b.2) } }
        q.setRenderPipelineState(pso["roadFragment"]!); var R = SIMD4<Float>(land.look.sea == nil && land.look.relief > 800 ? 1 : 1, 0, 0, 0); q.setFragmentBytes(&R, length: 16, index: 3); q.setVertexBuffer(land.roadMesh, offset: 0, index: 1); q.drawIndexedPrimitives(type: .triangle, indexCount: land.roadIndexCount, indexType: .uint32, indexBuffer: land.roadIndices, indexBufferOffset: 0)
        q.setRenderPipelineState(pso["treeFragment"]!); q.setFragmentTexture(leaf, index: 0); q.setFragmentTexture(leafN, index: 1); q.setVertexBuffer(visTrees, offset: 0, index: 3); for t in 0..<5 { q.setVertexBuffer(treeMeshes[t].vertices, offset: 0, index: 1); for l in 0..<3 { q.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: treeMeshes[t].indices, indexBufferOffset: 0, indirectBuffer: args, indirectBufferOffset: (t * 3 + l) * 20) } }
        q.setRenderPipelineState(pso["terrainFragment"]!); q.setVertexTexture(heights, index: 0); let pf = [cu.planes.0, cu.planes.1, cu.planes.2, cu.planes.3, cu.planes.4]; withUnsafePointer(to: &f.clip) { p in p.withMemoryRebound(to: SIMD4<Float>.self, capacity: 10) { c in for l in 0..<9 { let t = c[l].z * 128; for z in 0..<4 { for x in 0..<4 { if l > 0, (1...2).contains(x), (1...2).contains(z), l > 20 { continue }; let lo = SIMD2(c[l].x + Float(x) * t - cf.x, c[l].y + Float(z) * t - cf.z), mid = SIMD3(lo.x + t / 2, 0, lo.y + t / 2); if pf.contains(where: { let h = $0.x * mid.x + $0.z * mid.z + $0.w + (abs($0.x) + abs($0.z)) * t / 2 + abs($0.y) * 1900; return h < 0 }) { continue }; var pt = SIMD4<UInt32>(UInt32(l), UInt32(x), UInt32(z), 0); q.setVertexBytes(&pt, length: 16, index: 1); q.drawIndexedPrimitives(type: .triangle, indexCount: 64 * 64 * 6, indexType: .uint16, indexBuffer: patch, indexBufferOffset: 0) } } } } }
        q.setRenderPipelineState(pso["grassFragment"]!); q.setVertexBuffer(visGrass, offset: 0, index: 3); for t in 0..<3 { q.setVertexBuffer(grassMeshes[t].vertices, offset: 0, index: 1); for l in 0..<2 { q.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: grassMeshes[t].indices, indexBufferOffset: 0, indirectBuffer: args, indirectBufferOffset: (22 + t * 2 + l) * 20) } }
        q.setRenderPipelineState(pso["impostorFragment"]!); q.setVertexBuffer(fb, offset: 4096, index: 1); q.setVertexBuffer(visTrees, offset: 0, index: 3); q.setFragmentTexture(capColor, index: 0); q.setFragmentTexture(capNormal, index: 1); q.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: quad, indexBufferOffset: 0, indirectBuffer: args, indirectBufferOffset: 400)
        if land.look.sea != nil || land.look.lake != nil { q.setRenderPipelineState(pso["seaFragment"]!); q.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4) }
        q.setDepthStencilState(depthEqual); q.setRenderPipelineState(pso["skyFragment"]!); q.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); q.endEncoding()
        // After the scene: occlusion, upscaling, bloom, exposure, tone.
        guard let a = cmd.makeComputeCommandEncoder() else { return }; a.setBuffer(fb, offset: 0, index: 0); a.setTexture(T.depth, index: 0); a.setTexture(T.ao, index: 1); a.run(pipes.kernel("ssao"), T.ao.width, T.ao.height); a.setTexture(T.color, index: 0); a.setTexture(T.lit, index: 2); a.run(pipes.kernel("applyAO"), T.w, T.h); a.endEncoding(); var full = T.lit
        #if canImport(MetalFX)
        if let x = T.scaler { x.colorTexture = T.lit; x.depthTexture = T.depth; x.motionTexture = T.motion; x.outputTexture = T.full; x.jitterOffsetX = Self.jitterSign.x * jx; x.jitterOffsetY = Self.jitterSign.y * jy; x.reset = reset; x.encode(commandBuffer: cmd); full = T.full }
        #endif
        guard let b = cmd.makeComputeCommandEncoder() else { return }; var src = full; for (i, t) in T.bloom.enumerated() { var one: Float = i == 0 ? 1 : 0; b.setBytes(&one, length: 4, index: 0); b.setTexture(src, index: 0); b.setTexture(t, index: 1); b.run(pipes.kernel("bloomDown"), t.width, t.height); src = t }
        for i in stride(from: T.bloom.count - 2, through: 0, by: -1) { b.setTexture(src, index: 0); b.setTexture(T.bloom[i], index: 1); b.setTexture(T.up[i], index: 2); b.run(pipes.kernel("bloomUp"), T.up[i].width, T.up[i].height); src = T.up[i] }
        var mu = SIMD4<Float>(reset ? 1 : Float(1 - exp(-s.dt * 1.4)), (night ? 0.55 : 1) * (land.field.route.biome == .winter ? 1.55 : 1), 0, 0); b.setBuffer(exposure, offset: 0, index: 0); b.setBytes(&mu, length: 16, index: 1); b.setTexture(T.bloom[4], index: 0); b.run(pipes.kernel("meter"), 1); b.endEncoding()
        let o = MTLRenderPassDescriptor(); o.colorAttachments[0].texture = out; o.colorAttachments[0].loadAction = .dontCare; o.colorAttachments[0].storeAction = .store; guard let z = cmd.makeRenderCommandEncoder(descriptor: o) else { return }; let gl = Float(s.glow); var pu = [SIMD4<Float>(0.95 + 0.10 * gl, 0.05, 0.38, 0.010), SIMD4(Float(s.camera.focus), Float(s.camera.blur), 0.55, Float(s.camera.tilt)), SIMD4(1.12 + 0.12 * gl, 0.22 + 0.3 * gl, 1.20, Float(s.motionBlur)), SIMD4(Float(W), Float(H), Float(s.fade), near)]
        z.setRenderPipelineState(pso["final"]!); z.setFragmentBuffer(fb, offset: 0, index: 0); z.setFragmentBytes(&pu, length: 64, index: 1); z.setFragmentBuffer(exposure, offset: 0, index: 2); for (i, t) in [full, src, T.motion, T.depth].enumerated() { z.setFragmentTexture(t, index: i) }; z.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); z.endEncoding()
        lastCam = cam; lastLook = simd_normalize(s.camera.target - s.camera.position); lastFlat = flat; if let drawable { cmd.present(drawable) }; cmd.addCompletedHandler { [weak self, gate] c in gate.leave(); self?.gpuMilliseconds = (c.gpuEndTime - c.gpuStartTime) * 1000; if let e = c.error { print("GPU error:", e) } }; sent = true; cmd.commit(); if wait { cmd.waitUntilCompleted() }
    }
    private let patch: MTLBuffer
}
