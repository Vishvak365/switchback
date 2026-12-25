import Testing
import Foundation
@testable import RideCore

/// Writes a ride for other programs to read: FIT_OUT=/tmp/ride.fit swift test --filter exportSample
@Test(.enabled(if: ProcessInfo.processInfo.environment["FIT_OUT"] != nil)) func exportSample() throws {
    let p = RiderProfile(), route = RouteLibrary.find("col-de-la-borne")!, s = RideSession(route: route, profile: p, workout: WorkoutLibrary.all[1])
    for i in 0..<(1800 * 5) { s.tick(0.2, SensorFrame(power: s.targetWatts ?? 100, cadence: 88, heartRate: 120 + Double(i % 200) / 10, balance: 0.51)) }
    s.finish()
    let d = FIT.encode(start: Date(timeIntervalSince1970: 1_798_000_000), samples: s.samples, laps: s.laps, profile: p) { route.geoPoint(along: route.locate(s.startOffset + $0.distance).along) }
    try d.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["FIT_OUT"]!))
}
