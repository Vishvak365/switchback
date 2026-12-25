import Foundation
import Observation
import RideCore

public enum SensorRole: String, CaseIterable, Codable, Sendable { case trainer, power, cadence, heartRate, controller }

public struct SensorDevice: Identifiable, Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case found, connecting
        /// Connected and sending.
        case live
        /// Connected, but nothing usable is arriving. Other apps show this as "connected".
        case silent
        /// Was connected; being reconnected.
        case lost
    }
    public let id: String
    public var name: String
    public var abilities: Set<SensorRole>
    public var state: State
    public var battery: Int?
    public var rssi: Int?
    public var isWireless: Bool
    /// False when a strap says that it is not touching skin.
    public var hasContact: Bool?
    public var isRemembered: Bool
}

/// What is saved between launches.
public struct SensorMemory: Codable, Equatable, Sendable {
    public var devices: [String: String] = [:]
    public var roles: [SensorRole: String] = [:]
    public init() {}
    public init(from d: Decoder) throws { let c = try d.container(keyedBy: CodingKeys.self); devices = (try? c.decode([String: String].self, forKey: .devices)) ?? [:]; roles = (try? c.decode([SensorRole: String].self, forKey: .roles)) ?? [:] }
}

/// Everything the ride needs from hardware: who is connected, what they say, and a
/// way to command the trainer.
///
/// It knows nothing about radios. Scanners hand it links; tests hand it fake ones.
@MainActor @Observable public final class SensorHub {
    public private(set) var devices: [SensorDevice] = []
    public private(set) var memory: SensorMemory
    /// Why scanning cannot work, in words a rider can act on.
    public var radioProblem: String?
    @ObservationIgnored public var onMemoryChange: ((SensorMemory) -> Void)?
    @ObservationIgnored public var onButton: ((ControllerButton) -> Void)?
    @ObservationIgnored public var profile: RiderProfile
    /// Make the trainer follow the pedals when both report power.
    public var matchPedals = true

    private struct Field { var value: Double; var at: Double; var source: String }
    private final class Unit {
        let link: GATTLink
        var power: Field?, cadence: Field?, heartRate: Field?, balance: Field?, wheelKph: Field?
        var crank = RevolutionCounter(), wheel = RevolutionCounter(), buttons = ZwiftControllerDecoder()
        var driver: TrainerDriver?
        var lastData = -1e9, readySince: Double?, wanted = false, retryAt: Double?, failures = 0
        init(_ l: GATTLink) { link = l }
    }
    @ObservationIgnored private var units: [String: Unit] = [:]
    @ObservationIgnored private var match = PowerMatch()
    @ObservationIgnored private var lastCommandAt: Double?
    @ObservationIgnored private let clock: () -> Double

    /// How long a reading stays true after the last packet.
    static let powerLife = 3.0, heartLife = 6.0, silentAfter = 5.0, resetAfter = 12.0

    public init(profile: RiderProfile, memory: SensorMemory = .init(), clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.profile = profile; self.memory = memory; self.clock = clock
    }

    // MARK: Devices

    /// Called by a scanner each time it sees a device. Remembered ones connect at once.
    public func discovered(_ link: GATTLink, abilities: Set<SensorRole>, rssi: Int? = nil) {
        if let i = devices.firstIndex(where: { $0.id == link.id }) {
            if let rssi, abs((devices[i].rssi ?? -200) - rssi) > 3 { devices[i].rssi = rssi }
            if !devices[i].abilities.isSuperset(of: abilities) { devices[i].abilities.formUnion(abilities) }
            return
        }
        let known = memory.devices[link.id] != nil
        units[link.id] = Unit(link)
        devices.append(.init(id: link.id, name: link.name, abilities: abilities, state: .found, rssi: rssi, isWireless: link.isWireless, isRemembered: known))
        if known { connect(link.id) }
    }

    public func connect(_ id: String) {
        guard let u = units[id] else { return }
        u.wanted = true; u.retryAt = nil
        edit(id) { $0.state = .connecting; $0.isRemembered = true }
        if memory.devices[id] != u.link.name { memory.devices[id] = u.link.name; onMemoryChange?(memory) }
        let link = u.link
        link.onReady = { [weak self] s in self?.ready(id, s) }
        link.onValue = { [weak self] c, d in self?.value(id, c, d) }
        link.onDisconnect = { [weak self] _ in self?.dropped(id) }
        link.connect()
    }

    /// Disconnects and stops reconnecting on future launches.
    public func forget(_ id: String) {
        guard let u = units[id] else { return }
        u.wanted = false; u.driver = nil; u.readySince = nil; u.power = nil; u.cadence = nil; u.heartRate = nil; u.link.disconnect()
        memory.devices[id] = nil; memory.roles = memory.roles.filter { $0.value != id }
        edit(id) { $0.state = .found; $0.isRemembered = false }
        fillRoles(); onMemoryChange?(memory)
    }

    public func assign(_ role: SensorRole, to id: String?) { memory.roles[role] = id; match = PowerMatch(); onMemoryChange?(memory) }
    public func device(_ role: SensorRole) -> SensorDevice? { memory.roles[role].flatMap { id in devices.first { $0.id == id } } }

    private func edit(_ id: String, _ f: (inout SensorDevice) -> Void) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        var d = devices[i]; f(&d)
        if d != devices[i] { devices[i] = d } // Views only hear about real changes.
    }

    private func ready(_ id: String, _ services: [String: Set<String>]) {
        guard let u = units[id], u.wanted else { return }
        let now = clock()
        u.readySince = now; u.failures = 0; u.lastData = now
        var can: Set<SensorRole> = []
        if let p = TrainerDriver.choose(services) { u.driver = TrainerDriver(p, link: u.link, profile: profile); can.formUnion([.trainer, .power, .cadence]) }
        if services[GATT.cyclingPower] != nil { can.formUnion([.power, .cadence]) }
        if services[GATT.speedCadence] != nil { can.insert(.cadence) }
        if services[GATT.heartRate] != nil { can.insert(.heartRate) }
        let all = services.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        if all.contains(GATT.zwiftWrite) { can.insert(.controller); u.link.write(ZwiftControllerDecoder.handshake, to: GATT.zwiftWrite, withResponse: false) }
        edit(id) { $0.abilities = can; $0.state = .silent }
        fillRoles(); u.driver?.pump(now)
    }

    /// Gives each empty role to something that can fill it. Never takes a role away
    /// from a device that the rider chose, even while it is out of range.
    private func fillRoles() {
        let before = memory.roles
        for r in SensorRole.allCases where memory.roles[r].map({ memory.devices[$0] == nil }) ?? true {
            let able = devices.filter { units[$0.id]?.wanted == true && $0.abilities.contains(r) }
            memory.roles[r] = (able.first { $0.abilities.contains(.trainer) } ?? able.first)?.id
        }
        if memory.roles != before { onMemoryChange?(memory) }
    }

    private func dropped(_ id: String) {
        guard let u = units[id] else { return }
        u.driver = nil; u.readySince = nil
        guard u.wanted else { return }
        edit(id) { $0.state = .lost }
        // First retry at once, then back off so that a switched-off trainer costs nothing.
        u.retryAt = clock() + min(pow(2, Double(u.failures)) - 1, 10); u.failures += 1
    }

    // MARK: Readings

    private func value(_ id: String, _ ch: String, _ d: Data) {
        guard let u = units[id], u.wanted else { return }
        let now = clock()
        var r = Reading()
        switch ch {
        case GATT.heartRateMeasurement:
            r = Decode.heartRate(d); edit(id) { $0.hasContact = r.contact }
        case GATT.powerMeasurement: r = Decode.power(d, crank: &u.crank, now: now)
        case GATT.cscMeasurement: r = Decode.speedCadence(d, wheel: &u.wheel, crank: &u.crank, now: now)
        case GATT.indoorBikeData: r = Decode.indoorBike(d)
        case GATT.tacxNotify: r = Decode.fec(d)
        case GATT.batteryLevel: if let b = d.first { edit(id) { $0.battery = Int(min(b, 100)) } }; return
        case GATT.zwiftAsync:
            u.lastData = now; edit(id) { $0.state = .live }
            u.buttons.pressed(d).forEach { onButton?($0) }; return
        default: u.driver?.received(ch, d, now: now); return
        }
        // Some trainers report the same thing twice, in two formats and slightly out
        // of step. Follow one source per reading until it goes quiet.
        func take(_ f: inout Field?, _ v: Double?) {
            guard let v else { return }
            if let c = f, c.source != ch, now - c.at < 2 { return }
            f = Field(value: v, at: now, source: ch)
        }
        take(&u.power, r.power); take(&u.cadence, r.cadence); take(&u.heartRate, r.heartRate); take(&u.balance, r.balance); take(&u.wheelKph, r.speedKph)
        if r.power != nil || r.cadence != nil || r.heartRate != nil || r.speedKph != nil { u.lastData = now; edit(id) { $0.state = .live } }
    }

    /// The current readings, by role. Old values are dropped, never frozen on screen.
    public func frame() -> SensorFrame {
        let now = clock()
        func get(_ r: SensorRole, _ k: KeyPath<Unit, Field?>, _ life: Double) -> Double? {
            guard let id = memory.roles[r], let f = units[id]?[keyPath: k], now - f.at < life else { return nil }
            return f.value
        }
        let main = memory.roles[.power]
        let other = units.first { $0.key != main && ($0.value.power.map { now - $0.at < Self.powerLife } ?? false) }
        return SensorFrame(power: get(.power, \.power, Self.powerLife), altPower: other?.value.power?.value, cadence: get(.cadence, \.cadence, Self.powerLife),
                           heartRate: get(.heartRate, \.heartRate, Self.heartLife), balance: get(.power, \.balance, Self.powerLife), wheelKph: get(.trainer, \.wheelKph, Self.powerLife))
    }

    // MARK: Trainer

    /// - Parameter urgent: skips the pacing, for gear presses and mode changes.
    public func send(_ c: TrainerCommand, urgent: Bool = false) {
        guard let id = memory.roles[.trainer], let u = units[id], let driver = u.driver else { return }
        let now = clock()
        var out = c
        if matchPedals, case .erg(let w) = c, let p = memory.roles[.power], p != id, let f = units[p]?.power {
            let meter = now - f.at < Self.powerLife ? f.value : nil
            out = .erg(watts: match.setpoint(target: w, meter: meter, dt: min(max(now - (lastCommandAt ?? now), 0), 0.5)))
        }
        lastCommandAt = now
        driver.apply(out, now: now, urgent: urgent)
    }
    /// Seconds the trainer took to confirm the last command.
    public var trainerDelay: Double? { memory.roles[.trainer].flatMap { units[$0]?.driver?.roundTrip } }

    /// Housekeeping. Call a few times a second; more often does no harm.
    public func tick() {
        let now = clock()
        for (id, u) in units where u.wanted {
            if let t = u.retryAt, now >= t { u.retryAt = nil; u.link.connect() }
            guard let since = u.readySince else { continue }
            u.driver?.pump(now)
            // Controllers are quiet until a button is pressed, which is normal.
            let onlyButtons = devices.first { $0.id == id }?.abilities == [.controller]
            if onlyButtons { edit(id) { $0.state = .live } }
            else if now - u.lastData > Self.silentAfter {
                edit(id) { $0.state = .silent }
                if now - max(u.lastData, since) > Self.resetAfter { u.lastData = now; u.link.disconnect(); dropped(id) }
            }
        }
    }
}
