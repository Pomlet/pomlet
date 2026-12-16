import SwiftUI
import AppKit

// The bordered, prominent and borderless PrimitiveButtonStyles host a button that triggers the action; only
// borderless drops the bezel.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

// Hosts stay alive so their buttons' targets do.
@MainActor private func button<V: View>(_ root: V) -> NSButton {
    let host = NSHostingController(rootView: root)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
    host.view.layoutSubtreeIfNeeded()
    return views(NSButton.self, in: host.view)[0]
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        var pressed = 0

        let bordered = button(Button("A") { pressed += 1 }.buttonStyle(.bordered))
        let prominent = button(Button("B") { pressed += 10 }.buttonStyle(.borderedProminent))
        let borderless = button(Button("C") { pressed += 100 }.buttonStyle(.borderless))
        precondition(bordered.isBordered && prominent.isBordered && !borderless.isBordered)

        for b in [bordered, prominent, borderless] { b.performClick(nil) }
        precondition(pressed == 111)
        print("bordered, prominent and borderless button styles: PASS")
    }
}
