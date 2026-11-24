import Combine
import Darwin

final class NoopSubscription: Subscription {
    func request(_ demand: Subscribers.Demand) {}
    func cancel() {}
}
final class Receiver: Subscriber {
    typealias Input = Int
    typealias Failure = Never
    var subscription: (any Subscription)?
    func receive(subscription: any Subscription) { self.subscription = subscription }
    func receive(_ value: Int) -> Subscribers.Demand { .none }
    func receive(completion: Subscribers.Completion<Never>) {}
}
final class Source: ConnectablePublisher {
    typealias Output = Int
    typealias Failure = Never
    private var mutex = pthread_mutex_t()
    private var condition = pthread_cond_t()
    private var first = true
    private var entered = false
    private var released = false
    private var connects = 0
    private var disconnects = 0

    init() {
        precondition(pthread_mutex_init(&mutex,nil) == 0)
        precondition(pthread_cond_init(&condition,nil) == 0)
    }
    deinit {
        pthread_cond_destroy(&condition)
        pthread_mutex_destroy(&mutex)
    }
    func receive<S: Subscriber>(subscriber: S) where S.Input == Int, S.Failure == Never {
        subscriber.receive(subscription: NoopSubscription())
        pthread_mutex_lock(&mutex)
        if first {
            first = false
            entered = true
            pthread_cond_broadcast(&condition)
            while !released { pthread_cond_wait(&condition,&mutex) }
        }
        pthread_mutex_unlock(&mutex)
    }
    func waitForFirst() {
        pthread_mutex_lock(&mutex)
        while !entered { pthread_cond_wait(&condition,&mutex) }
        pthread_mutex_unlock(&mutex)
    }
    func releaseFirst() {
        pthread_mutex_lock(&mutex)
        released = true
        pthread_cond_broadcast(&condition)
        pthread_mutex_unlock(&mutex)
    }
    func connect() -> any Cancellable {
        pthread_mutex_lock(&mutex)
        connects += 1
        pthread_mutex_unlock(&mutex)
        return Connection(source: self)
    }
    func disconnect() {
        pthread_mutex_lock(&mutex)
        disconnects += 1
        pthread_mutex_unlock(&mutex)
    }
    func counts() -> (Int, Int) {
        pthread_mutex_lock(&mutex)
        defer { pthread_mutex_unlock(&mutex) }
        return (connects,disconnects)
    }
    final class Connection: Cancellable {
        let source: Source
        init(source: Source) { self.source = source }
        func cancel() { source.disconnect() }
    }
}
final class Worker {
    let automatic: Publishers.Autoconnect<Source>
    let receiver: Receiver
    init(_ automatic: Publishers.Autoconnect<Source>, _ receiver: Receiver) {
        self.automatic = automatic
        self.receiver = receiver
    }
}
@main struct Main {
    static func main() {
        let source = Source()
        let automatic = source.autoconnect()
        let first = Receiver()
        let second = Receiver()
        let worker = Unmanaged.passRetained(Worker(automatic,first))
        var thread = pthread_t(bitPattern: 0)
        precondition(pthread_create(&thread,nil,{ pointer in
            let worker = Unmanaged<Worker>.fromOpaque(pointer).takeRetainedValue()
            worker.automatic.receive(subscriber: worker.receiver)
            return nil
        },worker.toOpaque()) == 0)
        source.waitForFirst()
        automatic.receive(subscriber: second)
        precondition(source.counts().0 == 0)
        source.releaseFirst()
        precondition(pthread_join(thread!,nil) == 0)
        precondition(source.counts().0 == 1)
        first.subscription?.cancel()
        precondition(source.counts().1 == 0)
        second.subscription?.cancel()
        precondition(source.counts().1 == 1)
        print("Autoconnect concurrent first subscriptions PASS")
    }
}
