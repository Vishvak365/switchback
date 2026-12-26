import AVFoundation
import RideCore
import SoundKit

// Writes what a ride would sound like to a file, faster than real time.
//   switchback-sound out.wav seconds=10 bike=steel biome=forest hour=8 speed=9 cadence=85 power=200 surface=patched wet=0 …
// `score=FILE` reads "time key=value key=value …" lines instead, so that a film can lead it.
let args = CommandLine.arguments; guard args.count > 1 else { print("usage: switchback-sound out.wav [seconds=10 bike=aero biome=forest hour=10 speed=9 cadence=85 power=200 surface=smooth wet=0 trees=.5 … | score=FILE] [assets=FOLDER rate=48000 seed=1 only=bike|drive|tyres|world]"); exit(2) }
var opt: [String: String] = [:]; for a in args.dropFirst(2) { let p = a.split(separator: "=", maxSplits: 1).map(String.init); if p.count == 2 { opt[p[0]] = p[1] } }
let rate = Double(opt["rate"] ?? "") ?? 48000, folder = URL(fileURLWithPath: opt["assets"] ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Assets/sounds").standardized.path)
var s = SoundScene(); s.speed = 9; s.cadence = 85; s.power = 200; s.trees = 0.5
func apply(_ k: String, _ v: String) {
    let f = Float(v) ?? 0; switch k {
    case "bike": s.bike = BikeKind(rawValue: v) ?? .aero; case "biome": s.biome = Biome(rawValue: v) ?? .forest; case "season": s.season = Season(rawValue: v) ?? .summer; case "helmet": s.helmet = HelmetShape(rawValue: v) ?? .vented
    case "surface": s.surface = Surface.allCases.first { "\($0)" == v } ?? .smooth; case "hour": s.hour = f; case "speed": s.speed = f; case "cadence": s.cadence = f; case "power": s.power = f; case "wet": s.wet = f; case "heart": s.heart = f; case "draft": s.draft = f; case "headwind": s.headwind = f; case "braking": s.braking = f; case "dirt": s.dirt = f; case "crank": s.crank = f
    case "trees": s.trees = f; case "walls": s.walls = f; case "bridge": s.bridge = f > 0; case "race": s.isRace = f > 0; case "paused": s.paused = f > 0; case "shift": s.shifts += 1; case "ring": s.rings += 1; case "shore": s.shore = f; case "shoreX": s.shoreX = f; case "stream": s.stream = f; case "streamX": s.streamX = f; case "streamZ": s.streamZ = f
    case "crowdL": s.left = .init(x: -5, z: s.left.z, talk: f, cheer: s.left.cheer); case "crowdR": s.right = .init(x: 5, z: s.right.z, talk: f, cheer: s.right.cheer); case "cheerL": s.left = .init(x: -5, z: s.left.z, talk: s.left.talk, cheer: f); case "cheerR": s.right = .init(x: 5, z: s.right.z, talk: s.right.talk, cheer: f); case "crowdZ": s.left.z = f; s.right.z = f
    case "car": let p = v.split(separator: ",").compactMap { Float($0) }; if p.count == 3 { s.cars.0 = .init(id: 1, x: p[0], z: p[1], speed: p[2], big: false) }
    case "mate": let p = v.split(separator: ",").map(String.init); if p.count == 4 { s.mates.0 = .init(x: Float(p[0]) ?? 0, z: Float(p[1]) ?? 0, speed: s.speed, cadence: Float(p[2]) ?? 85, power: 180, bike: BikeKind(rawValue: p[3]) ?? .climber) }
    case "mateoff": s.mates.0 = .init(); case "tower": s.bellTower = f; s.bellTowerZ = f; default: break } }
for (k, v) in opt { apply(k, v) }; var score: [(Double, [(String, String)])] = []
if let f = opt["score"] { score = try String(contentsOfFile: f, encoding: .utf8).split(separator: "\n").compactMap { l in let p = l.split(separator: " ").map(String.init); guard let t = p.first.flatMap(Double.init) else { return nil }; return (t, p.dropFirst().compactMap { let q = $0.split(separator: "=", maxSplits: 1).map(String.init); return q.count == 2 ? (q[0], q[1]) : nil }) } }
let began = Date(), bank = ["bike", "drive", "tyres"].contains(opt["only"]) ? SoundBank.empty : SoundBank.load(folder), loaded = Date(), mix = RideMixer(rate: rate, bank: bank, seed: UInt32(opt["seed"] ?? "") ?? 1); if let o = opt["only"], o != "world" { var l = RideMixer.Levels(bike: 1, world: 0); if o == "drive" { l.tyres = 0 }; if o == "tyres" { l.drive = 0 }; mix.set(l) }; if opt["only"] == "world" { mix.set(.init(bike: 0, world: 1)) }
let seconds = Double(opt["seconds"] ?? "") ?? 10, total = Int(seconds * rate), format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!, file = try AVAudioFile(forWriting: URL(fileURLWithPath: args[1]), settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false]), buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
var at = 0, line = 0, busy = 0.0; while at < total { let n = min(512, total - at), t = Double(at) / rate; while line < score.count, score[line].0 <= t { score[line].1.forEach { apply($0.0, $0.1) }; line += 1 }
    if s.cars.0.id > 0 { s.cars.0.z += s.cars.0.speed * Float(Double(n) / rate) }; mix.set(s); buffer.frameLength = AVAudioFrameCount(n); let b = Date(); mix.render(buffer.floatChannelData![0], buffer.floatChannelData![1], count: n); busy += Date().timeIntervalSince(b); try file.write(from: buffer); at += n }
print(String(format: "%.1f s of sound, recordings %.0f s read in %.2f s, %.1f %% of one core, %d clicks, %d calls", seconds, bank.seconds, loaded.timeIntervalSince(began), busy / seconds * 100, mix.clicks, mix.calls))
