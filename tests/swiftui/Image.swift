@testable import SwiftUI
import AppKit

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Image>.size == MemoryLayout<UnsafeRawPointer>.size)
        let first = NSImage(size: NSSize(width: 32, height: 32))
        let second = NSImage(size: NSSize(width: 16, height: 16))
        precondition(Image(nsImage: first) == Image(nsImage: first))
        precondition(Image(nsImage: first) != Image(nsImage: second))
        precondition(Image("probe") == Image(decorative: "probe"))
        precondition(Image(nsImage: first).resizable() == Image(nsImage: first).resizable())
        precondition(Image(nsImage: first).resizable() != Image(nsImage: first))
        precondition(Image(nsImage: first).resizable(resizingMode: .tile) != Image(nsImage: first).resizable())
        let host = NSHostingController(rootView: Image(nsImage: first))
        let imageView = host.view.subviews[0] as! NSImageView
        precondition(imageView.image === first)
        host.rootView = Image(nsImage: second)
        precondition(host.view.subviews[0] === imageView && imageView.image === second)
        if ProcessInfo.processInfo.environment["POMLET_IMAGE_WINDOW"] == "1" {
            first.lockFocus()
            NSColor.green.setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 32, height: 32)).fill()
            NSColor.red.setFill()
            NSBezierPath(rect: NSRect(x: 8, y: 8, width: 16, height: 16)).fill()
            NSColor.yellow.setFill()
            NSBezierPath(rect: NSRect(x: 8, y: 8, width: 8, height: 8)).fill()
            first.unlockFocus()
            let caps = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
            host.rootView = Image(nsImage: first).resizable(capInsets: caps)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet image rendering probe"
            window.contentView = host.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 4))
            host.rootView = Image(nsImage: first).resizable(capInsets: caps, resizingMode: .tile)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 4))
            window.orderOut(nil)
        }
        print("Image frozen layout, native display and root updates: PASS")
    }
}
