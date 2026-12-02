import Foundation
import PomletUnwindProbe

@main struct Probe {
    @inline(never) static func normal() {
        precondition(PomletUnwindProbe(0) == 1)
    }

    @inline(never) static func asynchronous() async {
        await Task.yield()
        precondition(PomletUnwindProbe(1) == 1)
    }

    static func main() async {
        normal()
        await asynchronous()
        fputs("SWIFT ASYNC UNWIND PASS\n", stderr)
    }
}
