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
        message("SEMAPHORE ENTER")
        let queue = DispatchQueue(label: "pomlet.semaphore.delayed-signal")

        var earlySuccesses = 0
        var expirations = 0
        for iteration in 0..<32 {
            let semaphore = DispatchSemaphore(value: 0)
            if iteration % 3 == 1 {
                let prior = DispatchSemaphore(value: 0)
                precondition(prior.wait(timeout: .now() + .milliseconds(1)) == .timedOut)
                expirations += 1
            } else if iteration % 3 == 2 {
                let prior = DispatchSemaphore(value: 0)
                queue.asyncAfter(deadline: .now() + .milliseconds(1)) { prior.signal() }
                let result = prior.wait(timeout: .now() + .milliseconds(100))
                if result == .success {
                    earlySuccesses += 1
                } else {
                    message("EARLY WAIT EXPIRED \(iteration)")
                }
            }
            let delay = iteration % 3 == 2 ? 200 : 10
            queue.asyncAfter(deadline: .now() + .milliseconds(delay)) {
                semaphore.signal()
            }
            message("FOREVER WAIT \(iteration)")
            precondition(semaphore.wait(timeout: .distantFuture) == .success)
            message("FOREVER PASS \(iteration)")
        }
        precondition(earlySuccesses >= 8 && expirations >= 8)
        message("SEMAPHORE PASS early=\(earlySuccesses) expired=\(expirations)")
    }
}
