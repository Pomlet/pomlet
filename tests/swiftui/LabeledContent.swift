import SwiftUI
import AppKit

// LabeledContent shows its label before its content, the columns form style shows the form's row, a value
// TextField shows its value formatted and writes back the text it parses. onKeyPress with phases mounts.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func mount<Content: View>(_ content: Content) -> NSView {
    let host = NSHostingController(rootView: content)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    host.view.layoutSubtreeIfNeeded()
    return host.view
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        let labeled = mount(LabeledContent("Name") { Text("Value") })
        let fields = views(NSTextField.self, in: labeled).map { ($0.stringValue, $0.convert($0.bounds, to: labeled).minX) }
        let name = fields.first { $0.0 == "Name" }, value = fields.first { $0.0 == "Value" }
        precondition(name != nil && value != nil && name!.1 < value!.1, "label leads the content")

        let built = mount(LabeledContent(content: { Text("Content") }, label: { Text("Label") }))
        precondition(Set(views(NSTextField.self, in: built).map(\.stringValue)).isSuperset(of: ["Label", "Content"]))

        let form = mount(Form { Text(verbatim: "row") }.formStyle(.columns))
        precondition(views(NSTextField.self, in: form).map(\.stringValue) == ["row"], "the columns style shows the row")

        var count = 42
        let binding = Binding(get: { count }, set: { count = $0 })
        let editor = mount(TextField("Count", value: binding, format: .number))
        let editable = views(NSTextField.self, in: editor).filter(\.isEditable)
        precondition(editable.count == 1 && editable[0].stringValue == "42", "the value shows formatted")
        editable[0].stringValue = "7"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: editable[0])
        precondition(count == 7, "parsed text writes the value")
        editable[0].stringValue = "seven"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: editable[0])
        precondition(count == 7, "unparseable text keeps the value")

        _ = mount(Text("keys").onKeyPress(phases: .down) { _ in .handled })
        print("PASS")
    }
}
