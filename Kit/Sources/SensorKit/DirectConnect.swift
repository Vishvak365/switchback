import Foundation
import Network

/// Message framing for Direct Connect, the protocol trainers use over Wi-Fi and
/// Ethernet: a six-byte header with a big-endian length, then a GATT-like body.
public enum DirectConnectFrame {
    public enum Kind: UInt8, Sendable { case services = 1, characteristics, read, write, enableNotifications, notification }
    public struct Message: Equatable, Sendable { public var kind: UInt8; public var sequence: UInt8; public var status: UInt8; public var body: Data }

    public static func encode(_ k: Kind, sequence: UInt8, status: UInt8 = 0, body: Data = Data()) -> Data {
        Data([1, k.rawValue, sequence, status, UInt8(truncatingIfNeeded: body.count >> 8), UInt8(truncatingIfNeeded: body.count)]) + body
    }
    /// Removes and returns every complete message; partial ones wait for more bytes.
    public static func drain(_ buffer: inout Data) -> [Message] {
        var out: [Message] = []
        while buffer.count >= 6 {
            let b = [UInt8](buffer.prefix(6)), n = Int(b[4]) << 8 | Int(b[5])
            guard buffer.count >= 6 + n else { break }
            out.append(.init(kind: b[1], sequence: b[2], status: b[3], body: Data(buffer.dropFirst(6).prefix(n))))
            buffer = Data(buffer.dropFirst(6 + n))
        }
        return out
    }
    public static func bytes(_ uuid: String) -> Data {
        let full = uuid.count == 4 ? "0000\(uuid)-0000-1000-8000-00805f9b34fb" : uuid
        let h = full.filter { $0 != "-" }.map { UInt8(String($0), radix: 16) ?? 0 }
        return Data(stride(from: 0, to: h.count - 1, by: 2).map { h[$0] << 4 | h[$0 + 1] })
    }
    public static func uuid(_ d: Data) -> String {
        let h = d.map { String(format: "%02x", $0) }.joined()
        guard h.count == 32 else { return h }
        let c = Array(h); func s(_ a: Int, _ b: Int) -> String { String(c[a..<b]) }
        return GATT.normalize("\(s(0, 8))-\(s(8, 12))-\(s(12, 16))-\(s(16, 20))-\(s(20, 32))")
    }
}

@MainActor public final class DirectConnectLink: GATTLink {
    public let id: String, name: String
    public let isWireless = false
    public var onReady: (([String: Set<String>]) -> Void)?
    public var onValue: ((String, Data) -> Void)?
    public var onDisconnect: ((String?) -> Void)?
    private let endpoint: NWEndpoint
    private var connection: NWConnection?
    private var buffer = Data(), sequence: UInt8 = 0
    private var pending: [String] = [], found: [String: Set<String>] = [:]

    public init(name: String, endpoint: NWEndpoint) { self.name = name; self.endpoint = endpoint; id = "dircon:\(name)" }

    public func connect() {
        let tcp = NWProtocolTCP.Options(); tcp.noDelay = true; tcp.enableKeepalive = true; tcp.keepaliveIdle = 5
        let c = NWConnection(to: endpoint, using: NWParameters(tls: nil, tcp: tcp))
        connection = c; buffer = Data(); found = [:]
        c.stateUpdateHandler = { [weak self] s in
            Task { @MainActor in
                guard let self, self.connection === c else { return }
                switch s {
                case .ready: self.send(.services)
                case .failed(let e): self.drop(e.localizedDescription)
                case .cancelled: break
                default: break
                }
            }
        }
        receive(c); c.start(queue: .main)
    }
    public func disconnect() { connection?.cancel(); connection = nil }
    public func write(_ data: Data, to ch: String, withResponse: Bool) { send(.write, DirectConnectFrame.bytes(ch) + data) }

    private func drop(_ why: String?) { guard connection != nil else { return }; disconnect(); onDisconnect?(why) }
    private func send(_ k: DirectConnectFrame.Kind, _ body: Data = Data()) {
        sequence &+= 1
        connection?.send(content: DirectConnectFrame.encode(k, sequence: sequence, body: body), completion: .contentProcessed { _ in })
    }
    private func receive(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] d, _, done, err in
            Task { @MainActor in
                guard let self, self.connection === c else { return }
                if let d { self.buffer.append(d); for m in DirectConnectFrame.drain(&self.buffer) { self.handle(m) } }
                if done || err != nil { self.drop(err?.localizedDescription) } else { self.receive(c) }
            }
        }
    }
    private func handle(_ m: DirectConnectFrame.Message) {
        let b = m.body
        switch DirectConnectFrame.Kind(rawValue: m.kind) {
        case .services:
            pending = stride(from: 0, to: b.count - 15, by: 16).map { DirectConnectFrame.uuid(b.dropFirst($0).prefix(16)) }
            if pending.isEmpty { onReady?([:]) } else { pending.forEach { send(.characteristics, DirectConnectFrame.bytes($0)) } }
        case .characteristics:
            guard b.count >= 16 else { return }
            let s = DirectConnectFrame.uuid(b.prefix(16))
            for i in stride(from: 16, to: b.count - 16, by: 17) {
                let c = DirectConnectFrame.uuid(b.dropFirst(i).prefix(16)), props = b.dropFirst(i + 16).first ?? 0
                found[s, default: []].insert(c)
                if props & 0x0C != 0 { send(.enableNotifications, DirectConnectFrame.bytes(c) + Data([1])) }
            }
            pending.removeAll { $0 == s }
            if pending.isEmpty { onReady?(found) }
        case .notification, .read:
            guard b.count >= 16, m.status == 0 else { return }
            onValue?(DirectConnectFrame.uuid(b.prefix(16)), Data(b.dropFirst(16)))
        default: break
        }
    }
}
