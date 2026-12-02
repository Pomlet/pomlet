@testable import SwiftUI
import Foundation

@main private struct ProbeMain {
    static func main() {
        let base = Text("A").accessibilityHint(Text("hint"))
        let chained: ModifiedContent<Text, AccessibilityAttachmentModifier> = base
            .accessibility(hint: Text("again"))
            .accessibility(value: Text("value"))
            .accessibilityAction(.escape) {}
            .accessibilityHeading(.h2)
            .accessibilityInputLabels(["a", "b"])
            .accessibilitySortPriority(1)
        precondition(chained.content.content == "A")
        let labelled = Text("B").accessibilityLabel(Text("label")).accessibility(addTraits: .isButton)
        precondition(labelled.content.content.content == "B")
        let valued: ModifiedContent<Text, AccessibilityAttachmentModifier> = Text("C").accessibilityValue(Text("v")).accessibilitySortPriority(0)
        precondition(valued.content.content == "C")
        precondition(AccessibilityActionKind.default != .escape && AccessibilityActionKind(named: Text("x")) == AccessibilityActionKind(named: Text("x")))
        var environment = EnvironmentValues()
        precondition(environment.layoutDirection == .leftToRight)
        environment.layoutDirection = .rightToLeft
        precondition(environment.layoutDirection == .rightToLeft)
        print("Text accessibility modifiers chain on their content and layout direction round-trips: PASS")
    }
}
