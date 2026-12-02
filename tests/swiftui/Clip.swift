@testable import SwiftUI
import AppKit
private struct TestClip: Shape {
    var oval: Bool
    typealias AnimatableData = EmptyAnimatableData
    func path(in rect: CGRect) -> Path { oval ? Path(ellipseIn: rect) : Path(rect) }
    var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
}
@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_ClipEffect<Rectangle>>.size == 2)
        let host = NSHostingController(rootView: Color.blue.clipShape(TestClip(oval: true)))
        let clip = host.view.subviews[0]
        let child = clip.subviews[0]
        precondition(clip.hitTest(CGPoint(x: 2, y: 2)) != nil)
        precondition(clip.hitTest(CGPoint(x: 320, y: 240)) != nil)
        host.rootView = Color.red.clipShape(TestClip(oval: false))
        precondition(clip.subviews[0] === child && clip.hitTest(CGPoint(x: 2, y: 2)) != nil)
        host.rootView = Color.blue.clipShape(TestClip(oval: true))
        if ProcessInfo.processInfo.environment["POMLET_CLIP_WINDOW"] == "1" {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Pomlet ellipse clipping"
            window.contentView = host.view
            window.orderFront(nil)
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
            window.orderOut(nil)
            window.contentView = nil
        }
        print("Shape clipping frozen layout, preserved hit testing, shape updates and native child retention: PASS")
    }
}
