import Foundation
import simd

// The island's own roads. Every one has its own shape, a reason to ride it, and things to find.
extension RouteLibrary {
    private static func ring(_ id: String, _ name: String, _ b: Biome, seed: UInt64, km: Double, wiggle: Double = 0.2, stretch: Double = 1.35, _ blurb: String, _ h: @escaping (Double) -> Double, _ places: [Place]) -> Route { Route(id: id, name: name, blurb: blurb, biome: b, seed: seed, isLoop: true, path: loop(km: km, seed: seed, wiggle: wiggle, stretch: stretch, height: h), places: places) }
    private static func climb(_ id: String, _ name: String, _ b: Biome, seed: UInt64, approach: Double, legs: Int, leg: Double, spacing: Double, grade: Double, finish: Double, base: Double, _ blurb: String, _ places: [Place]) -> Route {
        var p = hairpins(approach: approach, legs: legs, legLength: leg, spacing: spacing, grade: grade, finish: finish, seed: seed); let d = base - p[0].y; for i in p.indices { p[i].y += d }; return Route(id: id, name: name, blurb: blurb, biome: b, seed: seed, isLoop: false, path: p, places: places) }
    /// A road that goes somewhere: wanders between two ends and never crosses itself.
    static func wander(km: Double, seed: UInt64, sway: Double, height: (Double) -> Double) -> [SIMD3<Double>] {
        var r = SplitMix64(seed: seed); let w = (1...7).map { k in (Double(k) * r.range(0.85, 1.2), r.range(0.4, 1) * sway / pow(Double(k), 0.55), r.range(0, 2 * .pi)) }, n = Int(km * 100), step = km * 1000 / Double(n); var p: [SIMD3<Double>] = [], x = 0.0, z = 0.0
        for i in 0...n { let u = Double(i) / Double(n), a = min(max(w.reduce(0) { $0 + $1.1 * sin($1.0 * u * 2 * .pi + $1.2) }, -1.25), 1.25); p.append([x, height(u), z]); x += cos(a) * step; z += sin(a) * step }; return p }
    private static func way(_ id: String, _ name: String, _ b: Biome, seed: UInt64, km: Double, sway: Double, _ blurb: String, _ h: @escaping (Double) -> Double, _ places: [Place]) -> Route { Route(id: id, name: name, blurb: blurb, biome: b, seed: seed, isLoop: false, path: wander(km: km, seed: seed, sway: sway, height: h), places: places) }
    private static func waves(_ base: Double, _ w: (Double, Double)...) -> (Double) -> Double { { u in base + w.enumerated().reduce(0) { $0 + $1.element.0 * sin(u * 2 * .pi * $1.element.1 + Double($1.offset)) } } }

    public static let all: [Route] = [
        // Alpine
        Route(id: "col-de-la-borne", name: "Col de la Borne", blurb: "Eleven kilometres of hairpins to a high pass, then the long way down.", biome: .alpine, seed: 23, isLoop: false, path: hairpins(approach: 1600, legs: 11, legLength: 640, spacing: 105, grade: 0.074, finish: 900, seed: 23),
              places: [.init("borne-chapel", "Chapel of the Third Bend", .chapel, at: 0.34, away: 26, "Its bell is rung by hand when the pass opens."), .init("borne-cross", "The Borne Cross", .cross, at: 0.985, away: -14, "The top. Everyone touches the stone."), .init("borne-balloon", "The Dawn Balloon", .balloon, at: 0.12, away: -140, when: .dawn, "It goes up with the first warm air and is gone by breakfast.")]),
        ring("lac-noir", "Lac Noir", .alpine, seed: 131, km: 12.5, wiggle: 0.17, "Around a dark lake, under walls that keep the sun out until ten.", heights([(0, 1240), (0.2, 1262), (0.38, 1338), (0.5, 1322), (0.7, 1256), (0.88, 1236)]), [.init("noir-boat", "The Ferryman’s Boat", .boat, at: 0.762, away: 55, "There has been no ferry for sixty years."), .init("noir-lookout", "Marmot Lookout", .lookout, at: 0.44, away: 24, "Built to count ibex.")]),
        climb("sept-virages", "Les Sept Virages", .alpine, seed: 149, approach: 700, legs: 7, leg: 420, spacing: 92, grade: 0.088, finish: 420, base: 980, "Seven bends, steep enough to matter and short enough to repeat.", [.init("virages-stones", "The Seven Sisters", .stones, at: 0.96, away: -26, "One stone for each bend.")]),
        // Coast
        ring("harbour-loop", "Harbour Loop", .coast, seed: 11, km: 9.6, "Low cliffs, sea air and one short kicker above the bay.", heights([(0, 14), (0.12, 18), (0.25, 40), (0.33, 62), (0.45, 30), (0.6, 16), (0.78, 28), (0.9, 12)]), [.init("harbour-light", "Skerry Light", .lighthouse, at: 0.525, away: -34, "Lit since 1871."), .init("harbour-tower", "The Salt Tower", .ruin, at: 0.71, away: -28, "Watchmen once looked for sails from here.")]),
        way("corniche", "The Corniche", .coast, seed: 163, km: 18, sway: 0.62, "Headland after headland, with the sea always on one side.", waves(52, (17, 3), (9, 8), (4, 15)), [.init("corniche-light", "Gull Point Light", .lighthouse, at: 0.945, away: 42, "The keeper paints it himself."), .init("corniche-boat", "Red Sail", .boat, at: 0.175, away: -120, when: .dusk, "She only sails home in the evening."), .init("corniche-arch", "The Needle’s Eye", .rockarch, at: 0.82, away: 0, "The road goes through it.")]),
        // Forest
        ring("blackwood", "Blackwood Rollers", .forest, seed: 37, km: 16.4, wiggle: 0.24, "Quiet forest road that never stays flat for long.", { u in 180 + 26 * sin(u * 2 * .pi) + 17 * sin(u * 14 * .pi + 1) + 9 * sin(u * 26 * .pi) }, [.init("blackwood-tower", "Fire Tower Nine", .lookout, at: 0.29, away: 26, "The other eight were taken by the forest."), .init("blackwood-stones", "The Listeners", .stones, at: 0.66, away: -30, when: .rain, "People say they are easier to find when it rains.")]),
        way("sawmill-road", "Sawmill Road", .forest, seed: 173, km: 11, sway: 0.5, "Down the old timber road, following the river out of the trees.", rise([(0, 390), (0.2, 352), (0.45, 300), (0.6, 292), (0.8, 244), (1, 212)]), [.init("sawmill-barn", "The Saw Shed", .barn, at: 0.52, away: 24, "You can still smell the resin."), .init("sawmill-chapel", "Woodcutters’ Chapel", .chapel, at: 0.86, away: -22, "Every beam was cut within sight of it.")]),
        // Desert
        ring("mesa-road", "Mesa Road", .desert, seed: 41, km: 21, wiggle: 0.13, "Long, open and fast, under red cliffs.", heights([(0, 620), (0.2, 632), (0.42, 700), (0.55, 705), (0.75, 640), (0.9, 622)]), [.init("mesa-pump", "Lonely Pump", .windpump, at: 0.21, away: 22, "It has creaked since before the road."), .init("mesa-balloon", "Sunrise Fleet", .balloon, at: 0.48, away: -170, when: .dawn, "They follow the cool air along the cliffs.")]),
        way("dry-river", "Dry River", .desert, seed: 181, km: 24, sway: 0.42, "The course of a river that left ten thousand years ago. Made for long, steady work.", waves(540, (16, 1.4), (6, 5), (3, 11)), [.init("dry-arch", "Window Rock", .rockarch, at: 0.36, away: 0, "You ride through the window."), .init("dry-observatory", "The Dark Sky Station", .observatory, at: 0.74, away: 38, when: .night, "It only opens its eye after dark.")]),
        // Farmland
        ring("millfield", "Millfield Flats", .farmland, seed: 53, km: 6.2, wiggle: 0.12, stretch: 1.6, "A flat six kilometres through the fields. Made for time trials.", { u in 70 + 3 * sin(u * 2 * .pi) + 1.5 * sin(u * 8 * .pi) }, [.init("mill-mill", "Millfield Mill", .windmill, at: 0.24, away: 34, "It ground the flour for three villages."), .init("mill-barn", "The Red Barn", .barn, at: 0.72, away: -26, "Turn it into your sprint marker.")]),
        ring("river-and-ridge", "River and Ridge", .farmland, seed: 67, km: 30, "Rolling valley miles with one real climb over the ridge. Good 70.3 practice.", { u in heights([(0, 200), (0.15, 214), (0.3, 226), (0.42, 250), (0.53, 452), (0.63, 282), (0.8, 228), (0.92, 206)])(u) + 7 * sin(u * 44 * .pi) }, [.init("ridge-turbine", "Ridge Three", .turbine, at: 0.53, away: 60, "One of three. The other two are somewhere else."), .init("ridge-mill", "Tilda’s Mill", .windmill, at: 0.17, away: -32, "Still turning on Sundays."), .init("ridge-chapel", "Chapel in the Corn", .chapel, at: 0.86, away: 28, "In August you see only the roof.")]),
        way("hundred-hedges", "Hundred Hedges", .farmland, seed: 191, km: 14, sway: 0.7, "Lanes that turn at every field, and a small hill whenever you relax.", waves(110, (9, 3), (6, 9), (3, 17)), [.init("hedges-ruin", "Castle Nobody", .ruin, at: 0.4, away: 36, "No book says who built it."), .init("hedges-balloon", "Harvest Balloon", .balloon, at: 0.78, away: -130, when: .dawn, "The farmer’s other hobby.")]),
        // Winter
        ring("white-pass", "White Pass", .winter, seed: 71, km: 14, "Snowfields, still air and a steady climb to the lake.", heights([(0, 1400), (0.14, 1422), (0.34, 1590), (0.46, 1640), (0.6, 1560), (0.8, 1440), (0.92, 1404)]), [.init("white-observatory", "The Aurora House", .observatory, at: 0.46, away: 32, when: .night, "Come at night and look up."), .init("white-chapel", "Snowbound Chapel", .chapel, at: 0.9, away: -26, "The door faces the wind on purpose.")]),
        climb("glacier-road", "Glacier Road", .winter, seed: 193, approach: 1100, legs: 8, leg: 560, spacing: 110, grade: 0.068, finish: 800, base: 1180, "Ploughed twice a day, up to where the ice begins.", [.init("glacier-hut", "Last Lookout", .lookout, at: 0.63, away: 22, "Past here there is only ice."), .init("glacier-cross", "Ice Cross", .cross, at: 0.98, away: 13, "Its arms grow frost feathers.")]),
        // Fjord
        ring("blue-arm", "The Blue Arm", .fjord, seed: 211, km: 19, wiggle: 0.18, stretch: 1.7, "Along the water with a thousand metres of rock above you.", heights([(0, 14), (0.18, 22), (0.31, 70), (0.4, 40), (0.6, 18), (0.76, 58), (0.88, 20)]), [.init("arm-boat", "Two Oars", .boat, at: 0.13, away: -60, "Somebody rows her every day."), .init("arm-church", "The Stave Church", .chapel, at: 0.45, away: -28, "Eight hundred winters old."), .init("arm-light", "The Little Light", .lighthouse, at: 0.63, away: 30, "The smallest on the island.")]),
        climb("troll-stair", "The Troll Stair", .fjord, seed: 223, approach: 900, legs: 9, leg: 480, spacing: 98, grade: 0.082, finish: 600, base: 20, "From the quay to the clouds in nine bends.", [.init("stair-stones", "Sleeping Trolls", .stones, at: 0.52, away: 26, when: .rain, "They were caught by the sun."), .init("stair-look", "Eagle’s Rail", .lookout, at: 0.97, away: -18, "The whole fjord in one look.")]),
        // Highland
        ring("heather-moor", "Heather Moor", .highland, seed: 227, km: 17, wiggle: 0.22, "Open moor, purple to the edge, and wind that has come a long way.", waves(236, (34, 1), (16, 4), (7, 11)), [.init("moor-stones", "The Long Dance", .stones, at: 0.22, away: 28, "Eleven dancers and a fiddler."), .init("moor-tower", "Kerr’s Tower", .ruin, at: 0.58, away: -32, "Half of it is in the farm walls."), .init("moor-turbine", "Ridge One", .turbine, at: 0.8, away: 70, "One of three.")]),
        way("old-drove", "The Old Drove", .highland, seed: 229, km: 21, sway: 0.5, "Cattle walked it for three hundred years. Two passes, one bothy.", rise([(0, 140), (0.15, 172), (0.3, 392), (0.42, 268), (0.55, 230), (0.72, 442), (0.86, 270), (1, 180)]), [.init("drove-cross", "Drovers’ Cairn", .cross, at: 0.3, away: 12, "Every drover added a stone."), .init("drove-loch", "Boat on the Black Loch", .boat, at: 0.065, away: 80, when: .dusk, "The light has to be low."), .init("drove-chapel", "The Bothy Chapel", .chapel, at: 0.9, away: 24, "The key is under the third slate.")]),
        climb("devils-elbow", "Devil’s Elbow", .highland, seed: 233, approach: 1200, legs: 4, leg: 520, spacing: 120, grade: 0.095, finish: 500, base: 190, "Short and rude. The steepest road on the island.", [.init("elbow-ruin", "The Tollhouse", .ruin, at: 0.6, away: 20, "The toll was a story.")]),
        // Autumn
        ring("copper-beeches", "Copper Beeches", .autumn, seed: 239, km: 13, wiggle: 0.24, "Gold overhead, gold on the road, and nobody about.", waves(280, (22, 1), (11, 5), (6, 12)), [.init("beeches-barn", "Cider Barn", .barn, at: 0.3, away: 24, "October is the month to pass it."), .init("beeches-mill", "Leaf Mill", .windmill, at: 0.68, away: -36, "Its sails throw leaves about.")]),
        way("lantern-road", "Lantern Road", .autumn, seed: 241, km: 16, sway: 0.58, "Through the burning woods to the lake below.", rise([(0, 520), (0.18, 548), (0.35, 470), (0.5, 498), (0.7, 366), (0.85, 340), (1, 280)]), [.init("lantern-chapel", "The Lantern Chapel", .chapel, at: 0.49, away: 24, when: .night, "There’s always one light on."), .init("lantern-ruin", "Hunter’s Keep", .ruin, at: 0.8, away: -30, "The hunters left. The owls did not.")]),
        climb("foxglove-hill", "Foxglove Hill", .autumn, seed: 251, approach: 800, legs: 5, leg: 460, spacing: 100, grade: 0.066, finish: 500, base: 250, "A gentle climb that is never the same colour twice.", [.init("foxglove-tower", "Fox Tower", .lookout, at: 0.95, away: 20, "Best seen from above the leaves.")]),
        // Volcano
        ring("ash-ring", "The Ash Ring", .volcanic, seed: 257, km: 15.5, wiggle: 0.15, stretch: 1.15, "Round the volcano on black sand, past moss that glows in the rain.", heights([(0, 190), (0.18, 214), (0.36, 300), (0.52, 352), (0.68, 268), (0.86, 200)]), [.init("ash-light", "The Black Light", .lighthouse, at: 0.09, away: 32, "Built from what the mountain threw at it."), .init("ash-arch", "The Fire Door", .rockarch, at: 0.41, away: 0, "Lava came through here once."), .init("ash-turbine", "Ridge Two", .turbine, at: 0.74, away: 64, "One of three.")]),
        climb("cinder-climb", "Cinder Climb", .volcanic, seed: 263, approach: 1000, legs: 8, leg: 500, spacing: 100, grade: 0.078, finish: 700, base: 240, "Up the side of the cone to the crater’s edge.", [.init("cinder-obs", "Crater Watch", .observatory, at: 0.6, away: 28, "It listens to the ground."), .init("cinder-cross", "Rim Cross", .cross, at: 0.985, away: 12, "Look in. Then look out.")]),
        // Blossom
        ring("thousand-petals", "Thousand Petals", .blossom, seed: 269, km: 11, wiggle: 0.22, "Low hills in flower, a lake, and a gate across the road.", waves(136, (14, 1), (7, 4), (3, 9)), [.init("petals-gate", "The First Gate", .torii, at: 0.18, away: 0, "Ride through, don’t look back."), .init("petals-pagoda", "Five Roofs", .pagoda, at: 0.52, away: 34, "One roof for each season, and one to spare.")]),
        climb("temple-steps", "Temple Steps", .blossom, seed: 271, approach: 1300, legs: 6, leg: 480, spacing: 100, grade: 0.06, finish: 500, base: 130, "A quiet climb through three gates to the bell.", [.init("steps-gate", "Gate of Rain", .torii, at: 0.42, away: 0, when: .rain, "It’s only here when it rains."), .init("steps-gate2", "Upper Gate", .torii, at: 0.8, away: 0, "Nearly there."), .init("steps-pagoda", "The Bell Pagoda", .pagoda, at: 0.97, away: 30, "Its bell is heard in the valley.")]),
        way("orchard-line", "Orchard Line", .blossom, seed: 277, km: 20, sway: 0.5, "An old railway through the orchards. Smooth, steady and pink.", waves(118, (13, 1.6), (4, 5)), [.init("orchard-boat", "Paper Boat", .boat, at: 0.325, away: 100, "White as folded paper."), .init("orchard-barn", "The Fruit Store", .barn, at: 0.66, away: -24, "It was the last station.")]),
    ]
}

/// The island, and how much of it you have seen. All of it is worked out from your rides.
public struct Atlas: Sendable {
    public struct Spot: Sendable, Identifiable { public let id: String; /// Position on the map, 0 to 1, and how wide the road is drawn.
        public var x: Double, y: Double, width: Double
        /// Riding this road opens these.
        public var opens: [String] }
    public enum State: Equatable, Sendable { case open, ridden, rumour }
    public static let spots: [Spot] = [
        .init(id: "col-de-la-borne", x: 0.475, y: 0.335, width: 0.052, opens: ["lac-noir", "sept-virages"]), .init(id: "lac-noir", x: 0.405, y: 0.365, width: 0.062, opens: ["glacier-road", "blue-arm"]), .init(id: "sept-virages", x: 0.545, y: 0.375, width: 0.036, opens: ["foxglove-hill"]),
        .init(id: "harbour-loop", x: 0.385, y: 0.835, width: 0.055, opens: ["corniche"]), .init(id: "corniche", x: 0.555, y: 0.865, width: 0.125, opens: ["ash-ring", "dry-river"]),
        .init(id: "blackwood", x: 0.345, y: 0.56, width: 0.078, opens: ["sawmill-road", "old-drove"]), .init(id: "sawmill-road", x: 0.435, y: 0.515, width: 0.065, opens: ["copper-beeches"]),
        .init(id: "mesa-road", x: 0.755, y: 0.725, width: 0.095, opens: ["dry-river"]), .init(id: "dry-river", x: 0.685, y: 0.815, width: 0.125, opens: ["cinder-climb"]),
        .init(id: "millfield", x: 0.475, y: 0.705, width: 0.036, opens: ["river-and-ridge", "hundred-hedges"]), .init(id: "river-and-ridge", x: 0.565, y: 0.65, width: 0.115, opens: ["mesa-road", "copper-beeches"]), .init(id: "hundred-hedges", x: 0.405, y: 0.75, width: 0.075, opens: ["heather-moor"]),
        .init(id: "white-pass", x: 0.535, y: 0.185, width: 0.066, opens: ["glacier-road"]), .init(id: "glacier-road", x: 0.42, y: 0.175, width: 0.045, opens: ["troll-stair"]),
        .init(id: "blue-arm", x: 0.255, y: 0.27, width: 0.095, opens: ["troll-stair", "heather-moor"]), .init(id: "troll-stair", x: 0.325, y: 0.175, width: 0.042, opens: []),
        .init(id: "heather-moor", x: 0.205, y: 0.515, width: 0.082, opens: ["old-drove", "devils-elbow"]), .init(id: "old-drove", x: 0.215, y: 0.665, width: 0.115, opens: []), .init(id: "devils-elbow", x: 0.265, y: 0.425, width: 0.034, opens: []),
        .init(id: "copper-beeches", x: 0.66, y: 0.515, width: 0.066, opens: ["lantern-road", "thousand-petals"]), .init(id: "lantern-road", x: 0.665, y: 0.4, width: 0.09, opens: ["temple-steps"]), .init(id: "foxglove-hill", x: 0.59, y: 0.465, width: 0.034, opens: ["lantern-road"]),
        .init(id: "ash-ring", x: 0.865, y: 0.885, width: 0.066, opens: ["cinder-climb"]), .init(id: "cinder-climb", x: 0.868, y: 0.835, width: 0.034, opens: []),
        .init(id: "thousand-petals", x: 0.805, y: 0.465, width: 0.058, opens: ["orchard-line", "temple-steps"]), .init(id: "temple-steps", x: 0.775, y: 0.355, width: 0.038, opens: []), .init(id: "orchard-line", x: 0.82, y: 0.575, width: 0.105, opens: []),
    ]
    /// One easy road in each direction is open from the first day.
    public static let start: Set<String> = ["col-de-la-borne", "harbour-loop", "blackwood", "millfield", "white-pass", "thousand-petals"]
    public private(set) var state: [String: State] = [:]
    /// Share of each road you have ridden, 0 to 1.
    public private(set) var seen: [String: Double] = [:]
    public private(set) var bins: [String: [Bool]] = [:]
    public private(set) var found: [String: Date] = [:]
    public init(rides: [RideRecord], everythingOpen: Bool = false) {
        for r in rides { for f in r.found ?? [] { found[f] = min(found[f] ?? .distantFuture, r.date) }; guard let id = r.routeID, let route = RouteLibrary.all.first(where: { $0.id == id }) else { continue }; let n = max(Int(route.length / 100), 1); var b = bins[id] ?? .init(repeating: false, count: n); let from = r.startOffset ?? 0
            for k in 0...Int(r.distance.held(0...3_000_000, or: 0) / 50) { let a = route.locate(from + Double(k) * 50).along; b[min(Int(a / route.length * Double(n)), n - 1)] = true }; bins[id] = b; seen[id] = Double(b.filter { $0 }.count) / Double(n) }
        for s in Self.spots { state[s.id] = seen[s.id] != nil ? .ridden : everythingOpen || Self.start.contains(s.id) ? .open : .rumour }
        // Half a road is enough to hear about the next one.
        for s in Self.spots where (seen[s.id] ?? 0) >= 0.5 { for o in s.opens where state[o] == .rumour { state[o] = .open } }
    }
    public func isOpen(_ id: String) -> Bool { state[id] != .rumour }
    public var ridden: Int { state.values.filter { $0 == .ridden }.count }
    /// Share of all the island's road you have ridden.
    public var share: Double { let all = RouteLibrary.all.reduce(0) { $0 + $1.length }; return RouteLibrary.all.reduce(0) { $0 + (seen[$1.id] ?? 0) * $1.length } / all }
    /// The road that opens a rumour.
    public static func way(to id: String) -> String? { spots.first { $0.opens.contains(id) }?.id }
    public static var places: [(route: Route, place: Place)] { RouteLibrary.all.flatMap { r in r.places.map { (r, $0) } } }
    /// Three to look for this week. The same for you and your friends.
    public func hunt(_ date: Date = .now, calendar: Calendar = .current) -> [(route: Route, place: Place)] {
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date); var g = SplitMix64(seed: UInt64(max((c.yearForWeekOfYear ?? 2026) * 100 + (c.weekOfYear ?? 1), 0))); let start = calendar.week(of: date)
        let open = Self.places.filter { p in isOpen(p.route.id) && (found[p.place.id].map { $0 >= start } ?? true) }; return Array(open.map { ($0, g.next()) }.sorted { $0.1 < $1.1 }.prefix(3).map(\.0)) }
}
