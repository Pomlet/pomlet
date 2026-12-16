// SwiftUI compatibility runtime: preference keys.
// Views mount natively here, so no preference values flow up the hierarchy yet: readers see the key's
// default value and onPreferenceChange actions never run.

public protocol PreferenceKey {
    associatedtype Value
    static var defaultValue: Value { get }
    static func reduce(value: inout Value, nextValue: () -> Value)
    static var _includesRemovedValues: Bool { get }
    static var _isReadableByHost: Bool { get }
    static func _preferenceValuesEqual(_ lhs: Value, _ rhs: Value) -> Bool
}

public extension PreferenceKey {
    static var _includesRemovedValues: Bool { false }
    static var _isReadableByHost: Bool { false }
    static func _preferenceValuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { false }
}

public extension PreferenceKey where Value: Equatable {
    static func _preferenceValuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { lhs == rhs }
}

@frozen public struct _PreferenceWritingModifier<Key: PreferenceKey>: ViewModifier {
    public var value: Key.Value

    @inlinable public init(key: Key.Type = Key.self, value: Key.Value) {
        self.value = value
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _PreferenceActionModifier<Key: PreferenceKey>: ViewModifier where Key.Value: Equatable {
    public var action: (Key.Value) -> Void

    @inlinable public init(action: @escaping (Key.Value) -> Void) {
        self.action = action
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func preference<Key: PreferenceKey>(key: Key.Type = Key.self, value: Key.Value) -> ModifiedContent<Self, _PreferenceWritingModifier<Key>> {
        modifier(_PreferenceWritingModifier<Key>(value: value))
    }

    func onPreferenceChange<Key: PreferenceKey>(_ key: Key.Type = Key.self, perform action: @escaping (Key.Value) -> Void) -> ModifiedContent<Self, _PreferenceActionModifier<Key>> where Key.Value: Equatable {
        modifier(_PreferenceActionModifier<Key>(action: action))
    }
}
