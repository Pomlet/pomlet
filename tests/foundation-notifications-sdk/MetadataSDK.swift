import Foundation

@main struct MetadataSDK {
    static func main() {
        let size = MemoryLayout<NotificationCenter.Notifications.Iterator>.size
        precondition(size == 8, "Iterator value-witness size must be bounded and genuine")
        print("PASS Iterator metadata-only size=\(size)")
    }
}
