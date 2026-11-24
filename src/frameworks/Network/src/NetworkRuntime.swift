import Foundation
import Dispatch

// Compatibility policy: report synthetic online status. No connectivity is sampled.
public struct NWPath: Equatable, CustomDebugStringConvertible, Sendable {
    public enum Status: Sendable, Hashable {
        case satisfied
        case unsatisfied
        case requiresConnection
    }

    public let status: Status
    fileprivate init(status: Status) { self.status = status }
    public var debugDescription: String { "synthetic online compatibility path" }
}

@_objcRuntimeName(_TtC7Network14_NWPathMonitor)
public final class NWPathMonitor: @unchecked Sendable, CustomDebugStringConvertible, AsyncSequence {
    public typealias Element = NWPath
    public typealias AsyncIterator = Iterator

    private let lock = NSLock()
    private var handler: (@Sendable (NWPath) -> Void)?
    private var deliveryQueue: DispatchQueue?
    private var cancelled = false
    private var started = false
    private var generation: UInt = 0
    private var nextID: UInt = 0
    private var streams: [UInt: AsyncStream<NWPath>.Continuation] = [:]

    public init() {}
    deinit { cancel() }

    public var currentPath: NWPath { NWPath(status: .satisfied) }
    public var debugDescription: String { "synthetic online compatibility monitor" }
    public var queue: DispatchQueue? {
        lock.lock()
        defer { lock.unlock() }
        return deliveryQueue
    }
    @preconcurrency public var pathUpdateHandler: (@Sendable (NWPath) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return handler
        }
        set {
            lock.lock()
            handler = newValue
            lock.unlock()
        }
    }

    public func start(queue: DispatchQueue) {
        lock.lock()
        guard !cancelled && !started else { lock.unlock(); return }
        started = true
        deliveryQueue = queue
        generation &+= 1
        let expected = generation
        lock.unlock()

        queue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            guard !self.cancelled && self.generation == expected else { self.lock.unlock(); return }
            let handler = self.handler
            self.lock.unlock()
            handler?(self.currentPath)
        }
    }

    public func cancel() {
        lock.lock()
        guard !cancelled else { lock.unlock(); return }
        cancelled = true
        generation &+= 1
        handler = nil
        let pending = Array(streams.values)
        streams.removeAll()
        lock.unlock()

        for continuation in pending { continuation.finish() }
    }

    private var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    private func removeStream(_ id: UInt) {
        lock.lock()
        let continuation = streams.removeValue(forKey: id)
        lock.unlock()
        continuation?.finish()
    }

    public __consuming func makeAsyncIterator() -> Iterator {
        lock.lock()
        nextID &+= 1
        let id = nextID
        lock.unlock()
        let stream = AsyncStream<NWPath>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            continuation.onTermination = { [weak self] _ in self?.removeStream(id) }
            self.lock.lock()
            let terminal = self.cancelled
            if !terminal { self.streams[id] = continuation }
            self.lock.unlock()
            if terminal { continuation.finish() }
            else { continuation.yield(self.currentPath) }
        }
        return Iterator(state: IteratorState(monitor: self, id: id, iterator: stream.makeAsyncIterator()))
    }

    fileprivate final class IteratorState: @unchecked Sendable {
        let monitor: NWPathMonitor
        let id: UInt
        var iterator: AsyncStream<NWPath>.Iterator
        init(monitor: NWPathMonitor, id: UInt, iterator: AsyncStream<NWPath>.Iterator) {
            self.monitor = monitor
            self.id = id
            self.iterator = iterator
        }
        deinit { monitor.removeStream(id) }
        func next() async -> NWPath? {
            guard !monitor.isCancelled && !Task.isCancelled else { return nil }
            let value = await withTaskCancellationHandler(operation: { await iterator.next() }, onCancel: { self.monitor.removeStream(self.id) })
            return monitor.isCancelled || Task.isCancelled ? nil : value
        }
    }

    public struct Iterator: AsyncIteratorProtocol {
        public typealias Element = NWPath
        fileprivate let state: IteratorState
        public mutating func next() async -> NWPath? { await state.next() }
    }
}
