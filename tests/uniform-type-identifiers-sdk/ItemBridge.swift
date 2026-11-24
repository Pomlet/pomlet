import Foundation
import UniformTypeIdentifiers
import OrielUTTypeItemProbe

@main struct Probe {
    static func main() {
        let reference = OrielBorrowUTTypeItem() as! UTTypeReference
        precondition(reference.identifier == "public.item")
        var value: UTType?
        UTType._forceBridgeFromObjectiveC(reference, result: &value)
        precondition(value == .item && value?.conforms(to: .item) == true)
        autoreleasepool {
            let copies = Array(repeating: value!, count: 128)
            precondition(copies.allSatisfy { $0._bridgeToObjectiveC() === reference })
        }
        precondition(OrielBorrowUTTypeItem() === reference)
        precondition(reference.identifier == "public.item")
        print("UTTYPE ITEM SWIFT BRIDGE PASS borrowed+stableIdentity+copies+pool")
    }
}
