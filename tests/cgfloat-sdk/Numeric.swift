import CoreGraphics
import Darwin

@inline(never) func genericAbsolute<T: SignedNumeric & Comparable>(_ value: T) -> T {
    abs(value)
}
@inline(never) func magnitudeType<T: Numeric>(_ type: T.Type) -> Any.Type {
    T.Magnitude.self
}

@inline(never) func genericMath<T: SignedNumeric & Comparable>(_ type: T.Type) -> T {
    var value = T(exactly: 3)!
    value += T(exactly: 2)!
    value *= T(exactly: 4)!
    value -= T(exactly: 1)!
    value.negate()
    return value
}

@main struct Main {
    static func main() {
        fputs("CGFLOAT ABS ENTER\n",stderr)
        fflush(stderr)
        precondition(MemoryLayout<CGFloat>.size == 8)
        fputs("CGFLOAT LAYOUT PASS\n",stderr)
        precondition(magnitudeType(CGFloat.self) == CGFloat.self)
        fputs("CGFLOAT MAGNITUDE METADATA PASS\n",stderr)
        let negative = CGFloat(-3.5)
        precondition(Double(genericAbsolute(negative)) == 3.5)
        fputs("CGFLOAT GENERIC ABS PASS\n",stderr)
        precondition(Double(abs(negative)) == 3.5)
        precondition(Double(genericMath(CGFloat.self)) == -19)
        precondition(CGFloat(exactly: Int64.max) == nil)
        precondition(CGFloat(exactly: Int64(1 << 53))!.native == Double(1 << 53))
        precondition(CGFloat(exactly: Int64((1 << 53) + 1)) == nil)
        precondition(CGFloat(-0.0).magnitude.native.sign == .plus)
        precondition(CGFloat(Double.nan) != CGFloat(Double.nan))
        fputs("CGFLOAT DIRECT ABS PASS\n",stderr)
        fflush(stderr)
    }
}
