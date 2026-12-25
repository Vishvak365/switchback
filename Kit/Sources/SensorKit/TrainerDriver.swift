import Foundation
import RideCore

/// Keeps one trainer doing what the ride wants.
///
/// Trainers accept one request at a time and drop or delay the rest. So requests wait
/// their turn here, a newer command replaces an older one that has not left yet, and
/// losing control (another app took over, the trainer reset) is repaired on its own.
@MainActor final class TrainerDriver {
    let proto: TrainerProtocol
    private let link: GATTLink
    private let profile: RiderProfile
    private var setup: [TrainerWrite] = [], commands: [TrainerWrite] = []
    private var pacer = CommandPacer()
    private var waitingSince: Double?, lastRecovery = -1e9
    private var wanted: TrainerCommand?
    /// Seconds from sending the last request to the trainer confirming it.
    private(set) var roundTrip: Double?
    private(set) var recoveries = 0

    init(_ proto: TrainerProtocol, link: GATTLink, profile: RiderProfile) {
        self.proto = proto; self.link = link; self.profile = profile; setup = proto.setup(profile: profile)
    }

    static func choose(_ services: [String: Set<String>]) -> TrainerProtocol? {
        let all = services.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        if all.contains(GATT.machineControlPoint) { return FTMSTrainer() }
        if all.contains(GATT.wahooControl) { return WahooTrainer() }
        if all.contains(GATT.tacxWrite) { return TacxTrainer() }
        return nil
    }

    func apply(_ c: TrainerCommand, now: Double, urgent: Bool = false) {
        wanted = c
        if urgent { pacer.expedite() }
        if pacer.shouldSend(c, now: now) { commands = proto.encode(c) }
        pump(now)
    }

    func received(_ ch: String, _ data: Data, now: Double) {
        if proto.lostControl(ch, data) {
            waitingSince = nil
            guard now - lastRecovery > 1.5 else { return }
            lastRecovery = now; recoveries += 1
            setup = proto.setup(profile: profile); pacer.reset()
            if let wanted { commands = proto.encode(wanted); _ = pacer.shouldSend(wanted, now: now) }
        } else if ch == GATT.machineControlPoint || ch == GATT.wahooControl {
            if let t = waitingSince { roundTrip = now - t }
            waitingSince = nil
        } else { return }
        pump(now)
    }

    func pump(_ now: Double) {
        // A lost reply must never freeze the resistance.
        if let t = waitingSince, now - t < 0.8 { return }
        waitingSince = nil
        while !setup.isEmpty || !commands.isEmpty {
            let w = setup.isEmpty ? commands.removeFirst() : setup.removeFirst()
            if w.needsResponse { waitingSince = now }
            link.write(w.data, to: w.characteristic, withResponse: w.needsResponse)
            if w.needsResponse { return }
        }
    }
}
