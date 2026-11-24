import Foundation
import Darwin
import Combine

@_silgen_name("oriel_notification_pending_deliveries")
func pendingDeliveries(_ subscription: any Subscription) -> Int

#if ORIEL_NOTIFY_SDK
@_silgen_name("oriel_notification_publisher_for_sdk")
func makePublisher(center: NotificationCenter, name: Notification.Name, object: AnyObject?) -> any Publisher<Notification, Never>
#else
func makePublisher(center: NotificationCenter, name: Notification.Name, object: AnyObject?) -> NotificationCenter.Publisher {
    let direct = NotificationCenter.Publisher(center: center, name: name, object: object)
    precondition(direct == center.publisher(for: name, object: object))
    precondition(direct != NotificationCenter.Publisher(center: NotificationCenter(), name: name, object: object))
    return direct
}
#endif

final class Receiver: Subscriber {
    typealias Input = Notification
    typealias Failure = Never
    var subscription: (any Subscription)?
    var values: [String] = []
    var action: ((Notification) -> Subscribers.Demand)?
    var cleanup: (() -> Void)?

    func receive(subscription: any Subscription) { self.subscription = subscription }
    func receive(_ input: Notification) -> Subscribers.Demand {
        values.append(input.name.rawValue)
        return action?(input) ?? .none
    }
    func receive(completion: Subscribers.Completion<Never>) { preconditionFailure("Notification publisher never completes") }
    deinit { cleanup?() }
}

final class Token: NSObject {
    var cleanup: (() -> Void)?
    deinit { cleanup?() }
}

final class ThreadTask {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    static func start(_ action: @escaping () -> Void) -> pthread_t {
        let task = ThreadTask(action)
        var thread: pthread_t?
        let opaque = Unmanaged.passRetained(task).toOpaque()
        precondition(pthread_create(&thread, nil, { pointer in
            Unmanaged<ThreadTask>.fromOpaque(pointer).takeRetainedValue().action()
            return nil
        }, opaque) == 0)
        return thread!
    }
}

final class DeliveryState {
    let condition = NSCondition()
    var active = 0
    var maximum = 0
    var entered = false
    var finish = false
    var cancelled = false
}

func cancellation(_ center: NotificationCenter, _ name: Notification.Name) {
    let receiver = Receiver()
    let state = DeliveryState()
    makePublisher(center: center, name: name, object: nil).receive(subscriber: receiver)
    receiver.subscription!.request(.unlimited)
    receiver.action = { _ in
        state.condition.lock()
        state.entered = true
        state.condition.broadcast()
        while !state.finish { state.condition.wait() }
        state.condition.unlock()
        return .max(1)
    }
    let posting = ThreadTask.start { center.post(name: name, object: nil) }
    state.condition.lock()
    while !state.entered { state.condition.wait() }
    state.condition.unlock()
    let waiting = ThreadTask.start { center.post(name: name, object: nil) }
    let subscription = receiver.subscription!
    let deadline = time(nil) + 5
    while pendingDeliveries(subscription) == 0 {
        precondition(time(nil) < deadline, "waiting delivery did not arrive")
        usleep(1000)
    }
    let cancelling = ThreadTask.start {
        subscription.cancel()
        state.condition.lock()
        state.cancelled = true
        state.condition.broadcast()
        state.condition.unlock()
    }
    usleep(100000)
    state.condition.lock()
    fputs("CANCEL RETURNED DURING CALLBACK \(state.cancelled)\n",stderr)
    state.finish = true
    state.condition.broadcast()
    state.condition.unlock()
    pthread_join(posting,nil)
    pthread_join(waiting,nil)
    pthread_join(cancelling,nil)
    precondition(receiver.values.count == 2, "accepted delivery survives cancellation")
    center.post(name: name, object: nil)
    precondition(receiver.values.count == 2, "future delivery cancelled")
}

func concurrency(_ center: NotificationCenter, _ name: Notification.Name, _ demand: Subscribers.Demand, expected: Int) {
    let receiver = Receiver(), state = DeliveryState()
    makePublisher(center:center,name:name,object:nil).receive(subscriber:receiver)
    receiver.subscription!.request(demand)
    receiver.action = { _ in
        state.condition.lock()
        state.active += 1
        state.maximum = max(state.maximum,state.active)
        state.condition.unlock()
        usleep(100000)
        state.condition.lock()
        state.active -= 1
        state.condition.unlock()
        return .max(1)
    }
    let threads = (0..<4).map { _ in ThreadTask.start { center.post(name:name,object:nil) } }
    for thread in threads { pthread_join(thread,nil) }
    precondition(state.maximum == 1 && receiver.values.count == expected, "serialized callback/demand reservation")
    receiver.subscription!.cancel()
}

func lifetime(_ center:NotificationCenter,_ name:Notification.Name) {
    weak var releasedReceiver: Receiver?
    weak var releasedObject: Token?
    var subscription:(any Subscription)?
    var cleanupCount = 0
    autoreleasepool {
        let receiver = Receiver(), object = Token()
        releasedReceiver = receiver
        releasedObject = object
        makePublisher(center:center,name:name,object:object).receive(subscriber:receiver)
        subscription = receiver.subscription
    }
    precondition(releasedReceiver != nil && releasedObject != nil)
    weak let weakSubscription = subscription as AnyObject?
    releasedReceiver!.cleanup = {
        cleanupCount += 1
        (weakSubscription as? any Subscription)?.request(.max(1))
        (weakSubscription as? any Subscription)?.cancel()
    }
    releasedObject!.cleanup = {
        cleanupCount += 1
        (weakSubscription as? any Subscription)?.cancel()
    }
    autoreleasepool { subscription!.cancel() }
    precondition(releasedReceiver == nil && releasedObject == nil && cleanupCount == 2, "cancel release and deinit reentrancy")
    subscription = nil
}

@main struct Main {
    static func main() {
        fputs("NOTIFICATION PUBLISHER ENTER\n",stderr)
        let center = NotificationCenter(), name = Notification.Name("oriel-notify")
        let object = Token(), other = Token(), receiver = Receiver()
        makePublisher(center:center,name:name,object:object).receive(subscriber:receiver)
        center.post(name:name,object:object)
        precondition(receiver.values.isEmpty)
        receiver.subscription!.request(.none)
        receiver.subscription!.request(.max(1))
        center.post(name:name,object:other)
        center.post(name:Notification.Name("other"),object:object)
        NotificationCenter().post(name:name,object:object)
        precondition(receiver.values.isEmpty)
        receiver.action = { _ in
            center.post(name:name,object:object)
            return .max(1)
        }
        center.post(name:name,object:object)
        precondition(receiver.values.count == 1, "finite reentrant drop")
        receiver.action = nil
        center.post(name:name,object:object)
        precondition(receiver.values.count == 2, "returned demand")
        receiver.subscription!.request(.unlimited)
        var nesting = false
        var events:[String] = []
        receiver.action = { _ in
            if !nesting {
                nesting = true
                events.append("outer-before")
                center.post(name:name,object:object)
                events.append("outer-after")
            } else { events.append("nested") }
            return .none
        }
        center.post(name:name,object:object)
        precondition(events == ["outer-before","nested","outer-after"], "synchronous recursion")
        receiver.action = { _ in
            receiver.subscription!.request(.max(1))
            receiver.subscription!.cancel()
            center.post(name:name,object:object)
            return .max(1)
        }
        center.post(name:name,object:object)
        let count = receiver.values.count
        center.post(name:name,object:object)
        precondition(receiver.values.count == count, "reentrant cancellation")
        receiver.action = nil
        fputs("NOTIFICATION FILTER DEMAND REENTRANCY PASS\n",stderr)
        lifetime(center,name)
        fputs("NOTIFICATION LIFETIME PASS\n",stderr)
        concurrency(center,name,.unlimited,expected:4)
        concurrency(center,name,.max(1),expected:1)
        fputs("NOTIFICATION CONCURRENCY PASS\n",stderr)
        cancellation(center,name)
        fputs("NOTIFICATION PUBLISHER PASS\n",stderr)
        fflush(stderr)
    }
}
