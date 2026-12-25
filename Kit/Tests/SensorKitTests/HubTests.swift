import Testing
import Foundation
import RideCore
@testable import SensorKit

@MainActor final class Rig {
    var now = 100.0
    let profile: RiderProfile
    let trainer: SimulatedTrainer
    private(set) var hub: SensorHub!
    init(memory: SensorMemory = .init()) {
        var p = RiderProfile(); p.ftp = 174; p.weightKg = 78; p.maxHR = 195; p.restHR = 56; profile = p
        trainer = SimulatedTrainer(profile: p)
        hub = SensorHub(profile: p, memory: memory, clock: { [unowned self] in now })
    }
    func pair() { hub.discovered(trainer, abilities: [.trainer]); hub.connect(trainer.id) }
    func run(_ s: Double, hz: Double = 60, _ each: () -> Void = {}) { for _ in 0..<Int(s * hz) { now += 1 / hz; trainer.advance(1 / hz); hub.tick(); each() } }
}

/// A power meter that does nothing but report.
@MainActor final class FakePedals: GATTLink {
    let id: String, name = "Pedals", isWireless = true
    var onReady: (([String: Set<String>]) -> Void)?, onValue: ((String, Data) -> Void)?, onDisconnect: ((String?) -> Void)?
    init(id: String = "pedals") { self.id = id }
    func connect() { onReady?([GATT.cyclingPower: [GATT.powerMeasurement]]) }
    func disconnect() {}
    func write(_ data: Data, to characteristic: String, withResponse: Bool) {}
    func say(_ w: Int) { onValue?(GATT.powerMeasurement, Data([0, 0, UInt8(w & 255), UInt8(w >> 8)])) }
}

@MainActor struct HubTests {
    @Test func aRideRunsEndToEnd() {
        let r = Rig(); r.pair()
        #expect(r.hub.device(.trainer)?.id == "simulated"); #expect(r.hub.device(.heartRate)?.id == "simulated")
        let s = RideSession(route: RouteLibrary.find("harbour-loop")!, profile: r.profile, workout: WorkoutLibrary.all[0])
        r.run(300) { s.tick(1 / 60, r.hub.frame()); r.hub.send(s.command) }
        #expect(abs(s.speed - s.physics.steadySpeed(power: r.trainer.power, grade: s.grade)) < 0.4); #expect(abs(r.trainer.power - (s.targetWatts ?? 0)) < 6); #expect((r.hub.frame().heartRate ?? 0) > 80)
        #expect(r.hub.devices[0].state == .live)
        // Pacing: at most four commands a second even at 60 frames.
        #expect(r.trainer.writes.count < 1200)
    }
    /// The screen shows a new power reading on the very next frame.
    @Test func readingsArriveWithoutSmoothingDelay() {
        let r = Rig(); r.pair(); let p = FakePedals(); r.hub.discovered(p, abilities: [.power]); r.hub.connect(p.id); r.hub.assign(.power, to: p.id)
        p.say(150); #expect(r.hub.frame().power == 150)
        p.say(420); #expect(r.hub.frame().power == 420)
    }
    @Test func gearPressReachesTheTrainerInTheSameFrame() {
        let r = Rig(); r.pair()
        let s = RideSession(route: RouteLibrary.find("col-de-la-borne")!, profile: r.profile)
        r.run(20) { s.tick(1 / 60, r.hub.frame()); r.hub.send(s.command) }
        let before = r.trainer.grade, n = r.trainer.writes.count
        s.shift(3); r.now += 1 / 60; s.tick(1 / 60, r.hub.frame()); r.hub.send(s.command, urgent: true)
        #expect(r.trainer.writes.count == n + 1); #expect(r.trainer.grade > before)
    }
    /// Other apps need a 200 to 300 W surge to bring back a 150 W target. This must not.
    /// A rider who returns at a grinding cadence is eased in, so gets longer.
    @Test(arguments: [(85.0, 5.0), (65, 14)]) func ergComesBackAfterADropAtEasyWatts(cadence: Double, within: Double) {
        let r = Rig(); r.pair()
        let s = RideSession(route: RouteLibrary.find("harbour-loop")!, profile: r.profile); s.setMode(.erg); s.setManualTarget(150)
        var hardest = 0.0
        func ride(_ t: Double) { r.run(t) { s.tick(1 / 60, r.hub.frame()); r.hub.send(s.command); hardest = max(hardest, r.trainer.ergTarget ?? 0) } }
        ride(30); #expect(abs(r.trainer.power - 150) < 3)
        r.trainer.drop(); r.trainer.effort = 60; r.trainer.cadence = cadence; hardest = 0
        ride(3); #expect(r.hub.devices[0].state == .live)
        ride(within); #expect(abs(r.trainer.power - 150) < 5); #expect(hardest <= 151)
    }
    @Test func controlIsTakenBack() {
        let r = Rig(); r.pair(); r.run(2) { r.hub.send(.erg(watts: 180)) }
        #expect(r.trainer.ergTarget == 180)
        r.trainer.stealControl(); #expect(r.trainer.ergTarget == 180) // Repaired in the same instant.
        r.run(4); r.trainer.disconnect(); r.trainer.connect(); r.run(1) { r.hub.send(.erg(watts: 190)) }
        #expect(r.trainer.ergTarget == 190)
    }
    @Test func slowTrainersGetTheNewestCommandNotAQueue() {
        let r = Rig(); r.trainer.replyDelay = 0.5; r.pair(); r.run(3)
        var w = 100.0
        r.run(5) { w += 0.5; r.hub.send(.erg(watts: w)) }
        #expect(abs((r.trainer.ergTarget ?? 0) - w) < 20) // Within what half a second of ramp explains.
        #expect(abs((r.hub.trainerDelay ?? 0) - 0.5) < 0.05)
    }
    @Test func aLostReplyDoesNotFreezeResistance() {
        let r = Rig(); r.trainer.replyDelay = 1e6; r.pair()
        r.run(6) { r.hub.send(.erg(watts: 210)) }
        #expect(r.trainer.ergTarget == 210)
    }
    @Test func silenceIsReportedAndRepaired() {
        let r = Rig(); r.pair(); r.run(2); r.trainer.mute = true
        r.run(4); #expect(r.hub.frame().power == nil) // Not frozen at the last number.
        r.run(2); #expect(r.hub.devices[0].state == .silent)
        r.run(12); r.trainer.mute = false; r.run(1); #expect(r.hub.devices[0].state == .live)
    }
    @Test func rememberedDevicesReconnectAndKeepTheirRoles() {
        var saved = SensorMemory(); let a = Rig(); a.hub.onMemoryChange = { saved = $0 }; a.pair()
        let data = try! JSONEncoder().encode(saved)
        let b = Rig(memory: try! JSONDecoder().decode(SensorMemory.self, from: data))
        b.hub.discovered(b.trainer, abilities: []) // Seen, not tapped.
        b.run(1); #expect(b.hub.devices[0].state == .live); #expect(b.hub.device(.power)?.id == "simulated")
        b.hub.forget("simulated"); #expect(b.hub.memory == SensorMemory()); #expect(b.hub.frame() == SensorFrame())
    }
    @Test func pedalsCanLeadWhileTheTrainerIsRecorded() {
        let r = Rig(); r.pair(); let p = FakePedals(); r.hub.discovered(p, abilities: [.power]); r.hub.connect(p.id)
        #expect(r.hub.device(.power)?.id == "simulated") // Pairing pedals changes nothing by surprise.
        r.hub.assign(.power, to: p.id)
        var n = 0
        // The pedals read 10 W less than the trainer; matching should close that gap.
        r.run(180) { n += 1; if n % 15 == 0 { p.say(Int(r.trainer.power) - 10) }; r.hub.send(.erg(watts: 200)) }
        let f = r.hub.frame()
        #expect(abs((f.power ?? 0) - 200) < 3); #expect(abs((f.altPower ?? 0) - 210) < 3)
    }
    /// Rough guard, not a benchmark: a frame's worth of sensor work must be negligible.
    @Test func hubIsCheap() {
        let r = Rig(); r.pair(); let t = ContinuousClock().measure { r.run(60) { _ = r.hub.frame(); r.hub.send(.erg(watts: 200)) } }
        #expect(t < .milliseconds(700))
    }
}
