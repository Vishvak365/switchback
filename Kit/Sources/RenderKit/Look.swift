import Foundation
import RideCore
import simd

/// Sun position and air. The rider sets the hour and the weather.
public struct Daylight: Equatable, Sendable {
    public var hour: Double = 9.5
    /// 0 clear to 1 overcast.
    public var cloud: Double = 0.35
    /// 0 dry to 1 soaked.
    public var wet: Double = 0
    /// 1 is a clear mountain day; 4 is thick summer haze.
    public var haze: Double = 1
    public var wind: Double = 0.8
    /// Where and when: degrees north, degrees the sun stands north of the equator, and the clock hour when it is highest. The island has an endless July in the Alps.
    public var latitude = 46.0, declination = 22.5, noon = 13.0
    /// The leaves and the snow, on roads that have seasons.
    /// On surveyed roads x really is east. The invented island keeps the light it was drawn for.
    private var east = -1.0
    public var season = Season.summer { didSet { day = RealDay(season) } }
    /// A day in a place that exists.
    public var day = RealDay(.summer) { didSet { east = 1; latitude = day.latitude; declination = day.declination; noon = day.noon } }
    public init(hour: Double = 9.5, cloud: Double = 0.35, wet: Double = 0, haze: Double = 1, wind: Double = 0.8) { self.hour = hour; self.cloud = cloud; self.wet = wet; self.haze = haze; self.wind = wind }
    /// A real day in the park.
    public init(hour: Double, season: Season, cloud: Double, wet: Double, haze: Double = 1.5, wind: Double = 0.6) { self.init(hour: hour, cloud: cloud, wet: wet, haze: haze, wind: wind); defer { self.season = season } }

    /// Direction to the sun. x east, y up, z south.
    public var sun: SIMD3<Float> { let lat = latitude * .pi / 180, dec = declination * .pi / 180, a = (hour - noon) / 24 * 2 * .pi, y = sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(a), e = -cos(dec) * sin(a), s = -(cos(lat) * sin(dec) - sin(lat) * cos(dec) * cos(a)); return simd_normalize(SIMD3(Float(e * east), Float(y), Float(s))) }

    /// Share of sunlight that gets through the air at a height in kilometres.
    static func through(height: Double, mu: Double, haze: Double) -> SIMD3<Float> {
        let RG = 6360.0, RT = 6460.0, r = RG + max(height, 0.01); if mu < 0, r * r * (mu * mu - 1) + RG * RG > 0 { return .zero }
        let L = -r * mu + (r * r * (mu * mu - 1) + RT * RT).squareRoot(), n = 60; var od = SIMD3<Double>.zero
        let ray = SIMD3<Double>(5.802e-3, 13.558e-3, 33.1e-3), ozone = SIMD3<Double>(0.650e-3, 1.881e-3, 0.085e-3), dt = L / Double(n)
        for i in 0..<n {
            let t = (Double(i) + 0.5) * dt, h = (r * r + t * t + 2 * r * mu * t).squareRoot() - RG
            let a: SIMD3<Double> = ray * exp(-h / 8), m: Double = 4.44e-3 * haze * exp(-h / 1.2), z: SIMD3<Double> = ozone * max(0, 1 - abs(h - 25) / 15)
            od += (a + SIMD3<Double>(repeating: m) + z) * dt
        }
        return SIMD3<Float>(Float(exp(-od.x)), Float(exp(-od.y)), Float(exp(-od.z)))
    }
}

/// One rider's appearance, ready for the GPU. Colours in linear light.
public struct RiderLook: Equatable, Sendable {
    public var kit: KitStyle
    /// 0 to 1: how much of the ride shows on the rider.
    public var sweat: Double = 0, wet: Double = 0, dirt: Double = 0
    public init(_ kit: KitStyle = .init()) { self.kit = kit }
    static func linear(_ h: UInt32) -> SIMD3<Float> { func f(_ s: UInt32) -> Float { let c = Float((h >> s) & 255) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }; return [f(16), f(8), f(0)] }
    var bodyName: String { kit.femaleBody ? "f" : "m" }
}

/// One rider in the scene for one frame. Position is in world metres from the field's centre. `RiderMotion` makes these from ride data.
public struct RiderPose: Sendable {
    public var id: Int, position: SIMD3<Double>, yaw: Double, pitch: Double, lean: Double
    /// Radians. Zero is the left pedal at the top.
    public var crank: Double, wheel: Double
    /// 0 seated, 1 out of the saddle. 1 is hard work. 1 is worn out. 1 is not pedalling. 1 is a low descending tuck.
    public var stand = 0.0, effort = 0.5, fatigue = 0.0, coast = 0.0, tuck = 0.0
    /// 1 has stopped: off the saddle, left foot on the road. 1 is slowing down, sitting up a little on the brakes.
    public var rest = 0.0, brake = 0.0
    /// Hands: all zero is the hoods.
    public var drops = 0.0, tops = 0.0, aero = 0.0
    /// Progress through a gesture, 0 to 1.
    public var drink = 0.0, wave = 0.0
    /// Radians: bars, head left and right, head up and down.
    public var steer = 0.0, look = 0.0, nod = 0.0
    /// Breaths taken so far, and how deep: 1 is normal riding.
    public var breath = 0.0, breathDepth = 1.0
    public var speed = 0.0, time = 0.0, alpha: Float = 1, tail: Float = 1
    public var style: RiderLook
    public init(id: Int, position: SIMD3<Double>, yaw: Double, pitch: Double, lean: Double, crank: Double, wheel: Double, style: RiderLook) { self.id = id; self.position = position; self.yaw = yaw; self.pitch = pitch; self.lean = lean; self.crank = crank; self.wheel = wheel; self.style = style }
    var triBars: Bool { style.kit.bikeKind == .tri }
}

public struct Camera: Sendable {
    public var position: SIMD3<Double>, target: SIMD3<Double>, fov: Double, roll: Double = 0
    public var focus: Double = 0, blur: Double = 0, tilt: Double = 0
    public init(position: SIMD3<Double>, target: SIMD3<Double>, fov: Double) { self.position = position; self.target = target; self.fov = fov }
}

func rotation(_ a: Float, _ axis: SIMD3<Float>) -> simd_float4x4 { simd_float4x4(simd_quatf(angle: a, axis: axis)) }
func translation(_ t: SIMD3<Float>) -> simd_float4x4 { var m = matrix_identity_float4x4; m.columns.3 = SIMD4(t, 1); return m }
