import Testing
import Foundation
import RideCore
@testable import GroupRide

func card(_ n: String) -> RiderCard { var p = RiderProfile(); p.name = n; return RiderCard(id: n, profile: p) }

/// Two or more people joined through a relay in memory, with delay, jitter and clocks that disagree.
@MainActor final class Net {
    var time = 1_790_000_000_000.0, room = RelayRoom<String>(), delay = 60.0, jitter = 0.0
    var wires: [String: Wire] = [:], queue: [(at: Double, run: () -> Void)] = [], rng = SplitMix64(seed: 3)
    func later(_ f: @escaping () -> Void) { queue.append((time + delay / 2 + Double.random(in: 0...1, using: &rng) * jitter, f)) }
    func out(_ o: [RelayRoom<String>.Out]) {
        for x in o { switch x {
        case .text(let k, let d): later { [self] in wires[k]?.text(d) }
        case .binary(let k, let d): later { [self] in wires[k]?.binary(d) }
        case .drop: break } }
    }
    func advance(_ ms: Double) { time += ms; let due = queue.filter { $0.at <= time }.sorted { $0.at < $1.at }; queue.removeAll { $0.at <= time }; due.forEach { $0.run() } }
}
@MainActor final class Wire: RideTransport {
    var onEvent: ((TransportEvent) -> Void)?; let net: Net; let skew: Double; var key = "", serial = 0, up = false
    init(_ n: Net, skew: Double = 0) { net = n; self.skew = skew }
    var clock: Double { net.time + skew }
    func open(room: String, card: RiderCard) { serial += 1; key = "\(card.id)#\(serial)"; up = true; net.wires[key] = self; var e = Envelope("hello"); e.v = 1; e.card = card; up(e.data) }
    private func up(_ d: Data) { let k = key; guard up else { return }; net.later { [net] in net.out(net.room.text(d, from: k, now: net.time)) } }
    func send(_ s: RiderState) { let k = key, d = s.data; guard up else { return }; net.later { [net] in net.out(net.room.binary(d, from: k, now: net.time)) } }
    func send(plan: RoomPlan) { var e = Envelope("plan"); e.plan = plan; up(e.data) }
    func say(_ t: String) { var e = Envelope("say"); e.say = t; up(e.data) }
    func checkClock() { var e = Envelope("ping"); e.sent = clock; up(e.data) }
    func close() { up = false; net.wires[key] = nil }
    func cut() { let k = key; close(); net.out(net.room.left(k)); onEvent?(.closed(reason: "cut", retry: true)) }
    func binary(_ d: Data) { onEvent?(.state(Int(d[0]) | Int(d[1]) << 8, RiderState(d.dropFirst(2))!)) }
    func text(_ d: Data) {
        let e = Envelope(d)!
        switch e.t {
        case "welcome": onEvent?(.joined(me: e.peer!, others: e.peers ?? [], plan: e.plan)); case "join": onEvent?(.arrived(.init(peer: e.peer!, card: e.card!))); case "leave": onEvent?(.left(e.peer!))
        case "plan": onEvent?(.plan(e.plan!)); case "say": onEvent?(.said(e.peer!, e.say!)); case "pong": onEvent?(.clock(sent: e.sent!, relay: e.now!, received: clock)); default: break }
    }
}

@MainActor struct GroupTests {
    @Test func stateSurvivesTheWire() {
        let s = RiderState(time: 4_000_000_000, distance: 12345.5, speed: 9.47, power: 168, heartRate: 146, cadence: 88, lane: -1.2, isPaused: true)
        #expect(s.data.count == RiderState.size); let b = RiderState(s.data)!
        #expect(b.time == s.time); #expect(b.distance == 12345.5); #expect(b.speed == 9.47); #expect(b.power == 168); #expect(b.heartRate == 146); #expect(abs(b.lane + 1.2) < 0.03); #expect(b.isPaused)
        #expect(RiderState(Data(count: 17)) == nil); #expect(RiderState(Data()) == nil)
    }
    /// Your friend must appear where they really are, not where they were when the packet left.
    @Test(arguments: [(40.0, 0.0), (150, 60), (400, 120)]) func positionsAgreeDespiteDelayAndWrongClocks(delay: Double, jitter: Double) {
        let n = Net(); n.delay = delay; n.jitter = jitter
        let wa = Wire(n, skew: 4321), wb = Wire(n, skew: -98_765)
        let a = GroupSession(transport: wa, card: card("ann"), clock: { wa.clock }), b = GroupSession(transport: wb, card: card("bo"), clock: { wb.clock })
        a.join("ABCDEF"); b.join("ABCDEF")
        var xa = 0.0, worst = 0.0, step = 0.0, last: Double?
        for i in 0..<(60 * 60) {
            n.advance(1000 / 60); let v = 9 + 2 * sin(Double(i) / 200); xa += v / 60
            a.tick(1 / 60, me: .init(distance: xa, speed: v, power: 200)); b.tick(1 / 60, me: .init(distance: 0, speed: 0, power: 0))
            if i > 600, let r = b.riders.first { worst = max(worst, abs(r.distance - xa)); if let l = last { step = max(step, abs(r.distance - l - v / 60)) }; last = r.distance }
        }
        #expect(worst < 1 + (delay + jitter) / 400, "off by \(worst) m"); #expect(step < 0.12, "jumped \(step) m in a frame")
    }
    @Test func lateJoinerGetsThePlanAndDropsHeal() {
        let n = Net(), wa = Wire(n), wb = Wire(n)
        let a = GroupSession(transport: wa, card: card("ann"), clock: { wa.clock }), b = GroupSession(transport: wb, card: card("bo"), clock: { wb.clock })
        func run(_ s: Double) { for _ in 0..<Int(s * 60) { n.advance(1000 / 60); for g in [a, b] { g.tick(1 / 60, me: .init(distance: 50, speed: 8, power: 150)) } } }
        a.setPlan(.init(routeID: "col-de-la-borne", workout: WorkoutLibrary.all[1], startAt: 5)); a.join("ABCDEF"); run(20); b.join("ABCDEF"); run(1)
        #expect(b.plan == a.plan); #expect(b.roster.map(\.card.name) == ["ann"]); #expect(a.roster.count == 1)
        var heard = ""; b.onSay = { heard = "\($0.name): \($1)" }; a.say("Nice pull"); run(0.3); #expect(heard == "ann: Nice pull")
        wa.cut(); run(0.1); #expect(a.status == .reconnecting); run(2); #expect(a.status == .riding); #expect(a.roster.count == 1); #expect(b.roster.count == 1)
        a.leave(); #expect(a.status == .idle)
    }
    @Test func codesAreForgivingButStrict() {
        for _ in 0..<200 { let c = RoomCode.make(); #expect(RoomCode.clean(" \(c.lowercased().prefix(3))-\(c.suffix(3)) ") == c) }
        #expect(RoomCode.clean("ABC10O") == nil); #expect(RoomCode.clean("ABC") == nil)
    }
    @Test func relayLimitsFloods() {
        var r = RelayRoom<String>(); func hi(_ n: String) -> Data { var e = Envelope("hello"); e.v = 1; e.card = card(n); return e.data }
        _ = r.text(hi("a"), from: "a", now: 0); _ = r.text(hi("b"), from: "b", now: 0)
        let s = RiderState(distance: 1, speed: 1, power: 1).data
        #expect((0..<500).reduce(0) { n, _ in n + r.binary(s, from: "a", now: 1).count } <= 40)
        #expect(r.text(Data("{\"t\":\"nonsense\"}".utf8), from: "b", now: 1).isEmpty); #expect(r.binary(Data(count: 3), from: "b", now: 1).isEmpty)
        var old = Envelope("hello"); old.v = 99; old.card = card("c"); #expect(r.text(old.data, from: "c", now: 2).last == .drop("c"))
    }
    /// Real sockets. Set RELAY_URL to run the same check against another relay, such as the Worker.
    @Test func overRealSockets() async throws {
        let server = RelayServer(); let port = try await server.start(localOnly: true); defer { server.stop() }
        let url = URL(string: ProcessInfo.processInfo.environment["RELAY_URL"] ?? "ws://127.0.0.1:\(port)")!
        let code = RoomCode.make(), a = GroupSession(transport: WebSocketTransport(base: url), card: card("ann")), b = GroupSession(transport: WebSocketTransport(base: url), card: card("bo"))
        a.setPlan(.init(routeID: "blackwood")); a.join(code)
        var x = 0.0
        func run(_ s: Double, until: () -> Bool = { false }) async throws { let end = Date.now + s; var t = Date.now; while Date.now < end, !until() { try await Task.sleep(for: .milliseconds(16)); let d = Date.now.timeIntervalSince(t); t = .now; x += 9 * d; a.tick(d, me: .init(distance: x, speed: 9, power: 210, heartRate: 150)); b.tick(d, me: .init(distance: 5, speed: 0, power: 0)) } }
        try await run(3) { a.status == .riding }; b.join(code); try await run(4) { b.riders.first?.latest != nil && a.riders.first?.latest != nil }; try await run(2.5)
        #expect(b.plan.routeID == "blackwood"); let r = try #require(b.riders.first)
        #expect(r.latest?.power == 210); #expect(abs(r.distance - x) < 1, "off by \(r.distance - x) m"); #expect((b.ping ?? 999) < 100)
        print("REAL off by \(r.distance - x) m, ping \(b.ping ?? -1) ms")
        a.leave(); try await run(2) { b.roster.isEmpty }; #expect(b.roster.isEmpty); b.leave()
    }
}

/// Whatever arrives from the other side, the ride here goes on.
@Suite @MainActor struct StrangerTests {
    @Test func anythingFromTheRoom() {
        final class Deaf: RideTransport { var onEvent: ((TransportEvent) -> Void)?; func open(room: String, card: RiderCard) {}; func send(_ s: RiderState) { _ = s.data }; func send(plan: RoomPlan) {}; func say(_ t: String) {}; func checkClock() {}; func close() {} }
        var g = SplitMix64(seed: 8), now = 1.79e12; let t = Deaf(), s = GroupSession(transport: t, card: card("me"), clock: { now }); s.join("ABC234"); let odd = [Double.nan, .infinity, -.infinity, 1e300, 0, -1, 5]; func o() -> Double { odd[Int(g.next() % 7)] }
        var plan = RoomPlan(); plan.startAt = .nan; #expect(Envelope({ var e = Envelope("plan"); e.plan = plan; return e }().data)?.t == "")
        for i in 0..<4000 { now += 40; let id = Int(g.next() % 5); switch g.next() % 8 { case 0: t.onEvent?(.joined(me: 1, others: [.init(peer: id, card: card("a")), .init(peer: id, card: card("a"))], plan: nil)); case 1: t.onEvent?(.arrived(.init(peer: id, card: card("b\(id)")))); case 2: t.onEvent?(.left(id)); case 3: t.onEvent?(.clock(sent: o(), relay: o(), received: o())); case 4: t.onEvent?(.closed(reason: "", retry: true)); case 5: t.onEvent?(.said(id, "x"))
            default: if let x = RiderState(Data([1] + (0..<16).map { _ in UInt8(truncatingIfNeeded: g.next()) })) { t.onEvent?(.state(id, x)) } }; s.tick(i % 90 == 0 ? .nan : 0.04, me: .init(distance: o(), speed: o(), power: o(), heartRate: o(), cadence: o(), lane: o())) }
    }
    @Test func noiseIntoTheRelay() { var r = RelayRoom<Int>(), g = SplitMix64(seed: 2), now = 0.0; let hello = { () -> Data in var e = Envelope("hello"); e.v = 1; e.card = card("x"); return e.data }(); for i in 0..<5000 { now += 30; var b = [UInt8](hello); for _ in 0..<Int(g.next() % 4) { b[Int(g.next() % UInt64(b.count))] = UInt8(truncatingIfNeeded: g.next()) }; _ = r.text(Data(b), from: i % 9, now: now); _ = r.binary(Data(b.prefix(17)), from: i % 9, now: now); if i % 7 == 0 { _ = r.left(i % 11) } } }
    /// URLSession stops the whole app when it is given any other kind of address.
    @Test func onlyRealAddressesAreOpened() throws { for a in ["http://x", "file:///etc", "ws:", "hello", "wss://"] { let t = WebSocketTransport(base: try #require(URL(string: a))); var why: String?; t.onEvent = { if case .closed(let w, let again) = $0, !again { why = w } }; t.open(room: "ABC234", card: card("a")); #expect(why != nil, "\(a)") } }
}
