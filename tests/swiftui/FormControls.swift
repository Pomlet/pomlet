import SwiftUI
import AppKit

private struct Columns: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: 100 * CGFloat(subviews.count), height: 30)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + 100 * CGFloat(index), y: bounds.minY),
                          proposal: ProposedViewSize(width: 100, height: 30))
        }
    }
}

private struct Row: Identifiable {
    let id: Int
    let name: String
}

@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private func mount<Content: View>(_ content: Content) -> NSHostingController<Content> {
    let host = NSHostingController(rootView: content)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    host.view.layoutSubtreeIfNeeded()
    return host
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        var choice = "b"
        let selection = Binding(get: { choice }, set: { choice = $0 })
        let menu = mount(Picker("Language", selection: selection) {
            TupleView((Text("A").tag("a"), Text("B").tag("b"), Text("C").tag("c")))
        })
        let popUps = views(NSPopUpButton.self, in: menu.view)
        precondition(popUps.count == 1 && popUps[0].itemTitles() == ["A", "B", "C"] && popUps[0].indexOfSelectedItem() == 1)
        popUps[0].selectItem(at: 2)
        popUps[0].sendAction(popUps[0].action, to: popUps[0].target)
        precondition(choice == "c")

        var number = 1
        let numbers = Binding(get: { number }, set: { number = $0 })
        let segmented = mount(Picker("", selection: numbers) { ForEach(0..<3) { Text("\($0)") } }.pickerStyle(SegmentedPickerStyle()))
        let segments = views(NSSegmentedControl.self, in: segmented.view)
        precondition(segments.count == 1 && segments[0].segmentCount == 3 && segments[0].selectedSegment == 1)
        segments[0].selectedSegment = 0
        segments[0].sendAction(segments[0].action, to: segments[0].target)
        precondition(number == 0)

        let columns = mount(Columns()({ TupleView((Text("left"), Text("right"))) }))
        let frames = views(NSTextField.self, in: columns.view).map { $0.convert($0.bounds, to: columns.view) }
        precondition(frames.count == 2 && frames.contains { $0.minX < 100 } && frames.contains { $0.minX >= 100 && $0.minX < 200 })

        var picked: Int? = nil
        let rows = [Row(id: 1, name: "one"), Row(id: 2, name: "two")]
        let list = mount(Form { List(selection: Binding(get: { picked }, set: { picked = $0 })) { ForEach(rows) { Text($0.name) } }.listStyle(BorderedListStyle()) })
        let labels = views(NSTextField.self, in: list.view).filter { $0.stringValue == "two" }
        precondition(labels.count == 1)
        let click = NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                                       windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        var target: NSView? = labels[0]
        while let view = target, String(describing: type(of: view)) != "NativeListRowView" { target = view.superview }
        precondition(target != nil)
        precondition(labels[0].convert(labels[0].bounds, to: target!).minX < 20, "rows are leading-aligned")
        target!.mouseDown(with: click)
        precondition(picked == 2)

        let buttons = mount(HStack { TupleView((Button("Cancel") {}.keyboardShortcut(.cancelAction), Button("OK") {}.keyboardShortcut(.defaultAction))) })
        let keys = views(NSButton.self, in: buttons.view).map(\.keyEquivalent)
        precondition(keys.contains("\r") && keys.contains("\u{1B}"))

        let message: String? = nil
        _ = mount(Text("idle").alert(isPresented: .constant(false)) { Alert(title: Text(message!)) })

        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        let sheet = NSWindow(contentViewController: NSHostingController(rootView: VStack {
            TupleView((Text("Languages"), List { ForEach(rows) { Text($0.name) } }.frame(minWidth: 200, minHeight: 300)))
        }))
        parent.orderFront(nil)
        parent.beginSheet(sheet) { _ in }
        sheet.layoutIfNeeded()
        let fitted = sheet.contentRect(forFrameRect: sheet.frame).size
        precondition(fitted.width == 200 && fitted.height > 300 && fitted.height < 340, "sheet \(fitted)")
        parent.endSheet(sheet)

        print("Picker, custom layout, list selection, keyboard shortcuts, idle alerts and sheet sizes: PASS")
    }
}
