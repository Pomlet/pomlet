import Darwin

@inline(never) func genericAbsolute<T: SignedNumeric & Comparable>(_ value: T) -> T {
    abs(value)
}
@inline(never) func magnitudeType<T: Numeric>(_ type: T.Type) -> Any.Type {
    T.Magnitude.self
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
        precondition(genericAbsolute(negative).native == 3.5)
        fputs("CGFLOAT GENERIC ABS PASS\n",stderr)
        precondition(abs(negative).native == 3.5)
        precondition(CGFloat(exactly: Int64.max) == nil)
        precondition(CGFloat(exactly: Int64(1 << 53))!.native == Double(1 << 53))
        precondition(CGFloat(exactly: Int64((1 << 53) + 1)) == nil)
        var arithmetic: CGFloat = 3
        arithmetic += 2
        arithmetic *= 4
        arithmetic -= 1
        precondition(arithmetic.native == 19)
        arithmetic.negate()
        precondition(arithmetic.native == -19 && arithmetic.magnitude.native == 19)
        precondition(CGFloat(-0.0).magnitude.native.sign == .plus)
        precondition(CGFloat(Double.nan) != CGFloat(Double.nan))
        fputs("CGFLOAT DIRECT ABS PASS\n",stderr)
        fflush(stderr)
    }
}
