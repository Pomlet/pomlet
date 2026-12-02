import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let hint: String = "Read more"
        let spoken: String = "Spoken label"
        let value = "Current value".dropFirst(3)
        func content(_ display: String) -> some View {
            Group { Text(verbatim: display) }
                .accessibilityHint(hint)
                .accessibilityIdentifier("identifier")
                .accessibilityHint(hint.dropFirst(5))
                .accessibilityLabel(spoken)
                .accessibilityValue(value)
        }
        let original = content("Visible label")
        let copies = [original, original]
        let host = NSHostingController(rootView: copies[1])
        let native = fields(host.view).first!
        precondition(native.stringValue == "Visible label")
        host.rootView = content("Updated visible label")
        precondition(fields(host.view).first === native && native.stringValue == "Updated visible label")
        let text = Text(verbatim: "Actual display").accessibilityLabel(spoken)
        let textCopies = [text, text]
        let textHost = NSHostingController(rootView: textCopies[0])
        precondition(fields(textHost.view).first!.stringValue == "Actual display")
        let raw: Group<Text> = Group { Text(verbatim: "Other visible label") }
        _ = NSHostingController(rootView: raw.accessibilityIdentifier("direct identifier")).view
        _ = NSHostingController(rootView: raw.accessibilityLabel(spoken)).view
        _ = NSHostingController(rootView: raw.accessibilityValue(value)).view
        let key: LocalizedStringKey = "Localized spoken label"
        let localized = NSHostingController(rootView: raw.accessibilityLabel(key))
        let legacy = NSHostingController(rootView: raw.accessibility(label: Text(verbatim: "Legacy spoken label")))
        precondition(fields(localized.view).first!.stringValue == "Other visible label" && fields(legacy.view).first!.stringValue == "Other visible label")
        fputs("Accessibility text SDK constructors, owned copies, native identity/updates and unchanged visible Text: PASS; AX effects pending\n", stderr)
        fflush(stderr)
    }
}
