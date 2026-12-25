import Foundation
import simd

extension CentralParkRoad {
    static var path: [SIMD3<Double>] {
        var p = SIMD3(first.0, first.1, first.2), path = [SIMD3<Double>(p) / 100]
        if let d = Data(base64Encoded: steps, options: .ignoreUnknownCharacters), let raw = try? (d as NSData).decompressed(using: .zlib) as Data { raw.withUnsafeBytes { b in let s = b.bindMemory(to: Int16.self); for i in 0..<s.count / 3 { p = p &+ SIMD3(Int(Int16(littleEndian: s[i * 3])), Int(Int16(littleEndian: s[i * 3 + 1])), Int(Int16(littleEndian: s[i * 3 + 2]))); path.append(SIMD3<Double>(p) / 100) } } }
        return path
    }
}

/// One real day in one real place: where the sun goes, and how warm it gets.
public struct RealDay: Equatable, Sendable {
    public var season: Season, title, day, note: String
    /// Degrees north, degrees that the sun stands north of the equator, and the clock hour when it is highest.
    public var latitude, declination, noon: Double
    /// Typical lowest and highest air temperature of the day, °C, and metres above the sea.
    public var cold, warm, height: Double
    /// The hour that a ride there starts at, unless the rider picks one. Nil follows the clock.
    public var start: Double?
    /// The day in New York.
    public init(_ s: Season) {
        season = s; title = s.title; day = s.day; note = s.note; latitude = 40.78; height = 0; start = nil
        switch s { case .spring: (declination, noon, cold, warm) = (10.9, 12.92, 8, 17); case .summer: (declination, noon, cold, warm) = (22.2, 13.02, 21, 30); case .autumn: (declination, noon, cold, warm) = (-16.6, 11.67, 6, 14); case .winter: (declination, noon, cold, warm) = (-18.2, 12.13, -4, 2) }
    }
    /// The day in Chattanooga. Spring there is race day.
    static func chattanooga(_ s: Season) -> RealDay {
        var d = RealDay(s); d.latitude = 34.97; d.height = 230
        switch s {
        case .spring: d.title = "Race day"; d.day = "May 16"; d.note = "Arch, cones, crowds and two thousand athletes"; (d.declination, d.noon, d.cold, d.warm) = (19.1, 13.63, 14, 27); d.start = 7.75
        case .summer: d.note = "An ordinary day, with the traffic it has"; (d.declination, d.noon, d.cold, d.warm) = (22.2, 13.78, 21, 32)
        case .autumn: d.note = "Lookout Mountain in colour"; (d.declination, d.noon, d.cold, d.warm) = (-16.6, 12.42, 6, 18)
        case .winter: d.note = "Bare woods, brown fields, no snow"; (d.declination, d.noon, d.cold, d.warm) = (-18.2, 12.90, 0, 11) }
        return d
    }
    /// Clock hours at which the top of the sun meets the horizon.
    public var sunrise: Double { noon - halfDay(-0.833) }
    public var sunset: Double { noon + halfDay(-0.833) }
    /// Half the time that the sun spends above an angle, in hours.
    public func halfDay(_ degrees: Double) -> Double { let r = Double.pi / 180, a = (sin(degrees * r) - sin(latitude * r) * sin(declination * r)) / (cos(latitude * r) * cos(declination * r)); return acos(min(max(a, -1), 1)) / r / 15 }
    /// Typical air temperature through the day, °C.
    public func temperature(hour: Double) -> Double { (cold + warm) / 2 + (warm - cold) / 2 * cos((hour - 15) / 24 * 2 * .pi) }
    /// The hours that the pictures on the picker were taken at: from before dawn until the night.
    public var lookHours: [Double] { [sunrise - 0.7, sunrise + 0.35, sunrise + 1.8, noon, sunset - 1.8, sunset - 0.5, sunset + 0.5, sunset + 1.8] }
    /// Mass of a cubic metre of air at this height, kg.
    public func airDensity(hour: Double) -> Double { 101_325 * exp(-height / 8434) / (287.05 * (273.15 + temperature(hour: hour))) }
}

/// Four real days. Leaves, snow and the path of the sun all follow from the day.
public enum Season: String, Codable, CaseIterable, Sendable, Identifiable {
    case spring, summer, autumn, winter
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
    public var day: String { switch self { case .spring: "April 18"; case .summer: "July 10"; case .autumn: "November 8"; case .winter: "January 28" } }
    public var note: String { switch self { case .spring: "Cherry blossom round the Reservoir"; case .summer: "Full shade, late sunsets"; case .autumn: "Elms gone gold, leaves in the gutter"; case .winter: "Ploughed road, snow on both sides" } }
    public var index: Int { Self.allCases.firstIndex(of: self)! }
    /// The same day in New York, where the first of these roads are.
    public var latitude: Double { RealDay(self).latitude }
    public var declination: Double { RealDay(self).declination }
    public var noon: Double { RealDay(self).noon }
    public var sunrise: Double { RealDay(self).sunrise }
    public var sunset: Double { RealDay(self).sunset }
    public func temperature(hour: Double) -> Double { RealDay(self).temperature(hour: hour) }
    public var lookHours: [Double] { RealDay(self).lookHours }
    public func airDensity(hour: Double) -> Double { RealDay(self).airDensity(hour: hour) }
    /// What day and hour it is in New York.
    public static func now(_ d: Date = .now) -> (season: Season, hour: Double) { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York") ?? .current; let q = c.dateComponents([.hour, .minute], from: d); return (of(d, calendar: c), Double(q.hour ?? 10) + Double(q.minute ?? 0) / 60) }
    public static func of(_ d: Date, calendar: Calendar = .current) -> Season { switch calendar.component(.month, from: d) { case 3...5: .spring; case 6...9: .summer; case 10...11: .autumn; default: .winter } }
}

extension Route {
    /// True for surveyed roads that exist.
    public var isReal: Bool { RouteLibrary.real.contains { $0.id == id } }
    public var town: String? { id == "central-park" ? "Manhattan, New York" : id == "nine-w" ? "Fort Lee, New Jersey, to Nyack, New York" : isChattanooga ? "Chattanooga, Tennessee, and north-west Georgia" : nil }
    /// What the days are like there.
    public func day(_ s: Season) -> RealDay { if isChattanooga { return .chattanooga(s) }; var d = RealDay(s); if id.hasPrefix("nine-w") { d.note = switch s { case .spring: "First green over the Palisades"; case .summer: "Deep shade, and everybody is out"; case .autumn: "The whole ridge in colour"; case .winter: "Bare woods, banks along the shoulder" } }; return d }
    /// This road or one of its stretches.
    private var isChattanooga: Bool { id.hasPrefix("chattanooga") }
    /// The morning when the road is closed for a race.
    public func isRace(_ s: Season) -> Bool { isChattanooga && s == .spring }
    /// The season that a road is famous for. It opens on that one until the rider picks another.
    public var greatDay: Season? { isChattanooga ? .spring : nil }
    /// Whose leaves the trees wear: in the south the woods are full by the middle of May.
    public func leaves(_ s: Season) -> Season { isChattanooga && s == .spring ? .summer : s }
    public func hasSnow(_ s: Season) -> Bool { s == .winter && !isChattanooga }
    /// A ride out to somewhere and home on the other side of the same road.
    public var isOutAndBack: Bool { id == "nine-w" }
    /// Where on the ride those are who come towards somebody here, or nil when nobody does.
    public func otherSide(_ along: Double) -> Double? {
        let L = length; if id == "nine-w" { return L - along }; guard id == "chattanooga", along < 11_200 || along > L - 11_200 else { return nil }
        let p = position(along: along); var best = (d: 24.0, s: -1.0); for k in -90...90 { let s = L - along + Double(k) * 8; if s < 0 || s > L || abs(s - along) < 200 { continue }; let q = position(along: s), d = hypot(q.x - p.x, q.z - p.z); if d < best.d { best = (d, s) } }; return best.s < 0 ? nil : best.s
    }
    /// A road that is too long to be in memory whole comes in stretches: from which metre each is needed.
    public var stretches: [(from: Double, index: Int)] { id == "nine-w" ? NineWRoad.stretches : id == "chattanooga" ? ChattanoogaRoad.stretches : [] }
    public func stretch(at along: Double) -> Int { let s = isLoop ? (along.truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length) : along; return stretches.last { $0.from <= s }?.index ?? 0 }
    /// Metres from a road's drawn line to where people ride on it, to the right. The line of the park's drive is its middle, the line of 9W is the rider's own.
    public var inside: Double { id == "central-park" ? 1.4 : id == "nine-w" ? 1.7 : id == "chattanooga" ? 1.7 : 0 }
    /// How much lower the road is this far to the right of the line: it falls away from its middle, and in Chattanooga it leans into the bends as surveyed.
    public func fall(_ right: Double, along: Double) -> Double { id == "chattanooga" ? -right * Self.tilt(along) : (stretches.isEmpty ? abs(right) : right) * 0.015 }
    private static let tilts: [Int8] = Data(base64Encoded: ChattanoogaRoad.tilt).flatMap { try? ($0 as NSData).decompressed(using: .zlib) as Data }.map { $0.map { Int8(bitPattern: $0) } } ?? [0, 0]
    private static func tilt(_ along: Double) -> Double { let f = min(max(along / 8, 0), Double(tilts.count) - 1.001), i = Int(f), t = f - Double(i); return tilts.count < 2 ? 0 : (Double(tilts[i]) * (1 - t) + Double(tilts[i + 1]) * t) / 1000 }
    /// How much higher the asphalt is `u` metres right of its middle, where it is banked by `bank`: a straight falls off to both sides, a bend to one.
    public static func rise(_ bank: Float, _ u: Float) -> Float { bank * u - abs(u) * 0.015 * min(max(1.3 - 14 * abs(bank), 0), 1) }
}
extension RouteLibrary {
    /// Surveyed roads that exist. They are not on the island, and they have real days instead of one endless July.
    public static let real: [Route] = [centralPark, nineW, chattanooga]

    /// A long road is stored as how its steps change, all x, then all y, then all z, in centimetres.
    private static func unfold(_ first: (Int, Int, Int), _ count: Int, _ steps: String) -> [SIMD3<Double>] {
        var p = SIMD3(first.0, first.1, first.2), path: [SIMD3<Double>] = []; path.reserveCapacity(count)
        if let d = Data(base64Encoded: steps, options: .ignoreUnknownCharacters), let raw = try? (d as NSData).decompressed(using: .zlib) as Data, raw.count == (count - 1) * 6 { raw.withUnsafeBytes { b in let s = b.bindMemory(to: Int16.self), n = count - 1; var v = SIMD3<Int>.zero; path.append(SIMD3<Double>(p) / 100); for i in 0..<n { v = v &+ SIMD3(Int(Int16(littleEndian: s[i])), Int(Int16(littleEndian: s[n + i])), Int(Int16(littleEndian: s[2 * n + i]))); p = p &+ v; path.append(SIMD3<Double>(p) / 100) } } }
        return path.isEmpty ? [SIMD3<Double>(p) / 100, SIMD3<Double>(p) / 100 + [2, 0, 0]] : path
    }

    /// The road that half of New York's cyclists ride on a Saturday, from the car park at the bridge to the end of the road at Nyack Beach, and home again on the other side.
    public static let nineW: Route = {
        let path = unfold(NineWRoad.first, NineWRoad.count, NineWRoad.steps)
        let L = 65_358.0; func at(_ id: String, _ name: String, _ s: Double, _ away: Double, _ note: String) -> Place { Place("nw-" + id, name, .landmark, at: s / L, away: away, note) }
        let geo = path.map { GeoPoint(lat: 40.985 - $0.z / 111_046, lon: -73.93 + $0.x / (111_320 * cos(40.985 * .pi / 180))) }
        return Route(id: "nine-w", name: "9W to Nyack", blurb: "Out from the car park at the George Washington Bridge, up 9W along the Palisades, through Piermont and Nyack to the beach at the end of the road, and back.", biome: .park, seed: 1929, isLoop: true, path: path, geo: geo,
            segments: [Segment(id: "nine-w-nyack", name: "Nyack Hill", kind: .climb, start: 27576, end: 28106), Segment(id: "nine-w-sprint", name: "Piermont Sprint", kind: .sprint, start: 24100, end: 24500), Segment(id: "nine-w-sparkill", name: "Out of Sparkill", kind: .climb, start: 44620, end: 47070), Segment(id: "nine-w-state-line", name: "State Line Hill", kind: .climb, start: 47450, end: 49910)],
            places: [
                at("bridge", "George Washington Bridge", 470, 158, "Open since 1931, and still the busiest road bridge there is. Most riders from the city start by crossing it."), at("bikes", "Strictly Bicycles", 1352, 20, "The bike shop on Hudson Terrace, where many Saturday rides begin."),
                at("market", "9W Market", 19950, -12, "Coffee and eggs just over the state line. Look for the pile of bikes."), at("creek", "Sparkill Creek", 23190, -130, "The marsh behind Piermont. The road crosses the creek on a little bridge."),
                at("flywheel", "The Flywheel", 23744, 146, "It drove the paper mill that stood by the water here."), at("pier", "Piermont Pier", 23800, 300, "A mile out into the Hudson. Half a million soldiers sailed for Europe from the end of it."),
                at("cuomo", "Mario Cuomo Bridge", 27380, 700, "Two decks, five kilometres long. It took over from the old Tappan Zee Bridge in 2017."), at("spoon", "Runcible Spoon", 29594, 15, "The bakery in Nyack where half of the riders turn round."),
                at("hopper", "Edward Hopper House", 29960, -42, "The painter was born here in 1882, with the light of the river in his bedroom window."), at("hook", "Hook Mountain", 32560, -300, "Cliffs over Nyack Beach, where the road ends. Turn round and ride home."),
                at("memorial", "Memorial Park", 36454, -151, "Nyack's lawn by the river, with the long bridge behind it."), at("tallman", "Tallman Mountain", 43994, -540, "The low banks in these woods were built for oil tanks that never came."),
                at("state-line", "State Line Lookout", 48708, -511, "The highest point of the Palisades cliffs, 160 metres above the river."), at("armstrong", "Armstrong Tower", 51878, 204, "Edwin Armstrong put up this mast in 1938 to show the world FM radio.")])
    }()

    /// The bike leg of the half-distance triathlon that Chattanooga holds every May, arch to arch: out of town through St. Elmo, down the valley under Lookout Mountain, round the cove, and home through Chickamauga. Surveyed from laser flights and aerial photographs; the course is the one of 2026.
    public static let chattanooga: Route = {
        let path = unfold(ChattanoogaRoad.first, ChattanoogaRoad.count, ChattanoogaRoad.steps), L = 91_460.0; func at(_ id: String, _ name: String, _ s: Double, _ away: Double, _ note: String) -> Place { Place("ch-" + id, name, .landmark, at: s / L, away: away, note) }
        let geo = path.map { GeoPoint(lat: 34.88 - $0.z / 110_940, lon: -85.35 + $0.x / (111_320 * cos(34.88 * .pi / 180))) }
        return Route(id: "chattanooga", name: "Chattanooga Half", blurb: "The bike course of the half-distance triathlon in May, arch to arch: along the river, out through St. Elmo, down the valley under Lookout Mountain, up Andrews Lane, over Hog Jowl Road and home through Chickamauga.", biome: .park, seed: 1816, isLoop: false, path: path, geo: geo,
            segments: [Segment(id: "chattanooga-andrews", name: "Andrews Lane", kind: .climb, start: 41_500, end: 41_920), Segment(id: "chattanooga-last", name: "The Last Hill", kind: .climb, start: 67_200, end: 69_820), Segment(id: "chattanooga-river", name: "Riverfront Sprint", kind: .sprint, start: 90_700, end: 91_180)],
            places: [
                at("landing", "Ross's Landing", 60, -90, "Chattanooga began here in 1816 as a trading post on the river. The bikes stand in the car park beside the road."), at("incline", "Incline Railway", 7372, 150, "Up the side of Lookout Mountain since 1895. At its steepest it climbs almost 73 metres in every hundred."),
                at("point", "Point Park", 7840, 1490, "The prow of Lookout Mountain, well over 400 metres above the river. In November 1863 they fought up there above the clouds."), at("line", "State Line", 10_244, 0, "Tennessee behind you, Georgia ahead. The road is called 193 from here."),
                at("cooper", "Cooper Heights", 31_404, 12, "The stop sign at Highway 136. Slow down, look both ways, and go on south."), at("cassandra", "Cassandra Baptist Church", 33_130, -52, "One of a dozen little churches on the way. On race morning they are out on the lawn."),
                at("cove", "West Cove Road", 35_824, -10, "Into McLemore Cove: Lookout Mountain on the right, Pigeon Mountain on the left, and nothing between them but farms."), at("andrews", "Andrews Lane", 41_500, 0, "A sharp left and straight up: thirty metres in four hundred, the steepest of the day. Be in the small ring before the corner."),
                at("jowl", "Hog Jowl Road", 44_608, 0, "Old, narrow and never flat, along the foot of Pigeon Mountain."), at("church", "Cove Methodist Church", 57_188, -70, "The northern door of the cove. From here the road runs out to Chickamauga."),
                at("gordon", "Gordon-Lee Mansion", 64_244, -206, "Built in 1847. Headquarters before the battle of Chickamauga, and a hospital after it."), at("spring", "Crawfish Spring", 64_232, 56, "Cold water out of the rock in the middle of town."),
                at("hill", "The Last Hill", 69_820, 0, "The highest the road gets on the way home. Down the other side, right on 193, and it is flat to the river."), at("aquarium", "Tennessee Aquarium", 91_170, 34, "The glass peaks at the end of the river road have stood here since 1992. They tell you the ride is almost done.")])
    }()

    public static let centralPark: Route = {
        let path = CentralParkRoad.path
        let o = GeoPoint(lat: 40.7823, lon: -73.9654), geo = path.map { GeoPoint(lat: o.lat - $0.z / GeoPoint.metresPerDegreeLat(o.lat), lon: o.lon + $0.x / GeoPoint.metresPerDegreeLon(o.lat)) }
        let L = 9770.0; func at(_ id: String, _ name: String, _ s: Double, _ away: Double, _ note: String) -> Place { Place("cp-" + id, name, .landmark, at: s / L, away: away, note) }
        return Route(id: "central-park", name: "Central Park Loop", blurb: "The whole Park Drive, counter-clockwise from Columbus Circle: Cat Hill, Harlem Hill and the Three Sisters, laid out from a laser survey of the park.", biome: .park, seed: 1857, isLoop: true, path: path, geo: geo,
            segments: [Segment(id: "central-park-cat", name: "Cat Hill", kind: .climb, start: 1500, end: 1912), Segment(id: "central-park-east", name: "Reservoir Sprint", kind: .sprint, start: 2960, end: 3340), Segment(id: "central-park-harlem", name: "Harlem Hill", kind: .climb, start: 5060, end: 5580)],
            places: [
                at("pond", "The Pond", 190, 30, "The park's low south end. The water was cut from a swamp in 1857."), at("balto", "Balto", 857, 29, "The sled dog who ran the last leg into Nome with medicine in 1925. Children have polished his back to gold."),
                at("bethesda", "Bethesda Terrace", 1386, -142, "The Angel of the Waters stands over the fountain, down the steps on the left."), at("boathouse", "Loeb Boathouse", 1510, -51, "Rowing boats on the Lake, and the foot of Cat Hill."),
                at("still-hunt", "Still Hunt", 1759, -8, "The bronze panther that gives Cat Hill its name. It has crouched on this rock since 1883."), at("needle", "Cleopatra's Needle", 2109, -29, "The oldest thing in the park by three thousand years. It came from Heliopolis by steamship."),
                at("met", "The Metropolitan Museum", 2162, 117, "The glass wall on the right holds a whole Egyptian temple."), at("guggenheim", "Guggenheim Museum", 2796, 60, "Frank Lloyd Wright's white spiral, just over the wall on Fifth Avenue."),
                at("reservoir", "The Reservoir", 3150, -60, "Forty-three hectares of open water with the whole West Side behind it."), at("garden", "Conservatory Garden", 4308, 90, "Behind the hedges: the park's one formal garden."), at("meer", "Harlem Meer", 4390, 100, "The north-east corner, and the last flat road before the big hill."),
                at("blockhouse", "Blockhouse No. 1", 5122, -69, "A stone fort from 1814, the oldest building in the park. Nobody ever attacked it."), at("great-hill", "Great Hill", 5623, 100, "The top of Harlem Hill. Breathe."), at("pool", "The Pool", 6142, 90, "A quiet water below the road, with willows round it."),
                at("eldorado", "The Eldorado", 7069, 106, "The first of the twin towers of Central Park West."), at("cottage", "Swedish Cottage", 8049, -37, "A schoolhouse from Sweden, now a marionette theatre."), at("dakota", "The Dakota", 8537, 172, "Built in 1884, when this was the edge of town."),
                at("strawberry", "Strawberry Fields", 8729, 65, "The quiet garden that remembers John Lennon."), at("tavern", "Tavern on the Green", 9166, 35, "Built as a sheepfold. The sheep of Sheep Meadow slept here until 1934.")])
    }()
}
