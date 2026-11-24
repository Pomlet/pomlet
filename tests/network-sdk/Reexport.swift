import Network

@main struct Main {
    static func main() async {
        precondition(MemoryLayout<NWPath.Status>.size == 1)
        precondition(MemoryLayout<NWPathMonitor.Iterator>.size == 8)
        let monitor = NWPathMonitor()
        precondition(monitor.currentPath.status == .satisfied)
        var iterator = monitor.makeAsyncIterator()
        let first = await iterator.next()
        precondition(first?.status == .satisfied)
        monitor.cancel()
        let ended = await iterator.next()
        precondition(ended == nil)
        print("Network framework reexport allocation, metadata, async iteration: PASS")
    }
}
