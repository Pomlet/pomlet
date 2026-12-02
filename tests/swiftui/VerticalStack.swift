@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        var clicked = 0
        let host = NSHostingController(rootView: VStack(alignment: .trailing, spacing: 6) {
            TupleView((Text(verbatim: "First"), Button(action: { clicked += 1 }) { Text(verbatim: "Click") }, Text(verbatim: "Last")))
        })
        let stack = host.view.subviews[0]
        precondition(stack.subviews.count == 3)
        let first = stack.subviews[0] as! NSTextField, button = stack.subviews[1] as! NSButton, last = stack.subviews[2] as! NSTextField
        precondition(first.frame.minY == 0 && button.frame.minY == 30 && last.frame.minY == 68)
        precondition(first.frame.width == 320 && button.frame.width == 120)
        precondition(first.frame.maxX == stack.bounds.maxX && button.frame.maxX == stack.bounds.maxX)
        button.performClick(nil)
        precondition(clicked == 1)
        host.rootView = VStack(alignment: .leading, spacing: 2) {
            TupleView((Text(verbatim: "Changed"), Button(action: { clicked += 10 }) { Text(verbatim: "New click") }, Text(verbatim: "Tail")))
        }
        precondition(stack.frame.width == host.view.bounds.width && stack.frame.height == host.view.bounds.height)
        precondition(stack.subviews[0] === first && stack.subviews[1] === button && stack.subviews[2] === last)
        precondition(first.stringValue == "Changed" && button.frame.minY == 26 && last.frame.minY == 60)
        precondition(first.frame.minX == 0 && button.frame.minX == 0)
        button.performClick(nil)
        precondition(clicked == 11)
        var proxy: ScrollViewProxy?
        let scrollHost = NSHostingController(rootView: ScrollViewReader { current in
            proxy = current
            return ScrollView { LazyVStack(alignment: .leading, spacing: 4) {
                TupleView((Text(verbatim: "Header"), ForEach(Array(0..<60), id: \.self) { Text(verbatim: "Row \($0)") }))
            } }
        })
        let scroll = scrollHost.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        precondition(document.subviews.count == 61 && document.frame.height == 1704)
        let zero = document.subviews[1]
        proxy!.scrollTo(30, anchor: .top)
        precondition(Double(scroll.contentView.bounds.origin.y) == 868)
        scrollHost.rootView = ScrollViewReader { current in
            proxy = current
            return ScrollView { LazyVStack(alignment: .center, spacing: 4) {
                TupleView((Text(verbatim: "Updated header"), ForEach(Array((0..<60).reversed()), id: \.self) { Text(verbatim: "Updated \($0)") }))
            } }
        }
        precondition(document.subviews[60] === zero && (zero as! NSTextField).stringValue == "Updated 0")
        proxy!.scrollTo(0, anchor: .bottom)
        precondition(Double(scroll.contentView.bounds.origin.y) == 1704 - Double(scroll.contentView.bounds.height))
        scrollHost.rootView = ScrollViewReader { current in
            proxy = current
            return ScrollView { LazyVStack(alignment: .leading, spacing: 4) {
                TupleView((Text(verbatim: "Header"), ForEach([0, 1, 2], id: \.self) { Text(verbatim: "Row \($0)") }))
            } }
        }
        precondition(document.subviews.count == 4 && document.frame.height == 108 && document.subviews[1] === zero)
        if ProcessInfo.processInfo.environment["POMLET_STACK_WINDOW"] == "1" {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet vertical stack rendering"
            window.contentView = host.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 5))
            window.orderOut(nil)
            window.contentView = nil
        }
        print("Vertical stacks render siblings with spacing, alignment, stable collection rows and scrolling: PASS")
    }
}
