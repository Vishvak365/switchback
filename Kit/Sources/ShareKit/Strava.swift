import Foundation

public struct StravaTokens: Codable, Equatable, Sendable {
    public var access: String, refresh: String
    public var expires: Double
    public var athlete: String?
}

/// The rider's own Strava API application. An open-source app cannot ship a shared
/// secret, so each rider (or whoever distributes a build) supplies one.
public struct StravaApp: Codable, Equatable, Sendable {
    public var clientID: String, clientSecret: String
    /// Strava has said that its address will change in 2027, so it is not fixed in code.
    public var base = URL(string: "https://www.strava.com")!
    public init(clientID: String, clientSecret: String) { self.clientID = clientID; self.clientSecret = clientSecret }
}

public enum StravaError: LocalizedError, Equatable {
    case notConnected, denied, missingPermission, rateLimited, rejected(String), offline, tookTooLong
    public var errorDescription: String? {
        switch self {
        case .notConnected: "Connect Strava first."
        case .denied: "Strava wasn't connected because access was declined."
        case .missingPermission: "Strava is connected, but without permission to upload. Connect again and leave the upload box ticked."
        case .rateLimited: "Strava is limiting uploads right now. The ride is saved and will be sent later."
        case .rejected(let why): "Strava didn't accept the ride: \(why)"
        case .offline: "Couldn't reach Strava. The ride is saved and will be sent later."
        case .tookTooLong: "Strava is still processing the ride. It should appear there soon."
        }
    }
    /// Worth sending again later without asking.
    public var isTemporary: Bool { self == .rateLimited || self == .offline }
}

public actor StravaClient {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let app: StravaApp
    private var tokens: StravaTokens?
    private var refreshing: Task<StravaTokens, Error>?
    private let store: @Sendable (StravaTokens?) -> Void
    private let fetch: Fetch
    private let sleep: @Sendable (Double) async throws -> Void

    /// - Parameter store: called with every new set of tokens. Save them in the Keychain:
    ///   Strava replaces the refresh token, and the old one stops working.
    public init(app: StravaApp, tokens: StravaTokens?, store: @escaping @Sendable (StravaTokens?) -> Void,
                fetch: @escaping Fetch = { let (d, r) = try await URLSession.shared.data(for: $0); guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }; return (d, h) },
                sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.app = app; self.tokens = tokens; self.store = store; self.fetch = fetch; self.sleep = sleep
    }
    public var isConnected: Bool { tokens != nil }

    // MARK: Connecting

    public nonisolated func signInURL(redirect: URL, state: String) -> URL {
        let page = app.base.appending(path: "oauth/authorize"); guard var c = URLComponents(url: page, resolvingAgainstBaseURL: false) else { return page }
        c.queryItems = [.init(name: "client_id", value: app.clientID), .init(name: "redirect_uri", value: redirect.absoluteString), .init(name: "response_type", value: "code"),
                        .init(name: "approval_prompt", value: "auto"), .init(name: "scope", value: "activity:write"), .init(name: "state", value: state)]
        return c.url ?? page
    }
    /// - Parameter state: the value given to `signInURL`. A reply without it is not ours.
    public func finishSignIn(_ callback: URL, state: String) async throws {
        let q = Dictionary((URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        guard q["state"] == state, q["error"] == nil, let code = q["code"], !code.isEmpty else { throw StravaError.denied }
        guard (q["scope"] ?? "").contains("activity:write") else { throw StravaError.missingPermission }
        try await exchange(["code": code, "grant_type": "authorization_code"])
    }
    public func disconnect() { tokens = nil; store(nil) }

    @discardableResult private func exchange(_ extra: [String: String]) async throws -> StravaTokens {
        var r = URLRequest(url: app.base.appending(path: "api/v3/oauth/token")); r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(extra.merging(["client_id": app.clientID, "client_secret": app.clientSecret]) { a, _ in a })
        struct Reply: Decodable { struct Athlete: Decodable { var firstname: String? }; var access_token: String; var refresh_token: String; var expires_at: Double; var athlete: Athlete? }
        let a = try JSONDecoder().decode(Reply.self, from: try await call(r))
        let t = StravaTokens(access: a.access_token, refresh: a.refresh_token, expires: a.expires_at, athlete: a.athlete?.firstname ?? tokens?.athlete)
        tokens = t; store(t); return t
    }
    private func access() async throws -> String {
        guard let t = tokens else { throw StravaError.notConnected }
        if t.expires - Date.now.timeIntervalSince1970 > 300 { return t.access }
        // Two uploads at once must not both spend the single-use refresh token.
        if let r = refreshing { return try await r.value.access }
        let r = Task { try await exchange(["refresh_token": t.refresh, "grant_type": "refresh_token"]) }
        refreshing = r; defer { refreshing = nil }
        return try await r.value.access
    }
    private func call(_ r: URLRequest) async throws -> Data {
        let d: Data, h: HTTPURLResponse
        do { (d, h) = try await fetch(r) } catch is CancellationError { throw CancellationError() } catch { throw StravaError.offline }
        struct Problem: Decodable { var message: String?; var error: String? }
        switch h.statusCode {
        case 200..<300: return d
        case 401: tokens = nil; store(nil); throw StravaError.notConnected
        case 403: throw StravaError.missingPermission
        case 429: throw StravaError.rateLimited
        case 500...: throw StravaError.offline
        default: let p = try? JSONDecoder().decode(Problem.self, from: d); throw StravaError.rejected(p?.error ?? p?.message ?? "error \(h.statusCode)")
        }
    }

    // MARK: Uploading

    /// Sends a ride and waits until Strava has made an activity of it.
    /// - Parameter id: any stable name for the ride. Sending the same ride twice gives the same activity.
    public func upload(fit: Data, name: String, description: String, id: String) async throws -> Int64 {
        let boundary = "switchback-\(UUID().uuidString)"
        var r = URLRequest(url: app.base.appending(path: "api/v3/uploads")); r.httpMethod = "POST"; r.timeoutInterval = 60
        r.setValue("Bearer \(try await access())", forHTTPHeaderField: "Authorization")
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var b = Data()
        for (k, v) in [("data_type", "fit"), ("sport_type", "VirtualRide"), ("trainer", "1"), ("name", name), ("description", description), ("external_id", "\(id).fit")] {
            b += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n".utf8)
        }
        b += Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"ride.fit\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8) + fit + Data("\r\n--\(boundary)--\r\n".utf8)
        r.httpBody = b
        struct Status: Decodable { var id: Int64; var error: String?; var activity_id: Int64? }
        var s = try JSONDecoder().decode(Status.self, from: try await call(r))
        for wait in [2.0, 2, 3, 3, 5, 5, 8, 8, 10, 10] {
            if let a = s.activity_id { return a }
            if let e = s.error {
                if let a = Self.duplicate(e) { return a }
                throw StravaError.rejected(e)
            }
            try await sleep(wait)
            var q = URLRequest(url: app.base.appending(path: "api/v3/uploads/\(s.id)")); q.setValue("Bearer \(try await access())", forHTTPHeaderField: "Authorization")
            s = try JSONDecoder().decode(Status.self, from: try await call(q))
        }
        throw StravaError.tookTooLong
    }
    /// "… duplicate of <a href='/activities/123'>…" means the ride is already there.
    static func duplicate(_ e: String) -> Int64? {
        guard e.localizedCaseInsensitiveContains("duplicate"), let m = e.firstMatch(of: #/(?:activities/|activity )(\d+)/#) else { return nil }
        return Int64(m.1)
    }
}
