import SwiftUI
import AppKit

// onCommand(_:perform:) performs its action when the selector travels up the responder chain from the
// modified view's content; with a nil action the command is not handled there.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private func field<V: View>(_ root: V) -> (NSHostingController<V>, NSTextField) {
    let host = NSHostingController(rootView: root)
    host.view.frame = NSRect(x: 0, y: 0, width: 200, height: 100)
    host.view.layoutSubtreeIfNeeded()
    return (host, views(NSTextField.self, in: host.view)[0])
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let command = Selector(("pomletTestCommand:"))
        let other = Selector(("pomletOtherCommand:"))
        var performed = 0

        let (host, text) = field(Text("Start").onCommand(command) { performed += 1 })
        precondition(text.tryToPerform(command, with: nil))
        precondition(performed == 1)
        precondition(!text.tryToPerform(other, with: nil))

        let (disabledHost, disabled) = field(Text("Start").onCommand(command, perform: nil))
        precondition(!disabled.tryToPerform(command, with: nil))
        precondition(performed == 1)
        withExtendedLifetime((host, disabledHost)) {}
        print("onCommand through the responder chain: PASS")
    }
}
