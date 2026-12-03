import SwiftUI
import AppKit

private struct RecordingStyle: ToggleStyle {
    let seen: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        seen(configuration.isOn)
        configuration.isOn.toggle()
        return EmptyView()
    }
}

@MainActor private func controls<Control: NSView>(_ type: Control.Type, in view: NSView) -> [Control] {
    view.subviews.flatMap { ($0 as? Control).map { [$0] } ?? controls(type, in: $0) }
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared
        var value = false
        let isOn = Binding(get: { value }, set: { value = $0 })

        let checkbox = NSHostingController(rootView: Toggle("A", isOn: isOn))
        let buttons = controls(NSButton.self, in: checkbox.view)
        precondition(buttons.count == 1 && buttons[0].state == .off)
        buttons[0].performClick(nil)
        precondition(value)

        let switches = NSHostingController(rootView: Toggle(isOn: isOn) { EmptyView() }.toggleStyle(SwitchToggleStyle()))
        let control = controls(NSButton.self, in: switches.view)
        precondition(control.count == 1 && control[0].state == .on)

        var seen: [Bool] = []
        let styled = NSHostingController(rootView: VStack { Toggle("C", isOn: isOn) }.toggleStyle(RecordingStyle { seen.append($0) }))
        _ = styled.view
        precondition(seen == [true] && !value)

        print("Toggle styles, native controls and configuration bindings: PASS")
    }
}
