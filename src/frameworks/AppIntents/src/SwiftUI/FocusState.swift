// SwiftUI compatibility runtime: FocusState.
// The frozen layout follows the published SwiftUI interface: value, location, resetValue. Like State
// here it has no graph storage, so an uninstalled wrapper reads its initial value and drops writes.
@frozen @propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {
    @frozen @propertyWrapper public struct Binding {
        @usableFromInline internal var binding: SwiftUI.Binding<Value>

        fileprivate init(_ binding: SwiftUI.Binding<Value>) { self.binding = binding }

        public var wrappedValue: Value {
            get { binding.wrappedValue }
            nonmutating set { binding.wrappedValue = newValue }
        }

        public var projectedValue: Self { self }
    }

    @usableFromInline internal var value: Value
    @usableFromInline internal var location: AnyLocation<Value>?
    @usableFromInline internal var resetValue: Value

    public init() where Value == Bool {
        value = false
        location = nil
        resetValue = false
    }

    public init<T>() where Value == T?, T: Hashable {
        value = nil
        location = nil
        resetValue = nil
    }

    public var wrappedValue: Value {
        get { location?.value ?? value }
        nonmutating set { location?.value = newValue }
    }

    public var projectedValue: Binding {
        if let location {
            return Binding(SwiftUI.Binding(get: { location.value }, set: { location.value = $0 }))
        }

        return Binding(.constant(value))
    }
}

extension FocusState: @unchecked Sendable where Value: Sendable {}

// Native views keep their own first responder; the binding is held but focus is not driven from it yet.
private struct NativeFocusModifier<Value: Hashable>: ViewModifier {
    let binding: FocusState<Value>.Binding
    let value: Value
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func focused(_ condition: FocusState<Bool>.Binding) -> some View {
        ModifiedContent(content: self, modifier: NativeFocusModifier(binding: condition, value: true))
    }

    func focused<Value: Hashable>(_ binding: FocusState<Value>.Binding, equals value: Value) -> some View {
        ModifiedContent(content: self, modifier: NativeFocusModifier(binding: binding, value: value))
    }

    // Native views draw their own focus ring, so the view is returned unchanged.
    func focusEffectDisabled(_ disabled: Bool = true) -> some View {
        self
    }
}
