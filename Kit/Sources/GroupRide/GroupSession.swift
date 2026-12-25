import Foundation
import Observation
import RideCore

/// Another person in the ride, moving smoothly between network updates.
public struct RemoteRider: Identifiable, Equatable, Sendable {
    public let id: Int
    public var card: RiderCard
    public fileprivate(set) var latest: RiderState?
    /// Where to draw them now.
    public fileprivate(set) var distance = 0.0
    public fileprivate(set) var lane = 1.7
    /// Seconds since we last heard from them.
    public fileprivate(set) var silence = 0.0
    fileprivate var error = 0.0
    fileprivate var heardAt = 0.0
    public var isFading: Bool { silence > 4 }
}

@MainActor @Observable public final class GroupSession {
    public enum Status: Equatable, Sendable { case idle, joining, riding, reconnecting, ended(String) }
    public private(set) var status = Status.idle
    /// Who is here. Changes only when someone joins or leaves, so views can watch it.
    public private(set) var roster: [Envelope.Peer] = []
    /// Everyone's position this frame. Not watched by views: it changes on every tick.
    @ObservationIgnored public private(set) var riders: [RemoteRider] = [] {
        didSet { let now = riders.map { Envelope.Peer(peer: $0.id, card: $0.card) }; if now != roster { roster = now } }
    }
    public private(set) var plan = RoomPlan()
    public private(set) var code = ""
    /// Round trip to the relay, in ms.
    public private(set) var ping: Double?
    @ObservationIgnored public var onSay: ((RiderCard, String) -> Void)?
    @ObservationIgnored public var onPlan: ((RoomPlan) -> Void)?

    @ObservationIgnored private let transport: RideTransport
    @ObservationIgnored private let card: RiderCard
    @ObservationIgnored private let clock: () -> Double
    private struct Net {
        var offset = 0.0, samples: [(rtt: Double, offset: Double)] = []
        var sentAt = -1e12, nextPing = 0.0, retryAt: Double?, failures = 0, planIsMine = false
        var lastSent: RiderState?
    }
    @ObservationIgnored private var net = Net()

    /// Updates per second. Speed barely changes in 200 ms, so more would not be visible.
    static let rate = 5.0

    /// - Parameter clock: local time in ms.
    public init(transport: RideTransport, card: RiderCard, clock: @escaping () -> Double = { Date.now.timeIntervalSince1970 * 1000 }) {
        self.transport = transport; self.card = card; self.clock = clock
        transport.onEvent = { [weak self] in self?.handle($0) }
    }

    /// The relay's clock, which everyone in the room shares.
    public var roomTime: Double { clock() + net.offset }

    public func join(_ code: String) { self.code = code; status = .joining; net.failures = 0; net.samples = []; transport.open(room: code, card: card) }
    public func leave() { status = .idle; net.retryAt = nil; riders = []; transport.close() }
    public func setPlan(_ p: RoomPlan) { plan = p; net.planIsMine = true; if status == .riding { transport.send(plan: p) } }
    public func say(_ s: String) { transport.say(s) }

    /// Call every frame.
    public func tick(_ dt: Double, me: RiderState) {
        let now = clock()
        if let r = net.retryAt, now >= r { net.retryAt = nil; transport.open(room: code, card: card) }
        if status == .riding {
            // Send early when effort changes sharply, so a friend sees an attack at once.
            let jump = net.lastSent.map { abs($0.power - me.power) > 60 } ?? false
            if now - net.sentAt >= (jump ? 80 : 1000 / Self.rate) { net.sentAt = now; var s = me; s.time = Self.wrap(roomTime); net.lastSent = s; transport.send(s) }
            if now >= net.nextPing { net.nextPing = now + (net.samples.count < 5 ? 400 : 5000); transport.checkClock() }
        }
        for i in riders.indices { advance(&riders[i], dt, now) }
    }

    private static func wrap(_ ms: Double) -> UInt32 { UInt32(truncatingIfNeeded: Int64(ms)) }
    /// Milliseconds since a wrapped relay time.
    private func age(_ t: UInt32) -> Double { Double(Int32(bitPattern: Self.wrap(roomTime) &- t)) }

    private func target(_ s: RiderState) -> Double { s.isPaused ? s.distance : s.distance + s.speed * min(max(age(s.time) / 1000, 0), 3) }
    private func advance(_ r: inout RemoteRider, _ dt: Double, _ now: Double) {
        guard let s = r.latest else { return }
        r.silence = (now - r.heardAt) / 1000
        // Predict from the last report, and let the correction fade instead of jumping.
        r.error *= exp(-dt / 0.35)
        r.distance = target(s) + r.error
        r.lane += (s.lane - r.lane) * min(1, dt * 3)
    }

    private func handle(_ e: TransportEvent) {
        let now = clock()
        switch e {
        case .joined(_, let others, let p):
            status = .riding; net.failures = 0; net.sentAt = -1e12; net.nextPing = 0
            let old = Dictionary(riders.map { ($0.card.id, $0) }, uniquingKeysWith: { a, _ in a })
            riders = others.map { o in var r = RemoteRider(id: o.peer, card: o.card); if let k = old[o.card.id] { r.latest = k.latest; r.distance = k.distance; r.lane = k.lane; r.heardAt = k.heardAt }; return r }
            // Whoever arrives in an empty room brings the plan. Everyone else takes the room's.
            if let p { net.planIsMine = false; plan = p; onPlan?(p) } else if net.planIsMine { transport.send(plan: plan) }
        case .arrived(let p): riders.removeAll { $0.id == p.peer || $0.card.id == p.card.id }; riders.append(.init(id: p.peer, card: p.card))
        case .left(let id): riders.removeAll { $0.id == id }
        case .plan(let p): net.planIsMine = false; plan = p; onPlan?(p)
        case .said(let id, let s): if let r = riders.first(where: { $0.id == id }) { onSay?(r.card, s) }
        case .state(let id, let s):
            guard let i = riders.firstIndex(where: { $0.id == id }) else { return }
            if let l = riders[i].latest, Int32(bitPattern: s.time &- l.time) < 0 { return } // Out of order.
            // Compare the old and new predictions for this same moment, not for the last frame drawn.
            let first = riders[i].latest == nil, drawn = riders[i].latest.map { target($0) + riders[i].error } ?? 0
            riders[i].latest = s; riders[i].heardAt = now; riders[i].silence = 0
            let e = drawn - target(s)
            riders[i].error = first || abs(e) > 80 ? 0 : e
            riders[i].distance = target(s) + riders[i].error
            if first { riders[i].lane = s.lane }
        case .clock(let sent, let relay, let received):
            net.samples.append((received - sent, relay - (sent + received) / 2)); if net.samples.count > 20 { net.samples.removeFirst() }
            // The quickest exchange had the least waiting in it, so it has the best clock.
            if let best = net.samples.min(by: { $0.rtt < $1.rtt }) {
                let before = riders.map { $0.latest.map(target) }
                net.offset = best.offset
                // A better clock moves everyone a little. Fade that in too.
                for i in riders.indices { if let b = before[i], let s = riders[i].latest { riders[i].error += b - target(s) } }
                ping = net.samples.last?.rtt }
        case .closed(let why, let retry):
            guard status != .idle else { return }
            if retry { status = .reconnecting; net.retryAt = now + min(500 * pow(2, Double(net.failures)), 8000); net.failures += 1 } else { status = .ended(why) }
        }
    }
}
