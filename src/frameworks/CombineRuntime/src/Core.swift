import Darwin

/// The mutex stays at one address throughout its initialized lifetime.
private final class OrielIdentifierSequence: @unchecked Sendable {
    private var mutex = pthread_mutex_t()
    private var nextValue: UInt = 0

    init() {
        precondition(pthread_mutex_init(&mutex, nil) == 0)
    }

    deinit {
        pthread_mutex_destroy(&mutex)
    }

    func next() -> UInt {
        pthread_mutex_lock(&mutex)
        defer { pthread_mutex_unlock(&mutex) }

        let value = nextValue
        nextValue += 1
        return value
    }
}

/// Stable identity for subscriptions and subscribers. Object identities do not retain the object.
public struct CombineIdentifier: Hashable, CustomStringConvertible {
    private let rawValue: UInt
    private static let sequence = OrielIdentifierSequence()

    public init() {
        rawValue = Self.sequence.next()
    }

    public init(_ object: AnyObject) {
        rawValue = UInt(bitPattern: Unmanaged.passUnretained(object).toOpaque())
    }

    public var description: String { "0x" + String(rawValue, radix: 16) }
    public static func == (a: Self, b: Self) -> Bool { a.rawValue == b.rawValue }
    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }
}

public protocol CustomCombineIdentifierConvertible {
    var combineIdentifier: CombineIdentifier { get }
}

extension CustomCombineIdentifierConvertible where Self: AnyObject {
    public var combineIdentifier: CombineIdentifier { CombineIdentifier(self) }
}

public protocol Cancellable {
    func cancel()
}

public protocol Subscription: Cancellable, CustomCombineIdentifierConvertible {
    func request(_ demand: Subscribers.Demand)
}

public protocol Subscriber<Input, Failure>: CustomCombineIdentifierConvertible {
    associatedtype Input
    associatedtype Failure: Error

    func receive(subscription: any Subscription)
    func receive(_ input: Input) -> Subscribers.Demand
    func receive(completion: Subscribers.Completion<Failure>)
}

public protocol Publisher<Output, Failure> {
    associatedtype Output
    associatedtype Failure: Error

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure
}

public enum Subscribers {
    @frozen public enum Completion<Failure: Error> {
        case finished
        case failure(Failure)
    }

    /// The SDK reserves Int.max + 1 for unlimited demand; higher raw values clamp to it.
    @frozen public struct Demand: Equatable, Comparable, Hashable, Codable, CustomStringConvertible {
        @usableFromInline internal let rawValue: UInt

        @usableFromInline internal init(rawValue: UInt) {
            self.rawValue = Swift.min(UInt(Int.max) + 1, rawValue)
        }

        public static let unlimited = Self(rawValue: UInt(Int.max) + 1)
        public static let none = Self(rawValue: 0)

        public static func max(_ value: Int) -> Self {
            precondition(value >= 0)
            return Self(rawValue: UInt(value))
        }

        public var max: Int? { self == .unlimited ? nil : Int(rawValue) }
        public var description: String { self == .unlimited ? "unlimited" : "max(\(rawValue))" }

        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue == rhs.rawValue }
        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
        public static func <= (lhs: Self, rhs: Self) -> Bool { lhs.rawValue <= rhs.rawValue }
        public static func > (lhs: Self, rhs: Self) -> Bool { lhs.rawValue > rhs.rawValue }
        public static func >= (lhs: Self, rhs: Self) -> Bool { lhs.rawValue >= rhs.rawValue }

        public static func + (lhs: Self, rhs: Self) -> Self {
            if lhs == .unlimited || rhs == .unlimited { return .unlimited }
            let sum = lhs.rawValue.addingReportingOverflow(rhs.rawValue)
            return sum.overflow ? .unlimited : Self(rawValue: sum.partialValue)
        }

        public static func + (lhs: Self, rhs: Int) -> Self {
            if lhs == .unlimited { return .unlimited }
            let sum = Int(lhs.rawValue).addingReportingOverflow(rhs)
            return sum.overflow ? .unlimited : .max(sum.partialValue)
        }

        public static func - (lhs: Self, rhs: Self) -> Self {
            if lhs == .unlimited { return .unlimited }
            if rhs == .unlimited { return .none }
            return .max(Int(lhs.rawValue) - Int(rhs.rawValue))
        }

        public static func - (lhs: Self, rhs: Int) -> Self {
            if lhs == .unlimited { return .unlimited }
            let difference = Int(lhs.rawValue).subtractingReportingOverflow(rhs)
            return difference.overflow ? .none : .max(difference.partialValue)
        }

        public static func * (lhs: Self, rhs: Int) -> Self {
            if lhs == .unlimited { return .unlimited }
            let product = Int(lhs.rawValue).multipliedReportingOverflow(by: rhs)
            return product.overflow ? .unlimited : .max(product.partialValue)
        }

        public static func += (lhs: inout Self, rhs: Self) { lhs = lhs + rhs }
        public static func += (lhs: inout Self, rhs: Int) { lhs = lhs + rhs }
        public static func -= (lhs: inout Self, rhs: Self) { lhs = lhs - rhs }
        public static func -= (lhs: inout Self, rhs: Int) { lhs = lhs - rhs }
        public static func *= (lhs: inout Self, rhs: Int) { lhs = lhs * rhs }

        public static func == (lhs: Self, rhs: Int) -> Bool { lhs.max == rhs }
        public static func != (lhs: Self, rhs: Int) -> Bool { !(lhs == rhs) }
        public static func < (lhs: Self, rhs: Int) -> Bool { lhs.max.map { $0 < rhs } ?? false }
        public static func <= (lhs: Self, rhs: Int) -> Bool { lhs.max.map { $0 <= rhs } ?? false }
        public static func > (lhs: Self, rhs: Int) -> Bool { lhs.max.map { $0 > rhs } ?? true }
        public static func >= (lhs: Self, rhs: Int) -> Bool { lhs.max.map { $0 >= rhs } ?? true }
        public static func == (lhs: Int, rhs: Self) -> Bool { rhs == lhs }
        public static func != (lhs: Int, rhs: Self) -> Bool { rhs != lhs }
        public static func < (lhs: Int, rhs: Self) -> Bool { rhs > lhs }
        public static func <= (lhs: Int, rhs: Self) -> Bool { rhs >= lhs }
        public static func > (lhs: Int, rhs: Self) -> Bool { rhs < lhs }
        public static func >= (lhs: Int, rhs: Self) -> Bool { rhs <= lhs }

        public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }
        public init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(UInt.self))
        }
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }
}

extension Subscribers.Completion: Equatable where Failure: Equatable {}
extension Subscribers.Completion: Hashable where Failure: Hashable {}
private enum CompletionCodingKeys: String, CodingKey { case success, error }

extension Subscribers.Completion: Encodable where Failure: Encodable {

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CompletionCodingKeys.self)
        switch self {
        case .finished:
            try container.encode(true, forKey: .success)
        case .failure(let failure):
            try container.encode(false, forKey: .success)
            try container.encode(failure, forKey: .error)
        }
    }
}

extension Subscribers.Completion: Decodable where Failure: Decodable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CompletionCodingKeys.self)
        if try container.decode(Bool.self, forKey: .success) {
            self = .finished
        } else {
            self = .failure(try container.decode(Failure.self, forKey: .error))
        }
    }
}

extension Subscriber where Input == () {
    public func receive() -> Subscribers.Demand { receive(()) }
}

public protocol ConnectablePublisher<Output, Failure>: Publisher {
    func connect() -> any Cancellable
}

public enum Publishers {}

public extension ConnectablePublisher {
    func autoconnect() -> Publishers.Autoconnect<Self> { Publishers.Autoconnect(upstream: self) }
}

extension Publishers {
    public class Autoconnect<Upstream: ConnectablePublisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public final let upstream: Upstream

        private enum State {
            case disconnected
            case connecting(Int)
            case connected(Int, any Cancellable)
        }
        private var mutex = pthread_mutex_t()
        private var state = State.disconnected

        public init(upstream: Upstream) {
            self.upstream = upstream
            precondition(pthread_mutex_init(&mutex, nil) == 0)
        }
        deinit { pthread_mutex_destroy(&mutex) }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            pthread_mutex_lock(&mutex)
            switch state {
            case .connected(let count, let connection):
                state = .connected(count + 1, connection)
                pthread_mutex_unlock(&mutex)
                upstream.receive(subscriber: Inner(downstream: subscriber, parent: self))
            case .connecting(let count):
                state = .connecting(count + 1)
                pthread_mutex_unlock(&mutex)
                upstream.receive(subscriber: Inner(downstream: subscriber, parent: self))
            case .disconnected:
                state = .connecting(1)
                pthread_mutex_unlock(&mutex)
                upstream.receive(subscriber: Inner(downstream: subscriber, parent: self))
                let connection = upstream.connect()
                pthread_mutex_lock(&mutex)
                if case .connecting(let count) = state { state = .connected(count, connection) }
                pthread_mutex_unlock(&mutex)
            }
        }

        private func willCancel() {
            var cancelled: (any Cancellable)?
            pthread_mutex_lock(&mutex)
            if case .connected(let count, let connection) = state {
                if count == 1 {
                    cancelled = connection
                    state = .disconnected
                } else {
                    state = .connected(count - 1, connection)
                }
            }
            pthread_mutex_unlock(&mutex)
            cancelled?.cancel()
        }

        private struct Inner<Downstream: Subscriber>: Subscriber where Downstream.Input == Output, Downstream.Failure == Failure {
            let downstream: Downstream
            let parent: Autoconnect
            var combineIdentifier: CombineIdentifier { downstream.combineIdentifier }

            func receive(subscription: any Subscription) {
                downstream.receive(subscription: SideEffectSubscription(parent: parent, upstream: subscription))
            }
            func receive(_ input: Output) -> Subscribers.Demand { downstream.receive(input) }
            func receive(completion: Subscribers.Completion<Failure>) { downstream.receive(completion: completion) }
        }

        private struct SideEffectSubscription: Subscription {
            let parent: Autoconnect
            let upstream: any Subscription
            var combineIdentifier: CombineIdentifier { upstream.combineIdentifier }

            func request(_ demand: Subscribers.Demand) { upstream.request(demand) }
            func cancel() {
                parent.willCancel()
                upstream.cancel()
            }
        }
    }
}
