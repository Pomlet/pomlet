import AppKit
import SwiftUI

private enum First {}
private enum Second {}
private final class Lifetime {}
private final class Counts {
    var made = 0
    var updates = 0
    var dismantled = 0
    var measured = 0
    var proposals: [ProposedViewSize] = []
    var fontPresent = false
    weak var view: NSView?
    weak var lifetime: Lifetime?
}
private final class Coordinator {
    let counts: Counts
    let lifetime = Lifetime()
    init(_ counts: Counts) { self.counts = counts; counts.lifetime = lifetime }
}
@MainActor private final class TaggedView<Tag>: NSView {
    let label = NSTextField(labelWithString: "")
    override init(frame: NSRect) { super.init(frame: frame); addSubview(label) }
    required init?(coder: NSCoder) { nil }
}
private struct Child<Tag>: NSViewRepresentable {
    let counts: Counts
    let text: String
    let idealHeight: CGFloat
    func makeCoordinator() -> Coordinator { Coordinator(counts) }
    func makeNSView(context: Context) -> TaggedView<Tag> {
        counts.made += 1
        counts.fontPresent = context.environment.font != nil
        let view = TaggedView<Tag>(frame: CGRect(x: 0, y: 0, width: 90, height: idealHeight))
        counts.view = view
        return view
    }
    func updateNSView(_ view: TaggedView<Tag>, context: Context) {
        precondition(context.coordinator.counts === counts)
        counts.updates += 1
        counts.fontPresent = context.environment.font != nil
        view.label.stringValue = text
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TaggedView<Tag>, context: Context) -> CGSize? {
        precondition(context.coordinator.counts === counts)
        counts.measured += 1
        counts.proposals.append(proposal)
        return CGSize(width: proposal.width ?? 90, height: idealHeight)
    }
    static func dismantleNSView(_ view: TaggedView<Tag>, coordinator: Coordinator) {
        coordinator.counts.dismantled += 1
    }
}

private struct Plain: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView(frame: CGRect(x: 0, y: 0, width: 10, height: 20)) }
    func updateNSView(_ view: NSView, context: Context) {}
}

@main private struct Main {
    @MainActor static func main() {
        fputs("NSVIEW REPRESENTABLE ENTER\n", stderr)
        fflush(stderr)
        _ = NSApplication.shared
        precondition(MemoryLayout<_ProposedSize>.size == 25 && MemoryLayout<_ProposedSize>.stride == 32)
        precondition(MemoryLayout<_LayoutTraits>.size == 48 && MemoryLayout<_LayoutTraits>.alignment == 8)
        let first = Counts(), second = Counts()
        func a(_ text: String) -> AnyView { AnyView(Child<First>(counts: first, text: text, idealHeight: 30)) }
        func b(_ text: String) -> AnyView { AnyView(Child<Second>(counts: second, text: text, idealHeight: 30)) }
        let empty = AnyView(EmptyView())
        let host = NSHostingController(rootView: a("initial"))
        host.rootView = a("before loading")
        precondition(first.made == 0)
        let container = host.view
        container.frame = CGRect(x: 0, y: 0, width: 360, height: 240)
        func settle() { container.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
        settle()
        let firstView = first.view as! TaggedView<First>
        precondition(first.made == 1 && firstView.label.stringValue == "before loading")
        host.rootView = a("updated")
        settle()
        precondition(first.view === firstView && first.made == 1 && firstView.label.stringValue == "updated")
        weak var oldLifetime = first.lifetime
        host.rootView = b("replacement")
        settle()
        precondition(first.dismantled == 1 && !firstView.isDescendant(of: container) && oldLifetime == nil)
        precondition(second.made == 1 && (second.view as! TaggedView<Second>).label.stringValue == "replacement")
        precondition(host.view === container)
        host.rootView = empty
        settle()
        precondition(second.dismantled == 1 && second.view.map { !$0.isDescendant(of: container) } ?? true)
        host.rootView = empty
        settle()
        precondition(second.dismantled == 1)

        let measured = Counts()
        func sized(_ text: String, _ height: CGFloat) -> some View {
            Child<First>(counts: measured, text: text, idealHeight: height).frame(width: 200)
        }
        let sizedHost = NSHostingController(rootView: sized("sized initial", 17))
        let sizedContainer = sizedHost.view
        sizedContainer.frame = CGRect(x: 0, y: 0, width: 360, height: 240)
        func settleSized() { sizedContainer.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
        settleSized()
        let measuredView = measured.view as! TaggedView<First>
        precondition(!measured.fontPresent && measured.measured > 0)
        precondition(measured.proposals.contains { $0.width == 200 })
        precondition(measuredView.frame.size == CGSize(width: 200, height: 17))
        sizedHost.rootView = sized("sized update", 29)
        settleSized()
        precondition(measured.view === measuredView && measured.made == 1)
        precondition(measuredView.label.stringValue == "sized update" && measuredView.frame.size == CGSize(width: 200, height: 29))
        let plainHost = NSHostingController(rootView: Plain())
        plainHost.view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        plainHost.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        precondition(!plainHost.view.subviews.isEmpty)
        fputs("PASS NSViewRepresentable make/update/identity/replacement/dismantle/ARC, environment and forwarded sizeThatFits\n", stderr)
        fflush(stderr)
    }
}
