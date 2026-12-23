import SwiftUI
import AppKit

// Text selections compare by their ranges, a TextField with a selection binding edits its text, the inset list
// and table styles take alternating rows, a scroll position keeps the latest request, Toggle(sources:) is on when
// every source is and sets them all, a spatial tap keeps its count, and saturation mounts its content.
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

private final class Flag {
    var on: Bool
    init(_ on: Bool) { self.on = on }
    var binding: Binding<Bool> { Binding(get: { self.on }, set: { self.on = $0 }) }
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        let string = "selection"
        let range = string.startIndex..<string.index(string.startIndex, offsetBy: 3)
        precondition(TextSelection(range: range) == TextSelection(range: range))
        precondition(TextSelection(range: range) != TextSelection(range: range.lowerBound..<string.endIndex))
        precondition(!TextSelection(range: range).isInsertion)
        precondition(TextSelection(insertionPoint: string.startIndex).isInsertion)

        var text = "typed"
        var selection: TextSelection? = nil
        let field = mount(TextField("Prompt", text: Binding(get: { text }, set: { text = $0 }),
                                    selection: Binding(get: { selection }, set: { selection = $0 }), axis: .vertical))
        let editable = views(NSTextField.self, in: field).filter(\.isEditable)
        precondition(editable.count == 1 && editable[0].stringValue == "typed", "the field shows its text")
        editable[0].stringValue = "edited"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: editable[0])
        precondition(text == "edited", "the field writes its text")

        let list = mount(List { ForEach(["one", "two"], id: \.self) { Text(verbatim: $0) } }.listStyle(InsetListStyle(alternatesRowBackgrounds: true)))
        precondition(views(NSTextField.self, in: list).map(\.stringValue) == ["one", "two"], "the inset list shows its rows")
        let table = mount(Text(verbatim: "table").tableStyle(InsetTableStyle(alternatesRowBackgrounds: true)))
        precondition(views(NSTextField.self, in: table).map(\.stringValue) == ["table"])

        var position = ScrollPosition(idType: Int.self)
        precondition(position.y == nil && position.viewID == nil)
        position.scrollTo(y: 120)
        precondition(position.y == 120 && position.x == nil && position.point == nil)
        position.scrollTo(id: 7)
        precondition(position.viewID(type: Int.self) == 7 && position.y == nil)
        precondition(position == ScrollPosition(id: 7) && position != ScrollPosition(idType: Int.self, edge: .top))
        var bound = position
        _ = mount(Text(verbatim: "scrolled").scrollPosition(Binding(get: { bound }, set: { bound = $0 })))

        let flags = [Flag(true), Flag(false)]
        var toggle = Toggle("All", sources: flags, isOn: \.binding)
        let mixed = views(NSButton.self, in: mount(toggle))
        precondition(mixed.count == 1 && mixed[0].state == .off, "a source that is off keeps the toggle off")
        mixed[0].performClick(nil)
        precondition(flags.allSatisfy(\.on), "turning the toggle on sets every source")
        toggle = Toggle("All", sources: flags, isOn: \.binding)
        precondition(views(NSButton.self, in: mount(toggle)).first?.state == .on)

        let tap = SpatialTapGesture(count: 2, coordinateSpace: .global)
        precondition(tap.count == 2 && tap.coordinateSpace == .global)

        precondition(views(NSTextField.self, in: mount(Text(verbatim: "grey").saturation(0))).map(\.stringValue) == ["grey"])
        print("PASS")
    }
}
