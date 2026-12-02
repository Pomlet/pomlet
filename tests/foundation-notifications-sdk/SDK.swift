import Foundation

final class TrackingCenter: NotificationCenter, @unchecked Sendable {
    private let trackingLock = NSLock()
    private var additions = 0
    private var deletions = 0

    var counts: (Int, Int) {
        trackingLock.lock()
        defer { trackingLock.unlock() }
        return (additions, deletions)
    }

    override func addObserver(forName name: NSNotification.Name?, object: Any?, queue: OperationQueue?, using block: @escaping @Sendable (Notification) -> Void) -> NSObjectProtocol {
        trackingLock.lock()
        additions += 1
        trackingLock.unlock()
        return super.addObserver(forName: name, object: object, queue: queue, using: block)
    }

    override func removeObserver(_ observer: Any) {
        trackingLock.lock()
        deletions += 1
        trackingLock.unlock()
        super.removeObserver(observer)
    }
}

private func require(_ condition: Bool, _ message: String) {
    guard condition else {
        fatalError(message)
    }
}

private func nextNotification<S: AsyncSequence>(_ sequence: S) async throws -> Notification? where S.Element == Notification {
    var iterator = sequence.makeAsyncIterator()
    return try await iterator.next()
}

private func makeIterator(_ center: TrackingCenter, _ name: Notification.Name) -> NotificationCenter.Notifications.Iterator {
    center.notifications(named: name).makeAsyncIterator()
}

@main struct NotificationsSDK {
    static func main() async {
        let metadata = unsafeBitCast(NotificationCenter.Notifications.Iterator.self, to: UnsafePointer<UnsafeRawPointer>.self)
        let witnesses = metadata[-1]
        let size = witnesses.load(fromByteOffset: 64, as: Int.self)
        require(size == MemoryLayout<NotificationCenter.Notifications.Iterator>.size && size > 0 && size < 1024, "genuine bounded Iterator value-witness size")
        print("PASS Iterator metadata size=\(size)")

        let name = Notification.Name("PomletNotificationsSDK")
        let center = TrackingCenter()
        let object = NSObject()
        let wrongObject = NSObject()
        var sequence: NotificationCenter.Notifications? = center.notifications(named: name, object: object)
        require(center.counts.0 == 1, "register when sequence is created")
        weak var weakSequence = sequence
        var iterator = sequence!.makeAsyncIterator()
        require(center.counts.0 == 1, "iterator reuses observer")
        center.post(name: Notification.Name("WrongName"), object: object)
        center.post(name: name, object: wrongObject)
        center.post(name: name, object: nil)
        center.post(name: name, object: object, userInfo: ["number": 17])
        let buffered = await iterator.next()
        require(buffered?.name == name && buffered?.object as AnyObject? === object, "name and object filter")
        require(buffered?.userInfo?["number"] as? Int == 17, "buffered payload delivery")
        print("PASS buffered delivery and name/object filter")

        sequence = nil
        require(weakSequence != nil, "iterator retains its sequence")
        require(center.counts.1 == 0, "iterator retains observer after sequence release")
        let pending = Task { await iterator.next() }
        try? await Task.sleep(nanoseconds: 50_000_000)
        pending.cancel()
        require(await pending.value == nil, "cancelled next returns nil")
        require(center.counts.1 == 1, "cancellation removes observer exactly once")
        print("PASS cancellation and shared observer cleanup")

        let secondCenter = TrackingCenter()
        var first = makeIterator(secondCenter, name)
        var second = first
        secondCenter.post(name: name, object: nil, userInfo: ["number": 1])
        secondCenter.post(name: name, object: nil, userInfo: ["number": 2])
        let one = await first.next()
        let two = await second.next()
        require(one?.userInfo?["number"] as? Int == 1 && two?.userInfo?["number"] as? Int == 2, "copied iterators consume shared buffer")
        let stop = Task { await second.next() }
        try? await Task.sleep(nanoseconds: 50_000_000)
        stop.cancel()
        require(await stop.value == nil, "copied iterator cancellation")
        require(await first.next() == nil, "shared sequence ends on cancellation")
        require(secondCenter.counts == (1, 1), "copied iterators keep one observer")
        print("PASS iterator copy and shared buffering")

        let genericCenter = TrackingCenter()
        let genericSequence = genericCenter.notifications(named: name)
        genericCenter.post(name: name, object: nil, userInfo: ["number": 23])
        let genericValue = try? await nextNotification(genericSequence)
        require(genericValue?.userInfo?["number"] as? Int == 23, "AsyncSequence and AsyncIterator witness delivery")
        print("PASS genuine async protocol witnesses")

        let cancelledCenter = TrackingCenter()
        let cancelledIterator = makeIterator(cancelledCenter, name)
        let alreadyCancelled = Task {
            try? await Task.sleep(nanoseconds: 50_000_000)
            return await cancelledIterator.next()
        }
        alreadyCancelled.cancel()
        require(await alreadyCancelled.value == nil, "cancellation before first next returns nil")
        require(cancelledCenter.counts == (1, 1), "cancel before next removes observer once")
        print("PASS cancellation before first next")

        let filterCenter = TrackingCenter()
        weak var weakFilter: NSObject?
        var filtered: NotificationCenter.Notifications?
        do {
            let filter = NSObject()
            weakFilter = filter
            filtered = filterCenter.notifications(named: name, object: filter)
        }
        require(weakFilter == nil, "sequence must not retain object filter")
        withExtendedLifetime(filtered) {}
        filtered = nil
        require(filterCenter.counts == (1, 1), "nonretaining filter sequence cleanup")
        print("PASS nonretaining filter ownership")

        let releaseCenter = TrackingCenter()
        do {
            let unused = releaseCenter.notifications(named: name)
            require(releaseCenter.counts.0 == 1, "unused sequence registers")
            withExtendedLifetime(unused) {}
        }
        require(releaseCenter.counts.1 == 1, "unused sequence deinit removes observer")
        print("PASS unused sequence ARC cleanup")
    }
}
