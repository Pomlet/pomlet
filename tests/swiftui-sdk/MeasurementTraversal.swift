import AppKit
import SwiftUI

@MainActor private final class Counter {
    var calls = 0
    var height: CGFloat = 17
    weak var view: NSView?
}
private struct Leaf: NSViewControllerRepresentable {
    let counter: Counter
    let height: CGFloat
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 20, height: 17))
        controller.view = view
        counter.view = view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NSViewController, context: Context) -> CGSize? {
        counter.calls += 1
        return CGSize(width: 20, height: height)
    }
}
@MainActor private func nested(_ counter: Counter) -> AnyView {
    var content = AnyView(Leaf(counter: counter, height: counter.height))
    for level in 0..<8 {
        if level % 2 == 0 { content = AnyView(HStack(spacing: 0) { content }) }
        else { content = AnyView(VStack(spacing: 0) { content }) }
    }
    return content
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counter = Counter()
        let host = NSHostingController(rootView: nested(counter))
        host.view.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
        host.view.layoutSubtreeIfNeeded()
        let first = counter.view!
        precondition(first.frame.size == CGSize(width: 20, height: 17))
        counter.height = 29
        host.rootView = nested(counter)
        host.view.layoutSubtreeIfNeeded()
        precondition(counter.view === first)
        precondition(first.frame.size == CGSize(width: 20, height: 29))
        print("SDK MEASUREMENT NESTED REPRESENTABLE FRAME UPDATE IDENTITY PASS calls", counter.calls)
    }
}
