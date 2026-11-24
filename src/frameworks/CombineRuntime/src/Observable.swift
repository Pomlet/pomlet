// Existing Published/ObservableObject compatibility; stream delivery is not implemented yet.
@propertyWrapper public struct Published<Value> {
    public enum Storage { case value(Value); case publisher(Publisher) }
    public struct Publisher { public var storage: AnyObject?; public init() { storage = nil } }
    public var storage: Storage
    public var wrappedValue: Value {
        get { if case .value(let value) = storage { return value }; fatalError("Publisher storage unavailable") }
        set { storage = .value(newValue) }
    }
    public var projectedValue: Publisher { get { Publisher() } set {} }
    public static subscript<EnclosingSelf: AnyObject>(
        _enclosingInstance observed: EnclosingSelf,
        wrapped wrappedKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Value>,
        storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Published<Value>>
    ) -> Value {
        get { observed[keyPath: storageKeyPath].wrappedValue }
        set { observed[keyPath: storageKeyPath].wrappedValue = newValue }
    }
    public init(wrappedValue: Value) { storage = .value(wrappedValue) }
    public init(initialValue: Value) { storage = .value(initialValue) }
}

public final class ObservableObjectPublisher: Publisher {
    public typealias Output = ()
    public typealias Failure = Never
    public init() {}
    public func receive<S: Subscriber>(subscriber: S) where S.Input == (), S.Failure == Never {}
    public func send() {}
}

public protocol ObservableObject: AnyObject {
    associatedtype ObjectWillChangePublisher: Publisher = ObservableObjectPublisher
        where ObjectWillChangePublisher.Failure == Never
    var objectWillChange: ObjectWillChangePublisher { get }
}

extension ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    public var objectWillChange: ObservableObjectPublisher { ObservableObjectPublisher() }
}
