@frozen public struct CGFloat: Comparable, SignedNumeric {
    public typealias NativeType = Double
    public typealias Magnitude = CGFloat
    public typealias IntegerLiteralType = Int

    public var native: Double

    public init(_ value: Double) { native = value }
    public init(integerLiteral value: Int) { native = Double(value) }
    public init?<T: BinaryInteger>(exactly source: T) {
        guard let value = Double(exactly: source) else { return nil }
        native = value
    }

    public static var zero: Self { Self(0) }
    public var magnitude: Self { Self(Swift.abs(native)) }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.native.isEqual(to: rhs.native) }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.native.isLess(than: rhs.native) }
    public static prefix func - (value: Self) -> Self { Self(-value.native) }
    public mutating func negate() { native.negate() }

    public static func + (lhs: Self, rhs: Self) -> Self { Self(lhs.native + rhs.native) }
    public static func - (lhs: Self, rhs: Self) -> Self { Self(lhs.native - rhs.native) }
    public static func * (lhs: Self, rhs: Self) -> Self { Self(lhs.native * rhs.native) }
    public static func += (lhs: inout Self, rhs: Self) { lhs.native += rhs.native }
    public static func -= (lhs: inout Self, rhs: Self) { lhs.native -= rhs.native }
    public static func *= (lhs: inout Self, rhs: Self) { lhs.native *= rhs.native }
}
