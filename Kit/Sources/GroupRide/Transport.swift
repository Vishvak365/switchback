import Foundation

public enum TransportEvent: Sendable {
    case joined(me: Int, others: [Envelope.Peer], plan: RoomPlan?)
    case arrived(Envelope.Peer)
    case left(Int)
    case state(Int, RiderState)
    case plan(RoomPlan)
    case said(Int, String)
    /// Round trip of a clock check: local send time, relay time, local receive time, in ms.
    case clock(sent: Double, relay: Double, received: Double)
    case closed(reason: String, retry: Bool)
}

/// The only thing the rest of the app knows about networking. To move to another
/// backend, write one of these.
@MainActor public protocol RideTransport: AnyObject {
    var onEvent: ((TransportEvent) -> Void)? { get set }
    func open(room: String, card: RiderCard)
    func send(_ s: RiderState)
    func send(plan: RoomPlan)
    func say(_ text: String)
    func checkClock()
    func close()
}

/// Talks to any relay that speaks docs/protocol.md: this package's own, or the Worker in server/.
@MainActor public final class WebSocketTransport: RideTransport {
    public var onEvent: ((TransportEvent) -> Void)?
    private let base: URL
    private var task: URLSessionWebSocketTask?
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 15; c.waitsForConnectivity = false; return URLSession(configuration: c)
    }()
    /// - Parameter base: for example ws://192.168.1.20:4871 or wss://ride.example.workers.dev
    public init(base: URL) { self.base = base }
    public static var nowMs: Double { Date.now.timeIntervalSince1970 * 1000 }

    public func open(room: String, card: RiderCard) {
        task?.cancel(); task = nil
        // Anything but these two kinds of address stops the whole app inside URLSession.
        guard ["ws", "wss"].contains(base.scheme?.lowercased() ?? ""), !(base.host() ?? "").isEmpty else { onEvent?(.closed(reason: "That address can't be used. It has to start with ws:// or wss://.", retry: false)); return }
        let t = Self.session.webSocketTask(with: base.appending(path: "room/\(room)")); task = t
        t.maximumMessageSize = 2 << 20; t.resume(); listen(t)
        var e = Envelope("hello"); e.v = Envelope.version; e.room = room; e.card = card; send(e)
    }
    public func close() { let t = task; task = nil; t?.cancel(with: .goingAway, reason: nil) }
    public func send(_ s: RiderState) { task?.send(.data(s.data)) { _ in } }
    public func send(plan: RoomPlan) { var e = Envelope("plan"); e.plan = plan; send(e) }
    public func say(_ text: String) { var e = Envelope("say"); e.say = text; send(e) }
    public func checkClock() { var e = Envelope("ping"); e.sent = Self.nowMs; send(e) }
    private func send(_ e: Envelope) { task?.send(.string(String(decoding: e.data, as: UTF8.self))) { _ in } }

    private func listen(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] r in
            let at = Self.nowMsNonisolated()
            Task { @MainActor in
                guard let self, self.task === t else { return }
                switch r {
                case .success(.data(let d)):
                    if d.count >= 2, let s = RiderState(d.dropFirst(2)) { self.onEvent?(.state(Int(d[d.startIndex]) | Int(d[d.startIndex + 1]) << 8, s)) }
                case .success(.string(let s)): if let e = Envelope(Data(s.utf8)) { self.handle(e, at) }
                case .success: break
                case .failure(let err):
                    self.task = nil; self.onEvent?(.closed(reason: err.localizedDescription, retry: true)); return
                }
                self.listen(t)
            }
        }
    }
    private nonisolated static func nowMsNonisolated() -> Double { Date.now.timeIntervalSince1970 * 1000 }
    private func handle(_ e: Envelope, _ at: Double) {
        switch e.t {
        case "welcome": if let p = e.peer { onEvent?(.joined(me: p, others: e.peers ?? [], plan: e.plan)) }
        case "join": if let p = e.peer, let c = e.card { onEvent?(.arrived(.init(peer: p, card: c))) }
        case "leave": if let p = e.peer { onEvent?(.left(p)) }
        case "plan": if let p = e.plan { onEvent?(.plan(p)) }
        case "say": if let p = e.peer, let s = e.say { onEvent?(.said(p, String(s.prefix(200)))) }
        case "pong": if let s = e.sent, let n = e.now { onEvent?(.clock(sent: s, relay: n, received: at)) }
        case "refused": close(); onEvent?(.closed(reason: e.why ?? "The room refused the connection.", retry: false))
        default: break
        }
    }
}
