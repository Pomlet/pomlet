@testable import SwiftUI
import AppKit

final class ScrollOwner {
    var edges: [Int8] = []
}

func attachmentField(_ modifier: AccessibilityAttachmentModifier, _ name: String) -> Any? {
    Mirror(reflecting: modifier).children.first { $0.label == name }?.value
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("ACCESSIBILITY SCROLL ENTER\n", stderr)
        weak var released: ScrollOwner?
        autoreleasepool {
            let owner = ScrollOwner()
            released = owner
            let base = ForEach(0..<8, id: \.self) { Text(verbatim: "row \($0)") }
            let initial: ModifiedContent<ForEach<Range<Int>,Int,Text>,AccessibilityAttachmentModifier> = base.accessibilityScrollAction { [owner] edge in
                owner.edges.append(edge.rawValue)
            }
            let hidden = initial.accessibilityHidden(true)
            let replacement: ModifiedContent<ForEach<Range<Int>,Int,Text>,AccessibilityAttachmentModifier> = hidden.accessibilityScrollAction { [owner] edge in
                owner.edges.append(edge.rawValue)
            }
            let copies = [replacement,replacement]
            precondition(Array(copies[0].content.data) == Array(0..<8))
            _ = copies[1].content.content(3)
            precondition(Mirror(reflecting: copies[0].modifier).children.contains { $0.label == "scrollAction" })
            let action = copies[0].modifier.scrollAction
            precondition(action != nil)
            action?(.leading)
            action?(.bottom)
            precondition(owner.edges.count == 2 && owner.edges[0] == Edge.leading.rawValue && owner.edges[1] == Edge.bottom.rawValue)
            let hiddenValue = copies[0].modifier.hidden
            precondition(hiddenValue == true,"specialized overload preserves other attachment fields")
            let host = NSHostingController(rootView: copies[1])
            host.view.layoutSubtreeIfNeeded()
            precondition(owner.edges.count == 2 && owner.edges[0] == Edge.leading.rawValue && owner.edges[1] == Edge.bottom.rawValue,"mount does not fabricate accessibility events")
            precondition(released === owner)
            fputs("ACCESSIBILITY SCROLL MOUNT PASS\n",stderr)
        }
        precondition(released == nil,"accessibility callback cleanup")
        fputs("ACCESSIBILITY SCROLL PASS\n",stderr)
        fflush(stderr)
    }
}
