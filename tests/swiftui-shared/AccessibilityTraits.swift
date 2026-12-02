import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let traits: AccessibilityTraits = [.isButton, .isHeader, .isImage]
        precondition(traits.contains(.isButton) && traits.contains(.isHeader))
        precondition(traits.intersection([.isHeader, .isSelected]) == .isHeader)
        precondition(traits.union(.isSelected).contains(.isSelected))
        precondition(traits.symmetricDifference(.isHeader) == [.isButton, .isImage])
        let wordTraits: AccessibilityTraits = [.isStaticText, .allowsDirectInteraction, .causesPageTurn]
        precondition(wordTraits.contains(.isStaticText) && wordTraits.contains(.causesPageTurn))
        var partial = AccessibilityTraits.isButton
        let inserted = partial.insert([.isButton, .isHeader])
        precondition(inserted.inserted && inserted.memberAfterInsert == [.isButton, .isHeader])
        partial = .isButton
        precondition(partial.remove([.isButton, .isHeader]) == AccessibilityTraits() && partial.isEmpty)
        partial = .isButton
        precondition(partial.update(with: [.isButton, .isHeader]) == .isButton && partial == .isButton)
        func content(_ value: String) -> some View {
            Text(verbatim: value).accessibilityAddTraits(traits).accessibilityRemoveTraits(.isHeader).accessibilityAddTraits(wordTraits)
        }
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let host = NSHostingController(rootView: content("Traits"))
        let label = fields(host.view).first!
        precondition(label.stringValue == "Traits")
        host.rootView = content("Updated traits")
        precondition(fields(host.view).first === label && label.stringValue == "Updated traits")
        fputs("AccessibilityTraits SDK set operations, verified compound semantics and native content preservation: PASS; AX effects pending\n", stderr)
        fflush(stderr)
    }
}
