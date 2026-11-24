import Darwin
import Foundation
import UniformTypeIdentifiers

@main
struct LookupBenchmark {
    static func cpuTime() -> Double {
        var usage = rusage()
        precondition(getrusage(RUSAGE_SELF, &usage) == 0)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) +
            Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }

    static func measure(_ operation: String, _ body: () -> Void) {
        for _ in 0..<10 { autoreleasepool(invoking: body) }
        let startCPU = cpuTime()
        let start = Date.timeIntervalSinceReferenceDate
        for _ in 0..<500 { autoreleasepool(invoking: body) }
        let elapsed = Date.timeIntervalSinceReferenceDate - start
        print("UTTYPE_LOOKUP_BENCH operation=\(operation) iterations=500 wall=\(elapsed) cpu=\(cpuTime() - startCPU)")
    }

    static func main() {
        _ = setpriority(PRIO_PROCESS, 0, 19)
        measure("extension") {
            let type = UTType(filenameExtension: "docx", conformingTo: .data)
            precondition(type?.identifier == "com.microsoft.word.openxmlformats.wordprocessingml.document")
        }
        measure("negative-conformance") {
            precondition(!UTType.image.conforms(to: .text))
        }
    }
}
