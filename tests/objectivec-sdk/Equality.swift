import Foundation
import Darwin

@main private struct Main {
    static func main() throws {
        let zero = NSNumber(value: 0)
        let copiedZero = NSNumber(value: UInt(0))
        let one = NSNumber(value: 1)
        precondition(zero == copiedZero && copiedZero == zero)
        precondition(zero != one && one != zero)
        precondition(NSString(string: "equal") == NSString(string: "equal"))
        precondition(NSString(string: "equal") != NSString(string: "different"))
        let object = NSObject()
        precondition(object == object && object != NSObject())

        for value: UInt in [0, 4, UInt(Int.max) + 1] {
            let number = NSNumber(value: value)
            precondition(UInt(exactly: number) == value)
            let bytes = try JSONEncoder().encode(value)
            let decoded = try JSONDecoder().decode(UInt.self, from: bytes)
            precondition(decoded == value)
        }
        for value in [-7, 0, 4] {
            let number = NSNumber(value: value)
            precondition(Int(exactly: number) == value)
            let bytes = try JSONEncoder().encode(value)
            let decoded = try JSONDecoder().decode(Int.self, from: bytes)
            precondition(decoded == value)
        }
        fputs("PASS SDK NSObject value/identity equality, exact integer conversion and JSON roundtrips\n", stderr)
        fflush(stderr)
    }
}
