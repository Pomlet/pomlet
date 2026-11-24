import AppKit

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let container = NSView(frame: CGRect(x: 100, y: 80, width: 60, height: 40))
        let child = NSView(frame: CGRect(x: 0, y: -40, width: 120, height: 80))
        root.addSubview(container)
        container.addSubview(child)
        let window = NSWindow(contentRect: root.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = root

        precondition(root.visibleRect == root.bounds, "window limits root visibility")
        precondition(container.visibleRect == CGRect(x: -100, y: -80, width: 300, height: 200))
        precondition(child.visibleRect == CGRect(x: -100, y: -40, width: 300, height: 200))
        precondition(root.hitTest(CGPoint(x: 120, y: 100)) === child)
        precondition(root.hitTest(CGPoint(x: 200, y: 100)) !== child, "drawing overflow does not expand hit testing")

        container.clipsToBounds = true
        precondition(container.visibleRect == container.bounds, "clipping toggle refreshes cache")
        precondition(child.visibleRect == CGRect(x: 0, y: 40, width: 60, height: 40), "descendant visibility cache refreshed")
        container.clipsToBounds = false
        precondition(child.visibleRect == CGRect(x: -100, y: -40, width: 300, height: 200))
        container.setFrameOrigin(CGPoint(x: 110, y: 90))
        precondition(child.visibleRect == CGRect(x: -110, y: -50, width: 300, height: 200), "frame movement refreshes descendant visibility")
        container.setBoundsOrigin(CGPoint(x: 7, y: 11))
        precondition(child.visibleRect == CGRect(x: -103, y: -39, width: 300, height: 200), "bounds movement refreshes descendant visibility")

        container.isHidden = true
        precondition(child.visibleRect == .zero)
        container.isHidden = false
        precondition(child.visibleRect == CGRect(x: -103, y: -39, width: 300, height: 200))
        window.setContentSize(CGSize(width: 400, height: 250))
        precondition(child.visibleRect == CGRect(x: -103, y: -39, width: 400, height: 250), "window resize refreshes visibility")

        window.contentView = NSView(frame: root.bounds)
        let maximum = CGFloat.greatestFiniteMagnitude
        precondition(root.window == nil)
        precondition(root.visibleRect == CGRect(x: -maximum / 2, y: -maximum / 2, width: maximum, height: maximum), "detached unclipped root is unbounded")
        root.clipsToBounds = true
        precondition(root.visibleRect == root.bounds)
        fputs("VISIBLE RECT WINDOW CLIPS HIT BOUNDS CACHE UPDATES PASS\n", stderr)
    }
}
