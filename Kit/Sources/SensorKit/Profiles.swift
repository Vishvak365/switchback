import Foundation

/// Bluetooth UUIDs as lower-case strings: short for standard ones, long otherwise.
/// Using plain strings keeps this file free of CoreBluetooth, so the same decoding
/// serves Bluetooth and Wi-Fi trainers and runs in tests.
public enum GATT {
    public static let heartRate = "180d", heartRateMeasurement = "2a37"
    public static let cyclingPower = "1818", powerMeasurement = "2a63"
    public static let speedCadence = "1816", cscMeasurement = "2a5b"
    public static let fitnessMachine = "1826", indoorBikeData = "2ad2", machineControlPoint = "2ad9", machineFeature = "2acc", machineStatus = "2ada"
    public static let battery = "180f", batteryLevel = "2a19"
    public static let wahooControl = "a026e005-0a7d-4ab3-97fa-f1500f9feb8b"
    public static let tacxFEC = "6e40fec1-b5a3-f393-e0a9-e50e24dcca9e", tacxNotify = "6e40fec2-b5a3-f393-e0a9-e50e24dcca9e", tacxWrite = "6e40fec3-b5a3-f393-e0a9-e50e24dcca9e"
    public static let zwiftController = "00000001-19ca-4651-86e5-fa29dcdd09d1", zwiftRide = "fc82"
    public static let zwiftAsync = "00000002-19ca-4651-86e5-fa29dcdd09d1", zwiftWrite = "00000003-19ca-4651-86e5-fa29dcdd09d1", zwiftReply = "00000004-19ca-4651-86e5-fa29dcdd09d1"

    public static func normalize(_ uuid: String) -> String {
        let u = uuid.lowercased()
        return u.count == 36 && u.hasPrefix("0000") && u.hasSuffix("-0000-1000-8000-00805f9b34fb") ? String(u.dropFirst(4).prefix(4)) : u
    }
    public static let scanServices = [heartRate, cyclingPower, speedCadence, fitnessMachine, tacxFEC, zwiftController, zwiftRide]
}

/// Little-endian reader that never reads past the end.
struct ByteReader {
    let b: [UInt8]; var i = 0; private(set) var overran = false
    init(_ d: Data) { b = [UInt8](d) }
    mutating func u8() -> Int { guard i < b.count else { overran = true; return 0 }; i += 1; return Int(b[i - 1]) }
    mutating func u16() -> Int { u8() | u8() << 8 }
    mutating func s16() -> Int { let v = u16(); return v > 32767 ? v - 65536 : v }
    mutating func u24() -> Int { u16() | u8() << 16 }
    mutating func u32() -> UInt32 { UInt32(u16()) | UInt32(u16()) << 16 }
    mutating func skip(_ n: Int) { for _ in 0..<n { _ = u8() } }
}

/// One set of readings decoded from a packet. Nil means the packet did not say.
public struct Reading: Equatable, Sendable {
    public var power: Double?
    public var cadence: Double?
    public var heartRate: Double?
    public var speedKph: Double?
    /// Left leg share, 0 to 1.
    public var balance: Double?
    public var contact: Bool?
    public init(power: Double? = nil, cadence: Double? = nil, heartRate: Double? = nil, speedKph: Double? = nil, balance: Double? = nil, contact: Bool? = nil) {
        self.power = power; self.cadence = cadence; self.heartRate = heartRate; self.speedKph = speedKph; self.balance = balance; self.contact = contact
    }
}

/// Turns cumulative revolutions and event times into a rate. Survives counter wrap,
/// repeated packets and sensors that simply stop sending changes when you stop.
public struct RevolutionCounter: Sendable {
    private var last: (revs: UInt32, time: Int)?
    private var lastChange = 0.0
    private var value: Double?
    public init() {}
    /// - Parameters:
    ///   - now: seconds on any steady clock.
    /// - Returns: revolutions per minute, or nil until two events have been seen.
    public mutating func update(revs: UInt32, time: Int, revBits: Int, ticks: Double, now: Double) -> Double? {
        defer { last = (revs, time) }
        guard let l = last else { lastChange = now; return nil }
        let dRev = revBits == 16 ? UInt32((revs &- l.revs) & 0xFFFF) : revs &- l.revs
        let dT = (time - l.time + 65536) % 65536
        if dRev > 0, dT > 0 {
            lastChange = now
            let rpm = Double(dRev) * 60 * ticks / Double(dT)
            if rpm < 250 || revBits == 32 { value = rpm }
        } else if now - lastChange > 2.2 { value = 0 }
        return value
    }
}

public enum Decode {
    public static func heartRate(_ d: Data) -> Reading {
        var r = ByteReader(d); let f = r.u8()
        let bpm = f & 1 != 0 ? r.u16() : r.u8()
        let supportsContact = f & 0b100 != 0, contact = f & 0b10 != 0
        // Zero means "no reading". Passing it on would look like a real value.
        return Reading(heartRate: bpm > 0 && !r.overran ? Double(bpm) : nil, contact: supportsContact ? contact : nil)
    }

    public static func power(_ d: Data, crank: inout RevolutionCounter, now: Double) -> Reading {
        var r = ByteReader(d); let f = r.u16(); let watts = r.s16()
        var out = Reading(power: r.overran ? nil : Double(max(watts, 0)))
        if f & 0x01 != 0 { let b = Double(r.u8()) / 200; if b > 0, b < 1 { out.balance = f & 0x02 != 0 ? b : nil } }
        if f & 0x04 != 0 { r.skip(2) }
        if f & 0x10 != 0 { r.skip(6) }
        if f & 0x20 != 0 { let n = r.u16(), t = r.u16(); if !r.overran { out.cadence = crank.update(revs: UInt32(n), time: t, revBits: 16, ticks: 1024, now: now) } }
        return out
    }

    public static func speedCadence(_ d: Data, wheel: inout RevolutionCounter, crank: inout RevolutionCounter, circumference: Double = 2.1, now: Double) -> Reading {
        var r = ByteReader(d); let f = r.u8(); var out = Reading()
        if f & 1 != 0 { let n = r.u32(), t = r.u16(); if !r.overran { out.speedKph = wheel.update(revs: n, time: t, revBits: 32, ticks: 1024, now: now).map { $0 * circumference * 60 / 1000 } } }
        if f & 2 != 0 { let n = r.u16(), t = r.u16(); if !r.overran { out.cadence = crank.update(revs: UInt32(n), time: t, revBits: 16, ticks: 1024, now: now) } }
        return out
    }

    /// FTMS Indoor Bike Data. Fields appear only if their flag is set, in this order.
    public static func indoorBike(_ d: Data) -> Reading {
        var r = ByteReader(d); let f = r.u16(); var out = Reading()
        func has(_ bit: Int) -> Bool { f & (1 << bit) != 0 }
        if !has(0) { out.speedKph = Double(r.u16()) / 100 }     // bit 0 is "more data", inverted
        if has(1) { r.skip(2) }
        if has(2) { out.cadence = Double(r.u16()) / 2 }
        if has(3) { r.skip(2) }
        if has(4) { r.skip(3) }
        if has(5) { r.skip(2) }
        if has(6) { out.power = Double(max(r.s16(), 0)) }
        if has(7) { r.skip(2) }
        if has(8) { r.skip(5) }
        if has(9) { let h = r.u8(); if h > 0 { out.heartRate = Double(h) } }
        return r.overran ? Reading() : out
    }

    /// Tacx FE-C messages carried over Bluetooth (ANT frames).
    public static func fec(_ d: Data) -> Reading {
        let b = [UInt8](d)
        guard b.count >= 13, b[0] == 0xA4, b.dropLast().reduce(0, ^) == b.last else { return Reading() }
        let p = Array(b[4..<12])
        switch p[0] {
        case 0x19:
            let w = Int(p[5]) | Int(p[6] & 0x0F) << 8
            return Reading(power: w == 0xFFF ? nil : Double(w), cadence: p[2] == 0xFF ? nil : Double(p[2]))
        case 0x10:
            let v = Int(p[4]) | Int(p[5]) << 8
            return Reading(speedKph: v == 0xFFFF ? nil : Double(v) * 0.0036)
        default: return Reading()
        }
    }
}

public enum ControllerButton: String, Sendable, CaseIterable { case shiftUp, shiftDown, left, right, up, down, a, b, y, z, power }

/// Zwift Click, Play and Ride controllers in their unencrypted mode.
public struct ZwiftControllerDecoder: Sendable {
    public static let handshake = Data("RideOn".utf8)
    private var held: Set<ControllerButton> = []
    public init() {}

    /// Returns buttons that went down in this packet.
    public mutating func pressed(_ d: Data) -> [ControllerButton] {
        let b = [UInt8](d)
        guard let type = b.first else { return [] }
        var now: Set<ControllerButton> = []
        let f = Self.fields(Array(b.dropFirst()))
        switch type {
        case 0x37: // Click: field 1 is plus, field 2 is minus; 0 means pressed.
            if f[1] == 0 { now.insert(.shiftUp) }; if f[2] == 0 { now.insert(.shiftDown) }
        case 0x23: // Ride: a bitmap where a cleared bit means pressed.
            guard let m = f[1] else { return [] }
            for (bit, k) in Self.rideBits where m & bit == 0 { now.insert(k) }
        case 0x07: // Play: field 1 tells left from right; buttons read 0 when pressed.
            let isLeft = f[1] == 1
            if f[7] == 0 || f[8] == 200 { now.insert(isLeft ? .shiftDown : .shiftUp) }
            for (n, l, r) in [(2, ControllerButton.up, ControllerButton.y), (3, .left, .z), (4, .right, .a), (5, .down, .b), (6, .power, .power)] where f[n] == 0 { now.insert(isLeft ? l : r) }
        default: return []
        }
        defer { held = now }
        return now.subtracting(held).sorted { $0.rawValue < $1.rawValue }
    }
    static let rideBits: [(UInt64, ControllerButton)] = [(0x1, .left), (0x2, .up), (0x4, .right), (0x8, .down), (0x10, .a), (0x20, .b), (0x40, .y), (0x80, .z),
        (0x100, .shiftDown), (0x200, .shiftDown), (0x1000, .shiftUp), (0x2000, .shiftUp), (0x800, .power), (0x8000, .power)]

    /// Reads just enough protobuf: the first varint of each numbered field.
    static func fields(_ b: [UInt8]) -> [Int: UInt64] {
        var out: [Int: UInt64] = [:], i = 0
        func varint() -> UInt64? { var v: UInt64 = 0, s: UInt64 = 0; while i < b.count, s < 64 { let c = b[i]; i += 1; v |= UInt64(c & 0x7F) << s; if c & 0x80 == 0 { return v }; s += 7 }; return nil }
        while i < b.count {
            guard let tag = varint() else { break }
            switch tag & 7 {
            case 0: guard let v = varint() else { return out }; if out[Int(tag >> 3)] == nil { out[Int(tag >> 3)] = v }
            case 2: guard let n = varint(), i + Int(min(n, 4096)) <= b.count else { return out }; i += Int(n)
            case 5: i += 4
            case 1: i += 8
            default: return out
            }
        }
        return out
    }
}
