@testable import SwiftUI
import Combine

private final class Model: ObservableObject {
    var count = 1
}

@main private struct ProbeMain {
    @MainActor static func main() {
        precondition(MemoryLayout<ObservedObject<Model>>.size == 2 * MemoryLayout<UnsafeRawPointer>.size)
        precondition(MemoryLayout<ObservedObject<Model>.Wrapper>.size == MemoryLayout<UnsafeRawPointer>.size)
        let model = Model()
        let observed = ObservedObject(wrappedValue: model)
        let binding = observed.projectedValue.count
        binding.wrappedValue = 2
        precondition(model.count == 2 && binding.wrappedValue == 2)
        model.count = 3
        precondition(binding.wrappedValue == 3)
        print("Observed object frozen layout and member bindings: PASS")
    }
}
