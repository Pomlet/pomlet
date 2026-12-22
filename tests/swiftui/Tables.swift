import SwiftUI
import AppKit

// Tables show one native column per table column, a row per element, and write the selected row's identifier.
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

@MainActor private func texts(_ view: NSView) -> [String] { views(NSTextField.self, in: view).map(\.stringValue) }

private struct Person: Identifiable {
    let id: Int
    let name: String
    let city: String
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        let people = [Person(id: 1, name: "Ada", city: "London"), Person(id: 2, name: "Grace", city: "Arlington")]
        var chosen: Int? = 2
        let tableView = mount(Table(people, selection: Binding(get: { chosen }, set: { chosen = $0 })) {
            TableColumn("Name", value: \.name).width(min: 50, ideal: 120, max: 300)
            TableColumn("City") { (person: Person) in Text(person.city) }
        })
        guard let table = views(NSScrollView.self, in: tableView).compactMap({ $0.documentView as? NSTableView }).first else { preconditionFailure("a table shows a native table view") }
        precondition(table.tableColumns.map(\.title) == ["Name", "City"], "one column per table column")
        precondition(table.tableColumns[0].width == 120 && table.tableColumns[0].minWidth == 50)
        precondition(table.numberOfRows == 2, "one row per element")
        let source = table.dataSource as! NSTableViewDataSource
        precondition(source.tableView?(table, objectValueFor: table.tableColumns[1], row: 0) as? String == "London", "cells show column text")
        precondition(table.selectedRow == 1, "the bound row is selected")
        table.selectRowIndexes(IndexSet(integer: 0) as NSIndexSet, byExtendingSelection: false)
        precondition(chosen == 1, "selecting a row writes its identifier")
        print("PASS")
    }
}
