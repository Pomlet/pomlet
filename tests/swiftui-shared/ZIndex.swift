import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

func traitValue(_ content: Any) -> Double {
    let modifier = Mirror(reflecting: content).children.first { $0.label == "modifier" }!.value
    return Mirror(reflecting: modifier).children.first { $0.label == "value" }!.value as! Double
}
final class Owner { var calls = 0 }
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for value in [0.0, -20.5, 40.25, Double.infinity, -Double.infinity] {
            let content = Text(verbatim: "layer").zIndex(value)
            let copies = [content, content]
            precondition(traitValue(copies[1]) == value, "typed z index survives copying")
        }
        precondition(traitValue(Text(verbatim: "nan").zIndex(.nan)).isNaN)
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let content = Text(verbatim: "owned").onAppear { [owner] in owner.calls += 1 }.zIndex(12)
            let copies = [content, content]
            let host = NSHostingController(rootView: copies[1])
            host.view.layoutSubtreeIfNeeded()
            precondition(traitValue(copies[0]) == 12)
            precondition(released === owner)
        }
        precondition(released == nil, "trait modifier releases its retained child")
        fputs("Z INDEX PASS\n", stderr)
    }
}
