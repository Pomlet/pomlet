import Foundation
import Combine
import Darwin

final class TimerSubscriber: Subscriber {
    typealias Input = Date
    typealias Failure = Never

    var subscription: (any Subscription)?
    var count = 0
    var lastTime = 0.0

    func receive(subscription: any Subscription) {
        precondition(self.subscription == nil)
        self.subscription = subscription
        subscription.request(.max(2))
        fputs("TIMER SUBSCRIBED\n",stderr)
    }
    func receive(_ input: Date) -> Subscribers.Demand {
        precondition(Thread.isMainThread,"timer scheduled on main run loop")
        let time = input.timeIntervalSince1970
        precondition(time > 0 && time >= lastTime)
        lastTime = time
        count += 1
        fputs("TIMER EVENT \(count)\n",stderr)
        return .none
    }
    func receive(completion: Subscribers.Completion<Never>) {
        preconditionFailure("periodic timer must not complete spontaneously")
    }
    func cancel() {
        subscription?.cancel()
        subscription = nil
    }
}

@main struct Main {
    static func main() {
        fputs("TIMER DELIVERY ENTER\n",stderr)
        fflush(stderr)
        weak var released: TimerSubscriber?
        autoreleasepool {
            let automatic = Timer.publish(every: 0.02, on: .main, in: .default).autoconnect()
            let receiver = TimerSubscriber()
            released = receiver
            automatic.receive(subscriber: receiver)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.20))
            precondition(receiver.count == 2,"finite demand must deliver exactly two real timer events")
            fputs("TIMER FINITE DEMAND PASS\n",stderr)
            receiver.subscription!.request(.max(1))
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.10))
            precondition(receiver.count == 3,"new demand resumes real timer delivery")
            receiver.cancel()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.10))
            precondition(receiver.count == 3,"cancellation stops later timer delivery")
            fputs("TIMER CANCEL PASS\n",stderr)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil,"timer cancellation releases downstream ownership")
        fputs("TIMER DELIVERY PASS\n",stderr)
        fflush(stderr)
    }
}
