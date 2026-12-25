import Foundation

/// The rules of a room, with no networking in them. The relay is deliberately simple:
/// it passes messages on, remembers the plan, and never computes anyone's position, so
/// it stays cheap and works the same on a laptop or a cloud worker.
///
/// server/room.mjs is the same logic in JavaScript. Change both.
public struct RelayRoom<Client: Hashable> {
    public enum Out: Equatable { case text(Client, Data), binary(Client, Data), drop(Client) }
    public static var capacity: Int { 50 }
    static var maxText: Int { 1 << 20 }
    static var messagesPerSecond: Double { 40 }

    private struct Member { var peer: Int; var card: RiderCard; var tokens: Double; var last: Double }
    private var members: [Client: Member] = [:]
    private var nextPeer = 1
    private var plan: RoomPlan?
    public init() {}
    public var isEmpty: Bool { members.isEmpty }
    public var count: Int { members.count }

    public mutating func text(_ d: Data, from c: Client, now: Double) -> [Out] {
        guard d.count <= Self.maxText, allow(c, now), let e = Envelope(d) else { return [] }
        if e.t == "hello" { return hello(e, c, now) }
        guard let m = members[c] else { return [] }
        switch e.t {
        case "ping": var r = Envelope("pong"); r.sent = e.sent; r.now = now; return [.text(c, r.data)]
        case "plan": guard let p = e.plan else { return [] }; plan = p; var r = Envelope("plan"); r.plan = p; return all(r.data, except: c)
        case "say": guard let s = e.say else { return [] }; var r = Envelope("say"); r.peer = m.peer; r.say = String(s.prefix(200)); return all(r.data, except: c)
        default: return []
        }
    }
    public mutating func binary(_ d: Data, from c: Client, now: Double) -> [Out] {
        guard d.count == RiderState.size, allow(c, now), let m = members[c] else { return [] }
        let out = Data([UInt8(m.peer & 255), UInt8(m.peer >> 8)]) + d
        return members.keys.filter { $0 != c }.map { .binary($0, out) }
    }
    public mutating func left(_ c: Client) -> [Out] {
        guard let m = members.removeValue(forKey: c) else { return [] }
        var r = Envelope("leave"); r.peer = m.peer; return all(r.data, except: c)
    }

    private mutating func hello(_ e: Envelope, _ c: Client, _ now: Double) -> [Out] {
        guard members[c] == nil, var card = e.card else { return [] }
        func refuse(_ why: String) -> [Out] { var r = Envelope("refused"); r.why = why; return [.text(c, r.data), .drop(c)] }
        guard e.v == Envelope.version else { return refuse("Your friend has a different version of the app. Update both and try again.") }
        card.name = String(card.name.prefix(24))
        var out: [Out] = []
        // The same person coming back after a drop replaces their old connection.
        if let old = members.first(where: { $0.value.card.id == card.id })?.key { out += left(old); out.append(.drop(old)) }
        guard members.count < Self.capacity else { return refuse("This room is full.") }
        let peer = nextPeer; nextPeer = nextPeer % 65_000 + 1
        var w = Envelope("welcome"); w.peer = peer; w.now = now; w.plan = plan
        w.peers = members.values.map { .init(peer: $0.peer, card: $0.card) }.sorted { $0.peer < $1.peer }
        out.append(.text(c, w.data))
        var j = Envelope("join"); j.peer = peer; j.card = card
        out += all(j.data, except: c)
        members[c] = Member(peer: peer, card: card, tokens: Self.messagesPerSecond, last: now)
        return out
    }
    private func all(_ d: Data, except c: Client) -> [Out] { members.keys.filter { $0 != c }.map { .text($0, d) } }
    /// Token bucket, so one broken client cannot flood the others.
    private mutating func allow(_ c: Client, _ now: Double) -> Bool {
        guard var m = members[c] else { return true }
        m.tokens = min(Self.messagesPerSecond, m.tokens + (now - m.last) / 1000 * Self.messagesPerSecond); m.last = now
        let ok = m.tokens >= 1; if ok { m.tokens -= 1 }
        members[c] = m; return ok
    }
}
