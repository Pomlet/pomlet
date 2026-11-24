import CoreFoundation

@inline(never) func same<T: Equatable>(_ lhs: T, _ rhs: T) -> Bool { lhs == rhs }
func check() {
    precondition(MemoryLayout<CGSize>.size == 16)
    precondition(MemoryLayout<CGSize>.stride == 16)
    precondition(MemoryLayout<CGSize>.alignment == 8)
    precondition(MemoryLayout<CGSize>.offset(of: \.width) == 0)
    precondition(MemoryLayout<CGSize>.offset(of: \.height) == 8)
    precondition(_typeName(CGSize.self, qualified: true) == "__C.CGSize")
    let a = CGSize(width: 20, height: 40)
    precondition(same(a, CGSize(width: 20, height: 40)))
    precondition(!same(a, CGSize(width: 21, height: 40)))
    precondition(!same(a, CGSize(width: 20, height: 41)))
    precondition(same(CGSize(width: 0, height: -0.0), CGSize(width: -0.0, height: 0)))
    precondition(!same(CGSize(width: Double.nan, height: 40), CGSize(width: Double.nan, height: 40)))
    precondition(!same(CGSize(width: 20, height: Double.nan), CGSize(width: 20, height: Double.nan)))
    precondition(same(CGSize(width: Double.infinity, height: -Double.infinity), CGSize(width: Double.infinity, height: -Double.infinity)))
    precondition(!same(CGSize(width: Double.infinity, height: 0), CGSize(width: -Double.infinity, height: 0)))
    let copies = [a, a]
    precondition(same(copies[1], a))
    precondition(same(Optional(a), Optional(a)))
    precondition(!same(Optional(a), nil))
    print("CGSIZE EQUALITY PASS")
}
@main struct Main { static func main() { check() } }
