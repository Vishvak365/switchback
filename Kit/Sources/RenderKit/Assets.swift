import Foundation
import Metal
import simd

public enum RenderError: LocalizedError {
    case missing(String), broken(String)
    public var errorDescription: String? { switch self { case .missing(let n): "A graphics file is missing: \(n)."; case .broken(let n): "The graphics could not start: \(n)." } }
}

/// What the graphics chip gave, or an error that a screen can show.
func need<T>(_ x: T?, _ what: String) throws -> T { guard let x else { throw RenderError.broken(what) }; return x }

/// Where models and textures live: the app bundle, or the repository during development.
public enum AssetFolder {
    public static var url: URL = {
        if let e = ProcessInfo.processInfo.environment["SWITCHBACK_ASSETS"] { return URL(fileURLWithPath: e) }
        if let u = Bundle.main.url(forResource: "Assets", withExtension: nil) { return u }
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Assets").standardized
    }()
}

/// A mesh written by tools/blender/export.py.
final class Mesh {
    struct Header: Decodable { struct LOD: Decodable { var vertexStart, vertexCount, indexStart, indexCount: Int }; struct Material: Decodable { var name: String; var color: [Float]?; var roughness, metallic: Float? }; struct Bone: Decodable { var name: String; var parent: Int; var head, tail: [Float] }; var lods: [LOD]; var materials: [Material]; var bones: [Bone]?; var crankAngle, crank, wheel: Float? }
    let header: Header, vertices: MTLBuffer, indices: MTLBuffer
    init(_ name: String, _ d: MTLDevice) throws {
        let u = AssetFolder.url.appendingPathComponent("models/\(name).sbm"); guard let data = try? Data(contentsOf: u, options: .mappedIfSafe) else { throw RenderError.missing(u.lastPathComponent) }
        guard data.count > 12 else { throw RenderError.broken(name) }; let (h, v): (Int, Int) = data.withUnsafeBytes { (Int($0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)), Int($0.loadUnaligned(fromByteOffset: 8, as: UInt32.self))) }
        guard h > 0, v > 0, 12 + h + v < data.count else { throw RenderError.broken(name) }
        header = try JSONDecoder().decode(Header.self, from: data[12..<12 + h])
        (vertices, indices) = try data.withUnsafeBytes { p in let o = try need(p.baseAddress, name); return (try need(d.makeBuffer(bytes: o + 12 + h, length: v), name), try need(d.makeBuffer(bytes: o + 12 + h + v, length: data.count - 12 - h - v), name)) }
        guard !header.lods.isEmpty, header.lods.allSatisfy({ $0.vertexStart >= 0 && $0.vertexCount > 0 && ($0.vertexStart + $0.vertexCount) * 48 <= v && $0.indexStart >= 0 && ($0.indexStart + $0.indexCount) * 4 <= indices.length }) else { throw RenderError.broken(name) }
        vertices.label = name
    }
    func draw(_ e: MTLRenderCommandEncoder, lod: Int, instances: Int = 1, base: Int = 0) {
        let l = header.lods[min(lod, header.lods.count - 1)]; e.setVertexBuffer(vertices, offset: 0, index: 1)
        e.drawIndexedPrimitives(type: .triangle, indexCount: l.indexCount, indexType: .uint32, indexBuffer: indices, indexBufferOffset: l.indexStart * 4, instanceCount: instances, baseVertex: l.vertexStart, baseInstance: base)
    }
}

enum TextureFile {
    /// Loads an .sbt file. `array` forces a 2D array even for one layer.
    static func load(_ name: String, _ d: MTLDevice, array: Bool = false) throws -> MTLTexture {
        let u = AssetFolder.url.appendingPathComponent("textures/\(name).sbt"); guard let data = try? Data(contentsOf: u, options: .mappedIfSafe) else { throw RenderError.missing(u.lastPathComponent) }
        guard data.count > 28 else { throw RenderError.broken(name) }
        return try data.withUnsafeBytes { p in
            let f = (0..<6).map { Int(p.loadUnaligned(fromByteOffset: 4 + $0 * 4, as: UInt32.self)) }, (w, h, layers, mips, block, srgb) = (f[0], f[1], f[2], f[3], f[4], f[5] == 1), t = MTLTextureDescriptor()
            guard (1...16384).contains(w), (1...16384).contains(h), (1...2048).contains(layers), (1...15).contains(mips), [5, 6, 8].contains(block) else { throw RenderError.broken(name) }
            t.pixelFormat = block == 8 ? (srgb ? .astc_8x8_srgb : .astc_8x8_ldr) : block == 5 ? (srgb ? .astc_5x5_srgb : .astc_5x5_ldr) : (srgb ? .astc_6x6_srgb : .astc_6x6_ldr); t.width = w; t.height = h; t.mipmapLevelCount = mips; t.textureType = layers > 1 || array ? .type2DArray : .type2D; t.arrayLength = layers; t.storageMode = .shared; t.usage = .shaderRead
            guard let x = d.makeTexture(descriptor: t) else { throw RenderError.broken(name) }; x.label = name; var o = 28
            for l in 0..<layers { for m in 0..<mips { let a = max(1, w >> m), b = max(1, h >> m), across = (a + block - 1) / block, n = across * ((b + block - 1) / block) * 16; guard o + n <= data.count else { throw RenderError.broken(name) }; x.replace(region: MTLRegionMake2D(0, 0, a, b), mipmapLevel: m, slice: l, withBytes: p.baseAddress! + o, bytesPerRow: across * 16, bytesPerImage: n); o += n } }
            return x
        }
    }
}

/// Compiles the shader sources once and keeps every pipeline.
final class Pipelines {
    let device: MTLDevice, library: MTLLibrary; private var compute: [String: MTLComputePipelineState] = [:]
    init(_ d: MTLDevice) throws {
        device = d; if let u = Bundle.main.url(forResource: "Switchback", withExtension: "metallib"), let l = try? d.makeLibrary(URL: u) { library = l; for n in Self.kernels { compute[n] = try build(n) }; return }
        let folder = Bundle.module.url(forResource: "Shaders", withExtension: nil) ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Shaders")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "metal" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let o = MTLCompileOptions(); o.languageVersion = .version3_1; library = try d.makeLibrary(source: files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n"), options: o); for n in Self.kernels { compute[n] = try build(n) }
    }
    /// Built while loading, when a failure can still be shown, and never in the middle of a frame.
    private static let kernels = ["applyAO", "parkSun", "baseMap", "bloomDown", "bloomUp", "clampArgs", "clipHeights", "clipNormals", "cloudDome", "cullTrees", "growGrass", "macroMap", "meter", "multiLUT", "noiseVolume", "projectSH", "queryHeights", "scatterTrees", "skyDome", "ssao", "sunMap", "transmittanceLUT"]
    private func build(_ n: String) throws -> MTLComputePipelineState { try device.makeComputePipelineState(function: need(library.makeFunction(name: n), n)) }
    func kernel(_ n: String) -> MTLComputePipelineState { guard let p = compute[n] else { preconditionFailure("\(n) is missing from the list above") }; return p }
    func render(_ v: String, _ f: String?, color: [MTLPixelFormat], depth: MTLPixelFormat = .depth32Float) throws -> MTLRenderPipelineState { let d = MTLRenderPipelineDescriptor(); d.label = v; d.vertexFunction = library.makeFunction(name: v); d.fragmentFunction = f.flatMap { library.makeFunction(name: $0) }; for (i, c) in color.enumerated() { d.colorAttachments[i].pixelFormat = c }; d.depthAttachmentPixelFormat = depth; return try device.makeRenderPipelineState(descriptor: d) }
}
extension MTLComputeCommandEncoder {
    func run(_ p: MTLComputePipelineState, _ w: Int, _ h: Int = 1, _ d: Int = 1) { setComputePipelineState(p); dispatchThreads(MTLSize(width: w, height: h, depth: d), threadsPerThreadgroup: h == 1 && d == 1 ? MTLSize(width: min(w, p.threadExecutionWidth * 2), height: 1, depth: 1) : MTLSize(width: 8, height: d > 1 ? 4 : 8, depth: d > 1 ? 4 : 1)) }
}
