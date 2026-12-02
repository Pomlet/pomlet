import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@inline(never) func roundTrip(_ value: ProposedViewSize) -> ProposedViewSize {
    ProposedViewSize(width: value.width, height: value.height)
}
@inline(never) func record(_ value: ProposedViewSize, _ callback: (CGFloat?, CGFloat?) -> Void) {
    callback(value.width, value.height)
}
@main struct Main {
    static func main() {
        precondition(MemoryLayout<ProposedViewSize>.size == 25)
        precondition(MemoryLayout<ProposedViewSize>.stride == 32)
        precondition(MemoryLayout<ProposedViewSize>.alignment == 8)
        precondition(MemoryLayout<ProposedViewSize>.offset(of: \.width) == 0)
        precondition(MemoryLayout<ProposedViewSize>.offset(of: \.height) == 16)
        let values: [(CGFloat?, CGFloat?)] = [(nil,nil),(40,nil),(nil,20),(40,20),(0,0),(.infinity,.infinity),(-0.0,0)]
        for (width, height) in values {
            let input = ProposedViewSize(width: width, height: height)
            let copies = [input, input]
            let result = roundTrip(copies[1])
            precondition(result.width == width && result.height == height)
            record(result) { actualWidth, actualHeight in
                precondition(actualWidth == width && actualHeight == height)
            }
            var changed = result
            changed.width = 99
            precondition(changed.width == 99 && result.width == width)
            precondition(changed.height == height)
        }
        fputs("PROPOSED VIEW SIZE PASS\n", stderr)
    }
}
