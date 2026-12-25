import MetalKit
import SwiftUI

/// The window onto the world. Calls back once per display frame.
@MainActor final class StageDelegate: NSObject, MTKViewDelegate {
    let ride: RideModel; init(_ r: RideModel) { ride = r }
    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
    func draw(in v: MTKView) { guard v.drawableSize.width > 8, let d = v.currentDrawable else { return }; ride.frame(d.texture, d, now: CACurrentMediaTime()); if ride.calm || Rehearsal.rate < 1, v.preferredFramesPerSecond != 30 { v.preferredFramesPerSecond = 30 } }
    static func make(_ c: StageDelegate) -> MTKView {
        let v = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice()); v.colorPixelFormat = .bgra8Unorm; v.framebufferOnly = false; v.preferredFramesPerSecond = 60; v.delegate = c; v.clearColor = MTLClearColor(red: 0.055, green: 0.075, blue: 0.082, alpha: 1); if let d = v.device { c.ride.prepare(d) } else { c.ride.withoutPicture("This device has no graphics chip that Switchback can use.") }; return v
    }
}
#if os(macOS)
struct Stage: NSViewRepresentable { let ride: RideModel
    func makeCoordinator() -> StageDelegate { .init(ride) }
    func makeNSView(context c: Context) -> MTKView { StageDelegate.make(c.coordinator) }
    func updateNSView(_ v: MTKView, context: Context) {}
}
#else
struct Stage: UIViewRepresentable { let ride: RideModel
    func makeCoordinator() -> StageDelegate { .init(ride) }
    func makeUIView(context c: Context) -> MTKView { StageDelegate.make(c.coordinator) }
    func updateUIView(_ v: MTKView, context: Context) {}
}
#endif
