import CoreGraphics

// Swift stops the whole program when a number that is infinite, "not a number" or too big is turned into an integer.
// In the middle of a ride that would be absurd: a strange reading from a sensor should look strange, not end the ride.
// These take the place of the standard conversions everywhere RideCore is imported. Nonsense becomes zero, and too big becomes the biggest there is, or for Int a million million, so that adding to it is still safe.
// Apple defines the one from CGFloat itself, so that one can only be made ambiguous: the compiler then asks for `Int(Double(x))`, which is safe.
public extension FixedWidthInteger {
    @inlinable @inline(__always) static func nearest<F: BinaryFloatingPoint>(_ x: F) -> Self {
        if let v = Self(exactly: x.rounded(.towardZero)) { return v }
        if x.isNaN { return 0 }; let most = Self(exactly: 1_000_000_000_000 as Int64) ?? .max; return x > 0 ? (Self.bitWidth == 64 ? most : .max) : Self.isSigned ? (Self.bitWidth == 64 ? 0 - most : .min) : 0
    }
}
public extension Int { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) }; @inlinable @inline(__always) init(_ x: Float) { self = .nearest(x) }; @inlinable @inline(__always) init(_ x: CGFloat) { self = .nearest(x) } }
public extension Int64 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }
public extension UInt64 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }
public extension UInt32 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) }; @inlinable @inline(__always) init(_ x: Float) { self = .nearest(x) } }
public extension UInt16 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }
public extension UInt8 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) }; @inlinable @inline(__always) init(_ x: Float) { self = .nearest(x) } }
public extension Int16 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }
public extension Int32 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }
public extension UInt { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }
public extension Int8 { @inlinable @inline(__always) init(_ x: Double) { self = .nearest(x) } }

public extension Double {
    /// Inside the range, whatever it was. Nonsense becomes `otherwise`.
    func held(_ r: ClosedRange<Double>, or otherwise: Double) -> Double { isFinite ? min(max(self, r.lowerBound), r.upperBound) : otherwise }
}
