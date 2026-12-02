@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Rectangle>.size == 0 && MemoryLayout<EmptyAnimatableData>.size == 0)
        precondition(MemoryLayout<Path>.size == 33 && MemoryLayout<Path>.stride == 40)
        precondition(MemoryLayout<FillStyle>.size == 2)
        let rectangle = CGRect(x: 3, y: 5, width: 90, height: 60)
        let path = Rectangle().path(in: rectangle)
        precondition(!path.isEmpty && path.boundingRect == rectangle && path == Path(rectangle))
        precondition(Path().isEmpty && Rectangle().sizeThatFits(ProposedViewSize(width: 80, height: 50)) == CGSize(width: 80, height: 50))
        let mutable = CGMutablePath()
        mutable.addRect(rectangle)
        let copied = Path(mutable)
        mutable.addRect(CGRect(x: 0, y: 0, width: 10, height: 10))
        precondition(copied.boundingRect == rectangle)
        let host = NSHostingController(rootView: Rectangle().fill(Color.red))
        precondition(host.view.subviews.count == 1)
        host.rootView = Rectangle().fill(Color.blue)
        if ProcessInfo.processInfo.environment["POMLET_SHAPE_WINDOW"] == "1" {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet rectangle rendering"
            window.contentView = host.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
            window.contentView = nil
        }
        print("Shape and path frozen layouts, rectangle geometry, path copies and native root updates: PASS")
    }
}
