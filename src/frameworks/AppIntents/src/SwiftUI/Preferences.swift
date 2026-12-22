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

@frozen public struct _AnchorWritingModifier<AnchorValue, Key: PreferenceKey>: ViewModifier {
    public var anchor: Anchor<AnchorValue>.Source
    public var transform: (Anchor<AnchorValue>) -> Key.Value

    @inlinable public init(anchor: Anchor<AnchorValue>.Source, transform: @escaping (Anchor<AnchorValue>) -> Key.Value) {
        self.anchor = anchor
        self.transform = transform
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

// Readers of a preference see its default value, so the overlay is built from Key.defaultValue.
@frozen public struct _OverlayPreferenceModifier<Key: PreferenceKey, Overlay: View>: ViewModifier {
    public var transform: (Key.Value) -> Overlay
    public var alignment: Alignment

    @inlinable public init(alignment: Alignment, transform: @escaping (Key.Value) -> Overlay) {
        self.transform = transform
        self.alignment = alignment
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _OverlayPreferenceModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: transform(Key.defaultValue), isOverlay: true, alignment: alignment)
    }
}

public struct PreferredColorSchemeKey: PreferenceKey {
    public typealias Value = ColorScheme?
    public static var defaultValue: ColorScheme? { nil }

    public static func reduce(value: inout ColorScheme?, nextValue: () -> ColorScheme?) {
        if value == nil { value = nextValue() }
    }
}

public extension View {
    func anchorPreference<A, K: PreferenceKey>(key _: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View {
        modifier(_AnchorWritingModifier<A, K>(anchor: value, transform: transform))
    }

    @inlinable func preferredColorScheme(_ colorScheme: ColorScheme?) -> some View {
        preference(key: PreferredColorSchemeKey.self, value: colorScheme)
    }

    func overlayPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center, _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(_OverlayPreferenceModifier<K, V>(alignment: alignment, transform: transform))
    }
}
