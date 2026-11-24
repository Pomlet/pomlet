@testable import SwiftUI
import AppKit

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let host = NSHostingController(rootView: ScrollView {
            VStack(content: { TupleView((
                Text(verbatim: String(repeating: "Long heading wraps through the real layout. ", count: 8)).font(.system(size: 40)),
                Text(verbatim: String(repeating: "Second paragraph fills the document. ", count: 20)).font(.system(size: 20))
            )) }).padding(16).background(Color.red)
        })
        let scroll = host.view.subviews[0] as! NSScrollView
        let document = scroll.documentView!
        let initialHeight = document.frame.height
        precondition(initialHeight > scroll.contentSize.height, "measured document must extend beyond viewport")
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let narrowHeight = document.frame.height
        precondition(narrowHeight > initialHeight && document.frame.width <= scroll.contentSize.width+1, "narrow resize rewraps retained content")
        document.scroll(CGPoint(x: 0, y: narrowHeight-scroll.contentSize.height))
        precondition(scroll.contentView.bounds.origin.y > 0)
        host.view.frame = CGRect(x: 0, y: 0, width: 525, height: 966)
        precondition(scroll.documentView === document && document.frame.height < narrowHeight, "wider resize reflows without replacing document")
        fputs("SCROLL RESIZE WRAP, REACHABILITY AND RETAINED DOCUMENT PASS\n", stderr)
    }
}
