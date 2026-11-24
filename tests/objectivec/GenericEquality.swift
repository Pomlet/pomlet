import Darwin

private func equal<T: Equatable>(_ lhs: T, _ rhs: T) -> Bool { lhs == rhs }
private func arraysEqual<T: Equatable>(_ lhs: [T], _ rhs: [T]) -> Bool { lhs == rhs }
private final class ValueObject: NSObject {
    let value: Int
    init(_ value: Int) { self.value = value; super.init() }
    override func isEqual(_ object: Any?) -> Int8 {
        guard let other = object as? ValueObject else { return 0 }
        return value == other.value ? 1 : 0
    }
}

@main private struct Main {
    @MainActor static func main() {
        let object = NSObject()
        precondition(equal(object,object))
        precondition(!equal(object,NSObject()))
        precondition(arraysEqual([object],[object]))
        precondition(!arraysEqual([object],[NSObject()]))
        precondition(arraysEqual([NSObject](),[]))
        precondition(!arraysEqual([object],[]))

        let a = ValueObject(7), b = ValueObject(7), c = ValueObject(9)
        precondition(a !== b && equal(a,b) && !equal(a,c))
        precondition(arraysEqual([a,b],[b,a]))
        precondition(!arraysEqual([a,b],[b,c]))
        let boxedA: NSObject = a, boxedB: NSObject = b
        precondition(equal(boxedA,boxedB))
        precondition(arraysEqual([boxedA],[boxedB]))

        fputs("NSOBJECT GENERIC EQUALITY PASS\n",stderr)
        fflush(stderr)
    }
}
