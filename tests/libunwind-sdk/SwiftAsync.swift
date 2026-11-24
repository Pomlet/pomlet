import Foundation
import OrielUnwindProbe

@main struct Probe {
    @inline(never) static func normal() {
        precondition(OrielUnwindProbe(0) == 1)
    }

    @inline(never) static func asynchronous() async {
        await Task.yield()
        precondition(OrielUnwindProbe(1) == 1)
    }

    static func main() async {
        normal()
        await asynchronous()
        fputs("SWIFT ASYNC UNWIND PASS\n", stderr)
    }
}
