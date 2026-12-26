import RideCore
import XCTest
@testable import SoundKit

final class SoundTests: XCTestCase {
    private static let bank = SoundBank.load(URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Assets/sounds").standardized)
    private let rate = 48000.0
    /// Renders some seconds the way a loudspeaker asks for them, in small pieces.
    private func hear(_ s: SoundScene, _ seconds: Double = 2, skip: Double = 0.5, bank: SoundBank = .empty, levels: RideMixer.Levels = .init(), seed: UInt32 = 3, piece: Int = 512, _ change: ((Double, inout SoundScene) -> Void)? = nil) -> (l: [Float], r: [Float], mix: RideMixer) {
        let m = RideMixer(rate: rate, bank: bank, seed: seed), n = Int((seconds + skip) * rate); var l = [Float](repeating: 0, count: n), r = l, s = s; m.set(levels); m.set(s); var at = 0
        l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in while at < n { let c = min(piece, n - at); if let change { change(Double(at) / rate, &s); m.set(s) }; m.render(l.baseAddress! + at, r.baseAddress! + at, count: c); at += c } } }; let k = Int(skip * rate); return (Array(l[k...]), Array(r[k...]), m) }
    private func loud(_ x: [Float]) -> Float { 10 * log10(x.reduce(0) { $0 + $1 * $1 } / Float(max(x.count, 1)) + 1e-12) }
    /// How much of it lies above a pitch, in dB against all of it.
    private func above(_ hz: Float, _ x: [Float]) -> Float { var a = Slope(hz, Float(rate)), b = Slope(hz, Float(rate)); return loud(x.map { b.high(a.high($0)) }) - loud(x) }
    private func still(_ f: (inout SoundScene) -> Void) -> SoundScene { var s = SoundScene(); s.speed = 9; s.cadence = 85; s.power = 200; s.biome = .winter; s.season = .winter; f(&s); return s }
    private func alone(drive: Bool) -> RideMixer.Levels { var l = RideMixer.Levels(bike: 1, world: 0); l.drive = drive ? 1 : 0; l.tyres = drive ? 0 : 1; return l }

    func testEveryToothClicksOnce() {
        for (kind, teeth) in [(BikeKind.aero, 54.0), (.climber, 36), (.tri, 54), (.gravel, 66), (.steel, 24)] { let s = still { $0.bike = kind; $0.cadence = 0; $0.power = 0 }, h = hear(s, 4); let want = teeth * 9 / 2.105 * 4.5
            XCTAssertEqual(Double(h.mix.clicks), want, accuracy: want * 0.05, "\(kind)") }
        XCTAssertEqual(hear(still { _ in }).mix.clicks, 0, "A hub is silent while you pedal")
    }
    func testCoastingSoundsUnlikePedalling() { for k in BikeKind.allCases { let c = hear(still { $0.bike = k; $0.cadence = 0; $0.power = 0 }, levels: alone(drive: true)).l, p = hear(still { $0.bike = k }, levels: alone(drive: true)).l; XCTAssertGreaterThan(loud(c), loud(p) + 1.5, "\(k)") } }
    func testEveryHubHasItsOwnVoice() {
        // Measured from a recording of a real hub: most of a click lies above 4 kHz.
        func voice(_ k: BikeKind) -> [Float] { let x = hear(still { $0.bike = k; $0.cadence = 0; $0.power = 0 }, levels: alone(drive: true)).l; return [above(800, x), above(4000, x), loud(x)] }; let v = BikeKind.allCases.map(voice)
        for i in v.indices { for j in v.indices where j < i { XCTAssertGreaterThan(zip(v[i], v[j]).map { abs($0 - $1) }.reduce(0, +), 1.0, "\(BikeKind.allCases[i]) and \(BikeKind.allCases[j])") } }; XCTAssertGreaterThan(voice(.steel)[1], -9); XCTAssertLessThan(voice(.tri)[1], voice(.steel)[1] - 2, "A disc wheel booms") }
    func testRoadsSoundDifferent() {
        func road(_ q: Surface) -> [Float] { hear(still { $0.surface = q; $0.bike = .climber }, 4, levels: alone(drive: false)).l }; let l = Dictionary(uniqueKeysWithValues: Surface.allCases.map { ($0, road($0)) })
        XCTAssertGreaterThan(loud(l[.coarse]!), loud(l[.smooth]!) + 3); XCTAssertGreaterThan(loud(l[.gravel]!), loud(l[.coarse]!) + 3); XCTAssertLessThan(above(4000, l[.snow]!), above(4000, l[.smooth]!) - 4, "Snow swallows the treble"); let wet = hear(still { $0.wet = 1; $0.bike = .climber }, 4, levels: alone(drive: false)).l; XCTAssertGreaterThan(above(4000, wet), above(4000, l[.smooth]!) + 2, "Water hisses")
        XCTAssertGreaterThan(loud(hear(still { $0.bridge = true; $0.bike = .climber }, 4, levels: alone(drive: false)).l), loud(l[.smooth]!) + 2) }
    func testFasterIsLouderAndDraftIsQuieter() { let w = RideMixer.Levels(bike: 0, world: 1); func wind(_ v: Float, _ d: Float) -> Float { loud(hear(still { $0.speed = v; $0.draft = d }, 4, skip: 2, levels: w).l) }; XCTAssertGreaterThan(wind(14, 1), wind(7, 1) + 6); XCTAssertLessThan(wind(11, 0.6), wind(11, 1) - 1.5) }
    func testNothingClipsOrBreaks() {
        var g = SystemRandomNumberGenerator(); for _ in 0..<12 { var s = SoundScene(); s.speed = [.nan, .infinity, -5, 0, 25, 400].randomElement(using: &g)!; s.cadence = [.nan, 0, 90, 9999].randomElement(using: &g)!; s.power = [.nan, -50, 0, 2000, 1e9].randomElement(using: &g)!; s.wet = [.nan, 0, 1, 7].randomElement(using: &g)!; s.hour = .random(in: -3...30); s.biome = Biome.allCases.randomElement(using: &g)!; s.bike = BikeKind.allCases.randomElement(using: &g)!; s.surface = Surface.allCases.randomElement(using: &g)!; s.isRace = true; s.left = .init(x: .nan, z: 0, talk: 9, cheer: 9); s.right = .init(x: 1, z: 0, talk: 4, cheer: .infinity); s.shore = 5; s.stream = .nan; s.bellTower = 3; s.cars.0 = .init(id: 1, x: 0, z: 0, speed: 90, big: true); s.cars.1 = .init(id: 2, x: .nan, z: .nan, speed: .nan, big: false); s.mates.0 = .init(x: 0, z: 0, speed: .infinity, cadence: 90, power: 400, bike: .tri)
            let h = hear(s, 1.5, skip: 0, bank: Self.bank); XCTAssertTrue((h.l + h.r).allSatisfy { $0.isFinite && abs($0) <= 1 }) } }
    func testPiecesOfAnySizeSoundTheSame() { let s = still { _ in }, a = hear(s, 1, piece: 512).l, b = hear(s, 1, piece: 37).l; XCTAssertEqual(a, b) }
    func testPausedIsCalm() { let w = still { _ in }; XCTAssertLessThan(loud(hear({ var p = w; p.paused = true; return p }(), 2, skip: 2).l), loud(hear(w, 2, skip: 2).l) - 12) }
    func testShiftAndBellAreHeard() {
        func peak(_ x: ArraySlice<Float>) -> Float { x.map(abs).max() ?? 0 }; let s = still { $0.speed = 3; $0.power = 60 }, q = hear(s, 2, skip: 0, levels: .init(bike: 1, world: 0)).l, h = hear(s, 2, skip: 0, levels: .init(bike: 1, world: 0)) { t, s in s.shifts = t > 1 ? 1 : 0 }.l, b = hear(s, 2, skip: 0, levels: .init(bike: 1, world: 0)) { t, s in s.rings = t > 1 ? 1 : 0 }.l; XCTAssertGreaterThan(peak(h[48000..<62000]), peak(q[48000..<62000]) * 1.3); XCTAssertGreaterThan(peak(b[48000..<62000]), peak(q[48000..<62000]) * 1.5) }

    // MARK: The world
    func testEveryRecordingIsThere() { XCTAssertFalse(Self.bank.isEmpty); XCTAssertEqual(Self.bank.beds.filter { $0.count > 100_000 }.count, SoundBank.Bed.allCases.count); for c in SoundBank.Call.allCases { XCTAssertFalse(Self.bank.calls[c.rawValue].isEmpty, "\(c)") } }
    func testMissingRecordingsAreSilence() { let b = SoundBank.load(URL(fileURLWithPath: "/nowhere")); XCTAssertTrue(b.isEmpty); XCTAssertTrue(hear(still { $0.biome = .forest; $0.trees = 1 }, bank: b).l.allSatisfy(\.isFinite)) }
    func testBirdsSingByDayAndHideFromRain() { var s = SoundScene(); s.speed = 8; s.trees = 0.9; s.biome = .forest; s.hour = 9; XCTAssertGreaterThan(hear(s, 20, bank: Self.bank).mix.calls, 5); s.hour = 1; XCTAssertEqual(hear(s, 10, bank: Self.bank).mix.calls, 0); s.hour = 9; s.wet = 1; XCTAssertEqual(hear(s, 10, bank: Self.bank).mix.calls, 0) }
    func testEveryPlaceHasLifeInSummer() { for b in Biome.allCases + [.park] where b != .winter { var s = SoundScene(); s.speed = 8; s.trees = 0.5; s.biome = b; s.hour = 9; XCTAssertGreaterThan(hear(s, 20, bank: Self.bank).mix.calls, 0, "\(b)") } }
    func testSoundComesFromWhereItIs() {
        let w = RideMixer.Levels(bike: 0, world: 1); var s = still { $0.speed = 0; $0.isRace = true }; s.left = .init(x: -6, z: 0, talk: 0.5, cheer: 1); let h = hear(s, 3, skip: 2, bank: Self.bank, levels: w); XCTAssertGreaterThan(loud(h.l), loud(h.r) + 4)
        s = still { $0.speed = 0 }; s.shore = 1; s.biome = .coast; s.shoreX = 60; let q = hear(s, 6, skip: 3, bank: Self.bank, levels: w); XCTAssertGreaterThan(loud(q.r), loud(q.l) + 1) }
    func testACarComesAndGoes() { let s = still { $0.speed = 0 }; let h = hear(s, 8, skip: 0, levels: .init(bike: 0, world: 1)) { t, s in s.cars.0 = .init(id: 7, x: -3, z: Float(100 - 25 * t), speed: -25, big: false) }.l, at = { (t: Double) in self.loud(Array(h[Int(t * self.rate)..<Int((t + 0.5) * self.rate)])) }; XCTAssertGreaterThan(at(3.75), at(0.8) + 12); XCTAssertGreaterThan(at(3.75), at(7) + 12) }
    func testLoopsHaveNoSeam() { let i = SoundBank.Bed.windTrees; var l = Loop(Self.bank, i, 44100, start: 0); l.want = 1; var worst: Float = 0, was: Float = 0, usual: Float = 0; for k in 0..<Int(130 * 44100) { let v = l.next(1).0; if k > 44100 { let d = abs(v - was); worst = max(worst, d); usual += d }; was = v }; XCTAssertLessThan(worst, usual / (129 * 44100) * 30) }
    func testItIsCheap() { var s = SoundScene(); s.speed = 9; s.trees = 1; s.wet = 1; s.isRace = true; s.left = .init(x: -5, z: 0, talk: 1, cheer: 1); s.right = s.left; s.shore = 1; s.stream = 1; s.heart = 170; for k in [\SoundScene.cars.0, \.cars.1, \.cars.2, \.cars.3] { s[keyPath: k] = .init(id: 1, x: 3, z: 10, speed: 5, big: false) }; for k in [\SoundScene.mates.0, \.mates.1, \.mates.2] { s[keyPath: k] = .init(x: 1, z: 2, speed: 9, cadence: 90, power: 200, bike: .aero) }; let t = Date(); _ = hear(s, 4, skip: 0, bank: Self.bank); let used = Date().timeIntervalSince(t) / 4; print("everything at once: \(Int(used * 100)) % of one core"); XCTAssertLessThan(used, 0.35) }
}
