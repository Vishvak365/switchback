import AVFoundation

/// The sound of the ride and nothing else: air, tyres, chain, freewheel, rain, breath. Made from the physics as you ride, so nothing loops and nothing is music.
final class RideSound: @unchecked Sendable {
    /// Targets written by the ride, read by the audio thread. Plain floats: a torn read is inaudible.
    private struct Mix { var air: Float = 0, airTone: Float = 300, tyre: Float = 0, chain: Float = 0, teeth: Float = 0, clicks: Float = 0, clickRate: Float = 0, rain: Float = 0, leaves: Float = 0, breath: Float = 0, breathRate: Float = 0.3, birds: Float = 0, sea: Float = 0, bell: Float = 0 }
    private let engine = AVAudioEngine(); private let box = UnsafeMutablePointer<Mix>.allocate(capacity: 1); private var node: AVAudioSourceNode?; private var bells: Float = 0
    /// Nil when there is nothing to play through. Building an engine on an output without channels stops the whole app.
    private var ready: Bool { let f = engine.outputNode.outputFormat(forBus: 0); return f.channelCount > 0 && f.sampleRate > 0 }
    private var watch: NSObjectProtocol?
    init?(volume: Double) {
        box.initialize(to: Mix()); #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers); try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        guard ready, let f = AVAudioFormat(standardFormatWithSampleRate: engine.outputNode.outputFormat(forBus: 0).sampleRate, channels: 2) else { return nil }; let rate = Float(f.sampleRate), box = box
        var s = Mix(), seed: UInt32 = 22222, l = [Float](repeating: 0, count: 19), rung: Float = 0, since: Float = 9, swell: Float = 0, ph: Float = 0, tick: Float = 0, ring: Float = 0, rp: Float = 0, gust: Float = 0, gt: Float = 0, br: Float = 0, bird: Float = 0, bt: Float = 3, bf: Float = 3200, bp: Float = 0, bpan: Float = 0.5
        func noise() -> Float { seed = seed &* 1664525 &+ 1013904223; return Float(Int32(bitPattern: seed)) / 2147483648 }
        func lp(_ i: Int, _ x: Float, _ hz: Float) -> Float { l[i] += (x - l[i]) * min(1, 6.283 * hz / rate); return l[i] }
        let n = AVAudioSourceNode(format: f) { _, _, count, list in
            let b = UnsafeMutableAudioBufferListPointer(list); guard b.count > 1, let L = b[0].mData?.assumingMemoryBound(to: Float.self), let R = b[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }; let g = box.pointee, k: Float = 1 / (rate * 0.12)
            for i in 0..<Int(count) {
                s.air += (g.air - s.air) * k; s.airTone += (g.airTone - s.airTone) * k; s.tyre += (g.tyre - s.tyre) * k; s.chain += (g.chain - s.chain) * k; s.teeth += (g.teeth - s.teeth) * k; s.clicks += (g.clicks - s.clicks) * k * 4; s.clickRate += (g.clickRate - s.clickRate) * k; s.rain += (g.rain - s.rain) * k; s.leaves += (g.leaves - s.leaves) * k; s.breath += (g.breath - s.breath) * k; s.breathRate += (g.breathRate - s.breathRate) * k; s.birds = g.birds
                gt -= 1 / rate; if gt < 0 { gt = 0.6 + abs(noise()) * 1.8; gust = 0.65 + abs(noise()) * 0.7 }; let gu = lp(0, gust, 0.5), a = noise(), c = noise()
                let al = lp(2, lp(1, a, s.airTone * gu), s.airTone * gu * 1.6), ar = lp(4, lp(3, c, s.airTone * gu * 0.93), s.airTone * gu * 1.5), low = lp(5, a + c, 95), hiss = a - lp(6, a, 2600), hissR = c - lp(7, c, 2600)
                var x = al * s.air * gu * 3.2, y = ar * s.air * gu * 3.2; let t = low * s.tyre * 2.2 + lp(8, hiss, 5200) * s.tyre * 0.16; x += t; y += t
                ph += s.teeth / rate; if ph > 1 { ph -= 1 }; let tooth = (ph < 0.5 ? 1 - 4 * abs(ph - 0.25) : 0), chain = (lp(9, noise() * tooth, 3100) - lp(10, a * tooth, 900)) * s.chain; x += chain * 0.9; y += chain * 1.1
                tick += s.clickRate / rate; if tick > 1 { tick -= 1; ring = 1 }; ring *= 1 - 900 / rate; rp += 3900 / rate; if rp > 1 { rp -= 1 }; let click = ring * (sin(rp * 6.283) * 0.5 + c * 0.5) * s.clicks; x += click * 0.8; y += click
                x += lp(16, hiss, 5200) * s.rain * 0.15; y += lp(17, hissR, 5200) * s.rain * 0.15; let lv = lp(11, hiss, 1500) * s.leaves * gu * 0.5; x += lv; y += lp(12, hissR, 1300) * s.leaves * gu * 0.5
                br += s.breathRate / rate; if br > 1 { br -= 1 }; let inh = br < 0.42 ? sin(br / 0.42 * 3.1416) * 0.55 : sin((br - 0.42) / 0.58 * 3.1416), bn = lp(13, a, br < 0.42 ? 1500 : 850) * inh * s.breath; x += bn; y += bn
                bt -= 1 / rate; if bt < 0 { if bird <= 0 { bird = 0.09 + abs(noise()) * 0.07; bf = 2700 + abs(noise()) * 1700; bpan = 0.2 + abs(noise()) * 0.6; bt = abs(noise()) < 0.72 ? 0.14 + abs(noise()) * 0.1 : 4 + abs(noise()) * 11 } }
                if bird > 0 { bird -= 1 / rate; bp += (bf + 900 * sin(bird * 60)) / rate; if bp > 1 { bp -= 1 }; let q = sin(bp * 6.283) * min(bird * 40, 1) * s.birds * 0.035; x += q * (1 - bpan); y += q * bpan }
                // Waves on the shore, and a bell on the handlebar for things worth looking at.
                swell += 0.115 / rate; if swell > 1 { swell -= 1 }; if g.sea > 0 { let e = pow(0.5 - 0.5 * cos(swell * 6.283), 2.2) * g.sea, w = lp(14, a, 900) * e, u = lp(15, c, 620) * e; x += w; y += u }
                if g.bell != rung { rung = g.bell; since = 0 }; if since < 3 { since += 1 / rate; var q: Float = 0; for hit: Float in [0, 0.17] { let u = since - hit; if u > 0 { q += (sin(u * 6.283 * 2380) * exp(-u * 3.2) + 0.55 * sin(u * 6.283 * 2391) * exp(-u * 3.0) + 0.42 * sin(u * 6.283 * 6190) * exp(-u * 7) + 0.20 * sin(u * 6.283 * 11300) * exp(-u * 14)) * min(u * 2500, 1) } }; x += q * 0.085; y += q * 0.075 }
                L[i] = tanh(x); R[i] = tanh(y)
            }; return noErr }
        node = n; engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: f); engine.mainMixerNode.outputVolume = Float(volume); try? engine.start()
        // Headphones in or out: the engine stops itself. Join it to whatever is there now and carry on.
        watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in guard let self, !self.over, self.ready, !self.engine.isRunning else { return }; self.engine.connect(self.engine.mainMixerNode, to: self.engine.outputNode, format: nil); try? self.engine.start() }
    }
    func update(speed v: Double, power: Double, cadence: Double, grade: Double, wind: Double, wet: Double, draft: Double, near: Bool, forest: Bool, sea: Bool = false, heart: Double?, paused: Bool) {
        let on: Float = paused ? 0.15 : 1, air = min(v / 14, 1.4) * draft, drive = cadence > 5 && power > 5; var m = Mix()
        m.air = Float(0.02 + 0.34 * air * air) * on; m.airTone = Float(180 + 620 * air); m.tyre = Float(min(v / 12, 1) * (0.16 + 0.12 * wet)) * on; m.chain = drive ? Float(0.05 + min(power / 900, 0.16)) * on : 0; m.teeth = Float(max(cadence, 0) / 60 * 48)
        m.clicks = !drive && v > 1.5 ? 0.13 * on : 0; m.clickRate = Float(v / 2.1 * 54 / 3); m.rain = Float(wet > 0.05 ? 0.3 + wet : 0) * on; m.leaves = forest ? 0.12 : 0.04; m.sea = sea ? 0.22 : 0; m.bell = bells; m.birds = wet > 0.3 || v > 13 ? 0 : 1; let h = heart ?? 90; m.breath = Float(max(0, (h - 125) / 60) * 0.16) * on; m.breathRate = Float(0.28 + max(0, h - 100) / 90 * 0.42); box.pointee = m
    }
    /// Two rings of a bicycle bell.
    func chime() { bells += 1; box.pointee.bell = bells }
    private var over = false
    func stop() { over = true; engine.stop() }
    deinit { if let watch { NotificationCenter.default.removeObserver(watch) }; engine.stop(); if let node { engine.detach(node) }; box.deallocate() }
}
