import Foundation

private final class NotificationSource: @unchecked Sendable {
    private let lock = NSLock()
    private var center: NotificationCenter?
    private var observer: NSObjectProtocol?
    private var continuation: AsyncStream<Notification>.Continuation?
    private var terminated = false
    private let filterIdentity: ObjectIdentifier?
    let stream: AsyncStream<Notification>

    init(center: NotificationCenter, name: Notification.Name, object: AnyObject?) {
        self.center = center
        filterIdentity = object.map(ObjectIdentifier.init)

        var continuation: AsyncStream<Notification>.Continuation!
        stream = AsyncStream { continuation = $0 }
        self.continuation = continuation
        continuation.onTermination = { [weak self] _ in self?.cancel() }

        let token = center.addObserver(forName: name, object: object, queue: nil) { [weak self] notification in
            self?.receive(notification)
        }

        lock.lock()
        if terminated {
            lock.unlock()
            center.removeObserver(token)
        } else {
            observer = token
            lock.unlock()
        }
    }

    deinit {
        cancel()
    }

    private func receive(_ notification: Notification) {
        // The legacy center also delivers nil-object posts to nonnil filters.
        // Preserve the supplied object's identity without retaining the object.
        if let filterIdentity {
            guard let object = notification.object as AnyObject?,
                  ObjectIdentifier(object) == filterIdentity else { return }
        }

        lock.lock()
        let continuation = self.continuation
        lock.unlock()

        continuation?.yield(notification)
    }

    func cancel() {
        lock.lock()
        guard !terminated else {
            lock.unlock()
            return
        }

        terminated = true
        let center = self.center
        let observer = self.observer
        let continuation = self.continuation
        self.center = nil
        self.observer = nil
        self.continuation = nil
        lock.unlock()

        if let observer { center?.removeObserver(observer) }
        continuation?.finish()
    }

    func next() async -> Notification? {
        await withTaskCancellationHandler {
            var iterator = stream.makeAsyncIterator()
            return await iterator.next()
        } onCancel: {
            self.cancel()
        }
    }
}

@available(macOS 12.0, *)
@_originallyDefinedIn(module: "Foundation", macOS 12.0)
extension NotificationCenter {
    public final class Notifications: AsyncSequence, @unchecked Sendable {
        public typealias Element = Notification
        public typealias AsyncIterator = Iterator
        private let source: NotificationSource

        fileprivate init(center: NotificationCenter, name: Notification.Name, object: AnyObject?) {
            source = NotificationSource(center: center, name: name, object: object)
        }

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = Notification
            private let sequence: Notifications

            fileprivate init(sequence: Notifications) {
                self.sequence = sequence
            }

            public func next() async -> Notification? {
                await sequence.source.next()
            }
        }

        public __consuming func makeAsyncIterator() -> Iterator {
            Iterator(sequence: self)
        }
    }

    public func notifications(named name: Notification.Name, object: AnyObject? = nil) -> Notifications {
        Notifications(center: self, name: name, object: object)
    }
}
