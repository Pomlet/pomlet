@testable import SwiftUI
import AppKit

@MainActor private final class StripedView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        for (index, color) in [NSColor.red, NSColor.green, NSColor.blue].enumerated() {
            color.setFill()
            NSBezierPath(rect: NSRect(x: 0, y: index * 300, width: 900, height: 300)).fill()
        }
    }
}
@MainActor private final class TallController: NSViewController {
    override func loadView() { view = StripedView(frame: NSRect(x: 0, y: 0, width: 900, height: 900)) }
}
@MainActor private final class Lifecycle {
    var created = 0
    var updates = 0
    var dismantled = 0
}
private struct TallContent: NSViewControllerRepresentable {
    let lifecycle: Lifecycle
    func makeNSViewController(context: Context) -> TallController {
        lifecycle.created += 1
        return TallController()
    }
    func updateNSViewController(_ controller: TallController, context: Context) { lifecycle.updates += 1 }
    func makeCoordinator() -> Lifecycle { lifecycle }
    static func dismantleNSViewController(_ controller: TallController, coordinator: Lifecycle) { coordinator.dismantled += 1 }
}
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let lifecycle = Lifecycle()
        var host: NSHostingController<ScrollView<TallContent>>? = NSHostingController(rootView: ScrollView { TallContent(lifecycle: lifecycle) })
        let scroll = host!.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        precondition(scroll.hasVerticalScroller && !scroll.hasHorizontalScroller)
        precondition(document.frame.height == 900 && document.frame.width == scroll.contentSize.width)
        document.scroll(NSPoint(x: 0, y: 100))
        precondition(scroll.contentView.bounds.origin.y == 100)
        host!.rootView = ScrollView(.horizontal, showsIndicators: false) { TallContent(lifecycle: lifecycle) }
        precondition(scroll.documentView === document && lifecycle.created == 1 && lifecycle.updates == 2)
        precondition(!scroll.hasVerticalScroller && !scroll.hasHorizontalScroller)
        precondition(document.frame.width == 900 && document.frame.height == scroll.contentSize.height)
        if ProcessInfo.processInfo.environment["POMLET_SCROLL_WINDOW"] == "1" {
            host!.rootView = ScrollView { TallContent(lifecycle: lifecycle) }
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet scrolling probe"
            window.contentView = host!.view
            document.scroll(.zero)
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 4))
            document.scroll(NSPoint(x: 0, y: 600))
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 4))
            window.orderOut(nil)
            window.contentView = nil
        }
        host = nil
        precondition(lifecycle.dismantled == 1)
        print("ScrollView native scrolling, axes, root updates and cleanup: PASS")
    }
}
