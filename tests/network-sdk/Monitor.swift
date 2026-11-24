import Foundation
import Dispatch
import Network

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var queueMatch = false
    func record(onQueue: Bool) { lock.lock(); count += 1; queueMatch = onQueue; lock.unlock() }
    var value: (Int, Bool) { lock.lock(); defer { lock.unlock() }; return (count, queueMatch) }
}
@main struct Main {
    static func main() async {
        precondition(MemoryLayout<NWPath.Status>.size == 1)
        precondition(MemoryLayout<NWPathMonitor.Iterator>.size == 8)
        let monitor = NWPathMonitor()
        precondition(monitor.queue == nil)
        if ProcessInfo.processInfo.environment["ORIEL_SYNTHETIC_NETWORK"] == "1" {
            precondition(monitor.currentPath.status == .satisfied, "explicit online compatibility policy")
        }
        let queue = DispatchQueue(label: "oriel-network-monitor-test")
        let key = DispatchSpecificKey<Int>()
        queue.setSpecific(key: key, value: 9)
        let count = Counter()
        monitor.pathUpdateHandler = { path in
            precondition(path.status == .satisfied)
            count.record(onQueue: DispatchQueue.getSpecific(key: key) == 9)
        }
        monitor.start(queue: queue)
        queue.sync {}
        try? await Task.sleep(nanoseconds: 100_000_000)
        precondition(count.value.0 == 1 && count.value.1)
        precondition(monitor.currentPath.status == .satisfied)
        precondition(monitor.queue === queue)
        monitor.cancel()
        monitor.cancel()
        let before = count.value.0
        monitor.start(queue: queue)
        queue.sync {}
        precondition(count.value.0 == before, "cancellation is terminal")

        let blocked = DispatchQueue(label: "oriel-network-cancel-before-callback")
        let semaphore = DispatchSemaphore(value: 0)
        blocked.async { semaphore.wait() }
        let suppressed = Counter()
        let cancelled = NWPathMonitor()
        cancelled.pathUpdateHandler = { _ in suppressed.record(onQueue: true) }
        cancelled.start(queue: blocked)
        cancelled.cancel()
        semaphore.signal()
        blocked.sync {}
        precondition(suppressed.value.0 == 0)

        let asyncMonitor = NWPathMonitor()
        var iterator = asyncMonitor.makeAsyncIterator()
        let first = await iterator.next()
        precondition(first?.status == .satisfied, "AsyncSequence delivers initial path without explicit start")
        asyncMonitor.cancel()
        let ended = await iterator.next()
        precondition(ended == nil, "monitor cancellation finishes iteration")
        var terminal = asyncMonitor.makeAsyncIterator()
        let alreadyEnded = await terminal.next()
        precondition(alreadyEnded == nil)

        let pendingMonitor = NWPathMonitor()
        var pending = pendingMonitor.makeAsyncIterator()
        pendingMonitor.cancel()
        let pendingResult = await pending.next()
        if ProcessInfo.processInfo.environment["ORIEL_SYNTHETIC_NETWORK"] == "1" {
            precondition(pendingResult == nil, "synthetic terminal cancellation suppresses buffered initial path")
        }

        let taskMonitor = NWPathMonitor()
        let reader = Task {
            var iterator = taskMonitor.makeAsyncIterator()
            _ = await iterator.next()
            return await iterator.next()
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        reader.cancel()
        let readerResult = await reader.value
        precondition(readerResult == nil, "task cancellation releases suspended next")
        taskMonitor.cancel()

        weak var released: NWPathMonitor?
        autoreleasepool {
            let temporary = NWPathMonitor()
            released = temporary
            temporary.start(queue: queue)
            temporary.cancel()
        }
        queue.sync {}
        try? await Task.sleep(nanoseconds: 300_000_000)
        precondition(released == nil, "queued callback does not retain monitor")
        print("Network monitor genuine ABI, online policy, queue, cancellation, AsyncSequence, ARC: PASS")
    }
}
