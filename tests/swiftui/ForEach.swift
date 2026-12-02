@testable import SwiftUI
import AppKit
private struct Row: Identifiable {
    let id: Int
    let title: String
}
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let host = NSHostingController(rootView: ForEach([Row(id: 1, title: "One"), Row(id: 2, title: "Two")]) { Text(verbatim: $0.title) })
        let rows = host.view.subviews[0]
        precondition(rows.subviews.count == 2)
        let one = rows.subviews[0] as! NSTextField, two = rows.subviews[1] as! NSTextField
        precondition(one.stringValue == "One" && two.stringValue == "Two")
        precondition(one.frame.maxY == two.frame.minY)
        host.rootView = ForEach([Row(id: 2, title: "Updated two"), Row(id: 3, title: "Three"), Row(id: 1, title: "Updated one")]) { Text(verbatim: $0.title) }
        precondition(rows.subviews.count == 3 && rows.subviews[0] === two && rows.subviews[2] === one)
        precondition(rows.frame.width == host.view.bounds.width && rows.frame.height == host.view.bounds.height)
        precondition(two.stringValue == "Updated two" && one.stringValue == "Updated one")
        host.rootView = ForEach([Row(id: 2, title: "Two")]) { Text(verbatim: $0.title) }
        precondition(rows.subviews.count == 1 && rows.subviews[0] === two && one.superview == nil)
        host.rootView = ForEach([Row]()) { Text(verbatim: $0.title) }
        precondition(rows.subviews.isEmpty)
        var appearances: [Int: Int] = [:]
        let appearanceHost = NSHostingController(rootView: ForEach([1, 2], id: \.self) { id in
            Text(verbatim: "Row \(id)").onAppear { appearances[id, default: 0] += 1 }
        })
        let appearanceWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
        appearanceWindow.contentView = appearanceHost.view
        precondition(appearances == [1: 1, 2: 1])
        appearanceHost.rootView = ForEach([2, 1], id: \.self) { id in
            Text(verbatim: "Row \(id)").onAppear { appearances[id, default: 0] += 1 }
        }
        precondition(appearances == [1: 1, 2: 1])
        appearanceWindow.contentView = nil
        let scrollHost = NSHostingController(rootView: ScrollView { ForEach(0..<30) { Text(verbatim: "Row \($0)") } })
        let scroll = scrollHost.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        precondition(document.subviews.count == 30 && document.frame.height == 720)
        document.scroll(NSPoint(x: 0, y: 120))
        precondition(scroll.contentView.bounds.origin.y == 120)
        if ProcessInfo.processInfo.environment["POMLET_FOREACH_WINDOW"] == "1" {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet collection rendering probe"
            window.contentView = scrollHost.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
            window.contentView = nil
        }
        print("ForEach rows, identity, reordering, removal and native scrolling: PASS")
    }
}
