import Testing
import Foundation
@testable import RideCore

/// screenshots/README.md shows every road. After adding one, run tools/pictures.py.
@Test func everyRoadHasItsPicture() throws {
    let root = URL(filePath: #filePath).appending(path: "../../../../screenshots").standardized
    let text = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
    for r in RouteLibrary.all {
        let p = "roads/\(r.id).jpg"
        #expect(text.contains(p) && text.contains("**\(r.name)**"), "\(r.name) is missing from screenshots/README.md")
        #expect(FileManager.default.fileExists(atPath: root.appending(path: p).path), "\(r.name) has no picture")
    }
}
