import AppKit

final class FlippedDocument: NSView {
    override var isFlipped: Bool { true }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for vertical in [false, true] {
            for initial in [CGSize(width: 640, height: 480), .zero] {
                let split = NSSplitView(frame: CGRect(origin: .zero, size: initial))
                split.isVertical = vertical
                split.adjustSubviews()
                precondition(split.subviews.isEmpty)

                let pane = NSView(frame: .zero)
                pane.autoresizingMask = [.width, .height]
                split.addSubview(pane)
                split.adjustSubviews()
                fputs("SINGLE SPLIT adjusted axis=\(vertical) initial=\(initial) pane=\(pane.frame)\n", stderr)
                precondition(pane.frame == split.bounds)

                let document = FlippedDocument(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
                document.autoresizingMask = [.width, .height]
                pane.addSubview(document)
                split.setFrameSize(CGSize(width: 976, height: 855))
                precondition(pane.frame == split.bounds)
                let expected = initial == .zero ? CGSize(width: 1616, height: 1335) : CGSize(width: 976, height: 855)
                precondition(document.frame.size == expected)
                split.adjustSubviews()
                precondition(pane.frame == split.bounds && document.frame.size == expected)
            }
        }
        for hidden in [false, true] {
            let split = NSSplitView(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
            split.bounds.origin = CGPoint(x: 5, y: 7)
            let pane = NSView(frame: .zero)
            pane.isHidden = hidden
            split.addSubview(pane)
            var events: [String] = []
            let center = NotificationCenter.default
            let will = center.addObserver(forName: NSSplitView.willResizeSubviewsNotification, object: split, queue: nil) { _ in events.append("will") }
            let did = center.addObserver(forName: NSSplitView.didResizeSubviewsNotification, object: split, queue: nil) { _ in events.append("did") }
            split.adjustSubviews()
            precondition(pane.frame == (hidden ? .zero : split.bounds))
            precondition(events.isEmpty)
            events.removeAll()
            split.adjustSubviews()
            precondition(events.isEmpty)
            center.removeObserver(will)
            center.removeObserver(did)
        }
        fputs("SINGLE SPLIT PASS\n", stderr)
    }
}
