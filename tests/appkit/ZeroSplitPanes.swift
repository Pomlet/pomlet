import AppKit

final class UnitDividerSplit: NSSplitView {
    override var dividerThickness: CGFloat { 1 }
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for vertical in [false, true] {
            for count in [2, 3, 4, 5] {
                let split = UnitDividerSplit(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
                split.isVertical = vertical
                split.bounds.origin = CGPoint(x: 5, y: 7)
                let panes = (0..<count).map { _ in NSView(frame: .zero) }
                panes.forEach { split.addSubview($0) }
                panes.forEach { $0.frame = .zero }
                split.adjustSubviews()
                let available: CGFloat = (vertical ? 640 : 480) - CGFloat(count - 1)
                let weightedCount = count > 2 ? count - 2 : count
                var previous: CGFloat = 0
                var position: CGFloat = vertical ? 5 : 7
                var index = 0
                for (paneIndex, pane) in panes.enumerated() {
                    let outer = count > 2 && (paneIndex == 0 || paneIndex == count - 1)
                    var size: CGFloat = 0
                    if !outer {
                        index += 1
                        let boundary = (Double(available) * Double(index) / Double(weightedCount)).rounded()
                        size = CGFloat(boundary) - previous
                        previous = CGFloat(boundary)
                    }
                    let expected = vertical ? CGRect(x: position, y: 7, width: size, height: 480) : CGRect(x: 5, y: position, width: 640, height: size)
                    precondition(pane.frame == expected, "zero-pane allocation matches native")
                    position += size + split.dividerThickness
                }
            }
            let hiddenSplit = UnitDividerSplit(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
            hiddenSplit.isVertical = vertical
            let hiddenPanes = (0..<3).map { _ in NSView(frame: .zero) }
            hiddenPanes[1].isHidden = true
            hiddenPanes.forEach { hiddenSplit.addSubview($0) }
            hiddenPanes.forEach { $0.frame = .zero }
            hiddenSplit.adjustSubviews()
            let half: CGFloat = vertical ? 319 : 239
            precondition(hiddenPanes[1].frame == .zero)
            precondition((vertical ? hiddenPanes[0].frame.width : hiddenPanes[0].frame.height) == half)
            precondition((vertical ? hiddenPanes[2].frame.width : hiddenPanes[2].frame.height) == half)
            precondition((vertical ? hiddenPanes[2].frame.minX : hiddenPanes[2].frame.minY) == half + 2)

            for extent in [CGFloat(0), 1, 2] {
                let tight = UnitDividerSplit(frame: CGRect(x: 0, y: 0, width: extent, height: extent))
                tight.isVertical = vertical
                let panes = (0..<3).map { _ in NSView(frame: .zero) }
                panes.forEach { tight.addSubview($0) }
                panes.forEach { $0.frame = .zero }
                tight.adjustSubviews()
                precondition(panes.allSatisfy { [$0.frame.minX, $0.frame.minY, $0.frame.width, $0.frame.height].allSatisfy { $0.isFinite } })
                tight.setFrameSize(CGSize(width: 640, height: 480))
                tight.adjustSubviews()
                precondition(panes.allSatisfy { $0.frame.width.isFinite && $0.frame.height.isFinite })
            }
        }
        fputs("ZERO SPLIT PASS\n", stderr)
    }
}
