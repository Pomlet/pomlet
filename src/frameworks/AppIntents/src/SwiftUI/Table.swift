// SwiftUI compatibility runtime: tables.
// A table shows its rows in a native table view, one column per table column, each cell showing the text of
// the column's content for that row.
import AppKit
import Foundation

public protocol TableRowContent<TableRowValue> {
    associatedtype TableRowValue: Identifiable
    associatedtype TableRowBody: TableRowContent

    var tableRowBody: TableRowBody { get }
}

public protocol TableColumnContent<TableRowValue, TableColumnSortComparator> {
    associatedtype TableRowValue: Identifiable
    associatedtype TableColumnSortComparator: SortComparator
    associatedtype TableColumnBody: TableColumnContent

    var tableColumnBody: TableColumnBody { get }
}

extension Never: TableRowContent, TableColumnContent {
    public typealias TableRowValue = Never
    public typealias TableColumnSortComparator = Never

    public var tableRowBody: Never { fatalError() }
    public var tableColumnBody: Never { fatalError() }
}

// One column of a table: its title, its width limits and the text it shows for a row.
internal struct NativeTableColumn {
    let title: String
    let width: (min: CGFloat?, ideal: CGFloat?, max: CGFloat?)
    let text: @MainActor (Any) -> String
}

internal protocol NativeTableColumns {
    @MainActor func nativeTableColumns() -> [NativeTableColumn]
}

public struct TableColumn<RowValue: Identifiable, Sort: SortComparator, Content: View, Label: View>: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort

    fileprivate let label: Label
    fileprivate let content: (RowValue) -> Content
    fileprivate var widthLimits: (min: CGFloat?, ideal: CGFloat?, max: CGFloat?) = (nil, nil, nil)

    public var tableColumnBody: Never { fatalError("Table columns render through their table") }

    public func width(min: CGFloat? = nil, ideal: CGFloat? = nil, max: CGFloat? = nil) -> TableColumn {
        var column = self
        column.widthLimits = (min, ideal, max)
        return column
    }

    public func width(_ width: CGFloat? = nil) -> TableColumn {
        self.width(min: width, ideal: width, max: width)
    }
}

public extension TableColumn where Sort == Never, Label == Text {
    init(_ titleKey: LocalizedStringKey, content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), content: content)
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), content: content)
    }

    init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>) where Content == Text {
        self.init(label: Text(titleKey), content: { Text(verbatim: $0[keyPath: value]) })
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>) where Content == Text {
        self.init(label: Text(title), content: { Text(verbatim: $0[keyPath: value]) })
    }
}

extension TableColumn: NativeTableColumns {
    @MainActor internal func nativeTableColumns() -> [NativeTableColumn] {
        let content = content
        return [NativeTableColumn(title: nativeTitle(of: label) ?? "", width: widthLimits,
                                  text: { row in (row as? RowValue).flatMap { nativeTitle(of: content($0)) } ?? "" })]
    }
}

@frozen public struct TupleTableColumnContent<RowValue: Identifiable, Sort: SortComparator, T>: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort

    public var value: T

    @inlinable public init(_ value: T) { self.value = value }

    public var tableColumnBody: Never { fatalError("Table columns render through their table") }
}

extension TupleTableColumnContent: NativeTableColumns {
    @MainActor internal func nativeTableColumns() -> [NativeTableColumn] {
        Mirror(reflecting: value).children.flatMap { ($0.value as? any NativeTableColumns)?.nativeTableColumns() ?? [] }
    }
}

@resultBuilder public struct TableColumnBuilder<RowValue: Identifiable, Sort: SortComparator> {
    @_alwaysEmitIntoClient public static func buildExpression<C: TableColumnContent>(_ column: C) -> C
        where C.TableRowValue == RowValue, C.TableColumnSortComparator == Sort { column }

    @_alwaysEmitIntoClient public static func buildBlock<C: TableColumnContent>(_ column: C) -> C
        where C.TableRowValue == RowValue, C.TableColumnSortComparator == Sort { column }

    @_alwaysEmitIntoClient public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent>(_ c0: C0, _ c1: C1)
        -> TupleTableColumnContent<RowValue, Sort, (C0, C1)> where C0.TableRowValue == RowValue, C1.TableRowValue == RowValue {
        TupleTableColumnContent((c0, c1))
    }

    @_alwaysEmitIntoClient public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent>(
        _ c0: C0, _ c1: C1, _ c2: C2) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2)>
        where C0.TableRowValue == RowValue, C1.TableRowValue == RowValue, C2.TableRowValue == RowValue {
        TupleTableColumnContent((c0, c1, c2))
    }

    @_alwaysEmitIntoClient public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent,
                                                         C3: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3)
        -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3)>
        where C0.TableRowValue == RowValue, C1.TableRowValue == RowValue, C2.TableRowValue == RowValue,
              C3.TableRowValue == RowValue {
        TupleTableColumnContent((c0, c1, c2, c3))
    }
}

public struct TableForEachContent<Data: RandomAccessCollection>: TableRowContent where Data.Element: Identifiable {
    public typealias TableRowValue = Data.Element

    fileprivate let data: Data

    public var tableRowBody: Never { fatalError("Table rows render through their table") }
}

internal protocol NativeTableRows {
    func nativeTableRows() -> [(id: AnyHashable, value: Any)]
}

extension TableForEachContent: NativeTableRows {
    internal func nativeTableRows() -> [(id: AnyHashable, value: Any)] { data.map { (AnyHashable($0.id), $0 as Any) } }
}

public struct Table<Value, Rows: TableRowContent, Columns: TableColumnContent>: View
    where Value == Rows.TableRowValue, Rows.TableRowValue == Columns.TableRowValue {
    fileprivate let rows: Rows
    fileprivate let columns: Columns
    fileprivate let selection: Binding<Value.ID?>?

    public var body: some View { NativeTableContent(table: self) }
}

public extension Table {
    init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Value.ID?>,
                                       @TableColumnBuilder<Value, Never> columns: () -> Columns)
        where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: selection)
    }

    init<Data: RandomAccessCollection>(_ data: Data, @TableColumnBuilder<Value, Never> columns: () -> Columns)
        where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element {
        self.init(rows: TableForEachContent(data: data), columns: columns(), selection: nil)
    }
}

extension Table: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

private struct NativeTableContent<Value, Rows: TableRowContent, Columns: TableColumnContent>: NSViewRepresentable
    where Value == Rows.TableRowValue, Rows.TableRowValue == Columns.TableRowValue {
    let table: Table<Value, Rows, Columns>

    func makeCoordinator() -> NativeTableSource { NativeTableSource() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let tableView = NSTableView(frame: scroll.bounds)
        tableView.dataSource = context.coordinator
        tableView.delegate = context.coordinator
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tableView = scroll.documentView as? NSTableView else { return }
        let source = context.coordinator
        let columns = (table.columns as? any NativeTableColumns)?.nativeTableColumns() ?? []
        source.rows = (table.rows as? any NativeTableRows)?.nativeTableRows() ?? []
        source.columns = columns
        let selection = table.selection
        source.select = selection.map { binding -> (AnyHashable?) -> Void in
            { id in binding.wrappedValue = id?.base as? Value.ID }
        }

        if tableView.tableColumns.count != columns.count {
            for column in tableView.tableColumns { tableView.removeTableColumn(column) }
            for index in columns.indices { tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("\(index)"))) }
        }
        for (column, native) in zip(tableView.tableColumns, columns) {
            column.title = native.title
            if let min = native.width.min { column.minWidth = min }
            if let max = native.width.max { column.maxWidth = max }
            if let ideal = native.width.ideal { column.width = ideal }
        }
        source.isUpdating = true
        tableView.reloadData()
        let selectedID = selection.flatMap { $0.wrappedValue.map { AnyHashable($0) } }
        if let row = source.rows.firstIndex(where: { $0.id == selectedID }) {
            tableView.selectRowIndexes(IndexSet(integer: row) as NSIndexSet, byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
        source.isUpdating = false
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 300
        let height = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 200
        return CGSize(width: width, height: height)
    }
}

@MainActor private final class NativeTableSource: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var rows: [(id: AnyHashable, value: Any)] = []
    var columns: [NativeTableColumn] = []
    var select: ((AnyHashable?) -> Void)?
    var isUpdating = false

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        guard let tableColumn, let index = tableView.tableColumns.firstIndex(of: tableColumn),
              columns.indices.contains(index), rows.indices.contains(row) else { return nil }
        return columns[index].text(rows[row].value)
    }

    override func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isUpdating, let tableView = notification.object as? NSTableView else { return }
        let row = tableView.selectedRow
        select?(rows.indices.contains(row) ? rows[row].id : nil)
    }
}
