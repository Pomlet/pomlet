@testable import SwiftUI
import AppKit

private final class ActionOwner { var calls: [String] = [] }
@MainActor private final class ChildController: NSViewController {
    override func loadView() { view = NSView(frame: NSRect(x: 0, y: 0, width: 80, height: 40)) }
}
private struct Child: NSViewControllerRepresentable {
    let baseline: NSAccessibilityCustomAction
    func makeNSViewController(context: Context) -> ChildController {
        let controller = ChildController()
        controller.view.setAccessibilityCustomActions([baseline])
        return controller
    }
    func updateNSViewController(_ controller: ChildController, context: Context) {}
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
        weak var released: ActionOwner?
        var builders = 0
        autoreleasepool {
            let baseline = NSAccessibilityCustomAction(name: "Existing") { true }
            var owner: ActionOwner? = ActionOwner()
            released = owner
            var original: AnyView? = AnyView(Child(baseline: baseline).accessibilityActions {
                builders += 1
                return ForEach(["First", "Second"], id: \.self) { [captured = owner!] value in
                    Button(value) { [captured] in captured.calls.append(value) }
                }
            })
            assert(builders == 1)
            var copies: [AnyView] = [original!, original!]
            original = nil
            owner = nil
            assert(released != nil)
            let host = NSHostingController(rootView: copies[0])
            host.view.frame = NSRect(x: 0, y: 0, width: 80, height: 40)
            host.view.layoutSubtreeIfNeeded()
            @MainActor func find(_ view: NSView) -> NSView? {
                if view.accessibilityCustomActions()?.count == 3 { return view }
                for child in view.subviews { if let result = find(child) { return result } }
                return nil
            }
            let child = find(host.view)!
            assert(child.accessibilityCustomActions()!.map { $0.name } == ["Existing", "First", "Second"])
            assert(child.subviews.isEmpty)
            assert(released!.calls.isEmpty)
            autoreleasepool {
                assert(child.accessibilityCustomActions()![1].handler!())
                assert(child.accessibilityCustomActions()![2].handler!())
            }
            assert(released!.calls == ["First", "Second"])
            host.rootView = copies[1]
            host.view.layoutSubtreeIfNeeded()
            assert(builders == 1)
            assert(child.accessibilityCustomActions()!.count == 3)
            copies.removeAll()
            host.rootView = AnyView(EmptyView())
            host.view.layoutSubtreeIfNeeded()
            assert(child.accessibilityCustomActions()!.count == 1)
            assert(child.accessibilityCustomActions()![0] === baseline)
        }
        assert(released == nil)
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
        precondition(measuredView.accessibilityCustomActions()!.count == 1)
        precondition(measuredView.accessibilityCustomActions()![0].handler!())
        precondition(calls == 1)
        fputs("AccessibilityActions measurement 17->29 identity PASS\n", stderr)
        print("AccessibilityActions owned PASS constructor copy ForEach callbacks ARC teardown")
    }
}
