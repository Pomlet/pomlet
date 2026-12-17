import SwiftUI
import AppKit

// Menu shows its buttons, dividers and submenus as a pull-down menu whose items run the buttons'
// actions; a context menu attaches the same items to the content's view. A button style draws the
// label it gets and the press runs the action. DisclosureGroup shows its content once expanded,
// through its binding or on its own. TextField edits its binding, HSplitView puts each child in a
// pane, and MutableCollection.move keeps the moved elements in order.
private struct Starred: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack { TupleView((Text(verbatim: "*"), configuration.label)) }
    }
}

@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private func viewsWithMenus(in view: NSView) -> [NSView] {
    view.subviews.flatMap { ($0.menu != nil ? [$0] : []) + viewsWithMenus(in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func host<V: View>(_ root: V) -> NSView {
    let host = NSHostingController(rootView: root)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 200)
    host.view.layoutSubtreeIfNeeded()
    return host.view
}

@MainActor private func texts(in view: NSView) -> [String] {
    views(NSTextField.self, in: view).filter { !$0.isEditable }.map(\.stringValue)
}

@MainActor private func drain() {
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        var ran: [String] = []

        let menu = Menu("File") {
            TupleView((Button("Open") { ran.append("open") }, Divider(),
                       Menu("Recent") { Button("One") { ran.append("one") } }))
        }
        let popUps = views(NSPopUpButton.self, in: host(menu))
        precondition(popUps.count == 1 && popUps[0].pullsDown, "\(popUps)")
        let items = popUps[0].menu!.items
        precondition(items.map(\.title) == ["File", "Open", "", "Recent"], "\(items.map(\.title))")
        precondition(items[2].isSeparatorItem)
        NSApp.sendAction(items[1].action, to: items[1].target, from: items[1])
        let one = items[3].submenu!.items[0]
        NSApp.sendAction(one.action, to: one.target, from: one)
        precondition(ran == ["open", "one"], "\(ran)")

        let context = host(Text(verbatim: "body").contextMenu { Button("Copy") { ran.append("copy") } })
        let owners = viewsWithMenus(in: context) + (context.menu != nil ? [context] : [])
        precondition(owners.count == 1, "\(owners)")
        let contextMenu = owners[0].menu!
        contextMenu.delegate?.menuNeedsUpdate?(contextMenu)
        precondition(contextMenu.items.map(\.title) == ["Copy"])

        let styled = host(Button("Go") { ran.append("go") }.buttonStyle(Starred()))
        precondition(texts(in: styled) == ["*", "Go"], "\(texts(in: styled))")
        let button = views(NSButton.self, in: styled).first!
        button.performClick(nil)
        precondition(ran.last == "go")

        var expanded = false
        let binding = Binding(get: { expanded }, set: { expanded = $0 })
        let bound = host(DisclosureGroup("More", isExpanded: binding) { Text(verbatim: "inside") })
        precondition(!texts(in: bound).contains("inside"))
        views(NSButton.self, in: bound).first!.performClick(nil)
        drain()
        precondition(expanded && texts(in: bound).contains("inside"), "\(texts(in: bound))")

        let free = host(DisclosureGroup("More") { Text(verbatim: "inside") })
        views(NSButton.self, in: free).first!.performClick(nil)
        drain()
        precondition(texts(in: free).contains("inside"), "\(texts(in: free))")

        var text = "a"
        var committed = false
        let field = views(NSTextField.self, in: host(TextField("Name", text: Binding(get: { text }, set: { text = $0 }),
                                                                onEditingChanged: { _ in }, onCommit: { committed = true })))
            .first { $0.isEditable }!
        precondition(field.stringValue == "a" && field.placeholderString == "Name")
        field.stringValue = "ab"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
        precondition(text == "ab", text)
        typealias DoCommand = @convention(c) (AnyObject, Selector, NSControl, NSTextView, Selector) -> Bool
        let delegate = field.delegate() as AnyObject
        let doCommand = #selector(NSControlTextEditingDelegate.control(_:textView:doCommandBy:))
        precondition(delegate.responds(to: doCommand))
        _ = unsafeBitCast(delegate.method(for: doCommand), to: DoCommand.self)(delegate, doCommand, field, NSTextView(),
                                                                             #selector(NSResponder.insertNewline(_:)))
        precondition(committed)

        let split = views(NSSplitView.self, in: host(HSplitView { TupleView((Text(verbatim: "left"), Text(verbatim: "right"))) }))
        precondition(split.count == 1 && split[0].isVertical && split[0].subviews.count == 2, "\(split)")

        var letters = ["a", "b", "c", "d", "e"]
        letters.move(fromOffsets: IndexSet([1, 3]), toOffset: 5)
        precondition(letters == ["a", "c", "e", "b", "d"], "\(letters)")
        letters.move(fromOffsets: IndexSet([4]), toOffset: 0)
        precondition(letters == ["d", "a", "c", "e", "b"], "\(letters)")

        precondition(KeyboardShortcut("a") == KeyboardShortcut("a", modifiers: .command))
        precondition(KeyboardShortcut("a") != KeyboardShortcut("a", modifiers: .option))
        precondition(Text("\(3.14159, specifier: "%.2f") units").content == "3.14 units")
        print("Controls: PASS")
    }
}
