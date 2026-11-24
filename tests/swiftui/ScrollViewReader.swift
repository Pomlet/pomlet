@testable import SwiftUI
import AppKit
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<ScrollViewReader<Text>>.size == 2 * MemoryLayout<UnsafeRawPointer>.size)
        precondition(MemoryLayout<IDView<Text, Int>>.size == MemoryLayout<Text>.size + MemoryLayout<Int>.size)
        var proxy: ScrollViewProxy?
        let host = NSHostingController(rootView: ScrollViewReader { current in
            proxy = current
            return ScrollView { ForEach(0..<60) { Text(verbatim: "Row \($0)").id("row-\($0)") } }
        })
        let scroll = host.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        precondition(document.subviews.count == 60 && document.frame.height == 1440)
        let first = document.subviews[0]
        proxy!.scrollTo("row-30", anchor: .top)
        precondition(Double(scroll.contentView.bounds.origin.y) == 720)
        proxy!.scrollTo("row-10")
        precondition(Double(scroll.contentView.bounds.origin.y) == 240)
        proxy!.scrollTo("row-30", anchor: .center)
        precondition(Double(scroll.contentView.bounds.origin.y) == 732 - Double(scroll.contentView.bounds.height) / 2)
        proxy!.scrollTo("missing", anchor: .top)
        precondition(Double(scroll.contentView.bounds.origin.y) == 732 - Double(scroll.contentView.bounds.height) / 2)
        let saved = proxy!
        host.rootView = ScrollViewReader { current in
            proxy = current
            return ScrollView { ForEach(0..<60) { Text(verbatim: "Updated \($0)").id("changed-\($0)") } }
        }
        precondition(document.subviews[0] === first && (first as! NSTextField).stringValue == "Updated 0")
        saved.scrollTo("changed-40", anchor: .bottom)
        precondition(Double(scroll.contentView.bounds.origin.y) == 984 - Double(scroll.contentView.bounds.height))
        var rowProxy: ScrollViewProxy?
        var rowHost: NSHostingController<ScrollViewReader<ScrollView<ForEach<Range<Int>, Int, Text>>>>? = NSHostingController(rootView: ScrollViewReader { current in
            rowProxy = current
            return ScrollView { ForEach(0..<60) { Text(verbatim: "Row \($0)") } }
        })
        let rowScroll = rowHost!.view.subviews[0] as! NSScrollView
        rowProxy!.scrollTo(20, anchor: .top)
        precondition(Double(rowScroll.contentView.bounds.origin.y) == 480)
        rowProxy!.scrollTo(59, anchor: .bottom)
        precondition(Double(rowScroll.contentView.bounds.origin.y) == 1440 - Double(rowScroll.contentView.bounds.height))
        weak var weakScroll = rowScroll
        rowHost = nil
        rowProxy!.scrollTo(5, anchor: .top)
        precondition(weakScroll?.documentView == nil)
        print("Scroll reader frozen layouts, explicit and collection identities, anchors, updates and cleanup: PASS")
    }
}
