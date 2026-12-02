import AppKit
import SwiftUI

private final class ButtonOwner { var calls = 0 }

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var released: ButtonOwner?
        autoreleasepool {
            func construct() -> (Button<Text>, Button<Text>) {
                let owner = ButtonOwner()
                released = owner
                let key: LocalizedStringKey = "Typed localized button"
                let typed: Button<Text> = Button(key, action: { [owner] in owner.calls += 1 })
                let literal: Button<Text> = Button("Literal localized button", action: { [owner] in owner.calls += 10 })
                return (typed, literal)
            }
            let original = construct()
            precondition(released != nil && MemoryLayout<Button<Text>>.size > 0)
            let copies = [original, original]
            precondition(released!.calls == 0)
            let host = NSHostingController(rootView: VStack {
                copies[1].0
                copies[1].1
            })
            host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 100)
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            precondition(released!.calls == 0, "constructors, copies and mounting do not invoke actions")
            @MainActor func buttons(_ view: NSView) -> [NSButton] {
                (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(buttons)
            }
            let controls = buttons(host.view)
            #if POMLET_DARLING
            precondition(controls.count == 2, "both localized buttons mount genuine NSButtons")
            @MainActor func labels(_ view: NSView) -> [String] {
                (view as? NSTextField).map { [$0.stringValue] } ?? view.subviews.flatMap(labels)
            }
            precondition(labels(controls[0]).contains("Typed localized button"))
            precondition(labels(controls[1]).contains("Literal localized button"))
            controls[0].performClick(nil)
            controls[1].performClick(nil)
            precondition(released!.calls == 11)
            fputs("Localized Button SDK native NSButton dispatch: PASS\n", stderr)
            #else
            if controls.count == 2 {
                precondition(controls[0].title == "Typed localized button")
                precondition(controls[1].title == "Literal localized button")
                controls[0].performClick(nil)
                controls[1].performClick(nil)
                precondition(released!.calls == 11)
                fputs("Localized Button SDK native NSButton dispatch: PASS\n", stderr)
            } else {
                fputs("Localized Button SDK: native SwiftUI exposes no two NSButton descendants; dispatch not measured\n", stderr)
            }
            #endif
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(released == nil, "localized Button copies and host release callbacks")
        fputs("Localized Button SDK typed key, literal overload, metadata, copies, host and callback ARC: PASS\n", stderr)
        fflush(stderr)
    }
}
