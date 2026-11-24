import AppKit
import SwiftUI

private final class InteractionOwner { var calls = 0 }

private struct NativeChild: NSViewControllerRepresentable {
    let label: String

    func makeNSViewController(context: Context) -> NSViewController {
        let view = NSTextField(frame: NSRect(x: 0, y: 0, width: 120, height: 24))
        view.isEditable = false
        view.isSelectable = false
        view.stringValue = label
        let controller = NSViewController()
        controller.view = view
        return controller
    }

    func updateNSViewController(_ controller: NSViewController, context: Context) {
        (controller.view as! NSTextField).stringValue = label
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var originalOwner: InteractionOwner?
        weak var updatedOwner: InteractionOwner?
        autoreleasepool {
            func content(_ label: String) -> some View {
                let owner = InteractionOwner()
                if label == "Initial child" { originalOwner = owner }
                else { updatedOwner = owner }
                return VStack {
                    Group { NativeChild(label: label) }
                        .accessibilityValue(String("Spoken value"))
                        .accessibilityRemoveTraits(.isHeader)
                    NativeChild(label: "Sibling child")
                        .accessibilityRespondsToUserInteraction(false)
                        .accessibilityIdentifier("sibling-id")
                        .accessibilityLabel(String("Spoken sibling"))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityScrollAction { [owner] _ in owner.calls += 1 }
                        .accessibilityRespondsToUserInteraction()
                        .accessibilityRespondsToUserInteraction(false)
                }
            }
            let original = content("Initial child")
            let copies = [original, original]
            precondition(originalOwner != nil)
            let host = NSHostingController(rootView: copies[1])
            host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 100)
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            @MainActor func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            let initial = fields(host.view)
            precondition(initial.count == 2)
            precondition(initial[0].stringValue == "Initial child" && initial[1].stringValue == "Sibling child")
            precondition(originalOwner!.calls == 0 && (updatedOwner?.calls ?? 0) == 0)
            host.rootView = content("Updated child")
            precondition(originalOwner != nil && updatedOwner != nil, "both attachment generations retain callback owners")
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            let updated = fields(host.view)
            precondition(updated.count == 2)
            precondition(updated[0] === initial[0] && updated[1] === initial[1])
            precondition(updated[0].stringValue == "Updated child" && updated[1].stringValue == "Sibling child")
            precondition(originalOwner!.calls == 0 && (updatedOwner?.calls ?? 0) == 0)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(originalOwner == nil && updatedOwner == nil, "SDK tuple attachments release both callback owners")
        fputs("Accessibility responds interaction SDK tuple copy, native child identity, update and ARC: PASS; AX effects pending\n", stderr)
        fflush(stderr)
    }
}
