import RideCore
import ShareKit
import SwiftUI

enum About { static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

#if os(macOS)
import AppKit

/// Finds, downloads and installs new versions. It only ever installs when asked, and never while a ride is under way or not yet on the disk.
@MainActor @Observable final class Updater {
    enum Step: Equatable { case idle, checking, newest, found(AppRelease), loading(AppRelease, Double), sealing(AppRelease), ready(AppRelease, URL), failed(String) }
    private(set) var step = Step.idle; var open = false; private(set) var release: AppRelease?
    @ObservationIgnored private weak var app: AppModel?; @ObservationIgnored private var work: Task<Void, Never>?; @ObservationIgnored private var daily: Timer?; @ObservationIgnored private var workshop: URL?
    private let env = ProcessInfo.processInfo.environment; private let here = Bundle.main.bundleURL; private let source: AppRelease.Source
    init() { source = ProcessInfo.processInfo.environment["SWITCHBACK_UPDATES"].flatMap(AppRelease.Source.test) ?? .gitHub }

    var place: AppSwap.Place { AppSwap.place(of: here) }
    /// Why the update can't go in at this moment.
    var wait: String? { guard let app else { return "Switchback is still starting." }; if app.ride != nil { return "Finish your ride first. The update waits." }; return app.unsaved.isEmpty ? nil : "A ride isn't on the disk yet. The update waits until it is." }

    /// Looks once at the start and once a day, and says nothing when there is no answer.
    func begin(_ a: AppModel) {
        guard app == nil else { return }; app = a; guard env["SWITCHBACK_DEMO"] == nil || source.local else { return }
        Task { [weak self] in try? await Task.sleep(for: .seconds(3)); self?.look(quietly: true); await self?.rehearse() }
        daily = .scheduledTimer(withTimeInterval: 86_400, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look(quietly: true) } }
    }
    /// For tests: SWITCHBACK_UPDATES=http://127.0.0.1:port/ with SWITCHBACK_UPDATE=show opens the sheet, =go also presses the button.
    private func rehearse() async { guard source.local, let w = env["SWITCHBACK_UPDATE"] else { return }; try? await Task.sleep(for: .seconds(2)); if app?.ride == nil { open = true }; if w == "go" { fetch(); while true { try? await Task.sleep(for: .seconds(1)); FileHandle.standardError.write(Data("update: \(step) \(wait ?? "")\n".utf8)) } } }
    func look(quietly: Bool = false) {
        if quietly, app?.prefs.lookForUpdates != true || app?.ride != nil { return }; switch step { case .checking, .loading, .sealing, .ready: return; default: break }
        if !quietly { step = .checking }
        work = Task { do { let r = try await AppRelease.newest(from: source); if let r, let mine = AppVersion(About.version), r.version > mine { release = r; step = .found(r) } else { release = nil; step = quietly ? .idle : .newest } } catch { if !quietly { step = .failed(error.localizedDescription) } } }
    }
    func fetch() {
        guard let r = release, place == .fine else { return }; switch step { case .checking, .loading, .sealing, .ready: return; default: break }; step = .loading(r, 0); let here = here, id = Bundle.main.bundleIdentifier ?? ""
        work = Task { do {
            let w = try AppSwap.workshop(near: here); workshop = w
            let zip = try await r.fetch(into: w) { [weak self] p in Task { @MainActor in if let self, case .loading(let x, let old) = self.step, p - old > 0.004 { self.step = .loading(x, p) } } }
            step = .sealing(r); let new = try await Task.detached { try AppSwap.unpack(zip, version: r.version, id: id) }.value; step = .ready(r, new); if open, wait == nil { install() }
        } catch is CancellationError { tidy(); step = .found(r) } catch { tidy(); step = .failed(error.localizedDescription) } }
    }
    func stop() { work?.cancel() }
    func install() {
        guard case .ready(_, let new) = step, wait == nil, let workshop else { return }
        do { try AppSwap.swap(new, here) } catch { step = .failed(error.localizedDescription); tidy(); return }
        do { try AppSwap.reopen(here, old: new, workshop: workshop, home: env["SWITCHBACK_HOME"]) } catch { app?.problem = "The new version is in place. Open Switchback again to use it." }
        open = false; Task { try? await Task.sleep(for: .milliseconds(600)); NSApp.windows.forEach { $0.preventsApplicationTerminationWhenModal = false }; NSApp.terminate(nil) }
    }
    private func tidy() { if let w = workshop { try? FileManager.default.removeItem(at: w) }; workshop = nil }
}

struct UpdateSheet: View { @Environment(Updater.self) private var up; @Environment(AppModel.self) private var app; @Environment(\.openURL) private var openURL
    var body: some View { VStack(alignment: .leading, spacing: 16) {
        HStack(alignment: .firstTextBaseline) { Text(title).font(.title(26)); Spacer(); Text("You have \(About.version)").font(.label(14)).foregroundStyle(Ink.dim) }
        if let r = up.release, !r.notes.isEmpty { ScrollView { Text(r.notes).font(.label(14)).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }.frame(height: 190).padding(14).background(Ink.slate).clipShape(.rect(cornerRadius: 4)) }
        if case .loading(_, let p) = up.step { ProgressView(value: min(max(p, 0), 1)).tint(Ink.sign).accessibilityLabel("Downloading") }
        if let n = note { Text(n).font(.label(14)).foregroundStyle(failed ? Ink.heart : Ink.dim).fixedSize(horizontal: false, vertical: true) }
        HStack { switch up.step {
            case .found: if up.place == .fine { Button("Update and restart") { up.fetch() }.buttonStyle(MainButton()) } else { page("Open the download page") }
            case .loading: Button("Stop") { up.stop() }.buttonStyle(PlainPlate())
            case .ready: Button("Restart now") { up.install() }.buttonStyle(MainButton()).disabled(up.wait != nil).opacity(up.wait == nil ? 1 : 0.4)
            case .failed: Button("Try again") { if up.release != nil { up.fetch() } else { up.look() } }.buttonStyle(MainButton()); if up.release != nil { page("Open the download page") }
            case .idle, .newest: Button("Check for updates") { up.look() }.buttonStyle(MainButton())
            case .checking, .sealing: ProgressView().controlSize(.small) }
            Spacer(); Button(up.release == nil ? "Close" : "Later") { up.open = false }.buttonStyle(PlainPlate()).keyboardShortcut(.cancelAction) }
    }.padding(26).frame(width: 520).background(Ink.plate).foregroundStyle(Ink.chalk).preferredColorScheme(.dark) }
    private func page(_ t: String) -> some View { Button(t) { openURL(up.release?.page ?? URL(string: "https://github.com/Vishvak365/switchback/releases")!) }.buttonStyle(PlainPlate()) }
    private var failed: Bool { if case .failed = up.step { true } else { false } }
    private var title: String { switch up.step { case .checking: "Looking for a new version"; case .newest: "You have the newest version"; case .idle: "Switchback \(About.version)"; case .failed: "That didn't work"; case .found(let r): "Switchback \(r.version) is out"; case .loading(let r, let p): "Downloading \(r.version), \(Int(p * 100))%"; case .sealing(let r): "Checking \(r.version)"; case .ready(let r, _): "\(r.version) is ready" } }
    private var note: String? { switch up.step {
        case .failed(let w): w
        case .found(let r): switch up.place { case .fine: "\(r.size / 1_000_000) MB. Your rides and settings stay where they are. macOS may ask about Bluetooth again after an update."; case .moveFirst: "Switchback is running from a disk image or straight from Downloads, where it can't be replaced. Quit it, drag it to your Applications folder and open it from there."; case .locked: "Switchback isn't allowed to change the folder it is in, so this update has to be downloaded by hand." }
        case .loading: "You can keep using Switchback."; case .ready: up.wait
        case .idle, .newest: app.prefs.lookForUpdates ? "Switchback looks for a new version each time it opens." : "Switchback only looks when you ask."
        default: nil } }
}
#endif

/// The line along the bottom of every screen: which version this is, and whether there is a newer one.
struct VersionLine: View {
    #if os(macOS)
    @Environment(Updater.self) private var up
    var body: some View { @Bindable var up = up; HStack(spacing: 16) { Button("Version \(About.version)") { up.open = true }.foregroundStyle(Ink.dim).help("Look for updates"); if let n = news { Button(n) { up.open = true }.foregroundStyle(Ink.sign) }; Spacer() }
        .buttonStyle(.plain).font(.label(12, .semibold)).lineLimit(1).padding(.horizontal, 20).frame(height: 28).background(Ink.slate).overlay(alignment: .top) { Rectangle().fill(Ink.rule).frame(height: 1) }.sheet(isPresented: $up.open) { UpdateSheet() } }
    private var news: String? { switch up.step { case .found(let r): "Version \(r.version) is out. Update"; case .loading(let r, let p): "Downloading \(r.version), \(Int(p * 100))%"; case .sealing(let r): "Checking \(r.version)"; case .ready(let r, _): "Restart to use \(r.version)"; case .failed where up.release != nil: "The update didn't finish"; default: nil } }
    #else
    var body: some View { Text("Version \(About.version)").font(.label(12, .semibold)).foregroundStyle(Ink.dim).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).frame(height: 24).background(Ink.slate) }
    #endif
}
