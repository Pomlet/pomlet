@testable import SwiftUI
import Foundation

@main private struct ProbeMain {
    static func main() {
        precondition(MemoryLayout<_HoverRegionModifier>.size == MemoryLayout<(Bool) -> Void>.size)
        var seen: [Bool] = []
        let hovered = Text("A").onHover { seen.append($0) }
        guard let modified = hovered as? ModifiedContent<Text, _HoverRegionModifier> else { preconditionFailure("onHover builds the hover region modifier") }
        precondition(modified.content.content == "A")
        modified.modifier.callback(true)
        modified.modifier.callback(false)
        precondition(seen == [true, false])
        print("onHover attaches a hover region modifier that reports its callback: PASS")
    }
}
