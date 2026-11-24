import AppKit
import SwiftUI

private final class ActionOwner { var calls = 0 }

private struct NativeChild: NSViewControllerRepresentable {
    let label: String

    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        let view = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 24))
        view.isEditable = false
        view.isSelectable = false
        view.stringValue = label
        controller.view = view
        return controller
    }

    func updateNSViewController(_ controller: NSViewController, context: Context) {
        (controller.view as! NSTextField).stringValue = label
    }
}

private final class MeasurementCounts {
    var made = 0
    weak var view: NSView?
}
private struct MeasuredChild: NSViewRepresentable {
    let counts: MeasurementCounts
    let height: CGFloat
    func makeNSView(context: Context) -> NSView {
        counts.made += 1
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 90, height: height))
        counts.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 90, height: height)
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var builderCalls = 0
        weak var originalOwner: ActionOwner?
        weak var updatedOwner: ActionOwner?
        autoreleasepool {
            func content(_ label: String) -> some View {
                let owner = ActionOwner()
                if label == "Initial child" { originalOwner = owner }
                else { updatedOwner = owner }
                return NativeChild(label: label).accessibilityActions {
                    let _ = { builderCalls += 1 }()
                    ForEach(["First", "Second"], id: \.self) { name in
                        Button(action: { [owner] in owner.calls += 1 }) {
                            Text(verbatim: name)
                        }
                    }
                }
            }
            let original = content("Initial child")
            precondition(builderCalls == 1 && originalOwner != nil)
            func checkBody<V: View>(_ view: V) { precondition(V.Body.self == Never.self) }
            checkBody(original)
            let copies = [original, original]
            precondition(builderCalls == 1)
            let host = NSHostingController(rootView: copies[1])
            host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 60)
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            @MainActor func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            @MainActor func buttons(_ view: NSView) -> [NSButton] {
                (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(buttons)
            }
            let first = fields(host.view)
            precondition(first.count == 1 && first[0].stringValue == "Initial child")
            precondition(buttons(host.view).isEmpty, "accessibility representation is not visible button content")
            precondition(builderCalls == 1 && originalOwner!.calls == 0)
            host.rootView = copies[0]
            host.view.layoutSubtreeIfNeeded()
            precondition(builderCalls == 1 && fields(host.view).first === first[0])
            host.rootView = content("Updated child")
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            precondition(builderCalls == 2 && originalOwner != nil && updatedOwner != nil)
            precondition(fields(host.view).count == 1 && fields(host.view).first === first[0])
            precondition(first[0].stringValue == "Updated child" && buttons(host.view).isEmpty)
            precondition(originalOwner!.calls == 0 && updatedOwner!.calls == 0)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(originalOwner == nil && updatedOwner == nil)
        precondition(builderCalls == 2)
        let measured = MeasurementCounts()
        var calls = 0
        func sized(_ height: CGFloat) -> some View {
            MeasuredChild(counts: measured, height: height)
                .accessibilityActions { Button("Measured action") { calls += 1 } }
                .frame(width: 200)
        }
        let measuredHost = NSHostingController(rootView: sized(17))
        measuredHost.view.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
        measuredHost.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        let measuredView = measured.view!
        precondition(measured.made == 1 && measuredView.frame.size == CGSize(width: 200, height: 17))
        measuredHost.rootView = sized(29)
        measuredHost.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(measured.made == 1 && measured.view === measuredView)
        precondition(measuredView.frame.size == CGSize(width: 200, height: 29))
        fputs("AccessibilityActions measurement 17->29 identity PASS\n", stderr)
        fputs("Accessibility actions SDK constructor, ForEach copy, builder timing, child identity and callback ARC: PASS\n", stderr)
        fflush(stderr)
    }
}
