import CoreGraphics
import RectCases

@inline(never) private func same<T: Equatable>(_ lhs: T, _ rhs: T) -> Bool { lhs == rhs }

@main private struct Main {
    static func main() {
        precondition(MemoryLayout<CGRect>.size == 32 && MemoryLayout<CGRect>.stride == 32)
        precondition(MemoryLayout<CGRect>.alignment == 8)
        precondition(MemoryLayout<CGRect>.offset(of: \.origin) == 0)
        precondition(MemoryLayout<CGRect>.offset(of: \.size) == 16)
        precondition(_typeName(CGRect.self, qualified: true) == "__C.CGRect")

        for index in 0..<PomletRectEqualityCaseCount() {
            let lhs = PomletRectEqualityLHS(index)
            let rhs = PomletRectEqualityRHS(index)
            let expected = PomletRectEqualityExpected(index)
            let name = String(cString: PomletRectEqualityName(index))
            precondition((lhs == rhs) == expected, "direct CGRect equality: \(name)")
            precondition(same(lhs, rhs) == expected, "generic CGRect equality: \(name)")
            precondition(same([lhs], [rhs]) == expected, "array CGRect equality: \(name)")
            precondition(same(Optional(lhs), Optional(rhs)) == expected, "optional CGRect equality: \(name)")
            precondition(same([0: lhs, 1: CGRect.zero], [1: CGRect.zero, 0: rhs]) == expected,
                         "dictionary CGRect equality: \(name)")
        }
        print("CGRECT SDK EQUALITY PASS \(PomletRectEqualityCaseCount()) CASES")
    }
}
