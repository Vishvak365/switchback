import Foundation
import RideCore

/// Bytes to write to a trainer characteristic.
public struct TrainerWrite: Equatable, Sendable { public var characteristic: String; public var data: Data; public var needsResponse: Bool }

/// Ways of talking to a trainer. Each turns a command into bytes and nothing more, so
/// adding a brand means adding a type here.
public protocol TrainerProtocol: Sendable {
    var name: String { get }
    func setup(profile: RiderProfile) -> [TrainerWrite]
    func encode(_ c: TrainerCommand) -> [TrainerWrite]
    /// Whether a reply from the trainer means that control was lost.
    func lostControl(_ characteristic: String, _ data: Data) -> Bool
}
extension TrainerProtocol { public func lostControl(_ characteristic: String, _ data: Data) -> Bool { false } }

private func le16(_ v: Int) -> [UInt8] { let u = UInt16(truncatingIfNeeded: v); return [UInt8(u & 0xFF), UInt8(u >> 8)] }

/// The open standard: Zwift Hub, KICKR (recent), Tacx, Elite, Saris, JetBlack, Wattbike and most others.
public struct FTMSTrainer: TrainerProtocol {
    public let name = "FTMS"
    public init() {}
    private func w(_ b: [UInt8]) -> TrainerWrite { .init(characteristic: GATT.machineControlPoint, data: Data(b), needsResponse: true) }
    public func setup(profile: RiderProfile) -> [TrainerWrite] { [w([0x00]), w([0x07])] }
    public func encode(_ c: TrainerCommand) -> [TrainerWrite] {
        switch c {
        case .erg(let watts): [w([0x05] + le16(Int(watts.rounded())))]
        case .simulation(let grade, let crr, let cw):
            [w([0x11] + le16(0) + le16(Int((min(max(grade, -0.4), 0.4) * 10_000).rounded())) + [UInt8(min(max(crr * 10_000, 0), 255)), UInt8(min(max(cw * 100, 0), 255))])]
        }
    }
    public func lostControl(_ ch: String, _ d: Data) -> Bool {
        let b = [UInt8](d)
        if ch == GATT.machineStatus { return b.first == 0xFF }
        // 0x80, request, 0x05 = "control not permitted".
        return ch == GATT.machineControlPoint && b.count >= 3 && b[0] == 0x80 && b[2] == 0x05
    }
}

/// Older KICKR and SNAP units that predate FTMS.
public struct WahooTrainer: TrainerProtocol {
    public let name = "Wahoo"
    public init() {}
    private func w(_ b: [UInt8]) -> TrainerWrite { .init(characteristic: GATT.wahooControl, data: Data(b), needsResponse: true) }
    public func setup(profile: RiderProfile) -> [TrainerWrite] {
        [w([0x20, 0xEE, 0xFC]), w([0x43] + le16(Int((profile.weightKg + profile.bikeKg) * 100)) + le16(4) + le16(Int(0.5 * 1.2 * 0.32 * 2 * 1000)))]
    }
    public func encode(_ c: TrainerCommand) -> [TrainerWrite] {
        switch c {
        case .erg(let watts): [w([0x42] + le16(Int(watts.rounded())))]
        case .simulation(let grade, _, _): [w([0x46] + le16(Int((min(max(grade, -1), 1) + 1) * 65535 / 2)))]
        }
    }
}

/// Tacx units that speak ANT FE-C over a Bluetooth serial link.
public struct TacxTrainer: TrainerProtocol {
    public let name = "Tacx FE-C"
    public init() {}
    private func page(_ p: [UInt8]) -> TrainerWrite {
        var m: [UInt8] = [0xA4, 0x09, 0x4F, 0x05] + p
        m.append(m.reduce(0, ^))
        return .init(characteristic: GATT.tacxWrite, data: Data(m), needsResponse: false)
    }
    public func setup(profile: RiderProfile) -> [TrainerWrite] {
        let kg = Int(profile.weightKg * 100), bike = Int(profile.bikeKg * 20)
        return [page([0x37] + le16(kg) + [0xFF, UInt8((bike & 0xF) << 4 | 0xF), UInt8(bike >> 4), 70, 0x00])]
    }
    public func encode(_ c: TrainerCommand) -> [TrainerWrite] {
        switch c {
        case .erg(let watts): [page([0x31, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF] + le16(Int((watts * 4).rounded())))]
        case .simulation(let grade, let crr, let cw):
            [page([0x33, 0xFF, 0xFF, 0xFF, 0xFF] + le16(Int((grade * 100 + 200) * 100)) + [UInt8(min(crr / 0.00005, 254))]),
             page([0x32, 0xFF, 0xFF, 0xFF, 0xFF, UInt8(min(cw * 2 * 100, 186)), 127, 100])]
        }
    }
}

/// Sends commands at a pace the trainer can follow.
///
/// Changes that a rider would notice go out at once. Small drifts are held back, and
/// unchanged commands are repeated now and then because some trainers forget them.
public struct CommandPacer: Sendable {
    public var minimumGap = 0.25, repeatAfter = 4.0
    private var last: TrainerCommand?
    private var lastTime = -1e9
    public init() {}
    public mutating func reset() { last = nil; lastTime = -1e9 }
    public mutating func shouldSend(_ c: TrainerCommand, now: Double) -> Bool {
        let since = now - lastTime
        let send: Bool
        switch (last, c) {
        case (.erg(let a)?, .erg(let b)): send = since >= minimumGap && abs(a - b) >= 1 || since >= repeatAfter
        case (.simulation(let a, _, _)?, .simulation(let b, _, _)): send = since >= minimumGap && abs(a - b) >= 0.001 || since >= repeatAfter
        default: send = true // First command, or a change of mode.
        }
        if send { last = c; lastTime = now }
        return send
    }
    /// Lets the next change skip the wait: used for gear presses.
    public mutating func expedite() { lastTime = -1e9 }
}
