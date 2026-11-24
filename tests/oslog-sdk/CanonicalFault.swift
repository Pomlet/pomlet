import os

@main struct Main {
    static func main() {
        precondition(MemoryLayout<OSLogType>.size == 1)
        precondition(OSLogType.fault.rawValue == 0x11)
        let copied = OSLogType.fault
        precondition(copied.rawValue == 0x11)
        print("Canonical os overlay SDK fault getter without insertion: PASS")
    }
}
