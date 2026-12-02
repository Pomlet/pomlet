import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
private struct AlignmentContent: View {
    @Environment(\.multilineTextAlignment) var alignment
    var body: some View { Text(verbatim: alignment == .leading ? "Leading environment" : "Other environment") }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var environment = EnvironmentValues()
        precondition(environment.multilineTextAlignment == .leading)
        let original = environment
        let keyPath = \EnvironmentValues.multilineTextAlignment
        environment[keyPath: keyPath] = .center
        precondition(environment.multilineTextAlignment == .center && original.multilineTextAlignment == .leading)
        var copy = environment
        copy[keyPath: keyPath] = .trailing
        precondition(copy.multilineTextAlignment == .trailing && environment.multilineTextAlignment == .center)
        func bodyType<Content: View>(_ type: Content.Type) -> Any.Type { Content.Body.self }
        _ = String(reflecting: bodyType(AlignmentContent.self))
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let host = NSHostingController(rootView: AlignmentContent())
        precondition(fields(host.view).first!.stringValue == "Leading environment")
        fputs("Environment multilineTextAlignment defaults, writable keypath, copy isolation and SDK View body environment lookup: PASS; native alignment propagation pending\n", stderr)
        fflush(stderr)
    }
}
