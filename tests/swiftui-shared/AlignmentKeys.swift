import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@main struct Main {
    static func main() {
        precondition(MemoryLayout<AlignmentKey>.size == 8)
        precondition(MemoryLayout<HorizontalAlignment>.size == 8)
        precondition(MemoryLayout<VerticalAlignment>.size == 8)
        let keys: [AlignmentKey] = [HorizontalAlignment.leading.key, HorizontalAlignment.center.key, HorizontalAlignment.trailing.key, VerticalAlignment.top.key, VerticalAlignment.center.key, VerticalAlignment.bottom.key]
        for (key, bits) in zip(keys, [UInt(2),4,6,9,11,13]) {
            var value = key
            withUnsafeBytes(of: &value) { precondition($0.load(as: UInt.self) == bits) }
        }
        for (leftIndex, left) in keys.enumerated() {
            for (rightIndex, right) in keys.enumerated() {
                precondition((left < right) == (leftIndex > rightIndex), "SDK keys compare in descending numeric order")
            }
        }
        precondition(Set(keys).count == 6)
        precondition(HorizontalAlignment.leading != HorizontalAlignment.trailing)
        precondition(VerticalAlignment.top != VerticalAlignment.bottom)
        fputs("ALIGNMENT KEYS PASS\n", stderr)
    }
}
