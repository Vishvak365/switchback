import CoreImage.CIFilterBuiltins
import RideCore
import SwiftUI

struct RideView: View {
    enum Style: String, Codable, CaseIterable { case chase, director, side, front, drone
        var name: String { switch self { case .chase: "Behind you"; case .director: "Director"; case .side: "Motorbike"; case .front: "Front"; case .drone: "Drone" } } }
    @Bindable var ride: RideModel; @Environment(AppModel.self) private var app; @Environment(\.accessibilityReduceMotion) private var still
    @State private var panel: Panel?; @State private var ending = false; @State private var controls = !isFilming; @State private var wake = 0
    enum Panel { case view, phone }
    var body: some View {
        GeometryReader { g in let short = g.size.height < 480, small = g.size.width < 760 || short, s = min(max(g.size.width / 1440, 0.72), 1.5)
            ZStack { Stage(ride: ride).ignoresSafeArea()
                if !ride.hideHUD {
                    Callouts(ride: ride).allowsHitTesting(false)
                    VStack(spacing: 0) {
                        HStack(alignment: .top, spacing: 14) {
                            if !small { RoadPanel(ride: ride).frame(width: 236 * s) }
                            Spacer(minLength: 0); VStack(spacing: 10) { if ride.plan.workout != nil { WorkoutStrip(ride: ride, small: small, short: short) }; Banner(ride: ride) }.frame(maxWidth: short ? 330 : small ? .infinity : 520 * s); Spacer(minLength: 0)
                            if !small { VStack(alignment: .trailing, spacing: 10) { MapPanel(ride: ride).frame(width: 190 * s, height: 150 * s); if ride.neighbours.count > 1 { RiderList(ride: ride, narrow: s < 0.9) } }.frame(width: max(236 * s, 184), alignment: .trailing) }
                        }.padding(.horizontal, small ? 10 : 20).padding(.top, small ? 6 : 18)
                        Spacer(minLength: 0)
                        FoundCard(ride: ride).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, small ? 10 : 20).padding(.bottom, 12)
                        if controls { Controls(ride: ride, panel: $panel, ending: $ending).padding(.bottom, 10).transition(.opacity) }
                        if short { SlimCockpit(ride: ride) } else if small { SmallCockpit(ride: ride) } else { Cockpit(ride: ride, s: s) }
                    }
                }
                if let panel { PanelCard(ride: ride, panel: panel) { self.panel = nil }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, short ? 70 : small ? 210 : 190 * s) }
                if let t = ride.diskTrouble { Text("This disk can't be written to (\(t)). Your ride is safe in memory for now. Make some room before you finish.").font(.label(14, .semibold)).foregroundStyle(Ink.slate).padding(.horizontal, 14).padding(.vertical, 8).background(Ink.sign).clipShape(.rect(cornerRadius: 3)).frame(maxHeight: .infinity, alignment: .top).padding(.top, 4) }
                if ride.shown.paused || ending { PauseCard(ride: ride, ending: $ending) }
                if let f = ride.failure { VStack(spacing: 14) { Text("The road couldn't be drawn").font(.title(26)); Text(f).foregroundStyle(Ink.dim); Text("Your trainer, your numbers and the recording all work without it.").foregroundStyle(Ink.dim); HStack { Button("Ride on without it") { ride.rideOn() }.buttonStyle(MainButton()); Button("End ride") { app.finish(ride) }.buttonStyle(PlainPlate()) } }.padding(28).background(Ink.plate) }
            }
        }.foregroundStyle(Ink.chalk).background(Ink.slate)
        #if os(macOS)
        .onContinuousHover { _ in poke() }
        #endif
        .simultaneousGesture(TapGesture().onEnded { poke() }).task(id: wake) { try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled, panel == nil { withAnimation(still ? nil : .easeOut(duration: 0.3)) { controls = false } } }
        .focusable().focusEffectDisabled().onKeyPress { key($0) }
        .onFilm("panel") { v in withAnimation(.easeOut(duration: 0.4)) { panel = v == "phone" ? .phone : nil; controls = v == "controls" } }
        .onAppear { keepAwake(true) }.onDisappear { keepAwake(false) }
    }
    private func poke() { if !controls { withAnimation(.easeOut(duration: 0.15)) { controls = true } }; wake += 1 }
    private func key(_ k: KeyPress) -> KeyPress.Result {
        switch k.key { case .upArrow: ride.nudge(true); case .downArrow: ride.nudge(false); case .space: ride.togglePause(); case .rightArrow: ride.session.skipStep(); case .leftArrow: ride.session.previousStep(); case .escape: panel = nil; ending = true
        default: switch k.characters { case "e": ride.toggleMode(); case "v": let a = Style.allCases; ride.view = a[((a.firstIndex(of: ride.view) ?? 0) + 1) % a.count]; case "h": ride.hideHUD.toggle(); case "l": ride.session.markLap(); case "w": ride.wave(); default: return .ignored } }; poke(); return .handled }
}

/// Flat ink over the picture: dark enough to read on snow.
private struct Plate: ViewModifier { func body(content: Content) -> some View { content.background(Ink.slate.opacity(0.80)).clipShape(.rect(cornerRadius: 3)) } }
extension View { func plate() -> some View { modifier(Plate()) } }

/// The bar along the bottom: power leads, then heart, with the last ten minutes between them and the road.
private struct Cockpit: View { let ride: RideModel, s: CGFloat; @Environment(AppModel.self) private var app
    var body: some View { let v = ride.shown, u = app.profile.units, z = PowerZone.zone(watts: v.power, ftp: app.profile.ftp)
        HStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14 * s) {
                Rectangle().fill(Ink.zone(z)).frame(width: 10 * s)
                VStack(alignment: .leading, spacing: -7 * s) { HStack(alignment: .firstTextBaseline, spacing: 6 * s) { Text("\(Int(v.power.rounded()))").font(.figure(70 * s, .bold)).contentTransition(.identity); Text("W").font(.figure(24 * s)).foregroundStyle(Ink.dim) }; Text(under(v)).font(.label(14 * s, .semibold)).foregroundStyle(tint(v)).lineLimit(1) }
            }.frame(width: 226 * s, alignment: .leading)
            Figure(s: s, big: v.heart.map { "\(Int($0))" } ?? "–", unit: "bpm", note: heartNote(v), tint: v.heart == nil ? Ink.dim : Ink.heartZone(HeartRateZones(app.profile).zone(v.heart ?? 0))).frame(width: 128 * s, alignment: .leading)
            Figure(s: s, big: v.cadence.map { "\(Int($0))" } ?? "–", unit: "rpm", note: v.step?.cadence.map { "aim for \($0)" } ?? " ", tint: Ink.dim).frame(width: 112 * s, alignment: .leading)
            Trace(points: ride.trail, ftp: app.profile.ftp, rest: app.profile.restHR, max: app.profile.maxHR).padding(.vertical, 12 * s).padding(.trailing, 22 * s)
            Figure(s: s, big: Say.speed(v.speed, u), unit: u == .metric ? "km/h" : "mph", note: Say.km(v.distance, u), tint: Ink.dim).frame(width: 130 * s, alignment: .leading)
            Figure(s: s, big: String(format: "%.1f", v.grade).replacingOccurrences(of: "-", with: "−"), unit: "%", note: Say.height(v.height, u), tint: Ink.dim).frame(width: 116 * s, alignment: .leading)
            Figure(s: s, big: Say.clock(v.time), unit: "", note: v.mode == .erg ? "Holding watts" : "Gear \(v.gear)", tint: Ink.dim).frame(width: 128 * s, alignment: .leading)
        }.padding(.trailing, 6 * s).frame(height: 116 * s).frame(maxWidth: .infinity).background(Ink.slate.opacity(0.88)).overlay(alignment: .top) { Rectangle().fill(Ink.zone(z)).frame(height: 3) }.accessibilityElement(children: .combine)
    }
    private func under(_ v: RideModel.Shown) -> String { if !v.trainer { return "Trainer not connected" }; if v.ergPhase == .waiting, v.mode == .erg { return "Pedal and it eases back in" }; if v.ergPhase == .easing { return "Easing off, find your cadence" }; if let t = v.target { let d = v.power - t; return v.ergPhase == .ramping ? "Building to \(Int(t)) W" : abs(d) <= max(t * 0.05, 7) ? "On \(Int(t)) W" : "\(Int(t)) W, \(d > 0 ? "ease off" : "push on")" }; return PowerZone.zone(watts: v.power, ftp: app.profile.ftp).name }
    private func tint(_ v: RideModel.Shown) -> Color { guard let t = v.target, v.trainer else { return v.trainer ? Ink.dim : Ink.heart }; return abs(v.power - t) <= max(t * 0.05, 7) ? Ink.good : Ink.sign }
    private func heartNote(_ v: RideModel.Shown) -> String { if let x = v.signal, x != .good { return x == .missing ? "no signal, load held" : "odd signal, load held" }; if case .heartRate(let a, let b)? = v.step?.target { let z = HeartRateZones(app.profile); return "\(Int(z.bpm(reserve: a)))–\(Int(z.bpm(reserve: b)))" }; return v.heart.map { let z = HeartRateZones(app.profile).zone($0); return z == 0 ? "Below zone 1" : "Zone \(z)" } ?? "no strap" }
}
private struct Figure: View { var s: CGFloat, big: String, unit: String, note: String, tint: Color
    var body: some View { VStack(alignment: .leading, spacing: 0) { HStack(alignment: .firstTextBaseline, spacing: 4 * s) { Text(big).font(.figure(40 * s)); Text(unit).font(.figure(15 * s)).foregroundStyle(Ink.dim) }; Text(note).font(.label(13 * s, .semibold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7) } } }
/// Power as coloured bars, heart rate as a line over it.
struct Trace: View { var points: [(p: Double, h: Double?, t: Double?)], ftp: Double, rest: Double, max: Double
    var body: some View { Canvas { g, s in let v = points.suffix(300), n = Swift.max(v.count, 60), w = s.width / Double(n), top = Swift.max(ftp * 1.5, (v.map(\.p).max() ?? 0) * 1.08); func y(_ p: Double) -> Double { s.height * (1 - Swift.min(p / top, 1)) }
        g.fill(Path(CGRect(x: 0, y: y(ftp), width: s.width, height: 1)), with: .color(Ink.rule)); let x0 = s.width - Double(v.count) * w; var line = Path(), open = false, want = Path(), wo = false
        for (i, q) in v.enumerated() { let x = x0 + Double(i) * w; g.fill(Path(CGRect(x: x, y: y(q.p), width: w + 0.3, height: s.height - y(q.p))), with: .color(Ink.zone(.zone(watts: q.p, ftp: ftp)).opacity(0.72)))
            if let h = q.h { let yy = s.height * (1 - Swift.min(Swift.max((h - rest) / (max - rest), 0), 1) * 0.94); open ? line.addLine(to: .init(x: x, y: yy)) : line.move(to: .init(x: x, y: yy)); open = true } else { open = false }
            if let t = q.t { wo ? want.addLine(to: .init(x: x, y: y(t))) : want.move(to: .init(x: x, y: y(t))); wo = true } else { wo = false } }
        g.stroke(want, with: .color(Ink.chalk.opacity(0.85)), style: .init(lineWidth: 1.5, dash: [3, 3])); g.stroke(line, with: .color(Ink.slate.opacity(0.6)), lineWidth: 4.5); g.stroke(line, with: .color(Ink.heart), style: .init(lineWidth: 2.2, lineJoin: .round)) }.accessibilityLabel("Power and heart rate over the last five minutes") } }
private struct SmallCockpit: View { let ride: RideModel; @Environment(AppModel.self) private var app
    var body: some View { let v = ride.shown, u = app.profile.units, z = PowerZone.zone(watts: v.power, ftp: app.profile.ftp)
        VStack(spacing: 8) { HStack(alignment: .firstTextBaseline) { Text("\(Int(v.power.rounded()))").font(.figure(58, .bold)); Text(v.target.map { "of \(Int($0)) W" } ?? "W").font(.figure(18)).foregroundStyle(Ink.dim); Spacer(); Text(v.heart.map { "\(Int($0))" } ?? "–").font(.figure(40)).foregroundStyle(Ink.heart); Text("bpm").font(.figure(14)).foregroundStyle(Ink.dim) }
            Trace(points: ride.trail, ftp: app.profile.ftp, rest: app.profile.restHR, max: app.profile.maxHR).frame(height: 46)
            HStack { Text(v.cadence.map { "\(Int($0)) rpm" } ?? "– rpm"); Spacer(); Text("\(Say.speed(v.speed, u)) \(u == .metric ? "km/h" : "mph")"); Spacer(); Text(String(format: "%.1f %%", v.grade)); Spacer(); Text(Say.clock(v.time)) }.font(.figure(17)) }
        .padding(.horizontal, 16).padding(.vertical, 12).background(Ink.slate.opacity(0.88).ignoresSafeArea(edges: .bottom)).overlay(alignment: .top) { Rectangle().fill(Ink.zone(z)).frame(height: 3) } } }

/// One line, for a phone on its side.
private struct SlimCockpit: View { let ride: RideModel; @Environment(AppModel.self) private var app
    var body: some View { let v = ride.shown, u = app.profile.units, z = PowerZone.zone(watts: v.power, ftp: app.profile.ftp)
        HStack(alignment: .firstTextBaseline, spacing: 14) { pair("\(Int(v.power.rounded()))", v.target.map { "of \(Int($0)) W" } ?? "W", 40, .bold, Ink.chalk); pair(v.heart.map { "\(Int($0))" } ?? "–", "bpm", 30, .semibold, Ink.heart)
            Trace(points: ride.trail, ftp: app.profile.ftp, rest: app.profile.restHR, max: app.profile.maxHR).frame(height: 34).alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            pair(v.cadence.map { "\(Int($0))" } ?? "–", "rpm", 22, .semibold, Ink.chalk); pair(Say.speed(v.speed, u), u == .metric ? "km/h" : "mph", 22, .semibold, Ink.chalk); pair(String(format: "%.1f", v.grade).replacingOccurrences(of: "-", with: "−"), "%", 22, .semibold, Ink.chalk); Text(Say.clock(v.time)).font(.figure(22)) }
        .lineLimit(1).padding(.horizontal, 16).padding(.vertical, 6).background(Ink.slate.opacity(0.88).ignoresSafeArea(edges: [.bottom, .horizontal])).overlay(alignment: .top) { Rectangle().fill(Ink.zone(z)).frame(height: 3).ignoresSafeArea(edges: .horizontal) } }
    private func pair(_ a: String, _ b: String, _ size: CGFloat, _ w: Font.Weight, _ c: Color) -> some View { HStack(alignment: .firstTextBaseline, spacing: 4) { Text(a).font(.figure(size, w)).foregroundStyle(c); Text(b).font(.figure(14)).foregroundStyle(Ink.dim) }.fixedSize() } }

/// What now, how long, what next.
private struct WorkoutStrip: View { let ride: RideModel, small: Bool, short: Bool; @Environment(AppModel.self) private var app
    var body: some View { let v = ride.shown
        VStack(alignment: .leading, spacing: short ? 5 : 8) {
            if let st = v.step { HStack(alignment: .firstTextBaseline, spacing: 12) { Text(ask(st, v.target)).font(.figure(small ? 26 : 32, .bold)); if let c = st.cadence { Text("\(c) rpm").font(.figure(19)).foregroundStyle(Ink.dim) }; Spacer(); Text(Say.clock(v.stepLeft)).font(.figure(small ? 26 : 32, .bold)).foregroundStyle(v.stepLeft < 6 ? Ink.sign : Ink.chalk) }
                GeometryReader { g in ZStack(alignment: .leading) { Rectangle().fill(Ink.rule); Rectangle().fill(Ink.sign).frame(width: g.size.width * (1 - v.stepLeft / max(st.seconds, 1))) } }.frame(height: 3)
                HStack { Text(st.note ?? " ").lineLimit(1); Spacer(); if let n = v.next { Text("Next: \(ask(n, nil)), \(Say.clock(n.seconds))") } else { Text("Last step") } }.font(.label(13)).foregroundStyle(Ink.dim)
            } else { Text("Workout done. Ride on as long as you like.").font(.label(17, .semibold)) }
            if !short { WorkoutShape(steps: ride.session.player?.steps ?? [], progress: v.progress).frame(height: 30) }
        }.padding(.horizontal, 14).padding(.vertical, short ? 8 : 14).plate() }
    private func ask(_ s: WorkoutStep, _ now: Double?) -> String { let f = app.profile.ftp * (ride.session.player?.bias ?? 1), z = HeartRateZones(app.profile); switch s.target { case .power(let p): return "\(Int((p * f).rounded())) W"; case .ramp(let a, let b): return now.map { "\(Int($0)) W" } ?? "\(Int(a * f)) to \(Int(b * f)) W"; case .heartRate(let a, let b): return "\(Int(z.bpm(reserve: a)))–\(Int(z.bpm(reserve: b))) bpm"; case .free: return "Ride free" } }
}
private struct RoadPanel: View { let ride: RideModel; @State private var heights: [Double] = []; @Environment(AppModel.self) private var app
    var body: some View { let v = ride.shown; VStack(alignment: .leading, spacing: 6) { Text(v.segment ?? ride.plan.route.name).font(.label(15, .bold)).lineLimit(1)
        RoadShape(heights: heights, here: v.along).frame(height: 52)
        HStack { if v.segment != nil { Text(Say.clock(v.segmentTime)) } else { Text("\(Say.km(ride.plan.route.length * (v.back ? v.along : 1 - v.along), app.profile.units)) \(v.back ? "back" : "left")") }; Spacer(); if let g = v.ghost { Text("\(Say.gap(g)) to your best").foregroundStyle(g <= 0 ? Ink.good : Ink.ghost) } else if v.draft < 0.97 { Text("Sheltered, \(Int((1 - v.draft) * 100))% less air") } }.font(.label(13).monospacedDigit()).foregroundStyle(Ink.dim); if let a = v.ahead { HStack(spacing: 7) { Image(systemName: "binoculars.fill").font(.system(size: 11)); Text((v.aheadKnown ?? "Something") + (a < 60 ? " is right here" : " in \(Int((a / 50).rounded()) * 50) m")).lineLimit(1) }.font(.label(13, .semibold).monospacedDigit()).foregroundStyle(Ink.sign) } }.padding(12).plate().task { heights = ride.plan.route.profile(samples: 160) } } }
private struct MapPanel: View { let ride: RideModel
    var body: some View { let r = ride.plan.route, pts = stride(from: 0, to: r.positions.count, by: max(r.positions.count / 400, 1)).map { r.positions[$0] }, here = r.position(along: ride.shown.along * r.length)
        Canvas { g, s in guard let x0 = pts.map(\.x).min(), let x1 = pts.map(\.x).max(), let z0 = pts.map(\.z).min(), let z1 = pts.map(\.z).max() else { return }; let k = min((s.width - 24) / max(x1 - x0, 1), (s.height - 24) / max(z1 - z0, 1)); func at(_ p: SIMD3<Double>) -> CGPoint { .init(x: s.width / 2 + (p.x - (x0 + x1) / 2) * k, y: s.height / 2 + (p.z - (z0 + z1) / 2) * k) }
            var p = Path(); p.addLines(pts.map(at)); if r.isLoop { p.closeSubpath() }; g.stroke(p, with: .color(Ink.slate), style: .init(lineWidth: 5, lineJoin: .round)); g.stroke(p, with: .color(Ink.chalk), style: .init(lineWidth: 2, lineJoin: .round)); let c = at(here); g.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(Ink.sign)) }.plate().accessibilityLabel("Map of \(r.name)") } }
/// Who is near. In a small window the names matter more than the gaps.
private struct RiderList: View { let ride: RideModel, narrow: Bool
    var body: some View { VStack(spacing: 0) { ForEach(ride.neighbours.prefix(7)) { n in HStack(spacing: 8) { Text(n.name).font(.label(14, n.isYou ? .bold : .semibold)).lineLimit(1); if n.simulated { Text("sim").font(.label(11)).foregroundStyle(n.isYou ? Ink.slate : Ink.dim).accessibilityLabel("simulated rider") }; Spacer(minLength: 0); if !n.isYou, !narrow { Text(Say.gap(-n.seconds)).font(.figure(15)).foregroundStyle(Ink.dim).fixedSize() }; Text("\(Int(n.watts)) W").font(.figure(15)).frame(width: 52, alignment: .trailing) }.padding(.horizontal, 10).frame(height: 28).foregroundStyle(n.isYou ? Ink.slate : Ink.chalk).background(n.isYou ? Ink.sign : .clear) } }.plate() } }
/// A place you just passed, in the corner where it covers nothing you came to see.
private struct FoundCard: View { let ride: RideModel
    var body: some View { ZStack { if let n = ride.notice, let p = n.picture { HStack(spacing: 14) { PlacePicture(id: p).frame(width: 132, height: 88); VStack(alignment: .leading, spacing: 4) { Text(n.title).font(.title(22)); Text(n.detail).font(.label(14)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: 260, alignment: .leading).padding(.vertical, 8) }.padding(.trailing, 16).plate().transition(.opacity).id(n.id) } }.animation(.easeOut(duration: 0.25), value: ride.notice) } }
private struct Banner: View { let ride: RideModel
    var body: some View { ZStack { if let n = ride.notice, n.picture == nil { Group { if let s = n.speaker { (Text(s).bold() + Text("  " + n.title).foregroundStyle(Ink.chalk.opacity(0.85))).font(.label(16)) } else { VStack(spacing: 2) { Text(n.title).font(.label(17, .bold)); Text(n.detail).font(.label(14)).foregroundStyle(Ink.dim) } } }.padding(.horizontal, 16).padding(.vertical, 10).plate().transition(.opacity).id(n.id) } }.animation(.easeOut(duration: 0.25), value: ride.notice) } }
/// Television call-outs: a line from the body to a figure.
private struct Callouts: View { let ride: RideModel
    var body: some View { TimelineView(.animation(minimumInterval: 1 / 60, paused: ride.view != .director)) { now in Canvas { g, s in _ = now.date; for (i, c) in ride.callouts.enumerated() where (0.215...0.83).contains(c.anchor.y) { let a = CGPoint(x: c.anchor.x * s.width, y: c.anchor.y * s.height), left = a.x > s.width * 0.55, b = CGPoint(x: a.x + (left ? -150 : 150), y: min(max(a.y - 70 + CGFloat(i) * 52, s.height * 0.215 + 26 + CGFloat(i) * 60), s.height * 0.845 - 30 - CGFloat(2 - i) * 60)), t = g.resolve(Text(c.value).font(.figure(32, .bold)).foregroundStyle(Ink.chalk)), l = g.resolve(Text(c.label).font(.label(12, .semibold)).foregroundStyle(Ink.dim)), ts = t.measure(in: s), ls = l.measure(in: s), w = max(ts.width, ls.width) + 20, r = CGRect(x: left ? b.x - w : b.x, y: b.y - 26, width: w, height: 54)
        var p = Path(); p.move(to: a); p.addLine(to: .init(x: b.x + (left ? 22 : -22), y: b.y)); p.addLine(to: b); g.stroke(p, with: .color(Ink.chalk), lineWidth: 1.5); g.fill(Path(ellipseIn: CGRect(x: a.x - 3.5, y: a.y - 3.5, width: 7, height: 7)), with: .color(Ink.sign)); g.fill(Path(r), with: .color(Ink.slate.opacity(0.88))); g.fill(Path(CGRect(x: left ? r.maxX - 3 : r.minX, y: r.minY, width: 3, height: r.height)), with: .color(Ink.sign)); g.draw(t, at: .init(x: r.minX + 10, y: r.minY + 4), anchor: .topLeading); g.draw(l, at: .init(x: r.minX + 10, y: r.maxY - ls.height - 4), anchor: .topLeading) } } } } }

private struct Controls: View { let ride: RideModel; @Binding var panel: RideView.Panel?; @Binding var ending: Bool
    var body: some View { let erg = ride.shown.mode == .erg; ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) {
        Button { ride.nudge(false) } label: { Label(erg ? "5 W less" : "Easier gear", systemImage: "minus") }; Button { ride.nudge(true) } label: { Label(erg ? "5 W more" : "Harder gear", systemImage: "plus") }
        Button(erg ? "Feel the road" : "Hold watts") { ride.toggleMode() }; if ride.plan.workout != nil { Button("Skip step") { ride.session.skipStep() } }
        Button("View and light") { panel = panel == .view ? nil : .view }; Button("Phone shifter") { panel = panel == .phone ? nil : .phone; Task { await ride.startRemote() } }; Button("Pause") { ride.togglePause() }; Button("End ride") { ending = true } }.buttonStyle(PlainPlate()).padding(.horizontal, 14) }.scrollBounceBehavior(.basedOnSize).frame(maxWidth: 940) } }
private struct PanelCard: View { @Bindable var ride: RideModel; let panel: RideView.Panel, close: () -> Void
    var body: some View { VStack(alignment: .leading, spacing: 14) { switch panel {
        case .view: Choice(options: RideView.Style.allCases.map { ($0, $0.name) }, value: $ride.view); Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) { GridRow { Text("Time of day"); Slider(value: $ride.hour, in: 5...21.5); Text(String(format: "%d:%02d", Int(ride.hour), Int(ride.hour * 60) % 60)).font(.figure(16)) }; GridRow { Text("Clouds"); Slider(value: $ride.cloud, in: 0...1); Text("\(Int(ride.cloud * 100))%").font(.figure(16)) }; GridRow { Text("Rain"); Slider(value: $ride.wet, in: 0...1); Text("\(Int(ride.wet * 100))%").font(.figure(16)) } }.font(.label(14)); if ride.view == .director { Text("Cuts between cameras. Best for easy riding.").font(.label(13)).foregroundStyle(Ink.dim) }
        case .phone: HStack(spacing: 18) { if let u = Rehearsal.rate < 1 ? URL(string: "https://example.com/switchback") : ride.remoteURL, let q = QR.image(u.absoluteString) { Image(decorative: q, scale: 1).interpolation(.none).resizable().frame(width: 150, height: 150).padding(8).background(.white) } else { ProgressView().frame(width: 150, height: 150) }; VStack(alignment: .leading, spacing: 6) { Text("Shift from your phone").font(.label(17, .bold)); Text("Point your phone's camera at the code. Both need to be on the same Wi-Fi. There is nothing to install.").font(.label(14)).foregroundStyle(Ink.dim).frame(maxWidth: 260, alignment: .leading) } } }
        Button("Close", action: close).buttonStyle(PlainPlate()) }.padding(18).frame(maxWidth: 560).background(Ink.plate).clipShape(.rect(cornerRadius: 4)).tint(Ink.sign) } }
private struct PauseCard: View { let ride: RideModel; @Binding var ending: Bool; @Environment(AppModel.self) private var app
    var body: some View { let v = ride.shown; VStack(alignment: .leading, spacing: 16) { Text(ending ? "End this ride?" : v.autoPaused ? "Paused. Pedal to carry on." : "Paused").font(.title(28)); Text("\(Say.clock(v.time)), \(Say.km(v.distance, app.profile.units)), \(Int(v.average)) W average" + (v.time < 60 ? ". Rides under a minute aren't kept." : "")).font(.label(15).monospacedDigit()).foregroundStyle(Ink.dim)
        HStack { Button(ending ? "Keep riding" : "Resume") { if ride.shown.paused { ride.togglePause() }; ending = false }.buttonStyle(MainButton()).keyboardShortcut(.defaultAction); Button(v.time < 60 ? "Leave" : "End and save") { app.finish(ride) }.buttonStyle(PlainPlate()) } }.padding(24).background(Ink.plate).clipShape(.rect(cornerRadius: 4)) } }
enum QR { static func image(_ s: String) -> CGImage? { let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8); f.correctionLevel = "M"; guard let o = f.outputImage?.transformed(by: .init(scaleX: 8, y: 8)) else { return nil }; return CIContext().createCGImage(o, from: o.extent) } }
