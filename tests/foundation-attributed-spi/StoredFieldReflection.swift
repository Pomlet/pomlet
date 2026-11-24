@_spi(OrielCompatibility) import OrielFoundationAttributed
import Foundation

final class Owner {}
struct Nested {
    var tag: UInt8
    var text: String
}
struct Fields {
    var flag: Bool
    var nested: Nested
    var text: String
    var owner: Owner
    var number: Int
}
enum Choice { case empty, payload(Int) }
@main struct Probe {
    static func main() {
        let expected: [(Any.Type, Int)] = [
            (Bool.self, MemoryLayout<Fields>.offset(of: \.flag)!),
            (Nested.self, MemoryLayout<Fields>.offset(of: \.nested)!),
            (String.self, MemoryLayout<Fields>.offset(of: \.text)!),
            (Owner.self, MemoryLayout<Fields>.offset(of: \.owner)!),
            (Int.self, MemoryLayout<Fields>.offset(of: \.number)!)
        ]
        var actual: [(Any.Type, Int)] = []
        precondition(orielForEachStoredField(of: Fields.self) { actual.append(($0, $1)); return true })
        precondition(actual.count == expected.count)
        for (a,b) in zip(actual,expected) { precondition(a.0 == b.0 && a.1 == b.1) }
        var visits = 0
        precondition(!orielForEachStoredField(of: Fields.self) { _,_ in visits += 1;return false })
        precondition(visits == 1)
        precondition(!orielForEachStoredField(of: Owner.self) { _,_ in preconditionFailure("class field callback") })
        precondition(!orielForEachStoredField(of: NSObject.self) { _,_ in preconditionFailure("ObjC field callback") })
        precondition(!orielForEachStoredField(of: Choice.self) { _,_ in preconditionFailure("enum field callback") })
        precondition(!orielForEachStoredField(of: Optional<Int>.self) { _,_ in preconditionFailure("optional field callback") })
        precondition(!orielForEachStoredField(of: (Int,Int).self) { _,_ in preconditionFailure("tuple field callback") })
        weak var released: Owner?
        do {
            let owner = Owner()
            released = owner
            let fields = Fields(flag: true,nested: Nested(tag: 1,text: "nested"),text: "text",owner: owner,number: 9)
            precondition(orielForEachStoredField(of: Fields.self) { _,_ in true })
            withExtendedLifetime(fields) {}
        }
        precondition(released == nil)
        print("STORED FIELD TYPE OFFSET BOUNDS CLASS REJECTION ARC PASS")
    }
}
