@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        let host = NSHostingController(rootView: red)
        let colorView = host.view.subviews[0]
        host.rootView = blue
        precondition(host.view.subviews[0] === colorView)
        if ProcessInfo.processInfo.environment["POMLET_COLOR_WINDOW"] == "1" {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet color rendering probe"
            window.contentView = host.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
        }
        print("Color native rendering and root updates: PASS")
    }
}
