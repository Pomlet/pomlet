@testable import SwiftUI
import AppKit

private final class InteractionOwner { var calls = 0 }

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var released: InteractionOwner?
        autoreleasepool {
            func attachment() -> ModifiedContent<Text, AccessibilityAttachmentModifier> {
                let owner = InteractionOwner()
                released = owner
                return ModifiedContent(content: Text(verbatim: "Visible child"), modifier: AccessibilityAttachmentModifier(children: .combine))
                    .accessibilityLabel(String("Spoken label"))
                    .accessibilityValue(String("Spoken value"))
                    .accessibilityIdentifier("interaction-id")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHidden(true)
                    .accessibilityScrollAction { [owner] _ in owner.calls += 1 }
                    .accessibilityAdjustableAction { [owner] _ in owner.calls += 10 }
            }
            let original = attachment()
            precondition(released != nil)
            precondition(original.modifier.respondsToUserInteraction == nil && original.modifier.hint == nil)
            precondition(original.modifier.focusBinding == nil)
            let disabled: ModifiedContent<Text, AccessibilityAttachmentModifier> = original.accessibilityRespondsToUserInteraction(false)
            let enabled: ModifiedContent<Text, AccessibilityAttachmentModifier> = disabled.accessibilityRespondsToUserInteraction()
            let disabledAgain: ModifiedContent<Text, AccessibilityAttachmentModifier> = enabled.accessibilityRespondsToUserInteraction(false)
            let freshDefault: ModifiedContent<Text, AccessibilityAttachmentModifier> = Text(verbatim: "Default child").accessibilityRespondsToUserInteraction()
            let freshFalse: ModifiedContent<Text, AccessibilityAttachmentModifier> = Text(verbatim: "False child").accessibilityRespondsToUserInteraction(false)
            precondition(freshDefault.modifier.respondsToUserInteraction == true)
            precondition(freshFalse.modifier.respondsToUserInteraction == false)
            let copies = [disabled, enabled, disabledAgain]
            for (index, copy) in copies.enumerated() {
                precondition(copy.modifier.respondsToUserInteraction == (index == 1))
                precondition(copy.modifier.children == original.modifier.children)
                precondition(copy.modifier.hidden == true)
                precondition(copy.modifier.label?.content == "Spoken label")
                precondition(copy.modifier.value?.content == "Spoken value")
                precondition(copy.modifier.identifier == "interaction-id")
                precondition(copy.modifier.addedTraits.contains(.isHeader))
                precondition(copy.content.content == "Visible child")
            }
            copies[2].modifier.scrollAction?(.top)
            copies[2].modifier.adjustableAction?(.increment)
            precondition(released!.calls == 11)
            @MainActor func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            let host = NSHostingController(rootView: copies[0])
            let native = fields(host.view).first!
            precondition(native.stringValue == "Visible child")
            host.rootView = copies[1]
            host.view.layoutSubtreeIfNeeded()
            precondition(fields(host.view).first === native)
            precondition(released!.calls == 11, "mount does not manufacture accessibility events")
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil, "attachment copies release callback owners")
        fputs("Accessibility responds interaction owned constructors, coalescing, preserved fields, ARC and native content: PASS; AX effects pending\n", stderr)
        fflush(stderr)
    }
}
