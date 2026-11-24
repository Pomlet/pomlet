@testable import SwiftUI
import Foundation

@main private struct ProbeMain {
    static func main() {
        precondition(MemoryLayout<Binding<Bool>>.size == 2 * MemoryLayout<UnsafeRawPointer>.size + 1)
        precondition(MemoryLayout<Binding<Int>>.size == 3 * MemoryLayout<UnsafeRawPointer>.size)
        var value = 10
        let binding = Binding(get: { value }, set: { value = $0 })
        let copy = binding
        copy.wrappedValue = 20
        precondition(value == 20 && binding.wrappedValue == 20)
        value = 30
        precondition(copy.wrappedValue == 30)
        let constant = Binding.constant(7)
        constant.wrappedValue = 8
        precondition(constant.wrappedValue == 7)
        let unmounted = State(wrappedValue: 4)
        precondition(MemoryLayout<State<Bool>>.size == 2 * MemoryLayout<UnsafeRawPointer>.size)
        precondition(unmounted.projectedValue.wrappedValue == 4)
        var mounted = State(wrappedValue: 0)
        mounted.location = AnyLocation(get: { value }, set: { value = $0 })
        mounted.projectedValue.wrappedValue = 40
        precondition(mounted.wrappedValue == 40 && value == 40)
        struct Model { var count: Int }
        var model = Model(count: 1)
        let modelBinding = Binding(get: { model }, set: { model = $0 })
        modelBinding.count.wrappedValue = 2
        precondition(model.count == 2)
        print("Binding frozen layout, shared reads and writes, and constants: PASS")
    }
}
