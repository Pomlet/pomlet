@testable import SwiftUI
import AppKit

@MainActor private final class Counts {
    var made = 0
    var dismantled = 0
    var lastProposal: ProposedViewSize?
    weak var child: NSViewController?
}

private struct MeasuredChild: NSViewControllerRepresentable {
    let counts: Counts
    let size: CGSize

    func makeCoordinator() -> Counts { counts }

    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let child = NSViewController()
        child.view = NSView(frame: CGRect(origin: .zero, size: size))
        counts.child = child
        return child
    }

    func updateNSViewController(_ child: NSViewController, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController child: NSViewController, context: Context) -> CGSize? {
        counts.lastProposal = proposal
        return size
    }

    static func dismantleNSViewController(_ child: NSViewController, coordinator: Counts) {
        coordinator.dismantled += 1
    }
}

@MainActor private func exercise<Wrapper: NativeTransparentContent>(
    _ initial: Wrapper, updated: Wrapper, counts: Counts,
    geometry: (Wrapper.NSViewControllerType, NSViewController) -> Void
) where Wrapper.Coordinator == Void {
    let context = Wrapper.Context(coordinator: ())
    var controller: Wrapper.NSViewControllerType? = initial.makeNSViewController(context: context)
    initial.updateNSViewController(controller!, context: context)
    let identity = ObjectIdentifier(counts.child!)
    for proposal in [ProposedViewSize(width: nil, height: nil),
                     ProposedViewSize(width: 0, height: 0),
                     ProposedViewSize(width: 580, height: 672),
                     ProposedViewSize(width: .infinity, height: nil)] {
        precondition(initial.sizeThatFits(proposal, nsViewController: controller!, context: context) == CGSize(width: 169, height: 30))
        precondition(counts.lastProposal!.width == proposal.width && counts.lastProposal!.height == proposal.height)
    }
    controller!.view.frame.size = CGSize(width: 169, height: 30)
    geometry(controller!, counts.child!)
    updated.updateNSViewController(controller!, context: context)
    precondition(ObjectIdentifier(counts.child!) == identity && counts.made == 1)
    precondition(updated.sizeThatFits(ProposedViewSize(width: nil, height: nil), nsViewController: controller!, context: context) == CGSize(width: 169, height: 44))
    let childView = counts.child!.view
    Wrapper.dismantleNSViewController(controller!, coordinator: ())
    precondition(childView.superview == nil && counts.child == nil && counts.dismantled == 1)
    controller = nil
}

@main private struct VisualEffectMeasurementOwned {
    @MainActor static func main() {
        _ = NSApplication.shared
        let offsetCounts = Counts()
        let offset = _OffsetEffect(offset: CGSize(width: 7, height: 9))
        exercise(NativeOffsetContent(content: MeasuredChild(counts: offsetCounts, size: CGSize(width: 169, height: 30)), effect: offset),
                 updated: NativeOffsetContent(content: MeasuredChild(counts: offsetCounts, size: CGSize(width: 169, height: 44)), effect: offset),
                 counts: offsetCounts) { controller, child in
            precondition(child.view.frame.origin == CGPoint(x: 7, y: controller.view.isFlipped ? 9 : -9))
            precondition(child.view.bounds.size == CGSize(width: 169, height: 30))
        }
        let scaleCounts = Counts()
        let scale = _ScaleEffect(scale: CGSize(width: 0.5, height: 0.5))
        exercise(NativeScaleContent(content: MeasuredChild(counts: scaleCounts, size: CGSize(width: 169, height: 30)), effect: scale),
                 updated: NativeScaleContent(content: MeasuredChild(counts: scaleCounts, size: CGSize(width: 169, height: 44)), effect: scale),
                 counts: scaleCounts) { _, child in
            precondition(child.view.bounds.size == CGSize(width: 169, height: 30))
            precondition(child.view.superview!.frame.size == CGSize(width: 84.5, height: 15))
        }
        print("VISUAL EFFECT MEASUREMENT OWNED PASS")
    }
}
