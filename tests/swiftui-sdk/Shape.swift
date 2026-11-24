import AppKit
import SwiftUI
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        let rect = CGRect(x: 2, y: 4, width: 80, height: 40)
        let shape = Rectangle()
        let path = shape.path(in: rect)
        precondition(MemoryLayout<Path>.size == 33 && path.boundingRect == rect && !path.isEmpty)
        precondition(path == Path(rect))
        precondition(shape.sizeThatFits(ProposedViewSize(width: 60, height: 30)) == CGSize(width: 60, height: 30))
        let host = NSHostingController(rootView: shape.fill(Color.blue))
        precondition(host.view.subviews.count == 1)
        host.rootView = shape.fill(Color.red)
        print("Apple SDK rectangle, shape conformance, path return layout and native fill ABI: PASS")
    }
}
