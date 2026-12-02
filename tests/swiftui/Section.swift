@testable import SwiftUI
import AppKit
private func sections() -> TupleView<(Section<IDView<Text, String>, ForEach<Range<Int>, Int, Text>, IDView<Text, String>>, Section<IDView<Text, String>, ForEach<Range<Int>, Int, Text>, IDView<Text, String>>)> {
    TupleView((
        Section(content: { ForEach(0..<24) { Text(verbatim: "A \($0)") } }, header: { IDView(Text(verbatim: "Header A"), id: "header-A") }, footer: { IDView(Text(verbatim: "Footer A"), id: "footer-A") }),
        Section(content: { ForEach(24..<48) { Text(verbatim: "B \($0)") } }, header: { IDView(Text(verbatim: "Header B"), id: "header-B") }, footer: { IDView(Text(verbatim: "Footer B"), id: "footer-B") })
    ))
}
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let plain = NSHostingController(rootView: Section(content: { Text(verbatim: "Content") }, header: { Text(verbatim: "Header") }, footer: { Text(verbatim: "Footer") }))
        let plainRows = plain.view.subviews[0].subviews as! [NSTextField]
        precondition(plainRows.map { $0.stringValue } == ["Header", "Content", "Footer"])
        let contentOnly = NSHostingController(rootView: Section { Text(verbatim: "Content only") })
        precondition(contentOnly.view.subviews[0].subviews.count == 1)
        let headerOnly = NSHostingController(rootView: Section(header: Text(verbatim: "Header"), content: Text(verbatim: "Content")))
        let footerOnly = NSHostingController(rootView: Section(footer: Text(verbatim: "Footer"), content: Text(verbatim: "Content")))
        precondition(headerOnly.view.subviews[0].subviews.count == 2 && footerOnly.view.subviews[0].subviews.count == 2)
        var proxy: ScrollViewProxy?
        let host = NSHostingController(rootView: ScrollViewReader { current in
            proxy = current
            return ScrollView { LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders, .sectionFooters]) { sections() } }
        })
        let scroll = host.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        let rows = document.subviews as! [NSTextField]
        let headerA = rows.first { $0.stringValue == "Header A" }!, footerA = rows.first { $0.stringValue == "Footer A" }!
        let headerB = rows.first { $0.stringValue == "Header B" }!, footerB = rows.first { $0.stringValue == "Footer B" }!
        precondition(rows.count == 52 && document.frame.height == 1248)
        precondition(headerA.frame.minY == 0 && footerA.frame.maxY == scroll.contentView.bounds.maxY)
        document.scroll(NSPoint(x: 0, y: 300))
        precondition(headerA.frame.minY == 300 && headerB.frame.minY == 624)
        precondition(footerA.frame.minY == 600 && footerB.frame.maxY == scroll.contentView.bounds.maxY)
        document.scroll(NSPoint(x: 0, y: 610))
        precondition(headerA.frame.minY == 600 && headerB.frame.minY == 624)
        document.scroll(NSPoint(x: 0, y: 650))
        precondition(headerB.frame.minY == 650)
        proxy!.scrollTo("header-A", anchor: .top)
        precondition(scroll.contentView.bounds.minY == 0)
        proxy!.scrollTo("footer-A", anchor: .top)
        precondition(scroll.contentView.bounds.minY == 600)
        document.scroll(NSPoint(x: 0, y: 650))
        host.rootView = ScrollViewReader { current in
            proxy = current
            return ScrollView { LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) { sections() } }
        }
        precondition(headerA.frame.minY == 0 && headerB.frame.minY == 624 && footerB.frame.minY == 1224)
        host.rootView = ScrollViewReader { current in
            proxy = current
            return ScrollView { LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders, .sectionFooters]) { sections() } }
        }
        precondition(headerB.frame.minY == scroll.contentView.bounds.minY)
        scroll.setFrameSize(NSSize(width: 360, height: 240))
        precondition(footerB.frame.maxY == scroll.contentView.bounds.maxY)
        if ProcessInfo.processInfo.environment["POMLET_SECTION_WINDOW"] == "1" {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet pinned section rendering"
            window.contentView = host.view
            document.scroll(NSPoint(x: 0, y: 300))
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
            window.contentView = nil
        }
        print("Sections render headers, content and footers; pins follow scrolling, boundaries and viewport resizing: PASS")
    }
}
