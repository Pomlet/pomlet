// SwiftUI compatibility runtime: EnvironmentObject.
import Combine
import Observation

// The hosting runtime fills _store from the enclosing environment before the owning view's body runs;
// applications read _store directly through the inlinable wrappedValue.
@frozen @propertyWrapper public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {
    @dynamicMemberLookup @frozen public struct Wrapper {
        internal let root: ObjectType

        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            Binding(get: { root[keyPath: keyPath] }, set: { root[keyPath: keyPath] = $0 })
        }
    }

    @usableFromInline internal var _store: ObjectType?
    @usableFromInline internal var _seed: Int = 0

    public init() {}

    @inlinable public var wrappedValue: ObjectType {
        guard let store = _store else { error() }
        return store
    }

    public var projectedValue: Wrapper { Wrapper(root: wrappedValue) }

    @usableFromInline internal func error() -> Never {
        fatalError("No ObservableObject of type \(ObjectType.self) is in the environment; add View.environmentObject(_:) for it to an ancestor of this view.")
    }
}

internal protocol NativeEnvironmentObjectField {
    static func bind(_ field: UnsafeMutableRawPointer, from environment: EnvironmentValues)
}

extension EnvironmentObject: NativeEnvironmentObjectField {
    static func bind(_ field: UnsafeMutableRawPointer, from environment: EnvironmentValues) {
        field.assumingMemoryBound(to: Self.self).pointee._store = environment[keyPath: ObjectType.environmentStore]
    }
}

// Environment objects are keyed by their type.
internal struct NativeEnvironmentObjectIndex<Object: ObservableObject>: Hashable {}

extension EnvironmentValues {
    internal subscript<Object: ObservableObject>(object index: NativeEnvironmentObjectIndex<Object>) -> Object? {
        get { self[NativeEnvironmentObjectKey<Object>.self] }
        set { self[NativeEnvironmentObjectKey<Object>.self] = newValue }
    }
}

private struct NativeEnvironmentObjectKey<Object: ObservableObject>: EnvironmentKey {
    static var defaultValue: Object? { nil }
}

extension ObservableObject {
    @usableFromInline internal static var environmentStore: WritableKeyPath<EnvironmentValues, Self?> {
        \EnvironmentValues[object: NativeEnvironmentObjectIndex<Self>()]
    }
}

public extension View {
    nonisolated func environmentObject<T: ObservableObject>(_ object: T) -> some View {
        environment(T.environmentStore, object)
    }
}

// Observable objects in the environment are keyed by their type too; reading one that no ancestor supplied
// through the non-optional form is a programming error.
internal struct NativeObservableIndex<Object: AnyObject & Observation.Observable>: Hashable {}

private struct NativeObservableKey<Object: AnyObject & Observation.Observable>: EnvironmentKey {
    static var defaultValue: Object? { nil }
}

extension EnvironmentValues {
    internal subscript<Object>(observable index: NativeObservableIndex<Object>) -> Object? {
        get { self[NativeObservableKey<Object>.self] }
        set { self[NativeObservableKey<Object>.self] = newValue }
    }

    internal subscript<Object>(requiredObservable index: NativeObservableIndex<Object>) -> Object {
        guard let object = self[observable: index] else {
            fatalError("No Observable object of type \(Object.self) is in the environment; add View.environment(_:) for it to an ancestor of this view.")
        }
        return object
    }
}

public extension View {
    nonisolated func environment<T: AnyObject & Observation.Observable>(_ object: T?) -> some View {
        environment(\EnvironmentValues[observable: NativeObservableIndex<T>()], object)
    }
}

public extension Environment {
    init(_ objectType: Value.Type) where Value: AnyObject & Observation.Observable {
        self.init(\EnvironmentValues[requiredObservable: NativeObservableIndex<Value>()])
    }

    init<T: AnyObject & Observation.Observable>(_ objectType: T.Type) where Value == T? {
        self.init(\EnvironmentValues[observable: NativeObservableIndex<T>()])
    }
}
