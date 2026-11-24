@testable import SwiftUI
import AppKit

final class AdjustmentOwner {
    var directions: [Int] = []
}

func checkDirectionLayout() {
    precondition(MemoryLayout<AccessibilityAdjustmentDirection>.size == 1)
    precondition(MemoryLayout<AccessibilityAdjustmentDirection>.stride == 1)
    precondition(MemoryLayout<AccessibilityAdjustmentDirection>.alignment == 1)
    var increment = AccessibilityAdjustmentDirection.increment
    var decrement = AccessibilityAdjustmentDirection.decrement
    withUnsafeBytes(of: &increment) { precondition($0[0] == 0) }
    withUnsafeBytes(of: &decrement) { precondition($0[0] == 1) }
    precondition(increment == .increment && increment != decrement)
    precondition(Set([increment,decrement,increment]).count == 2)
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("ACCESSIBILITY ADJUSTABLE ENTER\n",stderr)
        checkDirectionLayout()
        weak var released: AdjustmentOwner?
        autoreleasepool {
            let owner = AdjustmentOwner()
            released = owner
            let initial: ModifiedContent<Text,AccessibilityAttachmentModifier> = Text(verbatim: "adjustable").accessibilityAdjustableAction { [owner] direction in
                switch direction {
                case .increment: owner.directions.append(1)
                case .decrement: owner.directions.append(-1)
                @unknown default: preconditionFailure("unexpected adjustment direction")
                }
            }
            let hidden = initial.accessibilityHidden(true)
            let replacement: ModifiedContent<Text,AccessibilityAttachmentModifier> = hidden.accessibilityAdjustableAction { [owner] direction in
                switch direction {
                case .increment: owner.directions.append(2)
                case .decrement: owner.directions.append(-2)
                @unknown default: preconditionFailure("unexpected adjustment direction")
                }
            }
            let copies = [replacement,replacement]
            precondition(Mirror(reflecting: copies[0].modifier).children.contains { $0.label == "adjustableAction" })
            let action = copies[0].modifier.adjustableAction
            precondition(action != nil)
            action?(.increment)
            action?(.decrement)
            precondition(owner.directions == [2,-2],"replacement callback delivers both directions")
            precondition(copies[0].modifier.hidden == true,"preserve other attachment fields")
            precondition(copies[0].content.content == "adjustable","copied child remains valid")
            let host = NSHostingController(rootView: copies[1])
            host.view.layoutSubtreeIfNeeded()
            precondition(owner.directions == [2,-2],"mount does not fabricate accessibility events")
            precondition(released === owner)
            fputs("ACCESSIBILITY ADJUSTABLE MOUNT PASS\n",stderr)
        }
        precondition(released == nil,"adjustment callback cleanup")
        fputs("ACCESSIBILITY ADJUSTABLE PASS\n",stderr)
        fflush(stderr)
    }
}
