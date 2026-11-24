import AppKit
import SwiftUI
import Foundation

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("SWIFTUI ATTRIBUTES ENTER\n", stderr)
        fflush(stderr)
        var value = AttributedString("Grüße 👩🏽‍💻 e\u{301} مرحبا")
        value.swiftUI.font = .body
        value.swiftUI.foregroundColor = .blue
        value.swiftUI.backgroundColor = .red
        value.swiftUI.underlineStyle = .single
        value.swiftUI.strikethroughStyle = .single
        value.swiftUI.kern = 2
        value.swiftUI.tracking = 3
        value.swiftUI.baselineOffset = 4
        value.link = URL(string: "https://example.invalid/text")!
        let copied = value
        value.swiftUI.baselineOffset = 8
        precondition(copied.swiftUI.baselineOffset == 4 && value.swiftUI.baselineOffset == 8)
        precondition(String(copied.characters) == "Grüße 👩🏽‍💻 e\u{301} مرحبا")
        precondition(copied.runs.count == 1 && copied.runs.first!.baselineOffset == 4)
        precondition(copied.link == URL(string: "https://example.invalid/text")!)
        let text = Text(copied)
        var changed = copied
        changed.swiftUI.baselineOffset = 10
        precondition(text != Text(changed))
        precondition(text != Text(verbatim: String(copied.characters)))
        let copies = [text, text]
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let host = NSHostingController(rootView: copies[1])
        let label = fields(host.view).first!
        precondition(label.stringValue == String(copied.characters))
        host.rootView = Text(AttributedString("更新 🧑‍🚀"))
        precondition(fields(host.view).first === label && label.stringValue == "更新 🧑‍🚀")
        fputs("SwiftUI attributed scope keys, Unicode/runs/COW, Text owned copies and native root identity: PASS; per-run native styling pending\n", stderr)
        fflush(stderr)
    }
}
