import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private final class Owner: NSObject {}

private struct ProbeView: View {
    @GestureState var offset: CGFloat = 0
    var body: some View { Text(verbatim: "offset \(offset)") }
}

private func resetClosure<V>(_ state: GestureState<V>) -> (Binding<V>) -> Void {
    Mirror(reflecting: state).children.first { $0.label == "reset" }!.value as! (Binding<V>) -> Void
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("GESTURE STATE ENTER\n", stderr)
        fflush(stderr)
        precondition(MemoryLayout<GestureState<CGFloat>>.size == 32)
        precondition(MemoryLayout<GestureState<CGFloat>>.stride == 32)
        precondition(MemoryLayout<GestureState<String>>.size == 40)
        var state = GestureState(wrappedValue: "initial")
        state.update()
        let copies = [state, state.projectedValue]
        precondition(copies.allSatisfy { $0.wrappedValue == "initial" })
        precondition(GestureState<Int?>().wrappedValue == nil)
        var current = 99
        var seen = -1
        let binding = Binding<Int>(get: { current }, set: { current = $0 })
        resetClosure(GestureState(wrappedValue: 7))(binding)
        precondition(current == 7 && seen == -1)
        current = 99
        let custom = GestureState(wrappedValue: 8, reset: { value, _ in seen = value })
        precondition(seen == -1 && custom.wrappedValue == 8)
        resetClosure(custom)(binding)
        precondition(current == 8 && seen == 99)
        current = 99
        resetClosure(GestureState(wrappedValue: 9, resetTransaction: Transaction()))(binding)
        precondition(current == 9)
        weak var weakOwner: Owner?
        do {
            let owner = Owner()
            weakOwner = owner
            let owned = GestureState(wrappedValue: owner)
            let projected = owned.projectedValue
            let retained = [owned, projected]
            precondition(retained.allSatisfy { $0.wrappedValue === owner })
            var bound = Owner()
            resetClosure(projected)(Binding(get: { bound }, set: { bound = $0 }))
            precondition(bound === owner)
        }
        precondition(weakOwner == nil)
        let view = ProbeView()
        let viewCopies = [view, view]
        precondition(viewCopies.allSatisfy { $0.offset == 0 })
        func bodyType<V: View>(_: V.Type) -> Any.Type { V.Body.self }
        precondition(bodyType(ProbeView.self) == Text.self)
        let host = NSHostingController(rootView: view)
        precondition(!host.view.subviews.isEmpty)
        host.rootView = viewCopies[1]
        fputs("PASS SDK GestureState frozen layout, initial/projected/update/copy, strong ownership, reset closure and custom View body metadata; gesture graph dispatch pending\n", stderr)
        fflush(stderr)
    }
}
