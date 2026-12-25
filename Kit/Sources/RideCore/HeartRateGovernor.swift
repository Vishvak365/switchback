import Foundation

/// Steers ERG power to hold a heart-rate band.
///
/// Heart rate answers a change in power slowly: about 0.4 bpm per watt, two thirds of it after 65 s (Hunt and others
/// measured this on treadmills and cycle ergometers), and it creeps up over an hour at the same power. A controller that
/// reacts to the number on the screen therefore always acts too late and swings. This one asks a different question:
/// where will heart rate settle if nothing changes? For a first-order response that is `now + T × trend`. It moves power
/// towards the watts that settle inside the band, slowly, and leaves you alone while you are going to be fine.
public struct HeartRateGovernor: Sendable {
    public enum Signal: Equatable, Sendable { case good, missing, doubtful }
    public private(set) var watts: Double
    /// Why power is being held, if it is. The screen says so instead of pretending.
    public private(set) var signal = Signal.missing
    /// Where heart rate is heading, bpm.
    public private(set) var settling: Double?
    private let ftp: Double, gain: Double, timeConstant = 65.0
    private var smooth: Double?, trend = 0.0, clock = 0.0, last: Double?, quiet = 0.0, distrust = 0.0, hot = 0.0, floorWatts: Double

    public init(startWatts: Double, ftp: Double) {
        self.ftp = max(ftp, 60); watts = min(max(startWatts, 0.35 * self.ftp), 1.05 * self.ftp)
        // Fitter hearts move less per watt.
        gain = min(max(0.39 * 210 / self.ftp, 0.22), 0.62); floorWatts = 0.35 * self.ftp
    }

    public mutating func update(bpm: Double?, low: Double, high: Double, cadence: Double? = nil, dt: Double) -> Double {
        guard dt > 0 else { return watts }
        clock += dt
        // A strap that has slipped, dried or dropped out must never move the load.
        guard let bpm, bpm > 40, bpm < 225 else { quiet += dt; signal = quiet > 4 ? .missing : signal; trend *= exp(-dt / 10); return watts }
        quiet = 0
        if let l = last {
            let jump = abs(bpm - l) > max(6, 5 * dt)
            // Optical sensors sometimes count pedal strokes instead of beats.
            let locked = cadence.map { abs(bpm - $0) < 3 && abs(bpm - (smooth ?? bpm)) > 12 } ?? false
            if jump || locked { distrust = 10 }
        }
        last = bpm
        if distrust > 0 {
            distrust -= dt; signal = .doubtful; trend *= exp(-dt / 10)
            if distrust <= 0 { smooth = bpm; trend = 0 }   // It has stayed there: believe it.
            return watts
        }
        signal = .good
        let before = smooth ?? bpm, now = before + (bpm - before) * (1 - exp(-dt / 5)); smooth = now
        trend += ((now - before) / dt - trend) * (1 - exp(-dt / 14))
        let ahead = now + 0.8 * timeConstant * trend; settling = ahead
        // Aim for the middle of the band, but do nothing while the outcome lies in its inner part.
        let mid = (low + high) / 2, calm = max((high - low) * 0.28, 1.5), miss = mid - ahead, act = abs(miss) <= calm ? 0 : miss - (miss > 0 ? calm : -calm)
        // Watts that would close the gap, applied over about a minute.
        var rate = act / gain / 55
        if clock < 75, rate > 0 { rate *= 0.4 }            // The heart has not answered the warm-up yet.
        hot = now > high + 3 ? hot + dt : 0; if hot > 8 { rate = min(rate, -0.0035 * ftp) }
        watts += min(max(rate, -0.007 * ftp), 0.0035 * ftp) * dt; watts = min(max(watts, floorWatts), 1.05 * ftp)
        return watts
    }
    public mutating func nudge(_ w: Double) { watts = min(max(watts + w, 0.3 * ftp), 1.1 * ftp); floorWatts = min(floorWatts, watts) }
}
