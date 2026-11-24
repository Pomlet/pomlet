@usableFromInline
@_fixed_layout internal class AnySubscriberBase<Input, Failure: Error>: Subscriber {
    @inlinable internal init() {}
    @usableFromInline internal func receive(subscription: any Subscription) { fatalError("Abstract subscriber") }
    @usableFromInline internal func receive(_ input: Input) -> Subscribers.Demand { fatalError("Abstract subscriber") }
    @usableFromInline internal func receive(completion: Subscribers.Completion<Failure>) { fatalError("Abstract subscriber") }
}

@usableFromInline
@_fixed_layout internal final class AnySubscriberBox<Base: Subscriber>: AnySubscriberBase<Base.Input, Base.Failure> {
    @usableFromInline internal let base: Base

    @inlinable internal init(_ base: Base) { self.base = base }
    @inlinable internal override func receive(subscription: any Subscription) { base.receive(subscription: subscription) }
    @inlinable internal override func receive(_ input: Base.Input) -> Subscribers.Demand { base.receive(input) }
    @inlinable internal override func receive(completion: Subscribers.Completion<Base.Failure>) { base.receive(completion: completion) }
}

@usableFromInline
@_fixed_layout internal final class ClosureBasedAnySubscriber<Input, Failure: Error>: AnySubscriberBase<Input, Failure> {
    @usableFromInline internal let receiveSubscriptionThunk: (any Subscription) -> Void
    @usableFromInline internal let receiveValueThunk: (Input) -> Subscribers.Demand
    @usableFromInline internal let receiveCompletionThunk: (Subscribers.Completion<Failure>) -> Void

    @inlinable internal init(_ subscription: @escaping (any Subscription) -> Void, _ value: @escaping (Input) -> Subscribers.Demand, _ completion: @escaping (Subscribers.Completion<Failure>) -> Void) {
        receiveSubscriptionThunk = subscription
        receiveValueThunk = value
        receiveCompletionThunk = completion
    }
    @inlinable internal override func receive(subscription: any Subscription) { receiveSubscriptionThunk(subscription) }
    @inlinable internal override func receive(_ input: Input) -> Subscribers.Demand { receiveValueThunk(input) }
    @inlinable internal override func receive(completion: Subscribers.Completion<Failure>) { receiveCompletionThunk(completion) }
}

@frozen public struct AnySubscriber<Input, Failure: Error>: Subscriber, CustomStringConvertible, CustomReflectable, CustomPlaygroundDisplayConvertible {
    @usableFromInline internal let box: AnySubscriberBase<Input, Failure>
    @usableFromInline internal let descriptionThunk: () -> String
    @usableFromInline internal let customMirrorThunk: () -> Mirror
    @usableFromInline internal let playgroundDescriptionThunk: () -> Any
    public let combineIdentifier: CombineIdentifier

    public var description: String { descriptionThunk() }
    public var customMirror: Mirror { customMirrorThunk() }
    public var playgroundDescription: Any { playgroundDescriptionThunk() }

    @inlinable public init<S: Subscriber>(_ subscriber: S) where S.Input == Input, S.Failure == Failure {
        if let erased = subscriber as? Self {
            self = erased
            return
        }

        box = AnySubscriberBox(subscriber)
        combineIdentifier = subscriber.combineIdentifier
        let fixedDescription = String(describing: Swift.type(of: subscriber))
        if let described = subscriber as? any CustomStringConvertible {
            descriptionThunk = { described.description }
        } else {
            descriptionThunk = { fixedDescription }
        }
        customMirrorThunk = {
            if let reflected = subscriber as? any CustomReflectable { return reflected.customMirror }
            return Mirror(subscriber, children: [:])
        }
        if let displayed = subscriber as? any CustomPlaygroundDisplayConvertible {
            playgroundDescriptionThunk = { displayed.playgroundDescription }
        } else if let described = subscriber as? any CustomStringConvertible {
            playgroundDescriptionThunk = { described.description }
        } else {
            playgroundDescriptionThunk = { fixedDescription }
        }
    }

    @inlinable public init(receiveSubscription: ((any Subscription) -> Void)? = nil, receiveValue: ((Input) -> Subscribers.Demand)? = nil, receiveCompletion: ((Subscribers.Completion<Failure>) -> Void)? = nil) {
        box = ClosureBasedAnySubscriber(receiveSubscription ?? { _ in }, receiveValue ?? { _ in .none }, receiveCompletion ?? { _ in })
        combineIdentifier = CombineIdentifier()
        descriptionThunk = { "Anonymous AnySubscriber" }
        customMirrorThunk = { Mirror(reflecting: "Anonymous AnySubscriber") }
        playgroundDescriptionThunk = { "Anonymous AnySubscriber" }
    }

    @inlinable public func receive(subscription: any Subscription) { box.receive(subscription: subscription) }
    @inlinable public func receive(_ input: Input) -> Subscribers.Demand { box.receive(input) }
    @inlinable public func receive(completion: Subscribers.Completion<Failure>) { box.receive(completion: completion) }
}
