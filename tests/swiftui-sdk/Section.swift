import AppKit
import SwiftUI
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        var proxy: ScrollViewProxy?
        let host = NSHostingController(rootView: ScrollViewReader { current in
            proxy = current
            return ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders, .sectionFooters]) {
                    Section(content: { ForEach(0..<40) { Text(verbatim: "Row \($0)") } }, header: { Text(verbatim: "Header").id("header") }, footer: { Text(verbatim: "Footer").id("footer") })
                }
            }
        })
        let scroll = host.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        let rows = document.subviews as! [NSTextField]
        let header = rows.first { $0.stringValue == "Header" }!, footer = rows.first { $0.stringValue == "Footer" }!
        precondition(rows.count == 42 && document.frame.height == 1008)
        document.scroll(NSPoint(x: 0, y: 200))
        precondition(header.frame.minY == 200 && footer.frame.maxY == scroll.contentView.bounds.maxY)
        proxy!.scrollTo("header", anchor: .top)
        precondition(scroll.contentView.bounds.minY == 0)
        print("Apple SDK binary uses Pomlet section, identity, scroll reader and native pinning ABI: PASS")
    }
}
