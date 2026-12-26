import AVFoundation

extension SoundBank {
    /// Reads every recording in `Assets/sounds`. Takes a moment, so call it away from the main thread. A file that is missing or broken is simply not heard.
    public static func load(_ folder: URL) -> SoundBank {
        func read(_ name: String) -> (samples: [Float], channels: Int, rate: Float)? {
            guard let f = try? AVAudioFile(forReading: folder.appendingPathComponent(name + ".m4a")), f.length > 0, f.length < 20_000_000, let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: b)) != nil, let p = b.floatChannelData else { return nil }
            let n = Int(b.frameLength), c = min(Int(b.format.channelCount), 2); guard n > 0, c > 0 else { return nil }; var s = [Float](repeating: 0, count: n * c); for k in 0..<c { for i in 0..<n { let v = p[k][i]; s[i * c + k] = v.isFinite ? v : 0 } }; return (s, c, Float(f.processingFormat.sampleRate)) }
        let sizes = Call.allCases.map { c in (1...12).prefix { FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(c)-\($0).m4a").path) }.count }
        let names = Bed.allCases.map { "bed-\($0.file)" } + zip(Call.allCases, sizes).flatMap { c, n in (0..<n).map { "\(c)-\($0 + 1)" } }; var out = [(samples: [Float], channels: Int, rate: Float)?](repeating: nil, count: names.count); let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: names.count) { i in let r = autoreleasepool { read(names[i]) }; lock.lock(); out[i] = r; lock.unlock() }; return SoundBank(out, bedCount: Bed.allCases.count, callSizes: sizes)
    }
}
