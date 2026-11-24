import Combine
import Darwin

enum ProbeFailure: Error { case rejected }
final class SubscriptionProbe: Subscription {
    var requests: [Subscribers.Demand] = []
    var cancels = 0
    func request(_ demand: Subscribers.Demand) { requests.append(demand) }
    func cancel() { cancels += 1 }
}
final class Receiver: Subscriber, CustomStringConvertible, CustomReflectable, CustomPlaygroundDisplayConvertible {
    typealias Input = Int
    typealias Failure = Main.FailureType
    var label = "receiver"
    var values: [Int] = []
    var completions = 0
    var subscription: (any Subscription)?
    var description: String { label }
    var customMirror: Mirror { Mirror(self, children: ["label": label]) }
    var playgroundDescription: Any { values.count }

    func receive(subscription: any Subscription) { self.subscription = subscription }
    func receive(_ input: Int) -> Subscribers.Demand {
        values.append(input)
        return .max(4)
    }
    func receive(completion: Subscribers.Completion<Failure>) { completions += 1 }
}
final class Owner {
    var subscriptions = 0
    var inputs: [Int] = []
    var completions = 0
}
struct PlainReceiver: Subscriber {
    let combineIdentifier = CombineIdentifier()
    typealias Input = Int
    typealias Failure = Never
    func receive(subscription: any Subscription) {}
    func receive(_ input: Int) -> Subscribers.Demand { .none }
    func receive(completion: Subscribers.Completion<Never>) {}
}
@main struct Main {
    typealias FailureType = ProbeFailure
    static func main() {
        precondition(MemoryLayout<AnySubscriber<Int, Never>>.size == 64)
        precondition(MemoryLayout<AnySubscriber<Int, Never>>.stride == 64)
        precondition(MemoryLayout<AnySubscriber<Int, Never>>.alignment == 8)
        let subscription = SubscriptionProbe()
        let empty = AnySubscriber<Int, Never>()
        empty.receive(subscription: subscription)
        precondition(subscription.requests.isEmpty && subscription.cancels == 0)
        precondition(empty.receive(17) == .none)
        empty.receive(completion: .finished)
        precondition(empty.description == "Anonymous AnySubscriber")
        precondition(empty.playgroundDescription as? String == "Anonymous AnySubscriber")
        precondition(empty.customMirror.subjectType is String.Type)
        precondition(empty.combineIdentifier != AnySubscriber<Int, Never>().combineIdentifier)

        let plain = AnySubscriber(PlainReceiver())
        precondition(plain.description == "PlainReceiver")
        precondition(plain.playgroundDescription as? String == "PlainReceiver")
        precondition(plain.customMirror.subjectType is PlainReceiver.Type)
        precondition(plain.customMirror.children.isEmpty)

        weak var released: Receiver?
        var erased: AnySubscriber<Int, ProbeFailure>?
        var copy: AnySubscriber<Int, ProbeFailure>?
        do {
            let receiver = Receiver()
            released = receiver
            erased = AnySubscriber(receiver)
            copy = AnySubscriber(erased!)
            precondition(erased!.combineIdentifier == receiver.combineIdentifier)
            precondition(copy!.combineIdentifier == erased!.combineIdentifier)
            erased!.receive(subscription: subscription)
            precondition(receiver.subscription?.combineIdentifier == subscription.combineIdentifier)
            precondition(erased!.receive(9) == .max(4))
            precondition(receiver.values == [9])
            erased!.receive(completion: .failure(.rejected))
            precondition(receiver.completions == 1)
            receiver.label = "changed"
            precondition(copy!.description == "changed")
            precondition(copy!.playgroundDescription as? Int == 1)
            precondition(copy!.customMirror.children.first?.label == "label")
            precondition(copy!.customMirror.children.first?.value as? String == "changed")
        }
        precondition(released != nil)
        erased = nil
        precondition(released != nil)
        copy = nil
        precondition(released == nil)

        weak var releasedOwner: Owner?
        var closures: AnySubscriber<Int, ProbeFailure>?
        do {
            let owner = Owner()
            releasedOwner = owner
            closures = AnySubscriber(receiveSubscription: { [owner] _ in owner.subscriptions += 1 }, receiveValue: { [owner] input in owner.inputs.append(input); return .max(3) }, receiveCompletion: { [owner] _ in owner.completions += 1 })
        }
        precondition(releasedOwner != nil)
        closures!.receive(subscription: subscription)
        precondition(closures!.receive(11) == .max(3))
        closures!.receive(completion: .finished)
        precondition(releasedOwner?.subscriptions == 1)
        precondition(releasedOwner?.inputs == [11])
        precondition(releasedOwner?.completions == 1)
        closures = nil
        precondition(releasedOwner == nil)
        print("AnySubscriber ABI forwarding identity ARC PASS")
    }
}
