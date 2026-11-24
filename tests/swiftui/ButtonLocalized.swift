@testable import SwiftUI
import AppKit
private final class Owner { var calls = 0 }
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let key: LocalizedStringKey = "Localized action"
            let button = Button(key) { [owner] in owner.calls += 1 }
            assert(button.label == Text(key))
            let literal: Button<Text> = Button("Literal action") { [owner] in owner.calls += 10 }
            assert(literal.label == Text(LocalizedStringKey("Literal action")))
            let copies = [button, button]
            let host = NSHostingController(rootView: copies[1])
            host.view.frame = CGRect(x: 0, y: 0, width: 180, height: 40)
            host.view.layoutSubtreeIfNeeded()
            @MainActor func find(_ view: NSView) -> NSButton? {
                if let button = view as? NSButton { return button }
                for child in view.subviews { if let found = find(child) { return found } }
                return nil
            }
            let native = find(host.view)!
            @MainActor func labels(_ view: NSView) -> [String] {
                (view as? NSTextField).map { [$0.stringValue] } ?? view.subviews.flatMap(labels)
            }
            assert(labels(native) == [button.label.content] && owner.calls == 0)
            native.performClick(nil)
            assert(owner.calls == 1)
            host.rootView = literal
            host.view.layoutSubtreeIfNeeded()
            find(host.view)!.performClick(nil)
            assert(owner.calls == 11)
            assert(released != nil)
        }
        assert(released == nil)
        fputs("Button localized owned PASS labels copies native click ARC\n", stderr)
    }
}
