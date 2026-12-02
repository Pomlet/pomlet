@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_HiddenModifier>.size == 0)
        var host: NSHostingController<ModifiedContent<Text, _HiddenModifier>>? = NSHostingController(rootView: ModifiedContent(content: Text(verbatim: "Hidden"), modifier: _HiddenModifier()))
        let root = host!.view
        let hidden = root.subviews[0]
        precondition(hidden.isHidden && hidden.frame == root.bounds)
        precondition(hidden.hitTest(NSPoint(x: 1, y: 1)) == nil)
        let label = hidden.subviews[0] as! NSTextField
        host!.rootView = ModifiedContent(content: Text(verbatim: "Updated hidden"), modifier: _HiddenModifier())
        precondition(hidden.subviews[0] === label && label.stringValue == "Updated hidden")
        root.setFrameSize(NSSize(width: 240, height: 120))
        precondition(hidden.frame == root.bounds)
        if ProcessInfo.processInfo.environment["POMLET_HIDDEN_WINDOW"] == "1" {
            let color = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
            let overlay = NSHostingController(rootView: color.overlay(Text(verbatim: "Must not draw").hidden()))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet hidden rendering probe"
            window.contentView = overlay.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
            window.contentView = nil
        }
        host = nil
        precondition(hidden.subviews.isEmpty)
        print("Hidden view layout, hit testing, root updates and cleanup: PASS")
    }
}
