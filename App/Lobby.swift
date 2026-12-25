import GroupRide
import RideCore
import SwiftUI

/// Riding together: one makes a room, the other types the invite. Works on the same Wi-Fi with nothing else, or anywhere through a relay you host.
@MainActor @Observable final class Lobby {
    let app: AppModel; private(set) var session: GroupSession?; private(set) var invite = ""; var problem: String?; private(set) var isHost = false; @ObservationIgnored private var server: RelayServer?; @ObservationIgnored private var clock: Timer?
    init(_ a: AppModel) { app = a }
    func host(code fixed: String? = nil, localOnly: Bool = false) async {
        problem = nil; let code = fixed ?? RoomCode.make(); isHost = true
        if let u = URL(string: app.prefs.relay), ["ws", "wss"].contains(u.scheme ?? ""), u.host() != nil { open(u, code); invite = "\(code)@\(app.prefs.relay)"; return }
        do { let s = RelayServer(), port = try await s.start(port: 4871, advertise: nil, localOnly: localOnly); server = s; guard let u = URL(string: "ws://127.0.0.1:\(port)") else { return }; open(u, code); invite = "\(code)@\(Net.address() ?? "this-mac.local"):\(port)" } catch { problem = "The room couldn't be opened: \(error.localizedDescription)" }
    }
    func join(_ text: String) { problem = nil; isHost = false; let p = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@", maxSplits: 1).map(String.init); guard p.count == 2, let code = RoomCode.clean(p[0]), let u = URL(string: p[1].contains("://") ? p[1] : "ws://" + p[1]), u.host() != nil, ["ws", "wss"].contains(u.scheme ?? "") else { problem = "That doesn't look like an invite. It has the form ABC234@192.168.1.20:4871."; return }; invite = text; open(u, code) }
    private func open(_ u: URL, _ code: String) {
        let s = GroupSession(transport: WebSocketTransport(base: u), card: RiderCard(id: app.riderID, profile: app.profile)); session = s; s.onPlan = { [weak self] p in self?.planned(p) }
        s.onSay = { [weak self] c, t in self?.heard(c, t) }; s.join(code); clock?.invalidate(); clock = .scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in Task { @MainActor in guard let self, self.app.ride == nil else { return }; if self.session?.status == .idle { self.close(); return }; self.session?.tick(0.25, me: .init(distance: 0, speed: 0, power: 0, isPaused: true)) } }
        let w = app.thisWeek; Task { try? await Task.sleep(for: .seconds(1.5)); s.say("wk|\(Int(w.start.timeIntervalSince1970))|\(Int(w.seconds))|\(Int(w.ascent))|\(w.days)|\(Int(w.punch * 1000))|\(w.control.map { Int($0 * 1000) } ?? -1)") }
    }
    /// Sends everyone off together.
    func go(_ p: RidePlan) { guard let s = session else { return }; s.setPlan(RoomPlan(routeID: p.route.id, workout: p.workout, startAt: s.roomTime + 4000, rules: "together", season: p.route.isReal ? p.season.rawValue : nil, hour: p.route.isReal ? p.hour : nil)); begin(p) }
    private func planned(_ p: RoomPlan) { if let r = app.ride { if r.plan.route.id != p.routeID { r.post(.init(title: "Your friend picked another road", detail: "Finish this ride to join it.")) }; return } // The room repeats its plan after every lost connection. The ride under way stays.
        guard !isHost, let r = app.route(p.routeID) else { if !isHost { problem = "Your friend picked a road that isn't on this device." }; return }; var q = RidePlan(route: r, workout: p.workout, bunch: false, ghost: false); if r.isReal { q.season = p.season.flatMap(Season.init) ?? r.greatDay ?? Season.now().season; q.hour = p.hour.flatMap { (0...24).contains($0) ? $0 : nil } ?? Season.now().hour }; begin(q) }
    private func begin(_ p: RidePlan) { var p = p; p.bunch = false; app.start(p, group: session) }
    /// Friends swap week totals when they meet, so the duel goes on offline.
    private func heard(_ c: RiderCard, _ t: String) { let f = t.split(separator: "|", omittingEmptySubsequences: false).map(String.init); if f.count == 7, f[0] == "wk", let v = Optional(f.dropFirst().compactMap(Double.init)), v.count == 6 { var w = WeekSummary(start: Date(timeIntervalSince1970: v[0])); w.seconds = min(max(v[1], 0), 604_800); w.ascent = max(v[2], 0); w.days = Int(min(max(v[3], 0), 7)); w.punch = min(max(v[4] / 1000, 0), 3); w.control = v[5] < 0 ? nil : min(v[5] / 1000, 1); app.prefs.friend = .init(name: String(c.name.prefix(24)), week: w) } else if let r = app.ride { r.post(.init(title: String(t.prefix(80)), detail: "", speaker: c.name)) } }
    func close() { session?.leave(); session = nil; server?.stop(); server = nil; clock?.invalidate(); invite = "" }
}
enum Net { static func address() -> String? { var first: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&first) == 0 else { return nil }; defer { freeifaddrs(first) }; var p = first; while let i = p { p = i.pointee.ifa_next; guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), String(cString: i.pointee.ifa_name).hasPrefix("en"), i.pointee.ifa_flags & UInt32(IFF_UP) != 0 else { continue }; var h = [CChar](repeating: 0, count: 64); if getnameinfo(a, socklen_t(a.pointee.sa_len), &h, 64, nil, 0, NI_NUMERICHOST) == 0 { return String(cString: h) } }; return nil } }
struct LobbyView: View { @Bindable var lobby: Lobby; let plan: RidePlan; let close: () -> Void; @State private var text = ""
    var body: some View { VStack(alignment: .leading, spacing: 18) { HStack { Text("Ride with a friend").font(.title(26)); Spacer(); Button("Close", action: close).buttonStyle(PlainPlate()) }
        if let s = lobby.session { if lobby.isHost { Text("Send your friend this invite").font(.label(14)).foregroundStyle(Ink.dim); HStack { Text(lobby.invite).font(.figure(22)).textSelection(.enabled).lineLimit(1).minimumScaleFactor(0.6); ShareLink(item: lobby.invite) { Text("Share") }.buttonStyle(PlainPlate()) } }
            VStack(alignment: .leading, spacing: 8) { Text(lobby.app.profile.name + " (you)"); ForEach(s.riders) { r in Text(r.card.name) }; if s.riders.isEmpty { Text(state(s.status)).foregroundStyle(Ink.dim) } }.font(.label(16, .semibold))
            if lobby.isHost { Text("You ride \(plan.route.name)\(plan.workout.map { ", \($0.name)" } ?? ""). Each of you gets your own watts, and nobody is dropped: whoever falls behind is pulled back up. Only watts and heart rate are honest effort, and those are never touched.").font(.label(14)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true); Button("Start together") { lobby.go(plan) }.buttonStyle(MainButton()).disabled(s.riders.isEmpty).opacity(s.riders.isEmpty ? 0.4 : 1) } else { Text("The ride starts when your friend presses start.").font(.label(14)).foregroundStyle(Ink.dim) }
            Button("Leave the room") { lobby.close() }.buttonStyle(PlainPlate())
        } else { Button("Make a room") { Task { await lobby.host() } }.buttonStyle(MainButton()); HStack { TextField("Paste an invite", text: $text).textFieldStyle(.plain).font(.figure(18)).padding(10).background(Ink.raised).autocorrectionDisabled(); Button("Join") { lobby.join(text) }.buttonStyle(PlainPlate()) }; Text("On the same Wi-Fi this works as it is. From two homes, add a relay address in Settings first.").font(.label(13)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true) }
        if let p = lobby.problem { Text(p).font(.label(14)).foregroundStyle(Ink.heart).fixedSize(horizontal: false, vertical: true) } }.padding(26).frame(maxWidth: 540).background(Ink.plate).foregroundStyle(Ink.chalk) }
    private func state(_ s: GroupSession.Status) -> String { switch s { case .joining: "Opening the room"; case .reconnecting: "Reconnecting"; case .ended(let w): w; default: "Waiting for your friend" } }
}
