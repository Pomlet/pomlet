import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let plain = Text.LineStyle.single
        precondition(plain == Text.LineStyle())
        let colored = Text.LineStyle(pattern: .dashDot, color: .red)
        let copied: [Text.LineStyle?] = [nil, plain, colored, colored]
        precondition(copied[0] == nil && copied[2] == copied[3] && copied[1] != copied[2])
        precondition(Set([plain, colored]).count == 2)
        for pattern in [Text.LineStyle.Pattern.solid, .dot, .dash, .dashDot, .dashDotDot] {
            let owned = [Text.LineStyle(pattern: pattern, color: .blue), Text.LineStyle(pattern: pattern, color: .blue)]
            precondition(owned[0] == owned[1])
        }
        func content(_ value: String, active: Bool) -> Text {
            Text(verbatim: value).underline(active, color: .red).strikethrough(active, color: .blue)
        }
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let originals = [content("Decorated text", active: true), content("Decorated text", active: true)]
        let host = NSHostingController(rootView: originals[1])
        let label = fields(host.view).first!
        precondition(label.stringValue == "Decorated text")
        host.rootView = content("Updated decorated text", active: false)
        precondition(fields(host.view).first === label && label.stringValue == "Updated decorated text")
        precondition(EnvironmentValues().isEnabled)
        _ = Image(systemName: "chevron.down")
        fputs("Text.LineStyle SDK optional metadata, construction/equality/hash, owned color copies and text decoration updates: PASS; native line drawing pending\n", stderr)
        fflush(stderr)
    }
}
