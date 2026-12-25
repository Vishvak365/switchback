import CryptoKit
import Foundation
#if os(macOS)
import Security
#endif

/// "0.1.1" as numbers, so that 0.10 comes after 0.9.
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]
    public init?(_ s: String) {
        let t = s.hasPrefix("v") ? String(s.dropFirst()) : s, p = t.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(p.count), p.allSatisfy({ (1...6).contains($0.utf8.count) && $0.utf8.allSatisfy { (48...57).contains($0) } }) else { return nil }
        parts = p.compactMap { Int($0) }
    }
    private var padded: [Int] { parts + Array(repeating: 0, count: 4 - parts.count) }
    public static func == (a: Self, b: Self) -> Bool { a.padded == b.padded }
    public static func < (a: Self, b: Self) -> Bool { a.padded.lexicographicallyPrecedes(b.padded) }
    public var description: String { parts.map(String.init).joined(separator: ".") }
}

public enum UpdateError: LocalizedError, Equatable {
    case badAnswer, offline, tooOften, cutOff, damaged, notSwitchback, needsNewerSystem(String), notSwapped(String)
    public var errorDescription: String? { switch self {
    case .badAnswer: "GitHub's answer made no sense. Try again later."
    case .offline: "GitHub can't be reached. Everything else works without it."
    case .tooOften: "GitHub has had enough questions from this network for now. Try again in an hour."
    case .cutOff: "The download was cut off. Nothing has changed."
    case .damaged: "The download didn't match the one that was published, so it was thrown away. Nothing has changed."
    case .notSwitchback: "The download isn't the version of Switchback it should be, so it was thrown away. Nothing has changed."
    case .needsNewerSystem(let v): "The new version needs macOS \(v) or later. This one keeps working."
    case .notSwapped(let why): "macOS didn't let Switchback replace itself (\(why)). Nothing has changed. You can download the new version by hand."
    } }
}

/// A published version of the Mac app.
public struct AppRelease: Equatable, Sendable {
    public var version: AppVersion, notes: String, download: URL, page: URL, size: Int64, sha256: String

    /// Where new versions are published. Another place is only accepted on this computer, for tests.
    public struct Source: Sendable {
        public let feed: URL, local: Bool
        public static let gitHub = Source(feed: URL(string: "https://api.github.com/repos/Vishvak365/switchback/releases/latest")!, local: false)
        public static func test(_ s: String) -> Source? { guard let u = URL(string: s), u.scheme == "http", u.host() == "127.0.0.1" else { return nil }; return Source(feed: u, local: true) }
        func trusts(_ u: URL) -> Bool { local ? u.scheme == "http" && u.host() == "127.0.0.1" : u.scheme == "https" && u.host() == "github.com" && u.user() == nil && u.port == nil && u.path().hasPrefix("/Vishvak365/switchback/releases/") && !u.path().contains("..") }
    }
    static let asset = "Switchback-mac.zip", largest: Int64 = 2_000_000_000

    /// Reads GitHub's answer. Nil when nothing there can be installed; every download must come with its SHA-256.
    public static func read(_ d: Data, from source: Source) throws -> AppRelease? {
        struct Answer: Decodable { struct Asset: Decodable { var name: String, size: Int64, digest: String?, browser_download_url: String }; var tag_name: String, body: String?, html_url: String, draft: Bool?, prerelease: Bool?, assets: [Asset] }
        guard let a = try? JSONDecoder().decode(Answer.self, from: d) else { throw UpdateError.badAnswer }
        guard a.draft != true, a.prerelease != true, let v = AppVersion(a.tag_name), let f = a.assets.first(where: { $0.name == asset }) else { return nil }
        guard let u = URL(string: f.browser_download_url), let page = URL(string: a.html_url), source.trusts(u), source.trusts(page), (1...largest).contains(f.size) else { throw UpdateError.badAnswer }
        guard let g = f.digest?.lowercased(), g.hasPrefix("sha256:"), g.count == 71, g.dropFirst(7).allSatisfy(\.isHexDigit) else { throw UpdateError.badAnswer }
        return AppRelease(version: v, notes: plain(a.body ?? ""), download: u, page: page, size: f.size, sha256: String(g.dropFirst(7)))
    }
    /// The part of the notes that says what is new, without Markdown signs.
    static func plain(_ s: String) -> String {
        var o: [String] = []; for l in s.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") { if l.hasPrefix("## Install") || l.hasPrefix("## Download") { break }; var t = l; while t.hasPrefix("#") { t.removeFirst() }; if t.hasPrefix("- ") || t.hasPrefix("* ") { t = "• " + t.dropFirst(2) }; o.append(t.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)) }
        return String(o.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000))
    }

    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 20; c.timeoutIntervalForResource = 3600; c.httpAdditionalHeaders = ["User-Agent": "Switchback"]; return URLSession(configuration: c) }()
    /// Asks for the newest version. Sends nothing about the rider or the rides.
    public static func newest(from source: Source) async throws -> AppRelease? {
        var q = URLRequest(url: source.feed, cachePolicy: .reloadIgnoringLocalCacheData); q.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (d, r): (Data, URLResponse); do { (d, r) = try await session.data(for: q) } catch { throw UpdateError.offline }
        switch (r as? HTTPURLResponse)?.statusCode { case 200: return try read(d, from: source); case 404: return nil; case 403, 429: throw UpdateError.tooOften; default: throw UpdateError.badAnswer }
    }
    private final class Watch: NSObject, URLSessionTaskDelegate, @unchecked Sendable { let say: @Sendable (Double) -> Void; var seen: NSKeyValueObservation?; init(_ s: @escaping @Sendable (Double) -> Void) { say = s }
        func urlSession(_ s: URLSession, didCreateTask t: URLSessionTask) { seen = t.progress.observe(\.fractionCompleted) { [say] p, _ in say(p.fractionCompleted) } } }
    /// Downloads into `folder` and checks every byte against the published SHA-256.
    public func fetch(into folder: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let w = Watch(progress), (t, r): (URL, URLResponse); do { (t, r) = try await Self.session.download(for: URLRequest(url: download), delegate: w) } catch { if Task.isCancelled { throw CancellationError() }; throw UpdateError.cutOff }
        defer { try? FileManager.default.removeItem(at: t) }; guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.badAnswer }
        let z = folder.appending(path: Self.asset); try FileManager.default.moveItem(at: t, to: z); guard try Self.hash(z) == (size, sha256) else { try? FileManager.default.removeItem(at: z); throw UpdateError.damaged }; return z
    }
    static func hash(_ u: URL) throws -> (Int64, String) { let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }; var s = SHA256(), n: Int64 = 0; while let d = try h.read(upToCount: 1 << 20), !d.isEmpty { s.update(data: d); n += Int64(d.count) }; return (n, s.finalize().map { String(format: "%02x", $0) }.joined()) }
}

#if os(macOS)
/// Puts a downloaded version in the place of the running one.
public enum AppSwap {
    public enum Place: Equatable, Sendable { case fine, moveFirst, locked }
    /// macOS runs an app that was never moved out of Downloads from a hidden read-only copy, and a disk image can't be written to either.
    public static func place(of app: URL) -> Place {
        let f = FileManager.default, up = app.deletingLastPathComponent(); if app.path.contains("/AppTranslocation/") || (try? up.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true { return .moveFirst }
        return app.pathExtension == "app" && f.isWritableFile(atPath: up.path) && f.isWritableFile(atPath: app.path) ? .fine : .locked
    }
    /// A folder on the same disk as the app, so that the swap is a rename.
    public static func workshop(near app: URL) throws -> URL { try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true) }

    /// Unpacks the download and makes sure that it is a whole, sealed Switchback of the promised version.
    public static func unpack(_ zip: URL, version: AppVersion, id: String) throws -> URL {
        let f = FileManager.default, out = zip.deletingLastPathComponent().appending(path: "new"); try f.createDirectory(at: out, withIntermediateDirectories: true)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); p.arguments = ["-x", "-k", zip.path, out.path]; p.standardError = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; try p.run(); p.waitUntilExit(); guard p.terminationStatus == 0 else { throw UpdateError.damaged }
        try? f.removeItem(at: zip); let apps = try f.contentsOfDirectory(at: out, includingPropertiesForKeys: [.isSymbolicLinkKey]).filter { $0.pathExtension == "app" }
        guard apps.count == 1, let app = apps.first, try app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true, let d = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")), let i = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any],
              i["CFBundleIdentifier"] as? String == id, (i["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init) == version, let x = i["CFBundleExecutable"] as? String, f.isExecutableFile(atPath: app.appending(path: "Contents/MacOS/\(x)").path) else { throw UpdateError.notSwitchback }
        if let need = (i["LSMinimumSystemVersion"] as? String).flatMap(AppVersion.init) { let o = ProcessInfo.processInfo.operatingSystemVersion; if let have = AppVersion("\(o.majorVersion).\(o.minorVersion).\(o.patchVersion)"), have < need { throw UpdateError.needsNewerSystem(need.description) } }
        var c: SecStaticCode?; guard SecStaticCodeCreateWithPath(app as CFURL, [], &c) == errSecSuccess, let c, SecStaticCodeCheckValidity(c, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode), nil) == errSecSuccess else { throw UpdateError.damaged }
        return app
    }
    /// Exchanges the two in one step: at every moment there is a whole app in place. Afterwards `new` holds the old one.
    public static func swap(_ new: URL, _ app: URL) throws {
        if renamex_np(new.path, app.path, UInt32(RENAME_SWAP)) == 0 { return }; let first = errno; guard first == ENOTSUP || first == EINVAL else { throw UpdateError.notSwapped(String(cString: strerror(first))) }
        // Disks that can't exchange: move the old one aside, and back if anything goes wrong.
        let aside = new.deletingLastPathComponent().appending(path: "old.app"); guard rename(app.path, aside.path) == 0 else { throw UpdateError.notSwapped(String(cString: strerror(errno))) }
        guard rename(new.path, app.path) == 0 else { let e = errno; rename(aside.path, app.path); throw UpdateError.notSwapped(String(cString: strerror(e))) }; rename(aside.path, new.path)
    }
    /// Waits for this process to end, then opens the new version. If macOS refuses to open it, the old one goes back in its place.
    public static func reopen(_ app: URL, old: URL, workshop: URL, home: String?) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        p.arguments = ["-c", """
        n=0; while kill -0 "$1" 2>/dev/null; do sleep 0.1; n=$((n+1)); done
        if [ $n -gt 600 ]; then rm -rf "$4"; exit; fi
        start() { if [ -n "$5" ]; then /usr/bin/open "$2" --env "SWITCHBACK_HOME=$5"; else /usr/bin/open "$2"; fi; }
        if start "$@"; then rm -rf "$4"; else mv "$2" "$4/refused.app" && mv "$3" "$2" && start "$@"; fi
        """, "switchback-update", "\(ProcessInfo.processInfo.processIdentifier)", app.path, old.path, workshop.path, home ?? ""]; try p.run()
    }
}
#endif
