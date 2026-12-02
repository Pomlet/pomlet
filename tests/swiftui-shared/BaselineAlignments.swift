#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@main struct Main {
    static func main() {
        precondition(MemoryLayout<VerticalAlignment>.size == 8)
        let first = VerticalAlignment.firstTextBaseline
        let last = VerticalAlignment.lastTextBaseline
        precondition(first == .firstTextBaseline && last == .lastTextBaseline)
        precondition(first != last && first != .top && last != .bottom)
        let copiedFirst = withUnsafeBytes(of: first) { $0.load(as: VerticalAlignment.self) }
        let copiedLast = withUnsafeBytes(of: last) { $0.load(as: VerticalAlignment.self) }
        precondition(copiedFirst == first && copiedLast == last)
        precondition(first.key != last.key)
        print("Baseline alignment copied values and native ABI: PASS")
    }
}
