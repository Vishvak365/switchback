import Foundation
import RideCore

/// Who someone is. Sent once, on joining.
public struct RiderCard: Codable, Equatable, Sendable {
    /// Made up by the app on first launch. Says nothing about the person.
    public var id: String
    public var name: String
    public var kit: KitStyle
    public var weightKg: Double
    public var heightCm: Double
    public var ftp: Double
    public init(id: String, profile p: RiderProfile) { self.id = id; name = String(p.name.prefix(24)); kit = p.kit; weightKg = p.weightKg; heightCm = p.heightCm; ftp = p.ftp }
    /// What somebody else's app says about them, made safe to use.
    var sound: RiderCard { var p = RiderProfile(); p.name = name; p.weightKg = weightKg; p.heightCm = heightCm; p.ftp = ftp; p.kit = kit; return RiderCard(id: String(id.prefix(80)), profile: p.sound) }
}

/// Where someone is and how they are riding. Seventeen bytes, several times a second.
public struct RiderState: Equatable, Sendable {
    public var time: UInt32       // Relay clock, ms, wrapping.
    public var distance: Double
    public var speed: Double
    public var power: Double
    public var heartRate: Double?
    public var cadence: Double
    public var lane: Double
    public var isPaused: Bool
    public static let size = 17, kind: UInt8 = 1

    public init(time: UInt32 = 0, distance: Double, speed: Double, power: Double, heartRate: Double? = nil, cadence: Double = 0, lane: Double = 1.7, isPaused: Bool = false) {
        self.time = time; self.distance = distance; self.speed = speed; self.power = power; self.heartRate = heartRate; self.cadence = cadence; self.lane = lane; self.isPaused = isPaused
    }
    public var data: Data {
        var d = Data([Self.kind])
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        put(time); put(Float(distance).bitPattern); put(UInt16(min(max(speed * 100, 0), 65535))); put(UInt16(min(max(power, 0), 65535)))
        put(UInt8(min(max(heartRate ?? 0, 0), 255))); put(UInt8(min(max(cadence, 0), 255))); put(Int8(min(max(lane * 20, -127), 127))); put(UInt8(isPaused ? 1 : 0))
        return d
    }
    public init?(_ d: Data) {
        let b = [UInt8](d)
        guard b.count >= Self.size, b[0] == Self.kind else { return nil }
        func u16(_ i: Int) -> UInt16 { UInt16(b[i]) | UInt16(b[i + 1]) << 8 }
        func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i + 2)) << 16 }
        let x = Float(bitPattern: u32(5))
        guard x.isFinite, abs(x) < 1e7 else { return nil }
        self.init(time: u32(1), distance: Double(x), speed: Double(u16(9)) / 100, power: Double(u16(11)), heartRate: b[13] == 0 ? nil : Double(b[13]), cadence: Double(b[14]), lane: Double(Int8(bitPattern: b[15])) / 20, isPaused: b[16] & 1 != 0)
    }
}

/// What every member of a room agrees on. Kept by the relay so that a late joiner gets it.
public struct RoomPlan: Codable, Equatable, Sendable {
    public var routeID: String?
    /// For imported roads, which the other side does not have.
    public var routeFile: Data?
    public var workout: Workout?
    /// Relay clock, ms. Everyone starts at the same moment.
    public var startAt: Double?
    public var rules: String
    /// Real roads have seasons and hours, and friends should see the same day.
    public var season: String?, hour: Double?
    public init(routeID: String? = nil, routeFile: Data? = nil, workout: Workout? = nil, startAt: Double? = nil, rules: String = "together", season: String? = nil, hour: Double? = nil) { self.season = season; self.hour = hour; self.routeID = routeID; self.routeFile = routeFile; self.workout = workout; self.startAt = startAt; self.rules = rules }
}

/// JSON messages. Unknown kinds are ignored, so old and new versions can ride together.
public struct Envelope: Codable, Sendable {
    public struct Peer: Codable, Equatable, Sendable { public var peer: Int; public var card: RiderCard }
    public var t: String
    public var v: Int?
    public var room: String?
    public var card: RiderCard?
    public var peer: Int?
    public var peers: [Peer]?
    public var plan: RoomPlan?
    public var say: String?
    public var sent: Double?
    public var now: Double?
    public var why: String?
    public init(_ t: String) { self.t = t }
    public static let version = 1
    public var data: Data { (try? JSONEncoder().encode(self)) ?? Data("{\"t\":\"\"}".utf8) } // An empty kind is ignored by everyone.
    public init?(_ d: Data) { guard var e = try? JSONDecoder().decode(Self.self, from: d) else { return nil }; e.card = e.card?.sound; e.peers = e.peers?.prefix(100).map { .init(peer: $0.peer, card: $0.card.sound) }; self = e }
}

public enum RoomCode {
    /// No 0/O, 1/I/L, or U: codes get read aloud by people who are out of breath.
    static let letters = Array("23456789ABCDEFGHJKMNPQRSTVWXYZ")
    public static func make() -> String { var g = SystemRandomNumberGenerator(); return String((0..<6).map { _ in letters.randomElement(using: &g) ?? "A" }) }
    public static func clean(_ s: String) -> String? {
        let c = s.uppercased().filter { $0.isLetter || $0.isNumber }
        return c.count == 6 && c.allSatisfy(letters.contains) ? c : nil
    }
}
