import Foundation
import Testing
@testable import SensorKit
@Suite struct PhoneRemoteTests {
    @Test func onlyTheKeyOpensIt() async throws {
        final class Box: @unchecked Sendable { var p: [PhoneRemote.Press] = [] }; let box = Box(), r = PhoneRemote(); r.onPress = { box.p.append($0) }; let port = try await r.start(); defer { r.stop() }; let base = "http://127.0.0.1:\(port)"
        func call(_ path: String, _ method: String = "GET") async throws -> (Int, Data) { var q = URLRequest(url: URL(string: base + path)!); q.httpMethod = method; let (d, x) = try await URLSession.shared.data(for: q); return ((x as! HTTPURLResponse).statusCode, d) }
        #expect(try await call("/").0 == 404); #expect(try await call("/wrong/press/up", "POST").0 == 404); #expect(try await call("/\(r.key)").0 == 200)
        #expect(try await call("/\(r.key)/press/up", "POST").0 == 204); #expect(try await call("/\(r.key)/press/up").0 == 404); #expect(try await call("/\(r.key)/press/rm", "POST").0 == 404); #expect(box.p == [.up])
        r.set(.init(gear: "12", watts: 151, heart: 140, target: 150, mode: "erg", step: "Hold")); #expect(try JSONDecoder().decode(PhoneRemote.Status.self, from: try await call("/\(r.key)/status").1).watts == 151)
    }
}
