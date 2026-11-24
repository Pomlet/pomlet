import Foundation
import Combine
import Darwin

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message)
}

final class Owner {}

final class TestSubscription: Subscription {
    var requested: [Subscribers.Demand] = []
    var cancelled = false
    var owner: Owner?

    init(_ owner: Owner) { self.owner = owner }
    func request(_ demand: Subscribers.Demand) { requested.append(demand) }
    func cancel() { cancelled = true; owner = nil }
}

final class TestSubscriber: Subscriber {
    typealias Input = Int
    typealias Failure = Never
    var subscription: (any Subscription)?
    var values: [Int] = []
    var finished = false

    func receive(subscription: any Subscription) {
        self.subscription = subscription
        subscription.request(.max(2))
    }
    func receive(_ input: Int) -> Subscribers.Demand {
        values.append(input)
        return .max(1)
    }
    func receive(completion: Subscribers.Completion<Never>) {
        if case .finished = completion { finished = true }
    }
}

struct TestPublisher: Publisher {
    typealias Output = Int
    typealias Failure = Never
    let subscription: TestSubscription

    func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
        subscriber.receive(subscription: subscription)
        check(subscriber.receive(17) == .max(1), "generic input witness return")
        subscriber.receive(completion: .finished)
    }
}

func subscribe<P: Publisher, S: Subscriber>(_ publisher: P, _ subscriber: S)
where P.Output == S.Input, P.Failure == S.Failure {
    publisher.receive(subscriber: subscriber)
}

func cancel<S: Subscription>(_ subscription: S) {
    subscription.request(.unlimited)
    subscription.cancel()
}

func identifier<S: CustomCombineIdentifierConvertible>(_ source: S) -> CombineIdentifier {
    source.combineIdentifier
}

func lifetime() {
    weak var weakOwner: Owner?
    var subscription: TestSubscription?
    do {
        let owner = Owner()
        weakOwner = owner
        subscription = TestSubscription(owner)
    }
    check(weakOwner != nil, "subscription retains owner")
    let subscriber = TestSubscriber()
    subscribe(TestPublisher(subscription: subscription!), subscriber)
    check(subscriber.values == [17] && subscriber.finished, "generic witnesses")
    check(subscription!.requested == [.max(2)], "subscription request witness")
    check(identifier(subscriber) == CombineIdentifier(subscriber), "default object identifier witness")
    check(identifier(subscription!) == CombineIdentifier(subscription!), "inherited identifier witness")
    cancel(subscription!)
    check(subscription!.cancelled && subscription!.requested.last == .unlimited, "inherited cancel/request witnesses")
    check(weakOwner == nil, "cancel releases owner")
    subscriber.subscription = nil
    subscription = nil
}

@main struct Main {
    static func main() throws {
        fputs("COMBINE CORE ENTER\n", stderr)
        check(MemoryLayout<Subscribers.Demand>.size == 8, "frozen demand size")
        var demand = Subscribers.Demand.unlimited
        let raw = withUnsafeBytes(of: &demand) { $0.load(as: UInt.self) }
        check(raw == UInt(Int.max) + 1, "SDK unlimited representation")
        check(Subscribers.Demand.max(Int.max) + .max(1) == .unlimited, "overflow saturation")
        check(Subscribers.Demand.unlimited * 0 == .unlimited, "unlimited multiplication")
        check(Subscribers.Demand.max(8) * 3 == .max(24), "finite multiplication")
        check(Subscribers.Demand.max(8) - .max(3) == .max(5), "finite subtraction")
        check(Subscribers.Demand.max(8) - .unlimited == .none, "unlimited subtraction")
        check(Subscribers.Demand.unlimited - .unlimited == .unlimited, "left unlimited subtraction")
        check(Subscribers.Demand.none < .max(1) && .max(1) < .unlimited, "ordering")
        check(Subscribers.Demand.unlimited > Int.max && Int.max < Subscribers.Demand.unlimited, "integer ordering")
        check(Subscribers.Demand.max(4).max == 4 && Subscribers.Demand.unlimited.max == nil, "finite max getter")
        check(Set([Subscribers.Demand.max(4),.max(4),.unlimited]).count == 2, "hashing")
        check(Subscribers.Demand.max(4).description == "max(4)", "description")
        check(CombineIdentifier() != CombineIdentifier(), "generated identifiers unique")
        let owner = Owner()
        check(CombineIdentifier(owner) == CombineIdentifier(owner), "object identifier identity")
        lifetime()
        fputs("COMBINE CORE PASS\n", stderr)
    }
}
