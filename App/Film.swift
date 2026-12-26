import AVFoundation
import Metal
import RideCore
import SensorKit
import SwiftUI

extension View {
    /// Lets a film script work a control. Does nothing outside of filming.
    func onFilm(_ name: String, _ act: @escaping (String) -> Void) -> some View { onReceive(NotificationCenter.default.publisher(for: .init("film." + name))) { act($0.object as? String ?? "") } }
}
/// True while a film script is running. Only the Mac can film.
@MainActor var isFilming: Bool {
    #if os(macOS)
    return Film.current != nil
    #else
    return false
    #endif
}
#if os(macOS)
import AppKit
import ScreenCaptureKit

/// It runs at half speed and is played back at double, so that every frame of a 60 fps film is caught.
/// Films the app's own window from a script: SWITCHBACK_FILM=script.json. The trailer is made with it. Every number on screen comes from the
/// real engine, ridden by the simulated trainer. Apps may always record their own windows.
struct FilmScript: Decodable {
    struct Step: Decodable { var m: Double, from: Double, to: Double?, heart: [Double]?, cadence: Int?, note: String?
        var made: WorkoutStep { .init(m * 60, heart.map { .heartRate(low: $0[0], high: $0[1]) } ?? to.map { .ramp(from: from, to: $0) } ?? .power(from), cadence: cadence, note: note) } }
    struct Cue: Decodable { var at: Double, run: String, value: String? }
    var out: String, seconds: Double, lead = 0.0, size = [1440.0, 810.0]
    var screen: String?, route: String?, title: String?, steps: [Step]?, hour: Double?, cloud: Double?, wet: Double?, bunch: Bool?, ftp: Double?, heart: Double?, kit: KitStyle?, view: String?, hud: Bool?
    /// Metres along the road where the camera rolls, and how many seconds were ridden before that.
    var at: Double?, ridden: Double?, intro: Bool?, cues: [Cue]?
    private enum CodingKeys: String, CodingKey { case out, seconds, lead, size, screen, route, title, steps, hour, cloud, wet, bunch, ftp, heart, kit, view, hud, at, ridden, intro, cues }
    init(from d: Decoder) throws { let c = try d.container(keyedBy: CodingKeys.self); func g<T: Decodable>(_ k: CodingKeys) throws -> T? { try c.decodeIfPresent(T.self, forKey: k) }
        out = try c.decode(String.self, forKey: .out); seconds = try c.decode(Double.self, forKey: .seconds); lead = try g(.lead) ?? 0; size = try g(.size) ?? [1440, 810]; screen = try g(.screen); route = try g(.route); title = try g(.title); steps = try g(.steps); hour = try g(.hour); cloud = try g(.cloud); wet = try g(.wet); bunch = try g(.bunch); ftp = try g(.ftp); heart = try g(.heart); kit = try g(.kit); view = try g(.view); hud = try g(.hud); at = try g(.at); ridden = try g(.ridden); intro = try g(.intro); cues = try g(.cues) }
}

@MainActor final class Film: NSObject {
    static var current: Film?
    static func roll(_ app: AppModel) -> Bool {
        guard current == nil, let p = ProcessInfo.processInfo.environment["SWITCHBACK_FILM"] else { return false }
        do { let s = try JSONDecoder().decode(FilmScript.self, from: Data(contentsOf: URL(fileURLWithPath: p))); let f = Film(app, s); current = f; Task { await f.shoot() } } catch { say("script: \(error)"); NSApp.terminate(nil) }; return true
    }
    /// A ride without a window, to check what is heard: SWITCHBACK_LISTEN="route metres hour season wet bike seconds out.caf". The road is drawn where nobody sees it, and the sound goes to the file instead of the loudspeaker.
    static func listen(_ app: AppModel) {
        guard let q = ProcessInfo.processInfo.environment["SWITCHBACK_LISTEN"]?.split(separator: " ").map(String.init), q.count == 8, let road = app.route(q[0]) ?? RouteLibrary.find(q[0]), let chip = MTLCreateSystemDefaultDevice() else { return }
        Task { app.prefs.sound = true; app.prefs.volume = 0; app.prefs.quality = "light"; app.profile.kit.bikeKind = BikeKind(rawValue: q[5]) ?? .aero; app.useSimulatedTrainer(); app.simulated?.lively = true
            app.start(RidePlan(route: road, workout: Workout(name: "Ears", summary: "", category: .threshold, blocks: [.init([WorkoutStep(3600, .power(0.85), cadence: 88)])]), hour: Double(q[2]) ?? 10, cloud: 0.3, wet: Double(q[4]) ?? 0, season: Season(rawValue: q[3]) ?? .summer)); guard let r = app.ride else { say("no ride"); exit(1) }
            r.prepare(chip); if let f = r.failure { say("no road: \(f)"); exit(1) }; r.rehearse(to: Double(q[1]) ?? 0, seconds: 0); r.roll(intro: false); let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: 640, height: 360, mipmapped: false); d.usage = [.renderTarget, .shaderRead, .shaderWrite]; d.storageMode = .private; guard let out = chip.makeTexture(descriptor: d) else { exit(1) }
            let end = CACurrentMediaTime() + 2 + (Double(q[6]) ?? 10); var taped = false; while CACurrentMediaTime() < end { r.frame(out, nil, now: CACurrentMediaTime()); if !taped, CACurrentMediaTime() > end - (Double(q[6]) ?? 10) { taped = true; r.tapeSound(URL(fileURLWithPath: q[7])) }; if end - CACurrentMediaTime() < 5 { app.simulated?.cadence = 0; app.simulated?.effort = 0 }; try? await Task.sleep(for: .milliseconds(24)) }; r.tapeSound(nil); say("listened, drew \(r.drawn)"); exit(0) } }
    static func say(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
    let app: AppModel, s: FilmScript; private var stream: SCStream?; private let tape: Tape
    init(_ a: AppModel, _ s: FilmScript) { app = a; self.s = s; tape = Tape(URL(fileURLWithPath: s.out + ".mov")) }

    private func shoot() async {
        Rehearsal.rate = 0.5; app.prefs.sound = ProcessInfo.processInfo.environment["SWITCHBACK_EARS"] != nil; app.prefs.volume = 0; app.prefs.quality = "high"; app.profile.name = "You"; app.profile.weightKg = 72; app.profile.ftp = s.ftp ?? 238; app.profile.maxHR = 189; app.profile.restHR = 49; if let k = s.kit { app.profile.kit = k }; app.prefs.view = s.view.flatMap(RideView.Style.init(rawValue:)) ?? .chase
        guard let w = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 300 }) else { Film.say("no window"); return NSApp.terminate(nil) }
        w.styleMask.insert(.borderless); w.styleMask.remove(.titled); w.setContentSize(.init(width: s.size[0], height: s.size[1])); w.center(); w.level = .floating; w.ignoresMouseEvents = true; w.makeKeyAndOrderFront(nil); w.orderFrontRegardless()  // A covered window is hardly drawn, so nothing would be filmed.
        for c in s.cues ?? [] where c.at < 0 { cue(c) }  // Dressed before the camera runs.
        switch s.screen { case "atlas": app.screen = .atlas; case "garage": app.screen = .garage; case "home": app.screen = .home; case "workouts": app.screen = .workouts
        case "after": if let t = app.route(s.route ?? "col-de-la-borne") { let o = climb(t); app.finished = .init(record: RideRecord(date: .now, title: t.name, route: t, workoutID: nil, samples: o, profile: app.profile), samples: o, route: t, fit: nil, news: ["Best 20 minutes in 90 days: 229 W, up 6 W"]) }
        case "host": break
        default: app.useSimulatedTrainer(); app.simulated?.lively = true; ride() }
        if s.screen == "host" { app.useSimulatedTrainer(); app.simulated?.lively = true; if let h = s.heart { app.simulated?.set(heart: h) }; let l = Lobby(app); Demo.lobby = l; await l.host(code: "DEM234", localOnly: true); for _ in 0..<120 where l.session?.riders.isEmpty ?? true { try? await Task.sleep(for: .milliseconds(250)) }; l.go(plan(app.route(s.route ?? "harbour-loop")!)) }
        while app.ride?.loading == true { try? await Task.sleep(for: .milliseconds(100)) }
        if let r = app.ride, s.screen == nil { r.rehearse(to: s.at ?? 0, seconds: s.ridden ?? 0); r.hideHUD = !(s.hud ?? true) }
        try? await Task.sleep(for: .seconds(max(s.lead, 1)))
        do { try await start(w) } catch { Film.say("record: \(error)"); return NSApp.terminate(nil) }
        app.ride?.roll(intro: s.intro ?? false); let first = app.ride?.drawn ?? 0, t0 = CACurrentMediaTime(); var log = "t,speed,power,cadence,grade,heart,wet,near\n", said = 0, cues = (s.cues ?? []).filter { $0.at >= 0 }.sorted { $0.at < $1.at }
        while (CACurrentMediaTime() - t0) * Rehearsal.rate < s.seconds { let t = (CACurrentMediaTime() - t0) * Rehearsal.rate; while let c = cues.first, c.at <= t { cues.removeFirst(); cue(c); log += "#\(t),\(c.run)\n" }
            if let r = app.ride { let v = r.shown; log += String(format: "%.2f,%.2f,%.0f,%.0f,%.4f,%.0f,%.2f,%d\n", t, v.speed, v.power, v.cadence ?? 0, v.grade / 100, v.heart ?? 0, r.wet, r.neighbours.contains { !$0.isYou && abs($0.seconds) < 1 } ? 1 : 0); if r.found.count > said { said = r.found.count; log += "#\(t),chime\n" } }
            try? await Task.sleep(for: .milliseconds(50)) }
        try? await stream?.stopCapture(); await tape.close(); try? log.write(toFile: s.out + ".csv", atomically: true, encoding: .utf8); Film.say("\(w.occlusionState.contains(.visible) ? "" : "COVERED ")filmed \(tape.frames) frames, drew \((app.ride?.drawn ?? 0) - first), gpu \(app.ride?.renderer?.gpuMilliseconds ?? 0) ms, \(tape.trouble)"); app.simulated?.disconnect(); exit(0)
    }
    /// A made-up ride up the whole road, with the speed that these watts really give on each slope.
    private func climb(_ r: Route) -> [RideSample] { var g = SplitMix64(seed: 9), o: [RideSample] = [], d = 0.0, t = 0.0, slow = 0.0, heart = 104.0; while d < r.length - 5 { let grade = r.grade(ridden: d); slow += -slow / 40 + g.range(-1.6, 1.6); let w = max(222 + slow + g.range(-9, 9) + min(max(grade, 0), 0.1) * 60 - (t < 240 ? (240 - t) * 0.25 : 0), 60); var v = 12.0; for _ in 0..<30 { v += (w * 0.97 - (81 * 9.81 * (grade + 0.005) + 0.2 * v * v) * v) / (400 + 3 * v * v) }; v = min(max(v, 2), 16)
        let goal = 49 + 10 + 140 * 0.80 * w / 238 + min(t / 60, 50) * 0.12; heart += (goal - heart) / 60; o.append(RideSample(t: t, power: w, heartRate: heart, cadence: 82 + slow * 0.2 + g.range(-2, 2), speed: v, distance: d, elevation: r.position(along: d).y, grade: grade)); d += v; t += 1 }; return o }
    private func plan(_ r: Route) -> RidePlan { RidePlan(route: r, workout: s.steps.map { Workout(name: s.title ?? "Workout", summary: "", category: .threshold, blocks: [.init($0.map(\.made))]) }, hour: s.hour ?? 9.5, cloud: s.cloud ?? 0.35, wet: s.wet ?? 0, bunch: s.bunch ?? true) }
    private func ride() { guard let r = app.route(s.route ?? "col-de-la-borne") else { return Film.say("no road") }; if let h = s.heart { app.simulated?.set(heart: h) }; app.start(plan(r), at: 0) }
    private func cue(_ c: FilmScript.Cue) {
        let sim = app.simulated, r = app.ride
        switch c.run { case "stop": sim?.cadence = 0; case "go": sim?.cadence = 88; case "cadence": sim?.cadence = Double(c.value ?? "") ?? 88; case "effort": sim?.effort = Double(c.value ?? "") ?? 180; case "hud": withAnimation(.easeOut(duration: 0.35)) { r?.hideHUD = c.value == "off" }; case "cut": r?.cut(c.value ?? "chase"); case "mode": r?.toggleMode(); case "skip": r?.session.skipStep(); case "wave": r?.wave(); case "shift": r?.nudge(c.value == "up")
        case "view": if let v = c.value.flatMap(RideView.Style.init(rawValue:)) { r?.view = v }
        case "kit": if let o = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(app.profile.kit)) as? [String: Any], let n = c.value.flatMap({ try? JSONSerialization.jsonObject(with: Data($0.utf8)) }) as? [String: Any], let d = try? JSONSerialization.data(withJSONObject: o.merging(n) { $1 }), var k = try? JSONDecoder().decode(KitStyle.self, from: d) { if k.pattern.isEarned { k.series = app.earned(k.pattern) ?? [] }; app.profile.kit = k } else { Film.say("bad kit") }
        case "spin": Rehearsal.spin = Double(c.value ?? "") ?? 0
        case "bike": if let b = c.value.flatMap(BikeKind.init(rawValue:)) { app.profile.kit.bikeKind = b }
        case "screen": app.screen = c.value == "atlas" ? .atlas : c.value == "garage" ? .garage : c.value == "workouts" ? .workouts : .home
        default: NotificationCenter.default.post(name: .init("film." + c.run), object: c.value) }
    }
    private func start(_ w: NSWindow) async throws {
        guard #available(macOS 14.4, *) else { return }; let c = try await SCShareableContent.currentProcess; guard let q = c.windows.first(where: { Int($0.windowID) == w.windowNumber }) else { throw CocoaError(.fileNoSuchFile) }
        let k = SCStreamConfiguration(), z = w.backingScaleFactor; k.width = Int(s.size[0] * z); k.height = Int(s.size[1] * z); k.minimumFrameInterval = .zero; k.showsCursor = false; k.ignoreShadowsSingleWindow = true; k.queueDepth = 8; k.pixelFormat = kCVPixelFormatType_32BGRA; k.colorSpaceName = CGColorSpace.sRGB
        try tape.open(k.width, k.height); let st = SCStream(filter: SCContentFilter(desktopIndependentWindow: q), configuration: k, delegate: nil); try st.addStreamOutput(tape, type: .screen, sampleHandlerQueue: DispatchQueue(label: "film")); try await st.startCapture(); stream = st
        while tape.frames == 0 { try await Task.sleep(for: .milliseconds(20)) }
    }
}
/// Writes frames to a file as they come.
final class Tape: NSObject, SCStreamOutput, @unchecked Sendable {
    private let url: URL; private var w: AVAssetWriter?, i: AVAssetWriterInput?; private(set) var frames = 0; private(set) var trouble = "no trouble"
    init(_ u: URL) { url = u }
    func open(_ width: Int, _ height: Int) throws { try? FileManager.default.removeItem(at: url); let a = try AVAssetWriter(outputURL: url, fileType: .mov), b = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: width, AVVideoHeightKey: height, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 140_000_000, AVVideoExpectedSourceFrameRateKey: 60]]); b.expectsMediaDataInRealTime = true; a.add(b); a.startWriting(); w = a; i = b }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
        guard let w, let i, b.isValid, let m = (CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first, (m[.status] as? Int) == SCFrameStatus.complete.rawValue else { return }
        if frames == 0 { w.startSession(atSourceTime: b.presentationTimeStamp) }; if i.isReadyForMoreMediaData { if i.append(b) { frames += 1 } else { trouble = "\(w.error?.localizedDescription ?? "append failed")" } } else { trouble = "dropped a frame" }
    }
    func close() async { guard let w, let i else { return }; i.markAsFinished(); await withCheckedContinuation { c in w.finishWriting { c.resume() } }; if w.status != .completed { trouble = w.error?.localizedDescription ?? "not finished" } }
}
#endif
