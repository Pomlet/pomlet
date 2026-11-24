@testable import SwiftUI
import AppKit
import Combine
@MainActor private final class Model: ObservableObject {
    @Published var value = 3
}
@MainActor private final class Factory {
    var calls = 0
    let model = Model()
    func obtain() -> Model { calls += 1; return model }
}
@MainActor private struct StatefulView: View {
    @StateObject private var model: Model
    init(_ model: Model) { _model = StateObject(wrappedValue: model) }
    var body: Color { model.value == 3 ? Color.blue : Color.red }
}
@main private struct Probe {
    static func bodyType<V: View>(_: V.Type) -> Any.Type { V.Body.self }
    @MainActor static func main() {
        fputs("STATE OBJECT ENTER\n", stderr)
        _ = NSApplication.shared
        precondition(MemoryLayout<StateObject<Model>>.size == 17 && MemoryLayout<StateObject<Model>>.stride == 24)
        precondition(StateObject<Model>._propertyBehaviors == 2)
        let factory = Factory()
        let wrapper = StateObject(wrappedValue: factory.obtain())
        precondition(factory.calls == 0)
        precondition(wrapper.wrappedValue === factory.model && factory.calls == 1)
        let copied = wrapper
        precondition(copied.wrappedValue === factory.model && factory.calls == 2)
        let binding = wrapper.projectedValue.value
        precondition(factory.calls == 3 && binding.wrappedValue == 3)
        binding.wrappedValue = 9
        precondition(factory.model.value == 9)
        precondition(bodyType(StatefulView.self) == Color.self)
        _ = StatefulView(factory.model).body
        weak var retained: Model?
        var owner: StateObject<Model>?
        do {
            let object = Model()
            retained = object
            owner = StateObject(wrappedValue: object)
        }
        precondition(retained != nil && owner?.wrappedValue === retained)
        owner = nil
        precondition(retained == nil)
        let stable = StateObject(wrappedValue: factory.obtain())
        var registered = stable
        registered.storage = .object(ObservedObject(wrappedValue: factory.model))
        let before = factory.calls
        precondition(registered.wrappedValue === factory.model && registered.wrappedValue === factory.model)
        precondition(factory.calls == before)
        print("SDK StateObject frozen layout, lazy thunk, copy ownership, projected bindings and custom Body: PASS; graph registration pending")
    }
}
