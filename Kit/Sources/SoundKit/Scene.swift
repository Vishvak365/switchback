import RideCore

/// What the road is made of, as a tyre hears it.
public enum Surface: Int, Sendable, CaseIterable { case smooth, coarse, patched, concrete, snow, gravel }

/// Everything the ears need to know about this moment. Plain numbers only, so that the audio thread can copy it without touching memory management.
/// Directions are the rider's own: `x` metres to the right, `z` metres ahead.
public struct SoundScene: Sendable, Equatable {
    public struct Car: Sendable, Equatable { public var id = 0, x: Float = 0, z: Float = 1e4, speed: Float = 0, big = false; public init() {}; public init(id: Int, x: Float, z: Float, speed: Float, big: Bool) { self.id = id; self.x = x; self.z = z; self.speed = speed; self.big = big } }
    public struct Mate: Sendable, Equatable { public var x: Float = 0, z: Float = 1e4, speed: Float = 0, cadence: Float = 0, power: Float = 0, bike = BikeKind.climber; public init() {}; public init(x: Float, z: Float, speed: Float, cadence: Float, power: Float, bike: BikeKind) { self.x = x; self.z = z; self.speed = speed; self.cadence = cadence; self.power = power; self.bike = bike } }
    /// People on one side of the road: where most of the noise comes from, how many are talking and how many are cheering, both weighed by distance.
    public struct Crowd: Sendable, Equatable { public var x: Float = 0, z: Float = 0, talk: Float = 0, cheer: Float = 0; public init() {}; public init(x: Float, z: Float, talk: Float, cheer: Float) { self.x = x; self.z = z; self.talk = talk; self.cheer = cheer } }
    // The bike
    public var bike = BikeKind.aero, helmet = HelmetShape.vented, speed: Float = 0, cadence: Float = 0, power: Float = 0, draft: Float = 1, headwind: Float = 0, braking: Float = 0, dirt: Float = 0
    /// Where the pedals are, in radians, if somebody can see them: the push of each leg is then heard when it is seen. Below zero nobody says.
    public var crank: Float = -1
    /// Counts up. Each change is one shift, or one ring of the bell.
    public var shifts = 0, rings = 0
    public var surface = Surface.smooth, wet: Float = 0, bridge = false, paused = false, heart: Float = 0
    // The world
    public var biome = Biome.forest, season = Season.summer, hour: Float = 10
    /// Trees around you, 0 to 1. Walls of rock or houses, 0 to 1. Water: how near, 0 to 1, and which way.
    public var trees: Float = 0, walls: Float = 0, shore: Float = 0, shoreX: Float = 0, shoreZ: Float = 0, stream: Float = 0, streamX: Float = 0, streamZ: Float = 0
    public var isRace = false, bellTower: Float = 1e4, bellTowerX: Float = 0, bellTowerZ: Float = 0
    public var left = Crowd(), right = Crowd()
    public var cars: (Car, Car, Car, Car) = (.init(), .init(), .init(), .init()), mates: (Mate, Mate, Mate) = (.init(), .init(), .init())
    public init() {}
    public static func == (a: Self, b: Self) -> Bool { a.speed == b.speed && a.cadence == b.cadence && a.power == b.power && a.shifts == b.shifts && a.rings == b.rings && a.hour == b.hour && a.biome == b.biome && a.cars == b.cars && a.mates == b.mates }
    /// No sound may ever be made from a number that is not one.
    var safe: SoundScene {
        func f(_ x: Float, _ lo: Float, _ hi: Float) -> Float { x.isFinite ? min(max(x, lo), hi) : lo }
        var s = self; s.speed = f(speed, 0, 40); s.cadence = f(cadence, 0, 250); s.power = f(power, 0, 2500); s.draft = f(draft, 0, 1.5); s.headwind = f(headwind, -20, 20); s.braking = f(braking, 0, 1); s.dirt = f(dirt, 0, 1); s.crank = crank.isFinite && crank >= 0 ? crank.truncatingRemainder(dividingBy: 2 * .pi) : -1; s.wet = f(wet, 0, 1); s.heart = f(heart, 0, 230); s.hour = f(hour, 0, 24)
        s.trees = f(trees, 0, 1); s.walls = f(walls, 0, 1); s.shore = f(shore, 0, 1); s.stream = f(stream, 0, 1); for k in [\SoundScene.shoreX, \.shoreZ, \.streamX, \.streamZ, \.bellTowerX, \.bellTowerZ] { s[keyPath: k] = f(s[keyPath: k], -2000, 2000) }; s.bellTower = f(bellTower, 0, 1e4)
        func c(_ x: Crowd) -> Crowd { .init(x: f(x.x, -500, 500), z: f(x.z, -500, 500), talk: f(x.talk, 0, 4), cheer: f(x.cheer, 0, 4)) }; s.left = c(left); s.right = c(right)
        func v(_ x: Car) -> Car { .init(id: x.id, x: f(x.x, -500, 500), z: x.z.isFinite ? f(x.z, -1e4, 1e4) : 1e4, speed: f(x.speed, -60, 60), big: x.big) }; s.cars = (v(cars.0), v(cars.1), v(cars.2), v(cars.3))
        func m(_ x: Mate) -> Mate { .init(x: f(x.x, -100, 100), z: x.z.isFinite ? f(x.z, -1e4, 1e4) : 1e4, speed: f(x.speed, 0, 40), cadence: f(x.cadence, 0, 250), power: f(x.power, 0, 2500), bike: x.bike) }; s.mates = (m(mates.0), m(mates.1), m(mates.2)); return s
    }
}
