import RideCore
import SwiftUI
#if os(macOS)
import AppKit
import MetalKit
import ScreenCaptureKit
#endif

@main struct SwitchbackApp: App { @State private var app = AppModel(); @State private var strava = StravaLink()
    var body: some Scene { WindowGroup { RootView().environment(app).environment(strava).preferredColorScheme(.dark).onAppear { Demo.run(app) } }
        #if os(macOS)
        .defaultSize(width: 1440, height: 900).windowStyle(.hiddenTitleBar)
        #endif
    } }
struct RootView: View { @Environment(AppModel.self) private var app
    var body: some View { @Bindable var app = app; ZStack { if let r = app.ride { RideView(ride: r).id(ObjectIdentifier(r)) } else if let f = app.finished { AfterRideView(done: f) { app.finished = nil }.id(f.record.id) } else { Shell() } }.background(Ink.slate).foregroundStyle(Ink.chalk).font(.label(15))
        .sheet(isPresented: $app.showSensors) { SensorsView() }.alert("Something went wrong", isPresented: .init(get: { app.problem != nil }, set: { if !$0 { app.problem = nil } })) { Button("OK") {} } message: { Text(app.problem ?? "") } } }
/// Six places, always one click apart.
private struct Shell: View { @Environment(AppModel.self) private var app; private let tabs: [(Screen, String)] = [(.home, "Ride"), (.atlas, "Atlas"), (.workouts, "Workouts"), (.garage, "Garage"), (.history, "Rides"), (.settings, "Settings")]
    var body: some View { VStack(spacing: 0) { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 4) { ForEach(tabs, id: \.0) { s, n in Button { app.screen = s } label: { Text(n).font(.label(15, .semibold)).foregroundStyle(app.screen == s ? Ink.chalk : Ink.dim).padding(.horizontal, 14).frame(height: 44).overlay(alignment: .bottom) { if app.screen == s { Rectangle().fill(Ink.sign).frame(height: 3) } }.contentShape(.rect) }.buttonStyle(.plain).accessibilityAddTraits(app.screen == s ? .isSelected : []) } } .padding(.leading, lead) }.frame(maxWidth: .infinity, alignment: .leading).background(Ink.slate)
        switch app.screen { case .home: HomeView(); case .atlas: AtlasView(); case .workouts: WorkoutsView(); case .garage: GarageView(); case .history: HistoryView(); case .settings: SettingsView() } }
        #if os(macOS)
        .ignoresSafeArea(edges: .top)
        #endif
    }
    #if os(macOS)
    private let lead: CGFloat = 84
    #else
    private let lead: CGFloat = 8
    #endif
}
@MainActor func keepAwake(_ on: Bool) {
    #if os(macOS)
    if on { Awake.token = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Riding") } else if let t = Awake.token { ProcessInfo.processInfo.endActivity(t); Awake.token = nil }
    #else
    UIApplication.shared.isIdleTimerDisabled = on
    #endif
}
@MainActor private enum Awake { static var token: NSObjectProtocol? }
/// For tests and screenshots: SWITCHBACK_DEMO=ride|garage|workouts|after opens that screen with a simulated trainer.
@MainActor enum Demo { static func run(_ app: AppModel) { let e = ProcessInfo.processInfo.environment; guard let d = e["SWITCHBACK_DEMO"], app.ride == nil else { return }; if e["SWITCHBACK_SEED"] != nil, e["SWITCHBACK_HOME"] != nil, app.rides.count < 5 { seed(app) }; if d == "film" { film(app); return }; if e["SWITCHBACK_SEED"] != nil, e["SWITCHBACK_HOME"] != nil, app.rides.count < 5 { seed(app) }; Self.photograph(e, app); if d == "plain" { return }; if d != "join" { app.useSimulatedTrainer() }; switch d { case "atlas": app.screen = .atlas; case "garage": app.screen = .garage; case "workouts": app.screen = .workouts; case "settings": app.screen = .settings; case "history": app.screen = .history; case "after": if let r = app.rides.first(where: { e["SWITCHBACK_ROUTE"] == nil || $0.routeID == e["SWITCHBACK_ROUTE"] }), let t = app.route(r.routeID) { app.finished = .init(record: r, samples: app.store.samples(r.id), route: t, fit: app.store.fitURL(r.id), news: ["Best 5 minutes in 90 days: 212 W, up 6 W"]) }; case "host", "join": let l = Lobby(app); Self.lobby = l; let r = app.route(e["SWITCHBACK_ROUTE"]) ?? app.route("harbour-loop")!; if d == "join" { app.profile.name = "Sam"; app.profile.ftp = 115; app.profile.kit.jersey = 0xC9472E; app.profile.kit.bikeKind = .steel; app.profile.kit.pattern = .solid; app.useSimulatedTrainer(); if let h = Double(e["SWITCHBACK_HEART"] ?? "") { app.simulated?.set(heart: h); app.simulated?.lively = true }; if let r = Double(e["SWITCHBACK_RATE"] ?? "") { Rehearsal.rate = r }; l.join("DEM234@127.0.0.1:4871") } else { Task { await l.host(code: "DEM234", localOnly: true); for _ in 0..<80 where l.session?.riders.isEmpty ?? true { try? await Task.sleep(for: .milliseconds(250)) }; l.go(RidePlan(route: r, workout: app.suggest(minutes: 45, feel: 1).0, hour: 17.3)) } }
        case "ride", "director": if d == "director" { app.prefs.view = .director } else { app.prefs.view = .chase }; app.start(RidePlan(route: app.route(e["SWITCHBACK_ROUTE"]) ?? app.route("col-de-la-borne")!, workout: app.suggest(minutes: 45, feel: 1).0, hour: Double(e["SWITCHBACK_HOUR"] ?? "") ?? 9.5, bunch: true), at: Double(e["SWITCHBACK_AT"] ?? "") ?? 0); default: break } } }

extension Demo {
    static func film(_ app: AppModel) {
        #if os(macOS)
        _ = Film.roll(app)
        #endif
    }
    static var lobby: Lobby?
    /// Ten made-up rides in a throwaway folder, so that screens which need a past have one.
    static func seed(_ app: AppModel) {
        var g = SplitMix64(seed: 5); for (k, (id, share)) in [("harbour-loop", 1.4), ("col-de-la-borne", 0.62), ("blackwood", 1.0), ("corniche", 0.45), ("millfield", 2.6), ("lac-noir", 0.8), ("river-and-ridge", 0.55), ("thousand-petals", 1.1), ("copper-beeches", 0.7), ("harbour-loop", 1.0)].enumerated() {
            guard let r = RouteLibrary.find(id) else { continue }; let v = 8.2, n = Int(r.length * share / v), base = 135 + Double(k) * 4; var o: [RideSample] = []; for i in 0..<n { let t = Double(i), at = r.locate(t * v), w = max(base + 24 * sin(t / 95) + g.range(-9, 9), 0); o.append(RideSample(t: t, power: w, heartRate: min(108 + t / 14, 146) + w / 22, cadence: 86 + g.range(-3, 3), speed: v, distance: t * v, elevation: r.position(along: at.along).y, grade: r.grade(ridden: t * v))) }
            var x = RideRecord(date: .now.addingTimeInterval(-Double(24 - k * 2) * 86400), title: r.name, route: r, workoutID: nil, samples: o, profile: app.profile); let f = r.places.filter { $0.when == .any && $0.at < share }.map(\.id); x.found = f.isEmpty ? nil : f; _ = try? app.store.save(x, samples: o, laps: [], profile: app.profile, route: r) }; app.reload()
    }
    /// SWITCHBACK_SNAP=folder/name and SWITCHBACK_SNAP_AT=5,20 save pictures of the app's own window. Apps may always do that; no screen recording permission is involved.
    #if os(macOS)
    private static func stage(_ v: NSView?) -> MTKView? { v.flatMap { $0 as? MTKView ?? $0.subviews.lazy.compactMap { stage($0) }.first } }
    #endif
    static func photograph(_ e: [String: String], _ app: AppModel) {
        #if os(macOS)
        guard #available(macOS 14.4, *), let path = e["SWITCHBACK_SNAP"] else { return }; let times = (e["SWITCHBACK_SNAP_AT"] ?? "6").split(separator: ",").compactMap { Double($0) }
        // SWITCHBACK_HIDE=10,30 stops all drawing at 10 s, minimises the window, and brings both back at 30 s: the ride must not notice.
        let away = (e["SWITCHBACK_HIDE"] ?? "").split(separator: ",").compactMap { Double($0) }; if away.count == 2 { DispatchQueue.main.asyncAfter(deadline: .now() + away[0]) { stage(NSApp.windows.first?.contentView)?.isPaused = true; NSApp.windows.first?.miniaturize(nil) }; DispatchQueue.main.asyncAfter(deadline: .now() + away[1]) { let w = NSApp.windows.first; FileHandle.standardError.write(Data("minimised \(w?.isMiniaturized ?? false), beats without a picture \(app.ride?.beats ?? 0)\n".utf8)); w?.deminiaturize(nil); stage(w?.contentView)?.isPaused = false } }
        if let s = e["SWITCHBACK_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), s.count == 2 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.windows.first?.setContentSize(.init(width: s[0], height: s[1])) } }
        Task { @MainActor in var gone = 0.0; for (i, t) in times.enumerated() { try? await Task.sleep(for: .seconds(max(t - gone, 0))); gone = t
            do { let c = try await SCShareableContent.currentProcess; guard let w = c.windows.filter({ w in w.owningApplication?.processID == getpid() && NSApp.windows.contains { $0.windowNumber == Int(w.windowID) } && w.frame.width > 400 }).max(by: { $0.frame.width < $1.frame.width }) else { print("no window"); continue }; let k = SCStreamConfiguration(); k.width = Int(w.frame.width * 1.25); k.height = Int(w.frame.height * 1.25); k.showsCursor = false; k.ignoreShadowsSingleWindow = true
                let g = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: k); if let o = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path + (times.count > 1 ? "\(i)" : "") + ".png") as CFURL, "public.png" as CFString, 1, nil) { CGImageDestinationAddImage(o, g, nil); CGImageDestinationFinalize(o) } } catch { FileHandle.standardError.write(Data("snap: \(error)\n".utf8)) } }; if e["SWITCHBACK_STAY"] == nil { NSApp.terminate(nil) } }
        #endif
    }
}
