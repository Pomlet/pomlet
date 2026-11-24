import Foundation
import Darwin

@available(macOS 10.15, *)
extension NotificationCenter {
    public struct Publisher: Combine.Publisher, Equatable {
        public typealias Output = Notification
        public typealias Failure = Never

        public let center: NotificationCenter
        public let name: Notification.Name
        public let object: AnyObject?

        public init(center: NotificationCenter, name: Notification.Name, object: AnyObject? = nil) {
            self.center = center
            self.name = name
            self.object = object
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Notification, S.Failure == Never {
            let subscription = OrielNotificationSubscription(
                downstream: subscriber, center: center, name: name, object: object)
            subscriber.receive(subscription: subscription)
        }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.center === rhs.center && lhs.name == rhs.name && lhs.object === rhs.object
        }
    }

    public func publisher(for name: Notification.Name, object: AnyObject? = nil) -> Publisher {
        Publisher(center: self, name: name, object: object)
    }
}

/// State changes are locked; Foundation and downstream calls occur after unlocking.
private protocol OrielNotificationDeliveryDiagnostics {
    var pendingDeliveries: Int { get }
}

private final class OrielNotificationSubscription<Downstream: Subscriber>: Subscription, OrielNotificationDeliveryDiagnostics
where Downstream.Input == Notification, Downstream.Failure == Never {
    private let lock = NSCondition()
    private var downstream: Downstream?
    private var center: NotificationCenter?
    private var filterObject: AnyObject?
    private var observer: NSObjectProtocol?
    private var deliveryThread: pthread_t?
    private var deliveryDepth = 0
    private var waitingDeliveries = 0
    private var demand: Subscribers.Demand = .none

    init(downstream: Downstream, center: NotificationCenter, name: Notification.Name, object: AnyObject?) {
        self.downstream = downstream
        self.center = center
        filterObject = object
        observer = center.addObserver(forName: name, object: object, queue: nil) { [weak self] notification in
            self?.receive(notification)
        }
    }

    deinit {
        cancel()
    }

    func request(_ newDemand: Subscribers.Demand) {
        lock.lock()
        if downstream != nil {
            demand += newDemand
        }
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        let previousDownstream = downstream
        let previousCenter = center
        let previousObserver = observer
        let previousObject = filterObject
        downstream = nil
        center = nil
        observer = nil
        filterObject = nil
        demand = .none
        lock.broadcast()
        lock.unlock()

        if let previousObserver {
            previousCenter?.removeObserver(previousObserver)
        }
        // Subscriber/filter deinitializers may call back into the subscription.
        withExtendedLifetime((previousDownstream, previousObject)) {}
    }

    var pendingDeliveries: Int {
        lock.lock()
        defer { lock.unlock() }
        return waitingDeliveries
    }

    private func receive(_ notification: Notification) {
        let postingThread = pthread_self()
        lock.lock()
        guard demand > .none, let receiver = downstream else {
            lock.unlock()
            return
        }
        // Reserve demand on arrival, before waiting for another posting thread.
        demand -= .max(1)
        if let activeThread = deliveryThread, pthread_equal(activeThread, postingThread) == 0 {
            waitingDeliveries += 1
            while let activeThread = deliveryThread, pthread_equal(activeThread, postingThread) == 0 {
                lock.wait()
            }
            waitingDeliveries -= 1
        }
        deliveryThread = postingThread
        deliveryDepth += 1
        lock.unlock()

        // Same-thread recursion is synchronous. Other posting threads wait with
        // the condition unlocked, so downstream calls are serialized without
        // holding a lock around user callbacks.
        let additionalDemand = receiver.receive(notification)

        lock.lock()
        if downstream != nil {
            demand += additionalDemand
        }
        deliveryDepth -= 1
        if deliveryDepth == 0 {
            deliveryThread = nil
            lock.broadcast()
        }
        lock.unlock()
    }
}

/// Unique test/compatibility SPI. Its existential uses the public SDK Publisher ABI.
@_spi(OrielCompatibility)
@_silgen_name("oriel_notification_publisher_for_sdk")
public func orielNotificationPublisherForSDK(
    center: NotificationCenter, name: Notification.Name, object: AnyObject? = nil
) -> any Publisher<Notification, Never> {
    center.publisher(for: name, object: object)
}

/// Test diagnostics observe accepted deliveries under the subscription's condition.
@_spi(OrielCompatibility)
@_silgen_name("oriel_notification_pending_deliveries")
public func orielNotificationPendingDeliveries(_ subscription: any Subscription) -> Int {
    (subscription as? any OrielNotificationDeliveryDiagnostics)?.pendingDeliveries ?? 0
}
