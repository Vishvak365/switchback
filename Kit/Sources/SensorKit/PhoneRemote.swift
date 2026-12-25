import Foundation
import Network

/// Turns any phone on the same Wi-Fi into a shifter. The app shows a QR code; the phone opens a page served from here. No app to install, nothing leaves the house.
/// The address holds a random key that changes every launch, and requests without it get nothing.
public final class PhoneRemote: @unchecked Sendable {
    public enum Press: String, Sendable, CaseIterable { case up, down, harder, easier, mode, skip, lap, pause, wave }
    public struct Status: Codable, Equatable, Sendable { public var gear: String, watts: Int, heart: Int?, target: Int?, mode: String, step: String?; public init(gear: String, watts: Int, heart: Int?, target: Int?, mode: String, step: String?) { self.gear = gear; self.watts = watts; self.heart = heart; self.target = target; self.mode = mode; self.step = step } }
    public let key: String; public var onPress: (@Sendable (Press) -> Void)?
    private let queue = DispatchQueue(label: "phone-remote"); private var listener: NWListener?, status: Status?
    public init() { key = (0..<16).map { _ in String("abcdefghjkmnpqrstuvwxyz23456789".randomElement()!) }.joined() }
    public func set(_ s: Status) { queue.async { self.status = s } }
    public func start(port: UInt16 = 0) async throws -> UInt16 {
        let p = NWParameters.tcp; p.allowLocalEndpointReuse = true; let l = try NWListener(using: p, on: port == 0 ? .any : NWEndpoint.Port(rawValue: port)!); listener = l
        l.newConnectionHandler = { [weak self] c in guard let self else { return }; c.start(queue: self.queue); self.read(c, Data()) }
        return try await withCheckedThrowingContinuation { k in var done = false; l.stateUpdateHandler = { s in guard !done else { return }; switch s { case .ready: done = true; k.resume(returning: l.port?.rawValue ?? port); case .failed(let e): done = true; k.resume(throwing: e); case .cancelled: done = true; k.resume(throwing: CancellationError()); default: break } }; l.start(queue: queue) }
    }
    public func stop() { listener?.cancel(); listener = nil }
    /// The address to put in the QR code: this machine on the local network.
    public func url(port: UInt16) -> URL? { Self.localAddress().flatMap { URL(string: "http://\($0):\(port)/\(key)") } }
    static func localAddress() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&first) == 0 else { return nil }; defer { freeifaddrs(first) }; var found: [(String, String)] = []; var p = first
        while let i = p { defer { p = i.pointee.ifa_next }; guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), i.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0, i.pointee.ifa_flags & UInt32(IFF_UP) != 0 else { continue }; var h = [CChar](repeating: 0, count: Int(NI_MAXHOST)); if getnameinfo(a, socklen_t(a.pointee.sa_len), &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST) == 0 { found.append((String(cString: i.pointee.ifa_name), String(cString: h))) } }
        return (found.filter { $0.0.hasPrefix("en") }.sorted { $0.0 < $1.0 }.first ?? found.first)?.1
    }
    private func read(_ c: NWConnection, _ sofar: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] d, _, end, err in guard let self else { return }; let all = sofar + (d ?? Data()); if all.range(of: Data("\r\n\r\n".utf8)) != nil { self.answer(c, all) } else if end || err != nil || all.count > 16384 { c.cancel() } else { self.read(c, all) } }
    }
    private func answer(_ c: NWConnection, _ d: Data) {
        let line = String(decoding: d.prefix(400), as: UTF8.self).split(separator: "\r\n").first?.split(separator: " ") ?? [], method = line.first ?? "", path = (line.count > 1 ? line[1] : "").split(separator: "/").map(String.init); var code = "404 Not Found", type = "text/plain", body = Data()
        if let k = path.first, k == key {
            if path.count == 1, method == "GET" { code = "200 OK"; type = "text/html; charset=utf-8"; body = Data(Self.page.utf8) }
            else if path.count == 2, path[1] == "status", method == "GET" { code = "200 OK"; type = "application/json"; body = (try? JSONEncoder().encode(status)) ?? Data("null".utf8) }
            else if path.count == 3, path[1] == "press", method == "POST", let p = Press(rawValue: path[2]) { code = "204 No Content"; onPress?(p) }
        }
        let h = "HTTP/1.1 \(code)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'\r\nConnection: close\r\n\r\n"
        c.send(content: Data(h.utf8) + body, completion: .contentProcessed { _ in c.cancel() })
    }
    static let page = """
    <!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover,user-scalable=no"><meta name="apple-mobile-web-app-capable" content="yes"><title>Shifter</title>
    <style>*{box-sizing:border-box;-webkit-tap-highlight-color:transparent;touch-action:manipulation;user-select:none;-webkit-user-select:none}body{margin:0;height:100dvh;background:#101416;color:#f4f1ea;font:600 17px -apple-system,system-ui,sans-serif;display:grid;grid-template-rows:auto 1fr 1fr auto;gap:10px;padding:max(14px,env(safe-area-inset-top)) 14px max(14px,env(safe-area-inset-bottom))}
    header{display:flex;justify-content:space-between;align-items:baseline;font-variant-numeric:tabular-nums}#g{font-size:34px}#w{font-size:22px;color:#ffc24a}#s{color:#a5b0b3;font-weight:500}button{border:0;border-radius:22px;color:inherit;font:inherit;background:#1f272a}button:active{background:#ffc24a;color:#101416}.b{font-size:30px}.r{display:grid;grid-template-columns:repeat(4,1fr);gap:10px}.r button{height:62px;border-radius:16px;font-size:15px}</style>
    <header><span id="g">–</span><span id="s"></span><span id="w"></span></header><button class="b" id="up" data-p="up">Harder gear</button><button class="b" id="down" data-p="down">Easier gear</button><div class="r"><button data-p="mode" id="m">Mode</button><button data-p="skip">Skip</button><button data-p="lap">Lap</button><button data-p="pause">Pause</button></div>
    <script>const b=location.pathname.replace(/\\/$/,'');let erg=false;document.querySelectorAll('button').forEach(e=>e.addEventListener('pointerdown',()=>{let p=e.dataset.p;if(erg&&p=='up')p='harder';if(erg&&p=='down')p='easier';fetch(b+'/press/'+p,{method:'POST'}).catch(()=>{});navigator.vibrate&&navigator.vibrate(12)}));
    async function t(){try{const s=await(await fetch(b+'/status')).json();if(s){erg=s.mode=='erg';g.textContent=erg?(s.target?s.target+' W':'ERG'):s.gear;w.textContent=s.watts+' W'+(s.heart?'  '+s.heart+' bpm':'');document.getElementById('s').textContent=s.step||'';up.textContent=erg?'+5 watts':'Harder gear';down.textContent=erg?'−5 watts':'Easier gear';m.textContent=erg?'Feel the road':'Hold watts'}}catch(e){document.getElementById('s').textContent='Not connected'}setTimeout(t,500)}t();
    let l;async function k(){try{l=await navigator.wakeLock.request('screen')}catch(e){}}document.addEventListener('pointerdown',k,{once:true})</script></html>
    """
}
