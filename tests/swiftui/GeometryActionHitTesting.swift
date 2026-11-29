import SwiftUI
import AppKit
import Darwin

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var reported: [CGFloat] = []
        let host = NSHostingController(rootView: Color.red
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { reported.append($0) }
            .allowsHitTesting(false))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentViewController = host
        host.view.setFrameSize(CGSize(width: 120, height: 40))
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        host.view.setFrameSize(CGSize(width: 80, height: 40))
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        fputs("reported \(reported)\n", stderr)
        precondition(reported.first == 120 && reported.last == 80, "geometry action")

        let hit = host.view.hitTest(CGPoint(x: 10, y: 10))
        fputs("hit \(String(describing: hit.map { type(of: $0) }))\n", stderr)
        precondition(hit === host.view || hit == nil, "hit testing passes through")

        precondition(String(reflecting: _AllowsHitTestingModifier.self) == "SwiftUI._AllowsHitTestingModifier")
        precondition(MemoryLayout<_GeometryActionModifier<CGFloat>>.size == 32)
        print("GEOMETRY ACTION HIT TESTING PASS")
    }
}
