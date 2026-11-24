import AppKit

private func equal<T: Equatable>(_ lhs: T, _ rhs: T) -> Bool { lhs == rhs }
private func arraysEqual<T: Equatable>(_ lhs: [T], _ rhs: [T]) -> Bool { lhs == rhs }
private final class ValueObject: NSObject {
    let value: Int
    init(_ value: Int) { self.value = value; super.init() }
    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? ValueObject else { return false }
        return value == other.value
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

        let zero = NSNumber(value:0), secondZero = NSNumber(value:UInt(0)), one = NSNumber(value:1)
        precondition(equal(zero,secondZero) && !equal(zero,one))
        precondition(arraysEqual([zero,one],[secondZero,one]))
        precondition(!arraysEqual([zero,one],[secondZero,zero]))
        precondition(arraysEqual([NSString(string:"same")],[NSString(string:"same")]))
        precondition(!arraysEqual([NSString(string:"same")],[NSString(string:"other")]))

        let view = NSView(frame:.zero), other = NSView(frame:.zero)
        precondition(equal(view,view) && !equal(view,other))
        precondition(arraysEqual([view,other],[view,other]))
        precondition(!arraysEqual([view,other],[other,view]))
        fputs("NSOBJECT GENERIC EQUALITY PASS\n",stderr)
        fflush(stderr)
    }
}
