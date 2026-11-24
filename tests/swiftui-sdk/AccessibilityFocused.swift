import SwiftUI
import AppKit

final class FocusOwner {
    var focused = false
    var writes = 0
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("ACCESSIBILITY FOCUSED ENTER\n",stderr)
        precondition(MemoryLayout<AccessibilityFocusState<Bool>.Binding>.size == 17)
        precondition(MemoryLayout<AccessibilityFocusState<Bool>.Binding>.stride == 24)
        let normal = AccessibilityFocusState<Bool>()
        normal.projectedValue.wrappedValue = true
        precondition(!normal.wrappedValue,"normal unregistered focus state remains unchanged")
        weak var released: FocusOwner?
        autoreleasepool {
            func makeFocusedView() -> some View {
                let owner = FocusOwner()
                released = owner
                var condition = normal.projectedValue
                condition._binding = Binding(get: { [owner] in owner.focused }, set: { [owner] value in
                    owner.focused = value
                    owner.writes += 1
                })
                precondition(!condition.wrappedValue)
                return Text(verbatim: "focused child").accessibilityFocused(condition)
            }
            let focused = makeFocusedView()
            precondition(released != nil,"view retains the binding's captured owner after factory returns")
            let copies = [focused,focused]
            let host = NSHostingController(rootView: copies[1])
            host.view.layoutSubtreeIfNeeded()
            precondition(released != nil)
            fputs("ACCESSIBILITY FOCUSED MOUNT PASS\n",stderr)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil,"focus binding captured-owner cleanup")
        fputs("ACCESSIBILITY FOCUSED PASS\n",stderr)
        fflush(stderr)
    }
}
