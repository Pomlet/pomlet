@testable import SwiftUI
import AppKit

private final class Counts {
    var made = 0
    var updated = 0
    var dismantled = 0
    weak var child: NSView?
}

@MainActor private final class IdealView: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 120, height: 80) }
}

private struct Child: NSViewControllerRepresentable {
    let counts: Counts
    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = IdealView(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
        counts.child = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) { counts.updated += 1 }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Counts) { coordinator.dismantled += 1 }
    func makeCoordinator() -> Counts { counts }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 120, height: proposal.height ?? 80)
    }
}

@main private struct Main {
    @MainActor static func main() {
        fputs("ASPECT RATIO ENTER\n", stderr)
        fflush(stderr)
        _ = NSApplication.shared
        precondition(MemoryLayout<ContentMode>.size == 1 && MemoryLayout<ContentMode>.alignment == 1)
        precondition(ContentMode.allCases == [.fit, .fill])
        precondition(MemoryLayout<_AspectRatioLayout>.size == 10 && MemoryLayout<_AspectRatioLayout>.stride == 16)
        var layout = _AspectRatioLayout(aspectRatio: 2, contentMode: .fill)
        layout.animatableData = .zero
        precondition(layout.aspectRatio == 2 && layout.contentMode == .fill)
        let counts = Counts()
        func content(_ ratio: CGFloat?, _ mode: ContentMode) -> some View {
            Child(counts: counts).aspectRatio(ratio, contentMode: mode)
        }
        var host: NSHostingController? = NSHostingController(rootView: content(2, .fit))
        let container = host!.view
        let child = counts.child!
        let expectedFit = CGRect(x: 0, y: 80, width: 640, height: 320)
        precondition(child.frame == expectedFit, "fit \(child.frame)")
        host!.rootView = content(2, .fill)
        precondition(counts.child === child && counts.made == 1)
        precondition(child.frame == CGRect(x: -160, y: 0, width: 960, height: 480))
        host!.rootView = content(0.5, .fit)
        precondition(child.frame == CGRect(x: 200, y: 0, width: 240, height: 480))
        host!.rootView = content(nil, .fit)
        precondition(abs(Double(child.frame.minY) - 80.0 / 3) < 0.001 && abs(Double(child.frame.height) - 1280.0 / 3) < 0.001, "inferred \(child.frame)")
        container.setFrameSize(CGSize(width: 300, height: 300))
        precondition(child.frame == CGRect(x: 0, y: 50, width: 300, height: 200))
        precondition(counts.child === child && counts.made == 1)
        let ratioView = Child(counts: counts).aspectRatio(CGSize(width: 6, height: 3), contentMode: .fit)
        let ratioHost = NSHostingController(rootView: ratioView)
        _ = ratioHost.view
        precondition(counts.child!.frame == expectedFit)
        _ = Child(counts: counts).scaledToFit()
        _ = Child(counts: counts).scaledToFill()
        host = nil
        precondition(counts.dismantled == 1)
        precondition(container.subviews.count == 1)
        fputs("PASS AspectRatioLayout metadata, fit/fill/portrait/inferred geometry, child identity and teardown\n", stderr)
    }
}
