import SwiftUI
import AppKit

// Anchor preferences keep their content, an overlay built from a preference value shows the key's default value
// over its content, and a preferred color scheme keeps its content.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func texts<Content: View>(_ content: Content) -> [String] {
    let host = NSHostingController(rootView: content)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    host.view.layoutSubtreeIfNeeded()
    return views(NSTextField.self, in: host.view).map(\.stringValue)
}

private struct BoundsKey: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        let marked = Text("marked").anchorPreference(key: BoundsKey.self, value: .bounds) { [$0] }
        precondition(texts(marked) == ["marked"], "an anchor preference keeps its content")

        let overlaid = Text("base").overlayPreferenceValue(BoundsKey.self) { anchors in
            Text("anchors \(anchors.count)")
        }
        precondition(Set(texts(overlaid)) == ["base", "anchors 0"], "the overlay shows the default value")

        precondition(texts(Text("schemed").preferredColorScheme(.dark)) == ["schemed"])
        print("PASS")
    }
}
