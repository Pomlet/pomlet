@testable import SwiftUI
import Foundation
private final class Marker: NSObject {}
private struct ProbeValue: View {
    var marker: Marker
    var body: Never { fatalError() }
}
private func matches(_ erased: AnyView?, _ expected: Marker?) -> Bool {
    guard let original = erased?.storage.value as? ProbeValue else { return false }
    return original.marker === expected
}
@main private struct ProbeMain {
    static func main() {
        precondition(MemoryLayout<AnyView>.size == MemoryLayout<UnsafeRawPointer>.size)
        precondition(MemoryLayout<AnyView?>.size == MemoryLayout<AnyView>.size)
        weak var retained: Marker?
        var erased: AnyView?
        do {
            let marker = Marker()
            retained = marker
            erased = AnyView(ProbeValue(marker: marker))
        }
        precondition(retained != nil && matches(erased, retained))
        var copied = erased
        erased = nil
        precondition(retained != nil && matches(copied, retained))
        copied = nil
        precondition(retained == nil)
        print("AnyView layout, value retention, copy and release: PASS")
    }
}
