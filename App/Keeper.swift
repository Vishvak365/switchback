import RideCore
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// A finished ride that the disk would not take. It stays in memory, with its journal, until it is written.
struct Unsaved: Identifiable { var record: RideRecord, samples: [RideSample], laps: [Range<Int>], profile: RiderProfile, route: Route, journal: RideStore.Journal, why: String; var id: UUID { record.id }
    var fit: Data { let from = record.startOffset ?? 0; return FIT.encode(start: record.date, samples: samples, laps: laps, profile: profile) { route.geoPoint(along: route.locate($0.distance + from).along) } } }

/// What the app has to say about somebody's rides, along the bottom of every screen until it is dealt with.
struct KeeperStrip: View { @Environment(AppModel.self) private var app
    var body: some View { VStack(spacing: 8) {
        if let u = app.unsaved.first { strip(Ink.heart, "\(app.unsaved.count == 1 ? "Your ride isn't" : "\(app.unsaved.count) rides aren't") on the disk yet: \(u.why). \(app.unsaved.count == 1 ? "It is" : "They are") safe while Switchback stays open, and it keeps trying.") { Button("Try now") { app.saveWaiting() }.buttonStyle(MainButton())
            #if os(macOS)
            Button("Save a copy") { copy(u) }.buttonStyle(PlainPlate())
            #endif
        } }
        if app.unsaved.isEmpty, let r = app.recovered.first { strip(Ink.good, app.recovered.count == 1 ? "A ride was cut short. All \(Say.clock(r.seconds)) of it that was written down is back in your rides." : "\(app.recovered.count) rides were cut short. They are back in your rides.") { Button("Show") { app.recovered = []; app.show(r) }.buttonStyle(MainButton()); Button("OK") { app.recovered = [] }.buttonStyle(PlainPlate()) } }
    }.padding(16) }
    private func strip(_ c: Color, _ t: String, @ViewBuilder _ b: () -> some View) -> some View { HStack(spacing: 14) { Text(t).font(.label(15, .semibold)).lineLimit(4).minimumScaleFactor(0.8); Spacer(minLength: 8); b().fixedSize() }.padding(.leading, 18).padding(.trailing, 14).padding(.vertical, 12).frame(maxWidth: 820).background(Ink.raised).overlay(alignment: .leading) { Rectangle().fill(c).frame(width: 4) }.clipShape(.rect(cornerRadius: 4)) }
    #if os(macOS)
    private func copy(_ u: Unsaved) { let p = NSSavePanel(); p.nameFieldStringValue = "Switchback \(u.record.date.formatted(.iso8601.year().month().day())).fit"; guard p.runModal() == .OK, let to = p.url else { return }; do { try u.fit.write(to: to, options: .atomic) } catch { app.problem = "The copy couldn't be written: \(error.localizedDescription)" } }
    #endif
}

#if os(macOS)
/// Stands between a ride and the end of the app.
@MainActor final class Keeper: NSObject, NSApplicationDelegate {
    static weak var app: AppModel?
    func applicationDidFinishLaunching(_ n: Notification) {
        // An open sheet would otherwise block quitting, updating and shutting down the Mac.
        NotificationCenter.default.addObserver(forName: NSWindow.willBeginSheetNotification, object: nil, queue: .main) { _ in Task { @MainActor in NSApp.windows.forEach { $0.preventsApplicationTerminationWhenModal = false } } }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        guard let app = Self.app else { return .terminateNow }
        // Logging out and shutting down don't wait for an answer, and with the window gone there is nowhere to ride on. Then the ride is simply saved.
        let leaving = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil, seen = s.windows.contains { $0.isVisible && $0.canBecomeMain }, env = ProcessInfo.processInfo.environment, asks = !leaving && (env["SWITCHBACK_DEMO"] == nil || env["SWITCHBACK_ASK"] != nil)
        if let r = app.ride { if r.isWorthKeeping, seen, asks, !ask("End this ride?", "It will be saved before Switchback closes.", "Save and quit", "Keep riding") { return .terminateCancel }; app.finish(r) }
        app.saveWaiting(); if !app.unsaved.isEmpty { if asks, !ask("Your ride isn't on the disk yet", "\(app.unsaved[0].why). If you quit now, Switchback brings back what it could write down the next time it opens.", "Stay open", "Quit anyway") { app.letGo(); return .terminateNow } else if asks { return .terminateCancel }; app.letGo() }
        app.store.startWorked(); return .terminateNow
    }
    private func ask(_ title: String, _ text: String, _ yes: String, _ no: String) -> Bool { let a = NSAlert(); a.messageText = title; a.informativeText = text; a.addButton(withTitle: yes); a.addButton(withTitle: no); return a.runModal() == .alertFirstButtonReturn }
}
#endif
