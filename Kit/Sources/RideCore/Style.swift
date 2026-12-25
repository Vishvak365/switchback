import Foundation

/// The bikes in the garage. The numbers are typical published differences, not claims about a real product.
public enum BikeKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case aero, climber, tri, gravel, steel
    public var id: String { rawValue }
    public var name: String { switch self { case .aero: "Aero road"; case .climber: "Climber"; case .tri: "Triathlon"; case .gravel: "Gravel"; case .steel: "Classic steel" } }
    public var note: String { switch self { case .aero: "Deep wheels, wing bar. Fastest road bike on the flat."; case .climber: "Shallow wheels, thin tubes. Lightest here."; case .tri: "Disc wheel and aero bars. Your body lies down when the road allows it."; case .gravel: "43 mm tyres and flared bars. Comfortable, a little slower."; case .steel: "Thin steel tubes, polished parts, 32 spokes. Slowest, and worth it." } }
    /// Mass in kilograms, change in drag area in m², rolling resistance.
    public var kg: Double { switch self { case .aero: 7.9; case .climber: 6.9; case .tri: 9.0; case .gravel: 9.2; case .steel: 9.4 } }
    public var dragArea: Double { switch self { case .aero: -0.012; case .climber: 0; case .tri: -0.055; case .gravel: 0.012; case .steel: 0.010 } }
    public var rolling: Double { switch self { case .gravel: 0.0052; case .steel: 0.0043; default: 0.0040 } }
}
public enum HelmetShape: String, Codable, CaseIterable, Sendable { case vented, aero
    public var name: String { self == .vented ? "Vented" : "Aero" } }
public enum PaintFinish: String, Codable, CaseIterable, Sendable { case gloss, matte, metallic
    public var name: String { rawValue.capitalized } }
/// Jersey patterns. The last three are drawn from rides that happened.
public enum KitPattern: UInt8, Codable, CaseIterable, Sendable { case solid = 0, classic, hoops, sash, fade, dots, climb, power, weeks
    public var name: String { ["Solid", "Classic", "Hoops", "Sash", "Fade", "Dots", "Your climb", "Your power", "Your weeks"][Int(rawValue)] }
    public var isEarned: Bool { rawValue >= KitPattern.climb.rawValue } }

/// How a rider and bike look. Colours are sRGB hex so they survive the trip to other riders. Files and messages from older versions still load: missing fields get defaults.
public struct KitStyle: Codable, Equatable, Sendable {
    public var jersey: UInt32 = 0xE7AE2B, accent: UInt32 = 0x293A54, trim: UInt32 = 0xE8E6DF, shorts: UInt32 = 0x1E1F23, socks: UInt32 = 0xF0EEE8, gloves: UInt32 = 0x26272B
    public var helmet: UInt32 = 0xF1EEE7, shoes: UInt32 = 0xEDEBE6, lens: UInt32 = 0x59351F
    public var bike: UInt32 = 0x265681, fade: UInt32 = 0x265681, tape: UInt32 = 0x26262A
    public var skin: UInt32 = 0xB88771, hair: UInt32 = 0x35271F
    public var pattern: KitPattern = .classic, bikeKind: BikeKind = .aero, helmetShape: HelmetShape = .vented, finish: PaintFinish = .gloss
    public var femaleBody = false, ponytail = false, glovesOn = true, glasses = true, longSleeves = false
    /// 0 bare, 1 knee warmers, 2 full length.
    public var legs = 0
    /// Sock height, 0 low to 1 tall. Build, −1 slight to 1 solid.
    public var sockHeight = 0.5, build = 0.0
    /// Up to 48 heights, 0 to 255, for the patterns drawn from rides.
    public var series: [UInt8] = []
    public init() {}
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); func g<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decode(T.self, forKey: k) { v = x } }
        g(.jersey, &jersey); g(.accent, &accent); g(.trim, &trim); g(.shorts, &shorts); g(.socks, &socks); g(.gloves, &gloves); g(.helmet, &helmet); g(.shoes, &shoes); g(.lens, &lens); g(.bike, &bike); g(.fade, &fade); g(.tape, &tape); g(.skin, &skin); g(.hair, &hair)
        g(.pattern, &pattern); g(.bikeKind, &bikeKind); g(.helmetShape, &helmetShape); g(.finish, &finish); g(.femaleBody, &femaleBody); g(.ponytail, &ponytail); g(.glovesOn, &glovesOn); g(.glasses, &glasses); g(.longSleeves, &longSleeves); g(.legs, &legs); g(.sockHeight, &sockHeight); g(.build, &build); g(.series, &series)
        legs = min(max(legs, 0), 2); sockHeight = min(max(sockHeight.isFinite ? sockHeight : 0.5, 0), 1); build = min(max(build.isFinite ? build : 0, -1), 1); series = Array(series.prefix(48))
    }
    /// Heights for the climb jersey, from elevations.
    public static func series(from v: [Double], count: Int = 40) -> [UInt8] {
        guard v.count > 1, let lo = v.min(), let hi = v.max(), hi > lo else { return [] }
        return (0..<count).map { i in let x = Double(i) / Double(count - 1) * Double(v.count - 1), a = Int(x), b = min(a + 1, v.count - 1), y = v[a] + (v[b] - v[a]) * (x - Double(a)); return UInt8((40 + 215 * (y - lo) / (hi - lo)).rounded()) }
    }
}
