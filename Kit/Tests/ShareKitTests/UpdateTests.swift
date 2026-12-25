import Testing
import Foundation
@testable import ShareKit

@Suite struct UpdateTests {
    let hex = String(repeating: "ab", count: 32)
    func answer(tag: String = "v0.2", url: String = "https://github.com/Vishvak365/switchback/releases/download/v0.2/Switchback-mac.zip", digest: String? = nil, name: String = "Switchback-mac.zip", size: Int = 9, extra: String = "") -> Data {
        Data("{\"tag_name\":\"\(tag)\",\"body\":\"**New**\\r\\n- `a`\\n## Install\\nno\",\"html_url\":\"https://github.com/Vishvak365/switchback/releases/tag/v0.2\",\(extra)\"assets\":[{\"name\":\"\(name)\",\"size\":\(size),\"digest\":\(digest ?? "\"sha256:\(hex)\""),\"browser_download_url\":\"\(url)\"}]}".utf8) }

    @Test func versionsAreNumbers() throws {
        func v(_ s: String) throws -> AppVersion { try #require(AppVersion(s)) }
        #expect(try v("0.1") < v("0.1.1") && v("0.9") < v("0.10") && v("v1.0") == v("1") && v("1.2.3") > v("1.2")); #expect(try v("v0.1.1").description == "0.1.1")
        for s in ["", "v", "1.", ".1", "1..2", "1.2.3.4.5", "-1", "+1", "1.a", "٣", "9999999", "latest"] { #expect(AppVersion(s) == nil, "\(s)") }
    }
    @Test func onlyAnswersThatAddUpAreTaken() throws {
        let r = try #require(try AppRelease.read(answer(), from: .gitHub)); #expect(r.version.description == "0.2" && r.sha256 == hex && r.notes == "New\n• a")
        #expect(try AppRelease.read(answer(extra: "\"draft\":true,"), from: .gitHub) == nil); #expect(try AppRelease.read(answer(extra: "\"prerelease\":true,"), from: .gitHub) == nil); #expect(try AppRelease.read(answer(name: "other.zip"), from: .gitHub) == nil); #expect(try AppRelease.read(answer(tag: "nightly"), from: .gitHub) == nil)
        for u in ["http://github.com/Vishvak365/switchback/releases/download/a.zip", "https://github.com.evil.example/Vishvak365/switchback/releases/a.zip", "https://github.com/other/switchback/releases/a.zip", "https://x@github.com/Vishvak365/switchback/releases/a.zip", "https://github.com/Vishvak365/switchback/releases/../../../o/a.zip", "file:///tmp/a.zip", ""] { #expect(throws: UpdateError.badAnswer, "\(u)") { try AppRelease.read(answer(url: u), from: .gitHub) } }
        for d in ["null", "\"\"", "\"sha256:12\"", "\"md5:\(hex)\"", "\"sha256:\(String(repeating: "zz", count: 32))\""] { #expect(throws: UpdateError.badAnswer) { try AppRelease.read(answer(digest: d), from: .gitHub) } }
        for d in ["", "[]", "{}", "<html>"] { #expect(throws: UpdateError.badAnswer) { try AppRelease.read(Data(d.utf8), from: .gitHub) } }; #expect(throws: UpdateError.badAnswer) { try AppRelease.read(answer(size: 0), from: .gitHub) }
        #expect(AppRelease.Source.test("http://127.0.0.1:9/x") != nil); for s in ["https://127.0.0.1/x", "http://example.com", "http://127.0.0.1.example.com/"] { #expect(AppRelease.Source.test(s) == nil) }
    }
    #if os(macOS)
    /// Asks the real GitHub and downloads the real app: SWITCHBACK_LIVE=1 swift test --filter theRealRelease. Worth doing after every release.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SWITCHBACK_LIVE"] != nil)) func theRealRelease() async throws {
        let r = try #require(try await AppRelease.newest(from: .gitHub)), d = FileManager.default.temporaryDirectory.appending(path: "live-\(UUID().uuidString)"); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: d) }
        let zip = try await r.fetch(into: d) { _ in }, app = try AppSwap.unpack(zip, version: r.version, id: "app.switchback.Switchback"); print("live: \(r.version) from \(r.page), notes \(r.notes.count) characters"); #expect(version(app) == r.version.description && !r.notes.contains("Unzip"))
    }
    func run(_ a: String...) throws { let p = Process(); p.executableURL = URL(fileURLWithPath: a[0]); p.arguments = Array(a.dropFirst()); p.standardError = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; try p.run(); p.waitUntilExit(); try #require(p.terminationStatus == 0) }
    /// A tiny app, sealed the way ours is.
    func app(_ at: URL, _ version: String, id: String = "app.test", needs: String = "14.0") throws { let c = at.appending(path: "Contents"); try FileManager.default.createDirectory(at: c.appending(path: "MacOS"), withIntermediateDirectories: true); try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: c.appending(path: "MacOS/T").path)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleExecutable": "T", "CFBundlePackageType": "APPL", "LSMinimumSystemVersion": needs], format: .xml, options: 0).write(to: c.appending(path: "Info.plist")); try run("/usr/bin/codesign", "--force", "--sign", "-", at.path) }
    func version(_ a: URL) -> String? { (NSDictionary(contentsOf: a.appending(path: "Contents/Info.plist")) as? [String: Any])?["CFBundleShortVersionString"] as? String }

    @Test func aWholeUpdateIsSwappedInAndABadOneNeverIs() throws {
        let f = FileManager.default, root = f.temporaryDirectory.appending(path: "swap-\(UUID().uuidString)"); defer { try? f.removeItem(at: root) }; let place = root.appending(path: "Apps/S.app"); try app(place, "0.1"); #expect(AppSwap.place(of: place) == .fine); let v = try #require(AppVersion("0.2")); var k = 0
        func pack(_ make: (URL) throws -> Void) throws -> URL { k += 1; let d = root.appending(path: "w\(k)"), src = d.appending(path: "src/S.app"); try f.createDirectory(at: src.deletingLastPathComponent(), withIntermediateDirectories: true); try make(src); let z = d.appending(path: "a.zip"); try run("/usr/bin/ditto", "-c", "-k", "--norsrc", "--keepParent", src.path, z.path); return z }
        #expect(throws: UpdateError.notSwitchback) { try AppSwap.unpack(pack { try app($0, "0.3") }, version: v, id: "app.test") }; #expect(throws: UpdateError.notSwitchback) { try AppSwap.unpack(pack { try app($0, "0.2", id: "app.evil") }, version: v, id: "app.test") }; #expect(throws: UpdateError.needsNewerSystem("99")) { try AppSwap.unpack(pack { try app($0, "0.2", needs: "99") }, version: v, id: "app.test") }
        #expect(throws: UpdateError.damaged) { try AppSwap.unpack(pack { try app($0, "0.2"); let i = $0.appending(path: "Contents/Info.plist"); try (Data(contentsOf: i) + Data(" ".utf8)).write(to: i) }, version: v, id: "app.test") }
        let junk = root.appending(path: "junk/a.zip"); try f.createDirectory(at: junk.deletingLastPathComponent(), withIntermediateDirectories: true); try Data(repeating: 7, count: 5000).write(to: junk); #expect(throws: UpdateError.damaged) { try AppSwap.unpack(junk, version: v, id: "app.test") }; #expect(version(place) == "0.1")
        let new = try AppSwap.unpack(pack { try app($0, "0.2") }, version: v, id: "app.test"); try AppSwap.swap(new, place); #expect(version(place) == "0.2" && version(new) == "0.1"); try run("/usr/bin/codesign", "--verify", "--strict", place.path)
        #expect(throws: UpdateError.self) { try AppSwap.swap(root.appending(path: "gone.app"), place) }; #expect(version(place) == "0.2")
        try f.setAttributes([.posixPermissions: 0o500], ofItemAtPath: place.deletingLastPathComponent().path); #expect(AppSwap.place(of: place) == .locked); #expect(throws: UpdateError.self) { try AppSwap.swap(new, place) }; try f.setAttributes([.posixPermissions: 0o700], ofItemAtPath: place.deletingLastPathComponent().path); #expect(version(place) == "0.2")
        #expect(AppSwap.place(of: URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/1/d/Switchback.app")) == .moveFirst)
    }
    #endif
}
