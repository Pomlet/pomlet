// SwiftUI compatibility runtime: View.
import AppKit
import os
internal import PomletOSLog

public struct _ViewListInputs {}

public struct _ViewListOutputs {}

public struct _ViewListCountInputs {}

public protocol View {
    static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs
    static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs
    static func _viewListCount(inputs: _ViewListCountInputs) -> Int?
    associatedtype Body: View
    var body: Body { get }
}

public enum Log {
    private static let runtimeIssues = pomletCreateLog(subsystem: "com.apple.runtime-issues", category: "SwiftUI")

    public static var runtimeIssuesLog: OSLog { runtimeIssues }
}

public struct _GraphValue<T> {}

public struct _ViewInputs {}

public struct _ViewOutputs {}

public extension View {
    static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
    static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { nil }
}

@frozen public struct ModifiedContent<Content, Modifier> {
    public var content: Content
    public var modifier: Modifier
    public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }
}

@frozen public struct AnyView {
    public final class Storage {
        public let value: Any
        init<Value: View>(_ value: Value) { self.value = value }
    }
    public var storage: Storage
    public init<Value: View>(_ value: Value) { storage = Storage(value) }
}

@frozen public struct TupleView<Value>: View {
    public var value: Value
    public init(_ value: Value) { self.value = value }
    public var body: Never { fatalError() }
}

@frozen public struct Group<Content> {
    public var content: Content
}

extension Group: View where Content: View {
    public init(content: () -> Content) { self.content = content() }
    public var body: Never { fatalError() }
}

extension Optional: View where Wrapped: View {
    public var body: Never { fatalError() }
}

@frozen public struct _ConditionalContent<TrueContent, FalseContent> {
    @frozen public enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }
    public let storage: Storage
}

extension _ConditionalContent: View where TrueContent: View, FalseContent: View {
    public init(storage: Storage) { self.storage = storage }
    public var body: Never { fatalError() }
}

@frozen public struct EmptyView: View {
    public init() {}
    public var body: Never { fatalError() }
}

public struct _Graph {}

// Stands for the modified content inside a ViewModifier's body. The hosting runtime passes that content down
// the environment, keyed by the modifier type, so the innermost application of a modifier finds its own.
public struct _ViewModifier_Content<Modifier: ViewModifier> {}

extension ViewModifier {
    public typealias Content = _ViewModifier_Content<Self>
}

extension _ViewModifier_Content: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
}

internal struct NativeModifierContentIndex<Modifier: ViewModifier>: Hashable {}

private struct NativeModifierContentKey<Modifier: ViewModifier>: EnvironmentKey {
    static var defaultValue: (any View)? { nil }
}

extension EnvironmentValues {
    internal subscript<Modifier: ViewModifier>(modifierContent index: NativeModifierContentIndex<Modifier>) -> (any View)? {
        get { self[NativeModifierContentKey<Modifier>.self] }
        set { self[NativeModifierContentKey<Modifier>.self] = newValue }
    }
}

public protocol ViewModifier {
    static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs
    static func _makeViewList(modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs) -> _ViewListOutputs
    static func _viewListCount(inputs: _ViewListCountInputs, body: (_ViewListCountInputs) -> Int?) -> Int?
    associatedtype Body: View
    func body(content: _ViewModifier_Content<Self>) -> Body
}

public extension ViewModifier {
    static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs { _ViewOutputs() }
    static func _makeViewList(modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs) -> _ViewListOutputs { _ViewListOutputs() }
    static func _viewListCount(inputs: _ViewListCountInputs, body: (_ViewListCountInputs) -> Int?) -> Int? { nil }
}

extension Never: View {
    public typealias Body = Never
    public var body: Never { switch self {} }
}

extension AnyView: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
}

extension ModifiedContent: View where Content: View, Modifier: ViewModifier {
    public typealias Body = Never
    public var body: Never { fatalError() }
}
