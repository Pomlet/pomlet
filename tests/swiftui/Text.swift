@testable import SwiftUI
import AppKit

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Font>.size == MemoryLayout<UnsafeRawPointer>.size)
        precondition(MemoryLayout<Text>.size == 4 * MemoryLayout<UnsafeRawPointer>.size)
        let original = Text(verbatim: "Pomlet text probe")
        let styled = original.font(.system(size: 18, weight: .bold))
        precondition(original != styled && original == Text(verbatim: "Pomlet text probe"))
        let host = NSHostingController(rootView: styled)
        let field = host.view.subviews[0] as! NSTextField
        precondition(field.stringValue == "Pomlet text probe")
        precondition(field.font!.pointSize == 18)
        precondition(!field.isEditable && !field.drawsBackground)
        host.rootView = Text(verbatim: "Updated text")
        precondition(host.view.subviews[0] === field && field.stringValue == "Updated text")
        if ProcessInfo.processInfo.environment["POMLET_TEXT_WINDOW"] == "1" {
            host.rootView = Text(verbatim: "Pomlet text is rendering").font(.system(size: 24))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet text rendering probe"
            window.contentView = host.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 15))
            window.orderOut(nil)
        }
        print("Text frozen layout, styling, native display and root updates: PASS")
    }
}
