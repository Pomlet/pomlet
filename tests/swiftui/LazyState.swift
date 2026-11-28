@testable import SwiftUI

@main private struct ProbeMain {
    static func main() {
        final class Model { var count = 0 }
        var evaluations = 0
        let state = LazyState(wrappedValue: { evaluations += 1; return Model() }())
        precondition(evaluations == 0)
        let model = state.wrappedValue
        precondition(evaluations == 1 && state.wrappedValue === model)
        let copy = state
        precondition(copy.wrappedValue === model && evaluations == 1)
        let replacement = Model()
        copy.wrappedValue = replacement
        precondition(state.wrappedValue === replacement)
        let counter = LazyState(wrappedValue: 1)
        counter.projectedValue.wrappedValue = 5
        precondition(counter.wrappedValue == 5 && counter.projectedValue.wrappedValue == 5)
        let unread = LazyState(wrappedValue: { evaluations += 1; return 0 }())
        unread.wrappedValue = 2
        precondition(evaluations == 1 && unread.wrappedValue == 2)
        var stored = LazyState(wrappedValue: 0)
        stored.storage = .value(7)
        precondition(stored.wrappedValue == 7 && MemoryLayout<LazyState<Int>>.size == 24)
        print("LazyState lazy single evaluation, shared copies, binding and stored value: PASS")
    }
}
