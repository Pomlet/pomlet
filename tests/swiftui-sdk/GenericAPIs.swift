import AppKit
import SwiftUI

private struct Content: View {
    var body: some View { Group { Text(verbatim: "Generic APIs") } }
}

@main private struct Probe {
    static func bodyType<Value: View>(_: Value.Type) -> Any.Type { Value.Body.self }

    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(ColorScheme.light == .light && ColorScheme.light != .dark)
        _ = bodyType(Content.self)

        let group = Content().body
        let arbitraryModifier = group.modifier(42)
        precondition(arbitraryModifier.modifier == 42)

        let host = NSHostingController(rootView: group.modifier(_ScaleEffect(scale: CGSize(width: 1, height: 1))))
        func labels(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(labels)
        }
        precondition(labels(host.view).first?.stringValue == "Generic APIs")
        print("SDK ColorScheme equality, conditional Group constructor and unconstrained modifier: PASS")
    }
}
