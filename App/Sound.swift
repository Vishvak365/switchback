import AVFoundation
import RenderKit
import RideCore
import SoundKit
import simd

/// Plays the ride. What there is to hear is worked out in SoundKit; this only joins it to the loudspeaker.
final class RideSound: @unchecked Sendable {
    private let engine = AVAudioEngine(); private var mix: RideMixer; private var node: AVAudioSourceNode; private var watch: NSObjectProtocol?, over = false, format: AVAudioFormat, bank = SoundBank.empty
    /// The numbers of this moment. Whoever rides fills them in and calls `send`.
    var scene = SoundScene()
    private var levels: RideMixer.Levels
    /// Nil when there is nothing to play through. Building an engine on an output without channels stops the whole app.
    private static func speaker(_ e: AVAudioEngine) -> AVAudioFormat? { let f = e.outputNode.outputFormat(forBus: 0); return f.channelCount > 0 && f.sampleRate > 0 ? AVAudioFormat(standardFormatWithSampleRate: f.sampleRate, channels: 2) : nil }
    private static func source(_ m: RideMixer, _ f: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: f) { _, _, count, list in let b = UnsafeMutableAudioBufferListPointer(list); guard b.count >= 2, let l = b[0].mData, let r = b[1].mData else { return noErr }; m.render(l.assumingMemoryBound(to: Float.self), r.assumingMemoryBound(to: Float.self), count: Int(count)); return noErr } }
    init?(volume: Double, bike: Double, world: Double) {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers); try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        guard let f = Self.speaker(engine) else { return nil }; format = f; levels = .init(bike: Float(bike * 1.4), world: Float(world * 1.4)); mix = RideMixer(rate: f.sampleRate); mix.set(levels); node = Self.source(mix, f)
        engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: f); engine.mainMixerNode.outputVolume = Float(volume); try? engine.start()
        // The recordings take a moment to read. Until then you hear your bike.
        Task.detached(priority: .utility) { [weak self] in let b = SoundBank.load(AssetFolder.url.appendingPathComponent("sounds")); await MainActor.run { guard let self, !self.over, !b.isEmpty else { return }; self.bank = b; self.rebuild() } }
        // Headphones in or out: the engine stops itself. Join it to whatever is there now and carry on.
        watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in guard let self, !self.over, !self.engine.isRunning else { return }; self.rebuild() }
    }
    private func rebuild() {
        guard let f = Self.speaker(engine) else { return }; let old = node; format = f; mix = RideMixer(rate: f.sampleRate, bank: bank, seed: UInt32.random(in: 1...9999)); mix.set(levels); mix.set(scene); node = Self.source(mix, f)
        engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: f); engine.detach(old); if !engine.isRunning { try? engine.start() } }
    func send() { mix.set(scene) }
    /// Two rings of a bicycle bell.
    func chime() { scene.rings += 1; send() }
    func shifted() { scene.shifts += 1 }
    /// Writes what is heard to a file, for checking. Nil ends it.
    func tape(_ u: URL?) { node.removeTap(onBus: 0); guard let u, let f = try? AVAudioFile(forWriting: u, settings: format.settings) else { return }; node.installTap(onBus: 0, bufferSize: 4096, format: format) { b, _ in try? f.write(from: b) } }
    func stop() { over = true; engine.stop() }
    deinit { if let watch { NotificationCenter.default.removeObserver(watch) }; engine.stop(); engine.detach(node) }
}
