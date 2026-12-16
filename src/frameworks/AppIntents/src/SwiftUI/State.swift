// SwiftUI compatibility runtime: State.
import AppKit
import Combine
import Observation
@_spi(Reflection) import Swift

@MainActor @frozen @propertyWrapper public struct ObservedObject<ObjectType: ObservableObject> {
    @MainActor @frozen @dynamicMemberLookup public struct Wrapper {
        public let root: ObjectType
        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            Binding(get: { root[keyPath: keyPath] }, set: { root[keyPath: keyPath] = $0 })
        }
    }
    public var _seed: Int = 0
    public var wrappedValue: ObjectType
    public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }
    public var projectedValue: Wrapper { Wrapper(root: wrappedValue) }
}

public class AnyLocation<Value> {
    private let getValue: () -> Value
    private let setValue: (Value) -> Void
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        getValue = get
        setValue = set
    }
    public var value: Value {
        get { getValue() }
        set { setValue(newValue) }
    }
}

@frozen @propertyWrapper @dynamicMemberLookup public struct Binding<Value> {
    public var transaction: Transaction
    public var location: AnyLocation<Value>
    public var _value: Value
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        transaction = Transaction()
        location = AnyLocation(get: get, set: set)
        _value = get()
    }
    public init(wrappedValue: Value) {
        self = .constant(wrappedValue)
    }
    public static func constant(_ value: Value) -> Self {
        Self(get: { value }, set: { _ in })
    }
    public var wrappedValue: Value {
        get { location.value }
        nonmutating set { location.value = newValue }
    }
    public var projectedValue: Self { self }
    public subscript<Subject>(dynamicMember keyPath: WritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding<Subject>(get: { wrappedValue[keyPath: keyPath] }, set: { subject in
            var value = wrappedValue
            value[keyPath: keyPath] = subject
            wrappedValue = value
        })
    }
}

@dynamicMemberLookup public struct Bindable<Value> {
    public var wrappedValue: Value
    public var projectedValue: Self { self }
}

public extension Bindable where Value: AnyObject & Observation.Observable {
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    init(_ wrappedValue: Value) { self.wrappedValue = wrappedValue }
}

public extension Bindable where Value: AnyObject {
    subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding(get: { wrappedValue[keyPath: keyPath] }, set: { wrappedValue[keyPath: keyPath] = $0 })
    }
}

@frozen @propertyWrapper public struct State<Value> {
    public var value: Value
    public var location: AnyLocation<Value>? = nil
    public init(wrappedValue: Value) { self.value = wrappedValue }
    public var wrappedValue: Value {
        get { location?.value ?? value }
        nonmutating set { location?.value = newValue }
    }
    public var projectedValue: Binding<Value> {
        if let location {
            return Binding(get: { location.value }, set: { location.value = $0 })
        }
        return .constant(value)
    }
}

// The storage Xcode 27's `@State` macro generates (`__name: LazyState<Value>`): the initial value is
// evaluated once, when first needed. Apple publishes no declaration. Apps inline it as a frozen struct that starts
// with a `Storage`, write `.value` themselves, and check at runtime that `LazyState<Int>` is 24 bytes, so a
// pointer-sized field follows. Its role in Apple's type is unknown; here it stays nil. The `.location` case is this
// runtime's. Like State here it has no graph storage. See docs/swiftui-lazy-state.md.
@frozen public struct LazyState<Value> {
    public enum Storage {
        case value(Value)
        case location(AnyLocation<Value>)
    }

    @usableFromInline internal var storage: Storage
    @usableFromInline internal var reserved: AnyObject? = nil

    public init(wrappedValue: @autoclosure @escaping () -> Value) {
        var cached: Value?
        storage = .location(AnyLocation(get: {
            if let cached { return cached }
            let value = wrappedValue()
            cached = value
            return value
        }, set: { cached = $0 }))
    }

    public var wrappedValue: Value {
        get {
            switch storage {
            case .value(let value): return value
            case .location(let location): return location.value
            }
        }
        // A stored value has no location to write to, as with an uninstalled State.
        nonmutating set {
            if case .location(let location) = storage { location.value = newValue }
        }
    }

    public var projectedValue: Binding<Value> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

@frozen public struct IDView<Content: View, ID: Hashable>: View {
    public var content: Content
    public var id: ID
    public init(_ content: Content, id: ID) { self.content = content; self.id = id }
    public var body: Never { fatalError() }
}

public extension View {
    func id<ID: Hashable>(_ id: ID) -> some View { IDView(self, id: id) }
}

@MainActor internal final class NativeViewIdentity {
    let value: AnyHashable
    weak var logicalParent: NSView?
    var logicalFrame: CGRect?
    init(_ value: AnyHashable) { self.value = value }
}

internal var nativeViewIdentityKey: UInt8 = 0

@MainActor internal func viewIdentity(_ view: NSView) -> AnyHashable? {
    (objc_getAssociatedObject(view, &nativeViewIdentityKey) as? NativeViewIdentity)?.value
}

@MainActor internal func setViewIdentity(_ view: NSView, _ id: AnyHashable) {
    objc_setAssociatedObject(view, &nativeViewIdentityKey, NativeViewIdentity(id), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
}

private struct NativeIdentifiedContent<Content: View, ID: Hashable>: NativeTransparentContent {
    let content: Content
    let id: ID
    func makeNSViewController(context: Context) -> NativeSingleContentController { NativeSingleContentController() }
    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        controller.update(content)
        setViewIdentity(controller.view, AnyHashable(id))
    }
    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) { controller.dismantle() }
}

extension IDView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeIdentifiedContent(content: content, id: id)] }
}

public struct _DynamicPropertyBuffer {}

public protocol DynamicProperty {
    static func _makeProperty<V>(in buffer: inout _DynamicPropertyBuffer, container: _GraphValue<V>, fieldOffset: Int, inputs: inout _GraphInputs)
    static var _propertyBehaviors: UInt32 { get }
    // A macOS 26 requirement with no published contract; nil leaves the storage size to the runtime, which
    // this one does not track.
    static var _propertyStorageSize: Int? { get }
    mutating func update()
}

public extension DynamicProperty {
    static func _makeProperty<V>(in buffer: inout _DynamicPropertyBuffer, container: _GraphValue<V>, fieldOffset: Int, inputs: inout _GraphInputs) {}
    static var _propertyBehaviors: UInt32 { 0 }
    static var _propertyStorageSize: Int? { nil }
    mutating func update() {}
}

private enum PomletNamespaceIdentity {
    static let lock = NSLock()
    static var next = 1
    static func allocate() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let value = next
        next += 1
        return value
    }
}

@frozen @propertyWrapper public struct Namespace: DynamicProperty, Sendable {
    @usableFromInline internal var id: Int
    public init() { id = 0 }
    public var wrappedValue: ID { ID(id: id == 0 ? PomletNamespaceIdentity.allocate() : id) }
    @frozen public struct ID: Hashable {
        @usableFromInline internal let id: Int
    }
}

@frozen @propertyWrapper @preconcurrency @MainActor public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {
    @usableFromInline @frozen @preconcurrency @MainActor internal enum Storage {
        case initially(() -> ObjectType)
        case object(ObservedObject<ObjectType>)
    }

    @usableFromInline internal var storage: Storage

    nonisolated public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) {
        storage = .initially(thunk)
    }

    // An unregistered property evaluates its thunk on access, matching SwiftUI.
    // Graph registration must replace this storage with the owned object case.
    public var wrappedValue: ObjectType {
        switch storage {
        case .initially(let thunk): return thunk()
        case .object(let object): return object.wrappedValue
        }
    }

    public var projectedValue: ObservedObject<ObjectType>.Wrapper {
        switch storage {
        case .initially(let thunk): return ObservedObject(wrappedValue: thunk()).projectedValue
        case .object(let object): return object.projectedValue
        }
    }

    nonisolated public static var _propertyBehaviors: UInt32 { 2 }
}

// Fields the runtime fills before a view's body runs: namespaces get an identity, environment objects
// their object from the enclosing environment.
internal struct NativeBoundFields {
    var namespaces: [Int] = []
    var environmentObjects: [(offset: Int, type: any NativeEnvironmentObjectField.Type)] = []
    var isEmpty: Bool { namespaces.isEmpty && environmentObjects.isEmpty }
}

@MainActor internal func nativeBoundFields<Value>(_ type: Value.Type) -> NativeBoundFields {
    var fields = NativeBoundFields()
    let valid = _forEachField(of: type) { _, offset, fieldType, _ in
        guard offset >= 0 else { return true }
        if fieldType == Namespace.self,
           offset % MemoryLayout<Namespace>.alignment == 0,
           offset <= MemoryLayout<Value>.size - MemoryLayout<Namespace>.size {
            fields.namespaces.append(offset)
        } else if let object = fieldType as? any NativeEnvironmentObjectField.Type {
            fields.environmentObjects.append((offset, object))
        }
        return true
    }
    return valid ? fields : NativeBoundFields()
}

internal struct NativeBoundFieldsContent<Value: View>: NativeTransparentContent {
    let value: Value
    let fields: NativeBoundFields

    func makeNSViewController(context: Context) -> NativeBoundFieldsController<Value> { NativeBoundFieldsController() }
    func updateNSViewController(_ controller: NativeBoundFieldsController<Value>, context: Context) {
        controller.updateBoundView(value, fields: fields)
    }
    static func dismantleNSViewController(_ controller: NativeBoundFieldsController<Value>, coordinator: Void) {
        controller.stopBoundView()
    }
}

@MainActor internal final class NativeBoundFieldsController<Value: View>: NativeSingleContentController {
    private var identifiers: [Int: Int] = [:]

    func updateBoundView(_ value: Value, fields: NativeBoundFields) {
        var bound = value
        let environment = NativeEnvironmentScope.current
        withUnsafeMutableBytes(of: &bound) { bytes in
            for offset in fields.namespaces {
                let namespace = bytes.baseAddress!.advanced(by: offset).assumingMemoryBound(to: Namespace.self)
                guard namespace.pointee.id == 0 else { continue }
                let identifier = identifiers[offset] ?? PomletNamespaceIdentity.allocate()
                identifiers[offset] = identifier
                namespace.pointee.id = identifier
            }

            for field in fields.environmentObjects {
                field.type.bind(bytes.baseAddress!.advanced(by: field.offset), from: environment)
            }
        }
        NativeEnvironmentScope.withController(self) { update(bound.body) }
    }
    func stopBoundView() {
        identifiers.removeAll()
        dismantle()
    }
}
