import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

private struct ScalarGesture: Gesture {
    typealias Value = Int
    var body: Never { fatalError() }
    nonisolated static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Int> { fatalError() }
}
private final class Owner { var updates = 0; var ended = 0 }

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("GESTURE ADAPTER ENTER\n", stderr)
        fflush(stderr)
        func valueType<G: Gesture>(_: G.Type) -> Any.Type { G.Value.self }
        func bodyType<G: Gesture>(_: G.Type) -> Any.Type { G.Body.self }
        let drag = DragGesture(minimumDistance: 4, coordinateSpace: .named("adapter"))
        let state = GestureState(wrappedValue: CGFloat(0))
        let updating = drag.updating(state) { _, _, _ in }
        precondition(updating.base.minimumDistance == 4 && updating.state.wrappedValue == 0)
        func aligned(_ size: Int, to alignment: Int) -> Int { (size + alignment - 1) & -alignment }
        let stateOffset = aligned(MemoryLayout<DragGesture>.size, to: MemoryLayout<GestureState<CGFloat>>.alignment)
        let callbackOffset = aligned(stateOffset + MemoryLayout<GestureState<CGFloat>>.size, to: MemoryLayout<(DragGesture.Value, inout CGFloat, inout Transaction) -> Void>.alignment)
        precondition(MemoryLayout<GestureStateGesture<DragGesture, CGFloat>>.size == callbackOffset + 16)
        precondition(valueType(type(of: updating)) == DragGesture.Value.self && bodyType(type(of: updating)) == Never.self)
        let ended = updating.onEnded { _ in }
        let copies = [ended, ended]
        precondition(copies.count == 2 && valueType(type(of: copies[0])) == DragGesture.Value.self)
        weak var weakOwner: Owner?
        autoreleasepool {
            let owner = Owner()
            weakOwner = owner
            let scalar = ScalarGesture().updating(GestureState(wrappedValue: CGFloat(0))) { [owner] value, state, _ in
                owner.updates += 1
                state = CGFloat(value)
            }
            let retained = [scalar, scalar]
            precondition(MemoryLayout<GestureStateGesture<ScalarGesture, CGFloat>>.size == 48)
            var amount: CGFloat = 0
            var transaction = Transaction()
            retained[1].body(5, &amount, &transaction)
            precondition(amount == 5 && owner.updates == 1)
            let finished = scalar.onEnded { [owner] value in owner.ended += value }
            let finishedCopies = [finished, finished]
            precondition(finishedCopies.count == 2 && owner.ended == 0)
            precondition(valueType(type(of: finished)) == Int.self && bodyType(type(of: finished)) == Never.self)
        }
        precondition(weakOwner == nil)
        fputs("PASS SDK frozen gesture adapters, public callback/value/Body witnesses, copying and captured ownership; event dispatch pending\n", stderr)
        fflush(stderr)
    }
}
