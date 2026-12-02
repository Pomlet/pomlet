import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
private struct Inner: View {
    let value: String
    var body: some View { Text(verbatim: value) }
}
private struct Outer: View {
    let value: String
    var body: some View { Inner(value: value) }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let host = NSHostingController(rootView: Outer(value: "Nested body"))
        let label = fields(host.view).first!
        precondition(label.stringValue == "Nested body")
        host.rootView = Outer(value: "Updated body")
        precondition(fields(host.view).first === label && label.stringValue == "Updated body")
        let empty = NSHostingController(rootView: EmptyView())
        precondition(empty.view.subviews.isEmpty)
        let primitive = NSHostingController(rootView: Text(verbatim: "Never primitive"))
        precondition(fields(primitive.view).first!.stringValue == "Never primitive")
        fputs("Nested custom View bodies, native text identity/updates and safe EmptyView/Never primitives: PASS\n", stderr)
        fflush(stderr)
    }
}
