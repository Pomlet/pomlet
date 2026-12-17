import SwiftUI
import AppKit
import Darwin

// disabled(_:) clears isEnabled for the view and everything inside it; an enclosing disabled(true) wins over a
// nested disabled(false) (https://developer.apple.com/documentation/swiftui/view/disabled(_:)).

@MainActor private func buttons(_ view: NSView) -> [NSButton] {
    (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(buttons)
}

@MainActor private func enabled<V: View>(_ name: String, _ root: V) -> [Bool] {
    let host = NSHostingController(rootView: root)
    host.view.setFrameSize(CGSize(width: 300, height: 200))
    host.view.layoutSubtreeIfNeeded()
    let states = buttons(host.view).map(\.isEnabled)
    fputs("\(name): \(states)\n", stderr)
    return states
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var failed = false
        if enabled("plain", Button("Start", role: .cancel) {}) != [true] { failed = true }
        if enabled("disabled", Button("Start", role: .destructive) {}.disabled(true)) != [false] { failed = true }
        if enabled("not disabled", Button("Start") {}.disabled(false)) != [true] { failed = true }
        if enabled("outer wins", VStack { Button("Start") {}.disabled(false) }.disabled(true)) != [false] { failed = true }
        if enabled("toggle", Toggle("On", isOn: .constant(true)).disabled(true)).contains(true) { failed = true }
        precondition(!failed)
        print("BUTTON DISABLED PASS")
    }
}
