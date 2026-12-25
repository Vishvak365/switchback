import Foundation

/// Reads and writes the parts of Garmin's FIT format that a ride needs.
public enum FIT {
    static let epoch = 631_065_600.0
    static let crcTable: [UInt16] = [0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
                                     0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400]
    static func crc(_ data: some Sequence<UInt8>) -> UInt16 {
        var c: UInt16 = 0
        for b in data {
            var t = crcTable[Int(c & 0xF)]; c = (c >> 4) & 0x0FFF; c = c ^ t ^ crcTable[Int(b & 0xF)]
            t = crcTable[Int(c & 0xF)]; c = (c >> 4) & 0x0FFF; c = c ^ t ^ crcTable[Int((b >> 4) & 0xF)]
        }
        return c
    }

    // MARK: Encoding

    private enum Base: UInt8 { case enumT = 0x00, u8 = 0x02, u16 = 0x84, s16 = 0x83, u32 = 0x86, s32 = 0x85
        var size: Int { switch self { case .enumT, .u8: 1; case .u16, .s16: 2; default: 4 } }
        var invalid: Int64 { switch self { case .enumT, .u8: 0xFF; case .u16: 0xFFFF; case .s16: 0x7FFF; case .u32: 0xFFFF_FFFF; case .s32: 0x7FFF_FFFF } }
        var limits: ClosedRange<Double> { switch self { case .enumT, .u8: 0...254; case .u16: 0...65534; case .s16: -32767...32766; case .u32: 0...4_294_967_294; case .s32: -2_147_483_647...2_147_483_646 } }
    }
    private typealias Field = (UInt8, Base, Double?)

    private struct Writer {
        var bytes: [UInt8] = []
        var defined: [UInt8: (UInt16, [UInt8])] = [:]
        mutating func put(_ v: Int64, _ n: Int) { for i in 0..<n { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
        mutating func message(_ local: UInt8, _ global: UInt16, _ fields: [Field]) {
            let shape = fields.map(\.0)
            if defined[local]?.0 != global || defined[local]?.1 != shape {
                bytes += [0x40 | local, 0, 0]; put(Int64(global), 2); bytes.append(UInt8(fields.count))
                for f in fields { bytes += [f.0, UInt8(f.1.size), f.1.rawValue] }
                defined[local] = (global, shape)
            }
            bytes.append(local)
            for f in fields {
                let v = f.2.map { Int64(min(max($0.isFinite ? $0 : 0, f.1.limits.lowerBound), f.1.limits.upperBound).rounded()) } ?? f.1.invalid
                put(v, f.1.size)
            }
        }
    }

    public static func encode(start: Date, samples: [RideSample], laps: [Range<Int>] = [], profile: RiderProfile, geo: ((RideSample) -> GeoPoint?)? = nil) -> Data {
        var w = Writer()
        let t0 = (start.timeIntervalSince1970 - epoch).rounded()
        let end = t0 + (samples.last?.t ?? 0) + 1
        w.message(0, 0, [(0, .enumT, 4), (1, .u16, 255), (2, .u16, 1), (3, .u32, 1), (4, .u32, t0)])
        w.message(1, 21, [(253, .u32, t0), (0, .enumT, 0), (1, .enumT, 0)])
        let hasGeo = geo != nil
        for s in samples {
            let g = geo?(s)
            var f: [Field] = [(253, .u32, t0 + s.t.rounded())]
            if hasGeo { f += [(0, .s32, g.map { $0.lat / 180 * 2_147_483_648 }), (1, .s32, g.map { $0.lon / 180 * 2_147_483_648 })] }
            f += [(2, .u16, (s.elevation + 500) * 5), (3, .u8, s.heartRate), (4, .u8, s.cadence), (5, .u32, s.distance * 100),
                  (6, .u16, s.speed * 1000), (7, .u16, s.power), (9, .s16, s.grade * 10_000),
                  (30, .u8, s.balance.map { 128 + ((1 - $0) * 100).rounded() })]
            w.message(2, 20, f)
        }
        w.message(1, 21, [(253, .u32, end), (0, .enumT, 0), (1, .enumT, 4)])
        let ranges = laps.isEmpty ? [0..<samples.count] : laps
        for r in ranges where !r.isEmpty {
            let a = summary(samples[r], profile: profile)
            w.message(3, 19, [(253, .u32, t0 + samples[r.upperBound - 1].t + 1), (0, .enumT, 9), (1, .enumT, 1), (2, .u32, t0 + samples[r.lowerBound].t),
                              (7, .u32, a.elapsed * 1000), (8, .u32, Double(r.count) * 1000), (9, .u32, a.distance * 100), (11, .u16, a.m.kilojoules),
                              (13, .u16, a.speed * 1000), (14, .u16, a.maxSpeed * 1000), (15, .u8, a.m.averageHR), (16, .u8, a.m.maxHR > 0 ? a.m.maxHR : nil),
                              (17, .u8, a.m.averageCadence), (19, .u16, a.m.averagePower), (20, .u16, a.m.maxPower), (21, .u16, a.m.ascent),
                              (24, .enumT, 0), (25, .enumT, 2)])
        }
        if !samples.isEmpty {
            let a = summary(samples[...], profile: profile)
            w.message(4, 18, [(253, .u32, end), (0, .enumT, 8), (1, .enumT, 1), (2, .u32, t0), (5, .enumT, 2), (6, .enumT, 58),
                              (7, .u32, a.elapsed * 1000), (8, .u32, Double(samples.count) * 1000), (9, .u32, a.distance * 100), (11, .u16, a.m.kilojoules),
                              (14, .u16, a.speed * 1000), (15, .u16, a.maxSpeed * 1000), (16, .u8, a.m.averageHR), (17, .u8, a.m.maxHR > 0 ? a.m.maxHR : nil),
                              (18, .u8, a.m.averageCadence), (20, .u16, a.m.averagePower), (21, .u16, a.m.maxPower), (22, .u16, a.m.ascent),
                              (25, .u16, 0), (26, .u16, Double(ranges.count)), (28, .enumT, 0), (34, .u16, a.m.normalizedPower), (35, .u16, a.m.tss * 10),
                              (36, .u16, a.m.intensityFactor * 1000), (45, .u16, profile.ftp), (48, .u32, a.m.kilojoules * 1000)])
        }
        let local = end + Double(TimeZone.current.secondsFromGMT(for: start))
        w.message(5, 34, [(253, .u32, end), (0, .u32, Double(samples.count) * 1000), (1, .u16, 1), (2, .enumT, 0), (3, .enumT, 26), (4, .enumT, 1), (5, .u32, local)])

        var header: [UInt8] = [14, 0x20, 0x5C, 0x08]
        for i in 0..<4 { header.append(UInt8(truncatingIfNeeded: w.bytes.count >> (8 * i))) }
        header += Array(".FIT".utf8)
        let hc = crc(header); header += [UInt8(hc & 0xFF), UInt8(hc >> 8)]
        var out = header + w.bytes
        let c = crc(out); out += [UInt8(c & 0xFF), UInt8(c >> 8)]
        return Data(out)
    }

    private static func summary(_ s: ArraySlice<RideSample>, profile: RiderProfile) -> (m: LiveMetrics, distance: Double, elapsed: Double, speed: Double, maxSpeed: Double) {
        var m = LiveMetrics(profile: profile)
        s.forEach { m.add($0) }
        let d = (s.last?.distance ?? 0) - (s.first?.distance ?? 0)
        return (m, d, (s.last?.t ?? 0) - (s.first?.t ?? 0) + 1, d / Double(max(s.count, 1)), s.map(\.speed).max() ?? 0)
    }

    // MARK: Decoding

    public struct Activity: Sendable {
        public var start: Date
        public var samples: [RideSample]
        /// FIT sport number; 2 is cycling.
        public var sport: Int?
        public var geo: [GeoPoint?]
    }
    public enum DecodeError: Error { case notFIT, truncated }

    public static func decode(_ data: Data) throws -> Activity {
        let b = [UInt8](data)
        guard b.count > 14, b[8...11].elementsEqual(Array(".FIT".utf8)) else { throw DecodeError.notFIT }
        let size = Int(b[4]) | Int(b[5]) << 8 | Int(b[6]) << 16 | Int(b[7]) << 24
        var p = Int(b[0]); let end = min(p + size, b.count)
        struct Def { var global: Int; var big: Bool; var fields: [(num: Int, size: Int, base: UInt8)]; var dev: Int }
        var defs: [UInt8: Def] = [:], samples: [RideSample] = [], geo: [GeoPoint?] = []
        var t0: Double?, lastTime = 0.0, sport: Int?
        while p < end {
            let h = b[p]; p += 1
            if h & 0x80 == 0, h & 0x40 != 0 {
                guard p + 5 <= end else { throw DecodeError.truncated }
                let big = b[p + 1] == 1
                let global = big ? Int(b[p + 2]) << 8 | Int(b[p + 3]) : Int(b[p + 3]) << 8 | Int(b[p + 2])
                let n = Int(b[p + 4]); p += 5
                guard p + 3 * n <= end else { throw DecodeError.truncated }
                let f = (0..<n).map { (num: Int(b[p + 3 * $0]), size: Int(b[p + 3 * $0 + 1]), base: b[p + 3 * $0 + 2]) }
                p += 3 * n
                var dev = 0
                if h & 0x20 != 0 { guard p < end else { throw DecodeError.truncated }; let k = Int(b[p]); p += 1; guard p + 3 * k <= end else { throw DecodeError.truncated }; for i in 0..<k { dev += Int(b[p + 3 * i + 1]) }; p += 3 * k }
                defs[h & 0xF] = Def(global: global, big: big, fields: f, dev: dev)
                continue
            }
            let local = h & 0x80 != 0 ? (h >> 5) & 3 : h & 0xF
            guard let d = defs[local] else { throw DecodeError.truncated }
            let total = d.fields.reduce(0) { $0 + $1.size } + d.dev
            guard p + total <= end else { throw DecodeError.truncated }
            var v: [Int: Double] = [:]
            var q = p
            for f in d.fields {
                defer { q += f.size }
                guard d.global == 20 || d.global == 18 || f.num == 253, f.size <= 4 else { continue }
                var u: UInt64 = 0
                for i in 0..<f.size { u |= UInt64(b[q + (d.big ? f.size - 1 - i : i)]) << (8 * UInt64(i)) }
                let signed = [0x01, 0x83, 0x85].contains(f.base)
                let mask: UInt64 = f.size == 4 ? 0xFFFF_FFFF : (1 << (8 * UInt64(f.size))) - 1
                if u == (signed ? mask >> 1 : mask) { continue }
                if signed, u > mask >> 1 { v[f.num] = Double(Int64(u) - Int64(mask) - 1) } else { v[f.num] = Double(u) }
            }
            p += total
            if let t = v[253] { lastTime = t } else if h & 0x80 != 0 {
                let off = Double(h & 0x1F), low = lastTime.truncatingRemainder(dividingBy: 32)
                lastTime += off >= low ? off - low : off - low + 32
            }
            if d.global == 18 { sport = v[5].map(Int.init) }
            if d.global == 20 {
                if t0 == nil { t0 = lastTime }
                samples.append(RideSample(t: lastTime - t0!, power: v[7] ?? 0, heartRate: v[3], cadence: v[4], speed: (v[73] ?? v[6] ?? 0) / 1000,
                                          distance: (v[5]).map { $0 / 100 } ?? samples.last?.distance ?? 0,
                                          elevation: (v[78] ?? v[2]).map { $0 / 5 - 500 } ?? samples.last?.elevation ?? 0))
                if let la = v[0], let lo = v[1] { geo.append(GeoPoint(lat: la * 180 / 2_147_483_648, lon: lo * 180 / 2_147_483_648)) } else { geo.append(nil) }
            }
        }
        return Activity(start: Date(timeIntervalSince1970: (t0 ?? 0) + epoch), samples: samples, sport: sport, geo: geo)
    }
}
