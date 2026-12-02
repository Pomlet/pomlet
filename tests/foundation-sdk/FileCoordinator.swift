import Foundation
import Dispatch
import Darwin


func message(_ text: String) {
    fputs(text + "\n", stderr)
    fflush(stderr)
}

@main
struct Main {
    static func main() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("pomlet-owned-file-coordinator-" + UUID().uuidString)
        let expected = Data("owned coordinator regression\n".utf8)
        try! expected.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        message("COORDINATOR ENTER")

        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let finished = DispatchSemaphore(value: 0)
        queue.addOperation {
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var error: NSError?
            var calls = 0
            let caller = pthread_self()
            message("COORDINATOR BEFORE READ")
            coordinator.coordinate(readingItemAt: url, options: [], error: &error) { coordinated in
                calls += 1
                precondition(pthread_equal(pthread_self(), caller) != 0)
                precondition(try! Data(contentsOf: coordinated) == expected)
                message("COORDINATOR ACCESSOR")
            }
            message("COORDINATOR AFTER READ calls=\(calls) error=\(error?.code ?? 0)")
            precondition(error == nil && calls == 1)
            finished.signal()
        }
        let result = finished.wait(timeout: .now() + .seconds(8))
        message("COORDINATOR COMPLETION result=\(result == .success ? "success" : "timeout")")
        precondition(result == .success)
        message("COORDINATOR PASS")
    }
}
