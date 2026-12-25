import Testing
import Foundation
@testable import ShareKit

/// Stands in for Strava. No test here talks to the real one.
final class FakeStrava: @unchecked Sendable {
    var log: [URLRequest] = [], polls = 0, refreshes = 0, uploadReply = #"{"id":9,"error":null,"activity_id":null}"#, status = 201, saved: [StravaTokens?] = []
    let lock = NSLock()
    func client(expires: Double = 9e9) -> StravaClient {
        StravaClient(app: .init(clientID: "1", clientSecret: "s"), tokens: .init(access: "A", refresh: "R", expires: expires), store: { [self] in saved.append($0) }, fetch: { [self] in reply($0) }, sleep: { _ in })
    }
    func reply(_ r: URLRequest) -> (Data, HTTPURLResponse) {
        lock.withLock {
            log.append(r); var code = 200, body = "{}"
            switch r.url!.path {
            case "/api/v3/oauth/token": refreshes += 1; body = #"{"access_token":"A2","refresh_token":"R2","expires_at":9000000000,"athlete":{"firstname":"Ann"}}"#
            case "/api/v3/uploads": code = status; body = uploadReply
            default: polls += 1; body = polls < 3 ? #"{"id":9,"error":null,"activity_id":null}"# : #"{"id":9,"error":null,"activity_id":777}"#
            }
            return (Data(body.utf8), HTTPURLResponse(url: r.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
        }
    }
}
struct StravaTests {
    @Test func uploadsAsAnIndoorRideAndWaits() async throws {
        let f = FakeStrava(); #expect(try await f.client().upload(fit: Data([1, 2, 3]), name: "Harbour Loop", description: "", id: "x") == 777)
        let r = f.log[0], body = String(decoding: r.httpBody!, as: UTF8.self)
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer A"); #expect(body.contains("VirtualRide")); #expect(body.contains("name=\"trainer\"\r\n\r\n1")); #expect(body.contains("x.fit")); #expect(!r.url!.absoluteString.contains("A2"))
    }
    @Test func expiredTokensAreRenewedOnceAndSaved() async throws {
        let f = FakeStrava(); let c = f.client(expires: 0)
        async let a = c.upload(fit: Data(), name: "", description: "", id: "a"); async let b = c.upload(fit: Data(), name: "", description: "", id: "b"); _ = try await (a, b)
        #expect(f.refreshes == 1); #expect(f.saved.last??.refresh == "R2")
    }
    @Test func sendingTwiceFindsTheSameRide() async throws {
        let f = FakeStrava(); f.uploadReply = #"{"id":9,"error":"x.fit duplicate of <a href='/activities/4242' target='_blank'>Ride</a>","activity_id":null}"#
        #expect(try await f.client().upload(fit: Data(), name: "", description: "", id: "x") == 4242)
    }
    @Test func problemsAreExplained() async {
        for (code, want) in [(429, StravaError.rateLimited), (403, .missingPermission), (401, .notConnected), (502, .offline)] {
            let f = FakeStrava(); f.status = code; await #expect(throws: want) { try await f.client().upload(fit: Data(), name: "", description: "", id: "x") }
        }
    }
    @Test func signInChecksThatTheReplyIsOurs() async throws {
        let f = FakeStrava(), c = f.client(); let u = c.signInURL(redirect: URL(string: "http://127.0.0.1:4872/strava")!, state: "zz").absoluteString
        #expect(u.contains("scope=activity:write")); #expect(u.contains("state=zz"))
        await #expect(throws: StravaError.denied) { try await c.finishSignIn(URL(string: "http://127.0.0.1/?state=other&code=1&scope=activity:write")!, state: "zz") }
        await #expect(throws: StravaError.missingPermission) { try await c.finishSignIn(URL(string: "http://127.0.0.1/?state=zz&code=1&scope=read")!, state: "zz") }
        try await c.finishSignIn(URL(string: "http://127.0.0.1/?state=zz&code=1&scope=read,activity:write")!, state: "zz"); #expect(f.saved.last??.athlete == "Ann")
    }
}
