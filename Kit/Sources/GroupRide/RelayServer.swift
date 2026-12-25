import Foundation
import Network

/// A relay that runs inside the app, so two people on one network need no server, or
/// from the command line on any Mac.
public final class RelayServer: @unchecked Sendable {
    private final class Client { let c: NWConnection; var room: String?; var lastHeard = 0.0; init(_ c: NWConnection) { self.c = c } }
    private let queue = DispatchQueue(label: "relay")
    private var listener: NWListener?
    private var clients: [ObjectIdentifier: Client] = [:]
    private var rooms: [String: RelayRoom<ObjectIdentifier>] = [:]
    private var sweep: DispatchSourceTimer?
    public init() {}
    private var now: Double { Date.now.timeIntervalSince1970 * 1000 }

    /// - Parameters:
    ///   - port: 0 picks a free one.
    ///   - advertise: a room code to announce on the local network.
    ///   - localOnly: accept connections from this Mac only.
    /// - Returns: the port in use.
    public func start(port: UInt16 = 0, advertise: String? = nil, localOnly: Bool = false) async throws -> UInt16 {
        let ws = NWProtocolWebSocket.Options(); ws.autoReplyPing = true; ws.maximumMessageSize = 1 << 20
        let tcp = NWProtocolTCP.Options(); tcp.noDelay = true; tcp.enableKeepalive = true; tcp.keepaliveIdle = 10
        let p = NWParameters(tls: nil, tcp: tcp); p.defaultProtocolStack.applicationProtocols.insert(ws, at: 0); p.allowLocalEndpointReuse = true
        if localOnly { p.requiredInterfaceType = .loopback }
        let l = try NWListener(using: p, on: NWEndpoint.Port(rawValue: port) ?? .any)
        if let advertise { l.service = .init(name: "Switchback \(advertise)", type: "_switchback._tcp") }
        l.newConnectionHandler = { [weak self] in self?.accept($0) }
        listener = l
        let t = DispatchSource.makeTimerSource(queue: queue); t.schedule(deadline: .now() + 10, repeating: 10); t.setEventHandler { [weak self] in self?.dropSilent() }; t.resume(); sweep = t
        return try await withCheckedThrowingContinuation { k in
            @Sendable func finish(_ r: Result<UInt16, Error>) { l.stateUpdateHandler = nil; k.resume(with: r) }
            l.stateUpdateHandler = { s in
                switch s {
                case .ready: finish(.success(l.port?.rawValue ?? port))
                case .failed(let e): finish(.failure(e))
                case .cancelled: finish(.failure(CancellationError()))
                default: break
                }
            }
            l.start(queue: queue)
        }
    }
    public func stop() { queue.sync { sweep?.cancel(); listener?.cancel(); clients.values.forEach { $0.c.cancel() }; clients = [:]; rooms = [:] } }

    private func accept(_ c: NWConnection) {
        guard clients.count < 500 else { c.cancel(); return }
        let k = ObjectIdentifier(c), cl = Client(c); cl.lastHeard = now; clients[k] = cl
        c.stateUpdateHandler = { [weak self] s in
            switch s { case .failed, .cancelled: self?.gone(k); default: break }
        }
        c.start(queue: queue); receive(cl, k)
    }
    private func receive(_ cl: Client, _ k: ObjectIdentifier) {
        cl.c.receiveMessage { [weak self] d, ctx, _, err in
            guard let self, self.clients[k] != nil else { return }
            let m = ctx?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if err != nil || m?.opcode == .close || (d == nil && ctx?.isFinal == true) { cl.c.cancel(); self.gone(k); return }
            if let d {
                cl.lastHeard = self.now
                if cl.room == nil, m?.opcode == .text, let e = Envelope(d), e.t == "hello", let code = e.room.flatMap(RoomCode.clean) { cl.room = code }
                if let r = cl.room {
                    var room = self.rooms[r] ?? .init()
                    let out = m?.opcode == .binary ? room.binary(d, from: k, now: self.now) : room.text(d, from: k, now: self.now)
                    self.rooms[r] = room; self.deliver(out)
                }
            }
            self.receive(cl, k)
        }
    }
    private func deliver(_ out: [RelayRoom<ObjectIdentifier>.Out]) {
        for o in out {
            switch o {
            case .text(let k, let d): write(k, d, .text)
            case .binary(let k, let d): write(k, d, .binary)
            case .drop(let k): queue.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.clients[k]?.c.cancel() }
            }
        }
    }
    private func write(_ k: ObjectIdentifier, _ d: Data, _ op: NWProtocolWebSocket.Opcode) {
        clients[k]?.c.send(content: d, contentContext: .init(identifier: "m", metadata: [NWProtocolWebSocket.Metadata(opcode: op)]), completion: .contentProcessed { _ in })
    }
    private func gone(_ k: ObjectIdentifier) {
        guard let cl = clients.removeValue(forKey: k), let r = cl.room, var room = rooms[r] else { return }
        let out = room.left(k)
        rooms[r] = room.isEmpty ? nil : room; deliver(out)
    }
    /// A laptop that went to sleep does not say goodbye.
    private func dropSilent() { let t = now; for (k, c) in clients where t - c.lastHeard > 30_000 { c.c.cancel(); gone(k) } }
}
