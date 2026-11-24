import AppKit
import SwiftUI

private enum First {}
private enum Second {}
private final class Lifetime {}
private final class Counts {
    var made = 0
    var updates = 0
    var dismantled = 0
    weak var latestController: NSViewController?
    weak var latestLifetime: Lifetime?
}
private final class Coordinator {
    let counts: Counts
    let lifetime = Lifetime()
    init(_ counts: Counts) { self.counts = counts; counts.latestLifetime = lifetime }
}
@MainActor private final class TaggedController<Tag>: NSViewController {}
private struct Child<Tag>: NSViewControllerRepresentable {
    let counts: Counts
    let text: String
    func makeCoordinator() -> Coordinator { Coordinator(counts) }
    func makeNSViewController(context: Context) -> TaggedController<Tag> {
        counts.made += 1
        let controller = TaggedController<Tag>()
        controller.view = NSTextField(labelWithString: text)
        counts.latestController = controller
        return controller
    }
    func updateNSViewController(_ controller: TaggedController<Tag>, context: Context) {
        counts.updates += 1
        (controller.view as! NSTextField).stringValue = text
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: TaggedController<Tag>, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 100, height: proposal.height ?? 40)
    }
    static func dismantleNSViewController(_ controller: TaggedController<Tag>, coordinator: Coordinator) {
        coordinator.counts.dismantled += 1
    }
}

@main private struct Main {
    @MainActor static func main() {
        fputs("HOST ROOT UPDATE ENTER\n", stderr)
        fflush(stderr)
        _ = NSApplication.shared
        let first = Counts(), second = Counts()
        func a(_ text: String) -> AnyView { AnyView(Child<First>(counts: first, text: text)) }
        func b(_ text: String) -> AnyView { AnyView(Child<Second>(counts: second, text: text)) }
        let empty = AnyView(EmptyView())
        var host: NSHostingController? = NSHostingController(rootView: empty)
        host!.rootView = a("unloaded first")
        host!.rootView = b("unloaded second")
        precondition(first.made == 0 && second.made == 0)
        let container = host!.view
        container.frame = CGRect(x: 0, y: 0, width: 360, height: 240)
        func settle() {
            container.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        settle()
        precondition(first.made == 0 && second.made == 1)
        weak var old = second.latestController
        weak var oldLifetime = second.latestLifetime
        let secondField = old!.view as! NSTextField
        host!.rootView = b("updated second")
        settle()
        precondition(second.latestController === old && second.made == 1)
        precondition(secondField.stringValue == "updated second")
        host!.rootView = a("mounted first")
        settle()
        precondition(host!.view === container && first.made == 1 && second.dismantled == 1)
        precondition(secondField.superview == nil && old?.parent == nil && oldLifetime == nil)
        let firstField = first.latestController!.view as! NSTextField
        precondition(firstField.stringValue == "mounted first")
        let childFrame = firstField.convert(firstField.bounds, to: container)
        // Native NSTextField has a two-point horizontal alignment inset.
        precondition(childFrame.midX == container.bounds.midX && childFrame.height == container.bounds.height)
        precondition(childFrame.width >= container.bounds.width && childFrame.width <= container.bounds.width + 4)
        precondition(container.bounds.size == CGSize(width: 360, height: 240))
        host!.rootView = empty
        settle()
        precondition(first.dismantled == 1 && firstField.superview == nil)
        precondition(first.latestController?.parent == nil)
        host!.rootView = a("remounted first")
        settle()
        precondition(first.made == 2 && host!.view === container)
        precondition((first.latestController!.view as! NSTextField).stringValue == "remounted first")
        host!.rootView = empty
        settle()
        precondition(first.dismantled == 2)
        host = nil
        settle()
        precondition(first.dismantled == 2 && second.dismantled == 1)
        let initiallyEmptyCounts = Counts()
        let initiallyEmptyHost = NSHostingController(rootView: empty)
        let emptyContainer = initiallyEmptyHost.view
        emptyContainer.frame = CGRect(x: 0, y: 0, width: 360, height: 240)
        precondition(initiallyEmptyCounts.made == 0)
        initiallyEmptyHost.rootView = AnyView(Child<First>(counts: initiallyEmptyCounts, text: "after empty load"))
        emptyContainer.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        precondition(initiallyEmptyCounts.made == 1 && initiallyEmptyHost.view === emptyContainer)
        initiallyEmptyHost.rootView = empty
        emptyContainer.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        precondition(initiallyEmptyCounts.dismantled == 1)
        fputs("PASS HostRootUpdate lazy loading, same-type update, type replacement, empty transitions, container preservation and ARC\n", stderr)
    }
}
