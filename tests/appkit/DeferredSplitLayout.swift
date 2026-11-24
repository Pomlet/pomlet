import AppKit

final class Trace {
    var events: [String] = []
}

final class Split: NSSplitView {
    var trace: Trace?
    override var dividerThickness: CGFloat { 1 }
    override func layout() {
        trace?.events.append("split-before")
        super.layout()
        trace?.events.append("split-after")
    }
}

final class Pane: NSView {
    var trace: Trace?
    override func layout() {
        trace?.events.append("pane")
        super.layout()
    }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for vertical in [false, true] {
            let split = Split(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
            split.isVertical = vertical
            let trace = Trace()
            split.trace = trace
            let pane = Pane(frame: .zero)
            pane.trace = trace
            split.addSubview(pane)
            precondition(pane.frame == .zero, "insertion does not synchronously adjust")
            precondition(split.needsLayout)
            split.layoutSubtreeIfNeeded()
            precondition(pane.frame == split.bounds)
            precondition(!split.needsLayout)
            precondition(trace.events == ["split-before", "split-after", "pane"])

            let later = NSView(frame: .zero)
            split.addSubview(later)
            precondition(later.frame == .zero && !split.needsLayout)
            split.adjustSubviews()
            precondition(later.frame.width.isFinite && later.frame.height.isFinite)

            let zero = Split(frame: .zero)
            zero.isVertical = vertical
            let zeroPanes = (0..<2).map { _ in NSView(frame: .zero) }
            zeroPanes.forEach { zero.addSubview($0) }
            precondition(zeroPanes.allSatisfy { $0.frame == .zero })
            zero.layoutSubtreeIfNeeded()
            precondition(zeroPanes.allSatisfy { $0.frame == .zero })
            zero.setFrameSize(CGSize(width: 976, height: 855))
            zero.layoutSubtreeIfNeeded()
            precondition(zeroPanes.allSatisfy { $0.frame.width.isFinite && $0.frame.height.isFinite })
        }
        fputs("DEFERRED SPLIT PASS\n", stderr)
    }
}
