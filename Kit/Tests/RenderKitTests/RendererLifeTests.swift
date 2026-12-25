import Testing
import Metal
import RideCore
@testable import RenderKit

/// Leaving a screen throws its renderer away while the graphics chip may still be drawing for it. That must never take the app down.
@Suite(.serialized) struct RendererLifeTests {
    static let device = MTLCreateSystemDefaultDevice()
    func target(_ d: MTLDevice, _ w: Int = 960, _ h: Int = 600) -> MTLTexture { let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false); t.usage = [.renderTarget, .shaderRead]; t.storageMode = .private; return d.makeTexture(descriptor: t)! }
    func scene(_ r: Renderer, _ route: Route, _ s: Double) -> SceneFrame { let p = r.local(route.position(along: s)); return SceneFrame(camera: .init(position: p + [0, 2, 0], target: p + [8, 1, 0], fov: 50), riders: [], daylight: Daylight(hour: 9.5), time: s, dt: 1 / 60, focus: p) }

    @Test func droppingTheRendererMidFrameIsSafe() throws {
        guard let d = Self.device else { return }; let route = RouteLibrary.all[0], out = target(d)
        for i in 0..<6 { var r: Renderer? = try Renderer(device: d, quality: .light); try r!.load(route); for k in 0..<(1 + i % 3) { r!.draw(scene(r!, route, Double(k)), to: out) }; r = nil }
    }

    @Test func aStuckChipCostsAFrameNotTheApp() {
        let g = FrameGate(2); #expect(g.enter(within: 0) && g.enter(within: 0) && !g.enter(within: 0.01)); g.leave(); #expect(g.enter(within: 0)) // It goes away here with every place taken.
    }
    /// Window sizes and cameras nobody planned for, with the road changing in between.
    @Test func oddFramesAreSkippedOrDrawn() throws {
        guard let d = Self.device else { return }; let a = RouteLibrary.all[0], b = RouteLibrary.all[1], r = try Renderer(device: d, quality: .least); r.draw(scene(r, a, 0), to: target(d)); try r.load(a)
        for (w, h) in [(1, 1), (9, 700), (16, 16), (17, 401), (2500, 20), (640, 400)] { let t = target(d, w, h); for s in [0.0, 50] { r.draw(scene(r, a, s), to: t) } }
        let t = target(d, 640, 400), good = scene(r, a, 10); var f = good; f.camera.position = [.nan, 0, 0]; r.draw(f, to: t); f = good; f.camera.target = f.camera.position; r.draw(f, to: t); f = good; f.camera.fov = .infinity; r.draw(f, to: t); f = good; f.camera.position += [0, 1e12, 0]; f.camera.target += [0, 1e12, 0]; r.draw(f, to: t)
        try r.load(b); r.draw(scene(r, b, 10), to: t, wait: true); try r.load(a); r.draw(good, to: t, wait: true); #expect(r.skipped == 0)
    }
    /// The longest road that can be imported, and one with every point in the same place.
    @Test func roadsAtTheLimitsLoad() throws {
        guard let d = Self.device else { return }; let far = (0..<9000).map { i in (GeoPoint(lat: 46 + sin(Double(i) / 700) * 0.2, lon: 7 + Double(i) * 0.00014), Optional(500 + 400 * sin(Double(i) / 300))) }, r = try Renderer(device: d, quality: .least)
        for route in [try RouteImport.route(points: far, name: "far", biome: .alpine), Route(id: "dot", name: "dot", biome: .volcanic, seed: 2, isLoop: true, path: [.zero, .zero])] { try r.load(route); r.draw(scene(r, route, 20), to: target(d, 640, 400), wait: true); #expect(r.groundHeight(x: 0, z: 0).isFinite) }
    }
}
