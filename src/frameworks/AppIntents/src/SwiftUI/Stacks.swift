// SwiftUI compatibility runtime: Stacks.
import AppKit

public protocol _VariadicView_Root {
    static var _viewListOptions: Int { get }
}

public extension _VariadicView_Root {
    static var _viewListOptions: Int { 0 }
}

public enum _VariadicView {
    @frozen public struct Tree<Root: _VariadicView_Root, Content> {
        public var root: Root
        public var content: Content
        public init(_ root: Root, content: () -> Content) {
            self.root = root
            self.content = content()
        }
    }
}

@frozen public struct _ZStackLayout: _VariadicView_Root {
    public var alignment: Alignment
    public init(alignment: Alignment = .center) { self.alignment = alignment }
}

@frozen public struct ZStack<Content: View>: View {
    public var _tree: _VariadicView.Tree<_ZStackLayout, Content>
    public init(alignment: Alignment = .center, content: () -> Content) {
        _tree = .init(_ZStackLayout(alignment: alignment), content: content)
    }
    public var body: Never { fatalError() }
}

@frozen public struct _HStackLayout: _VariadicView_Root {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
}

@frozen public struct _VStackLayout: _VariadicView_Root {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
}

@frozen public struct HStack<Content: View>: View {
    public var _tree: _VariadicView.Tree<_HStackLayout, Content>
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, content: () -> Content) {
        _tree = .init(_HStackLayout(alignment: alignment, spacing: spacing), content: content)
    }
    public var body: Never { fatalError() }
}

@frozen public struct VStack<Content: View>: View {
    public var _tree: _VariadicView.Tree<_VStackLayout, Content>
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, content: () -> Content) {
        _tree = .init(_VStackLayout(alignment: alignment, spacing: spacing), content: content)
    }
    public var body: Never { fatalError() }
}

@frozen public struct Spacer: View {
    public var minLength: CGFloat?
    public init(minLength: CGFloat? = nil) { self.minLength = minLength }
    public var body: Never { fatalError() }
}

public struct Divider: View {
    public init() {}
    public var body: Never { fatalError("Native separator is mounted by the host") }
}

extension Divider: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeDividerContent()] }
}

private struct NativeDividerContent: NSViewControllerRepresentable {
    nonisolated init() {}
    func makeNSViewController(context: Context) -> NativeDividerController { NativeDividerController() }
    func updateNSViewController(_ controller: NativeDividerController, context: Context) {}
}

@MainActor private final class NativeDividerView: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 1) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlShadowColor.setFill()
        let y = bounds.midY - 0.5
        NSBezierPath(rect: NSRect(x: bounds.minX, y: y, width: bounds.width, height: 1)).fill()
    }
}

@MainActor private final class NativeDividerController: NSViewController {
    override func loadView() {
        view = NativeDividerView(frame: NSRect(x: 0, y: 0, width: 640, height: 1))
    }
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    public var data: Data
    public var content: (Data.Element) -> Content
    private let identifier: (Data.Element) -> ID
}

public extension ForEach where Content: View {
    init(_ data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
        self.identifier = { $0[keyPath: id] }
    }
}

public extension ForEach where ID == Data.Element.ID, Content: View, Data.Element: Identifiable {
    init(_ data: Data, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
        self.identifier = { $0.id }
    }
}

public extension ForEach where Data == Range<Int>, ID == Int, Content: View {
    init(_ data: Range<Int>, content: @escaping (Int) -> Content) {
        self.data = data
        self.content = content
        self.identifier = { $0 }
    }
}

// Static constructors that code built with the macOS 27 SDK calls instead of the initializers. Apple
// publishes no declaration; the mangled signatures show the same parameters, so they build the same value.
public extension ForEach {
    static func create(_ data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) -> ForEach {
        ForEach(data: data, content: content, identifier: { $0[keyPath: id] })
    }
}

public extension ForEach where ID == Data.Element.ID, Data.Element: Identifiable {
    static func create(_ data: Data, content: @escaping (Data.Element) -> Content) -> ForEach {
        ForEach(data: data, content: content, identifier: { $0.id })
    }
}

public extension ForEach where Data == Range<Int>, ID == Int {
    static func create(_ data: Range<Int>, content: @escaping (Int) -> Content) -> ForEach {
        ForEach(data: data, content: content, identifier: { $0 })
    }
}

public extension ForEach where Content: TabContent {
    init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content)
        where V == Content.TabValue {
        self.init(data: data, content: content, identifier: { $0[keyPath: id] })
    }
}

public extension ForEach where ID == Data.Element.ID, Content: TabContent, Data.Element: Identifiable {
    init<V>(_ data: Data, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TabValue {
        self.init(data: data, content: content, identifier: { $0.id })
    }
}

public extension ForEach where Data == Range<Int>, ID == Int, Content: TabContent {
    init<V>(_ data: Range<Int>, @TabContentBuilder<V> content: @escaping (Int) -> Content) where V == Content.TabValue {
        self.init(data: data, content: content, identifier: { $0 })
    }
}

extension ForEach: View where Content: View {
    public var body: Never { fatalError() }
}

public struct PinnedScrollableViews: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let sectionHeaders = Self(rawValue: 1)
    public static let sectionFooters = Self(rawValue: 2)
}

public struct GridItem: Sendable {
    public enum Size: Sendable {
        case fixed(CGFloat)
        case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity)
        case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity)
    }
    public var size: Size
    public var spacing: CGFloat?
    public var alignment: Alignment?
    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }
}

public struct LazyVGrid<Content: View>: View {
    private let columns: [GridItem]
    private let alignment: HorizontalAlignment
    private let spacing: CGFloat?
    private let pinnedViews: PinnedScrollableViews
    private let content: Content
    public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = [], content: () -> Content) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }
    public var body: Never { fatalError("Native grid content is mounted by the host") }
}

extension LazyVGrid: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        [NativeGridContent(content: content, columns: columns, alignment: alignment, spacing: spacing, pinnedViews: pinnedViews)]
    }
}

private struct NativeGridContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let columns: [GridItem]
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let pinnedViews: PinnedScrollableViews
    func makeNSViewController(context: Context) -> NativeCollectionController { NativeCollectionController(nibName: nil, bundle: nil) }
    func updateNSViewController(_ controller: NativeCollectionController, context: Context) {
        var rows = NativeStackRows()
        rows.append(content)
        controller.update(rows: rows.rows, spacing: spacing ?? 8, alignment: alignment, scrollIDs: rows.scrollIDs, pinnedViews: pinnedViews, sectionParts: rows.sectionParts, gridColumns: columns)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NativeCollectionController, context: Context) -> CGSize? {
        nsViewController.measuredSize(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeCollectionController, coordinator: Void) { controller.removeRows() }
}

private struct NativeGridTrack {
    let x: CGFloat
    let width: CGFloat
    let alignment: Alignment
}

private struct NativeGridTracks {
    let tracks: [NativeGridTrack]
    let width: CGFloat
}

private func nativeGridTracks(_ columns: [GridItem], width: CGFloat, needed: Int) -> NativeGridTracks {
    guard !columns.isEmpty else { return NativeGridTracks(tracks: [], width: 0) }
    let spacings = columns.enumerated().map { index, column in index == columns.count - 1 ? 0 : column.spacing ?? 8 }
    var widths = Array(repeating: CGFloat(0), count: columns.count)
    var remaining = width - spacings.reduce(0, +)
    var flexibleCount = columns.count
    for (index, column) in columns.enumerated() {
        if case .fixed(let value) = column.size {
            widths[index] = max(0, value)
            remaining -= widths[index]
            flexibleCount -= 1
        }
    }
    for (index, column) in columns.enumerated() {
        switch column.size {
        case .fixed: continue
        case .flexible(let minimum, let maximum):
            widths[index] = min(max(remaining / CGFloat(flexibleCount), minimum), maximum)
        case .adaptive:
            widths[index] = max(0, remaining / CGFloat(flexibleCount))
        }
        remaining -= widths[index]
        flexibleCount -= 1
    }
    var tracks: [NativeGridTrack] = []
    var x: CGFloat = 0
    for (index, column) in columns.enumerated() {
        let spacing = column.spacing ?? 8
        let count: CGFloat
        let cellWidth: CGFloat
        if case .adaptive(let minimum, let maximum) = column.size {
            let step = minimum + spacing
            count = step > 0 ? max(1, floor((widths[index] + spacing) / step)) : 1
            cellWidth = min(max(0, (widths[index] - (count - 1) * spacing) / count), maximum)
        } else {
            count = 1
            cellWidth = widths[index]
        }
        // Empty trailing columns affect alignment but need no retained cell track.
        let emitted = Int(min(count, CGFloat(max(0, needed - tracks.count))))
        for cell in 0..<emitted {
            tracks.append(NativeGridTrack(x: x + CGFloat(cell) * (cellWidth + spacing), width: cellWidth, alignment: column.alignment ?? .center))
        }
        x += count * cellWidth + (count - 1) * spacing + spacings[index]
    }
    return NativeGridTracks(tracks: tracks, width: x)
}

public struct LazyVStack<Content: View>: View {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    public var pinnedViews: PinnedScrollableViews
    public var content: Content
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = [], content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }
    public var body: Never { fatalError() }
}

public struct Section<Parent, Content, Footer> {
    public var header: Parent
    public var content: Content
    public var footer: Footer

    // A collapsed section shows its header and footer only.
    var isExpanded: Binding<Bool>? = nil
}

public extension Section {
    // The macOS 27 SDK's counterpart of `init(isExpanded:content:header:)`, inferred from its mangled
    // signature.
    static func create(isExpanded: Binding<Bool>?, content: Content, header: Parent, footer: Footer) -> Section {
        var section = Section(header: header, content: content, footer: footer)
        section.isExpanded = isExpanded
        return section
    }
}

extension Section: View where Parent: View, Content: View, Footer: View {
    public var body: Never { fatalError() }
}

public extension Section where Parent: View, Content: View, Footer: View {
    init(header: Parent, footer: Footer, content: Content) {
        self.header = header; self.content = content; self.footer = footer
    }
    init(header: Parent, footer: Footer, content: () -> Content) { self.init(header: header, footer: footer, content: content()) }
    init(content: () -> Content, header: () -> Parent, footer: () -> Footer) {
        self.init(header: header(), footer: footer(), content: content())
    }
}

public extension Section where Parent: View, Content: View, Footer == EmptyView {
    init(header: Parent, content: () -> Content) { self.init(header: header, content: content()) }
    init(header: Parent, content: Content) { self.init(header: header, footer: EmptyView(), content: content) }
    init(content: () -> Content, header: () -> Parent) { self.init(header: header(), content: content()) }
}

public extension Section where Parent == EmptyView, Content: View, Footer: View {
    init(footer: Footer, content: () -> Content) { self.init(footer: footer, content: content()) }
    init(footer: Footer, content: Content) { self.init(header: EmptyView(), footer: footer, content: content) }
    init(content: () -> Content, footer: () -> Footer) { self.init(footer: footer(), content: content()) }
}

public extension Section where Parent == EmptyView, Content: View, Footer == EmptyView {
    init(content: () -> Content) { self.init(header: EmptyView(), footer: EmptyView(), content: content()) }
}

extension Section: NativeStackChildren where Parent: View, Content: View, Footer: View {
    internal func stackChildren() -> [(StackChildKey, any View)] {
        if isExpanded?.wrappedValue == false { return [(.section(.header), header), (.section(.footer), footer)] }

        return [(.section(.header), header), (.section(.content), content), (.section(.footer), footer)]
    }
}

extension Section: HostingContent where Parent: View, Content: View, Footer: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        [NativeVerticalStackContent(content: self, alignment: .leading, spacing: nil)]
    }
}

internal enum SectionRowKind: Hashable { case header, content, footer }

private struct SectionRowPart {
    let section: AnyHashable
    let kind: SectionRowKind
}

private struct SectionGeometry {
    var minY = CGFloat.greatestFiniteMagnitude
    var maxY = -CGFloat.greatestFiniteMagnitude
    var headers: [AnyHashable] = []
    var footers: [AnyHashable] = []
}

internal enum StackChildKey: Hashable {
    case position(Int)
    case element(AnyHashable)
    case section(SectionRowKind)
}

private struct StackRowID: Hashable { let path: [StackChildKey] }

internal protocol NativeStackDistributingModifier: ViewModifier {}

private func nativeModifiedStackChild<Child: View, Modifier: ViewModifier>(
    _ child: Child, modifier: Modifier
) -> any View {
    ModifiedContent(content: child, modifier: modifier)
}

extension ModifiedContent: NativeStackChildren
where Content: View & NativeStackChildren, Modifier: NativeStackDistributingModifier {
    internal func stackChildren() -> [(StackChildKey, any View)] {
        content.stackChildren().map { key, child in
            (key, nativeModifiedStackChild(child, modifier: modifier))
        }
    }
}

internal protocol NativeStackChildren {
    func stackChildren() -> [(StackChildKey, any View)]
}

extension TupleView: NativeStackChildren {
    internal func stackChildren() -> [(StackChildKey, any View)] {
        Mirror(reflecting: value).children.enumerated().compactMap { index, child in
            (child.value as? any View).map { (.position(index), $0) }
        }
    }
}

extension Group: NativeStackChildren where Content: View {
    internal func stackChildren() -> [(StackChildKey, any View)] { [(.position(0), content)] }
}

extension AnyView: NativeStackChildren {
    internal func stackChildren() -> [(StackChildKey, any View)] { [(.position(0), storage.value as! any View)] }
}

extension Optional: NativeStackChildren where Wrapped: View {
    internal func stackChildren() -> [(StackChildKey, any View)] { map { [(.position(0), $0)] } ?? [] }
}

extension _ConditionalContent: NativeStackChildren where TrueContent: View, FalseContent: View {
    internal func stackChildren() -> [(StackChildKey, any View)] {
        switch storage {
        case .trueContent(let view): return [(.position(0), view)]
        case .falseContent(let view): return [(.position(1), view)]
        }
    }
}

extension ForEach: NativeStackChildren where Content: View {
    internal func stackChildren() -> [(StackChildKey, any View)] { data.map { (.element(AnyHashable(identifier($0))), content($0)) } }
}

internal struct NativeStackRows {
    var rows: [(AnyHashable, any View)] = []
    var scrollIDs: [AnyHashable: AnyHashable] = [:]
    fileprivate var sectionParts: [AnyHashable: [SectionRowPart]] = [:]
    mutating func append<Value: View>(_ value: Value, path: [StackChildKey] = [], scrollID: AnyHashable? = nil) {
        if let children = value as? any NativeStackChildren {
            for (key, child) in children.stackChildren() {
                let childScrollID: AnyHashable?
                if case .element(let id) = key { childScrollID = id } else { childScrollID = scrollID }
                append(child, path: path + [key], scrollID: childScrollID)
            }
        } else {
            let id = AnyHashable(StackRowID(path: path))
            rows.append((id, value))
            sectionParts[id] = path.enumerated().compactMap { index, key in
                guard case .section(let kind) = key else { return nil }
                return SectionRowPart(section: AnyHashable(StackRowID(path: Array(path.prefix(index)))), kind: kind)
            }
            if let scrollID { scrollIDs[id] = scrollID }
        }
    }
}

private struct NativeHorizontalStackContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let alignment: VerticalAlignment
    let spacing: CGFloat?

    func makeNSViewController(context: Context) -> NativeCollectionController { NativeCollectionController(nibName: nil, bundle: nil) }
    func updateNSViewController(_ controller: NativeCollectionController, context: Context) {
        var rows = NativeStackRows()
        rows.append(content)
        controller.update(rows: rows.rows, spacing: spacing ?? 8, horizontalAlignment: alignment)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NativeCollectionController, context: Context) -> CGSize? {
        nsViewController.measuredSize(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeCollectionController, coordinator: Void) { controller.removeRows() }
}

internal struct NativeVerticalStackContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    var pinnedViews: PinnedScrollableViews = []
    var distributesHeight = false
    func makeNSViewController(context: Context) -> NativeCollectionController { NativeCollectionController(nibName: nil, bundle: nil) }
    func updateNSViewController(_ controller: NativeCollectionController, context: Context) {
        var rows = NativeStackRows()
        rows.append(content)
        controller.update(rows: rows.rows, spacing: spacing ?? 8, alignment: alignment, scrollIDs: rows.scrollIDs, pinnedViews: pinnedViews, sectionParts: rows.sectionParts, distributesHeight: distributesHeight)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NativeCollectionController, context: Context) -> CGSize? {
        nsViewController.measuredSize(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeCollectionController, coordinator: Void) { controller.removeRows() }
}

extension LazyVStack: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeVerticalStackContent(content: content, alignment: alignment, spacing: spacing, pinnedViews: pinnedViews)] }
}

@MainActor internal func bindCollectionViewports(_ controller: NSViewController, to clip: NSClipView) {
    if controller is NativeScrollController { return }
    (controller as? NativeCollectionController)?.bindClip(clip)
    for child in controller.children { bindCollectionViewports(child, to: clip) }
}

private struct DuplicateCollectionID: Hashable {
    let identifier: AnyHashable
    let occurrence: Int
}

private struct NativeCollectionContent: NSViewControllerRepresentable {
    let rows: [(AnyHashable, any View)]
    func makeNSViewController(context: Context) -> NativeCollectionController { NativeCollectionController(nibName: nil, bundle: nil) }
    func updateNSViewController(_ controller: NativeCollectionController, context: Context) { controller.update(rows: rows) }
    static func dismantleNSViewController(_ controller: NativeCollectionController, coordinator: Void) { controller.removeRows() }
}

private func compareCollectionViews(_ left: NSView, _ right: NSView, _ context: UnsafeMutableRawPointer?) -> ComparisonResult {
    let positions = context!.assumingMemoryBound(to: [ObjectIdentifier: Int].self).pointee
    let leftPosition = positions[ObjectIdentifier(left)] ?? 0
    let rightPosition = positions[ObjectIdentifier(right)] ?? 0
    return leftPosition < rightPosition ? .orderedAscending : leftPosition > rightPosition ? .orderedDescending : .orderedSame
}

@MainActor private final class CollectionContainer: NSView {
    var resized: (() -> Void)?
    var superviewChanged: (() -> Void)?
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); superviewChanged?() }
    override var isFlipped: Bool { true }
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        resized?()
    }
}

@MainActor internal final class NativeCollectionController: NSViewController {
    private struct Entry {
        let mount: HostedControllerMount
        let type: ObjectIdentifier
        var size: CGSize
    }
    private var entries: [AnyHashable: Entry]
    private var order: [AnyHashable]
    private var gridColumns: [GridItem]?
    private var horizontalAlignment: VerticalAlignment?
    private var distributesHeight = false
    private var isLayingOut = false
    private var rowSpacing: CGFloat = 0
    private var rowAlignment: HorizontalAlignment?
    private var pinnedViews: PinnedScrollableViews = []
    private var sectionParts: [AnyHashable: [SectionRowPart]] = [:]
    private weak var observedClip: NSClipView?
    private weak var boundClip: NSClipView?
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        entries = [:]
        order = []
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }
    required init?(coder: NSCoder) { nil }
    override func loadView() {
        let container = CollectionContainer(frame: NSRect(x: 0, y: 0, width: 640, height: 1))
        view = container
        container.resized = { [weak self] in self?.layoutRows() }
        container.superviewChanged = { [weak self] in self?.configureClipObserver() }
    }
    deinit {
        NotificationCenter.default.removeObserver(self)
        let cleanup = entries.values.map { $0.mount.dismantle }
        if Thread.isMainThread { cleanup.forEach { $0() } }
        else { DispatchQueue.main.async { cleanup.forEach { $0() } } }
    }
    private func remove(_ id: AnyHashable) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        entry.mount.dismantle()
        entry.mount.controller.view.removeFromSuperview()
        entry.mount.controller.removeFromParent()
    }
    func removeRows() {
        NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: observedClip)
        observedClip = nil
        boundClip = nil
        for id in Array(entries.keys) { remove(id) }
        order = []
    }
    fileprivate func update(rows: [(AnyHashable, any View)], spacing: CGFloat = 0, alignment: HorizontalAlignment? = nil, scrollIDs: [AnyHashable: AnyHashable] = [:], pinnedViews: PinnedScrollableViews = [], sectionParts: [AnyHashable: [SectionRowPart]] = [:], gridColumns: [GridItem]? = nil, horizontalAlignment: VerticalAlignment? = nil, distributesHeight: Bool = false) {
        precondition(gridColumns == nil || horizontalAlignment == nil)
        self.gridColumns = gridColumns
        self.horizontalAlignment = horizontalAlignment
        self.distributesHeight = distributesHeight
        rowSpacing = spacing
        rowAlignment = alignment
        self.pinnedViews = pinnedViews
        self.sectionParts = sectionParts
        var nextOrder: [AnyHashable] = []
        var occurrences: [AnyHashable: Int] = [:]
        for (identifier, content) in rows {
            let occurrence = occurrences[identifier, default: 0]
            occurrences[identifier] = occurrence + 1
            let id = occurrence == 0 ? identifier : AnyHashable(DuplicateCollectionID(identifier: identifier, occurrence: occurrence))
            guard let native = nativeControllerContent(content, bounds: view.bounds) else { continue }
            let type = ObjectIdentifier(Swift.type(of: native))
            if var entry = entries[id], entry.type == type {
                let previousSize = entry.mount.controller.view.frame.size
                entry.mount.update(native)
                let updatedSize = entry.mount.controller.view.frame.size
                if updatedSize.width != previousSize.width { entry.size.width = updatedSize.width }
                if updatedSize.height != previousSize.height { entry.size.height = updatedSize.height }
                entries[id] = entry
            } else {
                remove(id)
                let mount = HostedControllerMount(native)
                addChild(mount.controller)
                entries[id] = Entry(mount: mount, type: type, size: mount.controller.view.frame.size)
            }
            if let row = entries[id]?.mount.controller.view, viewIdentity(row) == nil { setViewIdentity(row, scrollIDs[identifier] ?? identifier) }
            nextOrder.append(id)
        }
        let retained = Set(nextOrder)
        for id in Array(entries.keys) where !retained.contains(id) { remove(id) }
        order = nextOrder
        let rowViews = order.compactMap { entries[$0]?.mount.controller.view }
        let current = view.subviews
        if current.count != rowViews.count || !zip(current, rowViews).allSatisfy({ $0 === $1 }) {
            for row in rowViews where row.superview !== view { view.addSubview(row) }
            var positions: [ObjectIdentifier: Int] = [:]
            for (index, row) in rowViews.enumerated() { positions[ObjectIdentifier(row)] = index }
            withUnsafeMutablePointer(to: &positions) { view.sortSubviews(compareCollectionViews, context: UnsafeMutableRawPointer($0)) }
        }
        if gridColumns == nil && horizontalAlignment == nil && !distributesHeight {
            let height = max(0, order.reduce(CGFloat(0)) { $0 + (entries[$1]?.size.height ?? 0) } + CGFloat(max(0, order.count - 1)) * rowSpacing)
            view.setFrameSize(NSSize(width: view.frame.width, height: height))
        }
        configureClipObserver()
    }
    func bindClip(_ clip: NSClipView) { boundClip = clip; configureClipObserver() }
    private func configureClipObserver() {
        let clip = pinnedViews.isEmpty ? nil : (boundClip ?? view.enclosingScrollView?.contentView)
        if observedClip !== clip {
            if let old = observedClip { NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: old) }
            observedClip = clip
            if let clip {
                clip.postsBoundsChangedNotifications = true
                NotificationCenter.default.addObserver(self, selector: #selector(clipBoundsChanged(_:)), name: NSView.boundsDidChangeNotification, object: clip)
            }
        }
        layoutRows()
    }
    @objc private func clipBoundsChanged(_ notification: Notification) { layoutRows() }
    private func pinSections(frames: [AnyHashable: CGRect]) {
        guard let clip = observedClip, !pinnedViews.isEmpty else { return }
        let viewport = view.convert(clip.bounds, from: clip)
        var sections: [AnyHashable: SectionGeometry] = [:]
        for id in order {
            guard let frame = frames[id] else { continue }
            for part in sectionParts[id] ?? [] {
                var section = sections[part.section] ?? SectionGeometry()
                section.minY = min(section.minY, frame.minY)
                section.maxY = max(section.maxY, frame.maxY)
                if part.kind == .header { section.headers.append(id) }
                if part.kind == .footer { section.footers.append(id) }
                sections[part.section] = section
            }
        }
        var floating = Set<AnyHashable>()
        for section in sections.values {
            func pin(_ ids: [AnyHashable], header: Bool) {
                guard let first = ids.first.flatMap({ frames[$0] }), let last = ids.last.flatMap({ frames[$0] }) else { return }
                let height = last.maxY - first.minY
                let start: CGFloat
                if header {
                    guard viewport.minY > first.minY && viewport.minY < section.maxY else { return }
                    start = min(viewport.minY, section.maxY - height)
                } else {
                    guard viewport.maxY < last.maxY && viewport.maxY > section.minY else { return }
                    start = max(viewport.maxY - height, section.minY)
                }
                let offset = start - first.minY
                for id in ids {
                    guard let entry = entries[id], var frame = frames[id] else { continue }
                    frame.origin.y += offset
                    entry.mount.controller.view.frame = frame
                    floating.insert(id)
                }
            }
            if pinnedViews.contains(.sectionHeaders) { pin(section.headers, header: true) }
            if pinnedViews.contains(.sectionFooters) { pin(section.footers, header: false) }
        }
        var positions: [ObjectIdentifier: Int] = [:]
        for (index, id) in order.enumerated() {
            if let row = entries[id]?.mount.controller.view { positions[ObjectIdentifier(row)] = index + (floating.contains(id) ? order.count : 0) }
        }
        withUnsafeMutablePointer(to: &positions) { view.sortSubviews(compareCollectionViews, context: UnsafeMutableRawPointer($0)) }
    }
    private func gridGeometry(width: CGFloat, columns: [GridItem]) -> (size: CGSize, frames: [AnyHashable: CGRect]) {
        let geometry = nativeGridTracks(columns, width: width, needed: order.count)
        guard geometry.width > 0 else { return (.zero, [:]) }
        if geometry.tracks.isEmpty {
            return (CGSize(width: max(width, geometry.width), height: 0), [:])
        }

        let offset: CGFloat
        if rowAlignment == .leading { offset = 0 }
        else if rowAlignment == .trailing { offset = width - geometry.width }
        else { offset = (width - geometry.width) / 2 }
        var frames: [AnyHashable: CGRect] = [:]
        var pending: [(AnyHashable, NativeGridTrack, CGSize)] = []
        var y: CGFloat = 0
        var hasRow = false
        func placeRow() {
            guard !pending.isEmpty else { return }
            if hasRow { y += rowSpacing }
            let rowHeight = pending.map { $0.2.height }.max() ?? 0
            for (id, track, size) in pending {
                let x = track.alignment.horizontal == .leading ? offset + track.x : track.alignment.horizontal == .trailing ? offset + track.x + track.width - size.width : offset + track.x + (track.width - size.width) / 2
                let top = track.alignment.vertical == .top ? y : track.alignment.vertical == .bottom ? y + rowHeight - size.height : y + (rowHeight - size.height) / 2
                frames[id] = CGRect(x: x.rounded(), y: top.rounded(), width: (x + size.width).rounded() - x.rounded(), height: (top + size.height).rounded() - top.rounded())
            }
            y += rowHeight
            hasRow = true
            pending = []
        }
        for id in order {
            guard let entry = entries[id] else { continue }
            let spanning = (sectionParts[id] ?? []).contains { $0.kind == .header || $0.kind == .footer }
            if spanning {
                placeRow()
                if hasRow { y += rowSpacing }
                let size = entry.mount.measure(ProposedViewSize(width: width, height: nil)) ?? CGSize(width: width, height: entry.size.height)
                frames[id] = CGRect(x: 0, y: y.rounded(), width: width.rounded(), height: size.height.rounded())
                y += size.height
                hasRow = true
                continue
            }
            let track = geometry.tracks[pending.count]
            let size = entry.mount.measure(ProposedViewSize(width: track.width, height: nil)) ?? CGSize(width: min(entry.size.width, track.width), height: entry.size.height)
            pending.append((id, track, size))
            if pending.count == geometry.tracks.count { placeRow() }
        }
        placeRow()
        return (CGSize(width: max(width, geometry.width), height: max(0, y)), frames)
    }

    private func layoutGridRows(_ columns: [GridItem]) {
        let geometry = gridGeometry(width: view.bounds.width, columns: columns)
        var frames = geometry.frames
        for id in order {
            guard let child = entries[id]?.mount.controller.view else { continue }
            var frame = geometry.frames[id] ?? .zero
            frame.origin.x += view.bounds.minX
            frame.origin.y += view.bounds.minY
            frames[id] = frame
            child.frame = frame
            if let identity = objc_getAssociatedObject(child, &nativeViewIdentityKey) as? NativeViewIdentity {
                identity.logicalParent = view
                identity.logicalFrame = frame
            }
        }
        if view.frame.height != geometry.size.height {
            view.setFrameSize(CGSize(width: view.frame.width, height: geometry.size.height))
        }
        pinSections(frames: frames)
    }

    private func gridMeasuredSize(_ proposal: ProposedViewSize, columns: [GridItem]) -> CGSize {
        if let width = proposal.width {
            guard width.isFinite else { return .zero }
            return gridGeometry(width: max(0, width), columns: columns).size
        }
        // The ideal proposal samples the first authored column count of entries,
        // including section supplements; later rows do not enlarge the ideal width.
        let idealWidth = order.prefix(columns.count).reduce(CGFloat(0)) { width, id in
            guard let entry = entries[id] else { return width }
            return width + (childSize(entry, proposal: ProposedViewSize(width: nil, height: nil)) ?? entry.size).width
        }
        let spacing = columns.dropLast().reduce(CGFloat(0)) { $0 + ($1.spacing ?? 8) }
        let width = idealWidth + spacing
        return gridGeometry(width: width, columns: columns).size
    }

    private func childSize(_ entry: Entry, proposal: ProposedViewSize) -> CGSize? {
        let measured = entry.mount.measure(proposal)
        if proposal.width?.isFinite == false || proposal.height?.isFinite == false {
            // A maximum-size query cannot use geometry cached by a layout pass.
            guard let measured, measured.width >= 0, measured.height >= 0 else { return nil }
            return measured
        }
        let size = measured ?? entry.size
        return CGSize(width: size.width.isFinite ? max(0, size.width) : entry.size.width,
                      height: size.height.isFinite ? max(0, size.height) : entry.size.height)
    }

    func measuredSize(_ proposal: ProposedViewSize) -> CGSize? {
        NativeMeasurementScope.measure(self, proposal) {
            if let alignment = horizontalAlignment { return horizontalGeometry(proposal, alignment: alignment)?.size }
            if let columns = gridColumns { return gridMeasuredSize(proposal, columns: columns) }
            if distributesHeight { return verticalGeometry(proposal)?.size }
            var sizes: [CGSize] = []
            for id in order {
                guard let entry = entries[id] else { continue }
                guard let size = childSize(entry, proposal: ProposedViewSize(width: proposal.width, height: nil)) else { return nil }
                sizes.append(size)
            }
            return CGSize(width: sizes.map(\.width).max() ?? 0,
                          height: sizes.reduce(0) { $0 + $1.height } + CGFloat(max(0, sizes.count - 1)) * rowSpacing)
        }
    }

    private func stackSizes(_ proposal: ProposedViewSize, axis: Axis) -> [AnyHashable: CGSize]? {
        let horizontal = axis == .horizontal
        func length(_ size: CGSize) -> CGFloat { horizontal ? size.width : size.height }
        func offered(_ value: CGFloat?) -> ProposedViewSize {
            horizontal ? ProposedViewSize(width: value, height: proposal.height) : ProposedViewSize(width: proposal.width, height: value)
        }
        func measure(_ entry: Entry, _ proposed: ProposedViewSize) -> CGSize? {
            childSize(entry, proposal: proposed)
        }
        var sizes: [AnyHashable: CGSize] = [:]
        let extent = horizontal ? proposal.width : proposal.height
        if let extent, extent.isFinite {
            var flexibility: [AnyHashable: CGFloat] = [:]
            for id in order {
                guard let entry = entries[id] else { continue }
                let minimum = length(entry.mount.measure(offered(0)) ?? entry.size)
                let maximum = entry.mount.measure(offered(.infinity)).map(length) ?? .infinity
                flexibility[id] = maximum - minimum
            }
            let sorted = order.enumerated().sorted { lhs, rhs in
                let left = flexibility[lhs.element] ?? 0, right = flexibility[rhs.element] ?? 0
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            let spacing = CGFloat(max(0, order.count - 1)) * rowSpacing
            var remaining = max(0, extent - spacing)
            for (index, item) in sorted.enumerated() {
                guard let entry = entries[item.element] else { continue }
                guard let size = measure(entry, offered(max(0, remaining / CGFloat(sorted.count - index)))) else { return nil }
                sizes[item.element] = size
                remaining -= length(size)
            }
        } else {
            for id in order {
                guard let entry = entries[id] else { continue }
                guard let size = measure(entry, proposal) else { return nil }
                sizes[id] = size
            }
        }
        return sizes
    }

    private func verticalGeometry(_ proposal: ProposedViewSize) -> (size: CGSize, sizes: [AnyHashable: CGSize])? {
        guard let sizes = stackSizes(proposal, axis: .vertical) else { return nil }
        return (CGSize(width: sizes.values.map(\.width).max() ?? 0,
                       height: sizes.values.reduce(0) { $0 + $1.height } + CGFloat(max(0, sizes.count - 1)) * rowSpacing), sizes)
    }

    private func layoutVerticalStackRows() {
        guard let geometry = verticalGeometry(ProposedViewSize(width: view.bounds.width, height: view.bounds.height)) else { return }
        var guides: [AnyHashable: CGFloat] = [:]
        if rowAlignment == .leading {
            for id in order {
                guard let entry = entries[id], let size = geometry.sizes[id] else { continue }
                if let storage = objc_getAssociatedObject(entry.mount.controller.view, &nativeAlignmentGuideKey) as? NativeAlignmentStorage {
                    storage.evaluate(size)
                    guides[id] = storage.values[HorizontalAlignment.leading.key] ?? 0
                } else { guides[id] = 0 }
            }
        }
        let anchor = guides.values.max() ?? 0
        var y = view.bounds.minY + (view.bounds.height - geometry.size.height) / 2
        for id in order {
            guard let entry = entries[id], let size = geometry.sizes[id] else { continue }
            let width = size.width
            let x: CGFloat
            if rowAlignment == .leading { x = view.bounds.midX - geometry.size.width / 2 + anchor - (guides[id] ?? 0) }
            else if rowAlignment == .trailing { x = view.bounds.midX + geometry.size.width / 2 - width }
            else { x = view.bounds.midX - width / 2 }
            let frame = CGRect(x: x, y: y, width: width, height: size.height)
            entry.mount.controller.view.frame = frame
            if let identity = objc_getAssociatedObject(entry.mount.controller.view, &nativeViewIdentityKey) as? NativeViewIdentity {
                identity.logicalParent = view
                identity.logicalFrame = frame
            }
            y += size.height + rowSpacing
        }
    }

    private func horizontalGeometry(_ proposal: ProposedViewSize, alignment: VerticalAlignment) -> (size: CGSize, frames: [AnyHashable: CGRect])? {
        let spacing = CGFloat(max(0, order.count - 1)) * rowSpacing
        guard let sizes = stackSizes(proposal, axis: .horizontal) else { return nil }
        var guides: [AnyHashable: CGFloat] = [:]
        for id in order {
            guard let entry = entries[id], let size = sizes[id] else { continue }
            let fallback: CGFloat = alignment == .center ? size.height / 2 : alignment == .bottom || alignment == .lastTextBaseline ? size.height : 0
            if let storage = objc_getAssociatedObject(entry.mount.controller.view, &nativeAlignmentGuideKey) as? NativeAlignmentStorage {
                storage.evaluate(size)
                guides[id] = storage.values[alignment.key] ?? fallback
            } else { guides[id] = fallback }
        }
        let anchor = guides.values.max() ?? 0
        let descent = order.map { (sizes[$0]?.height ?? 0) - (guides[$0] ?? 0) }.max() ?? 0
        let size = CGSize(width: sizes.values.reduce(0) { $0 + $1.width } + spacing, height: anchor + descent)
        var frames: [AnyHashable: CGRect] = [:]
        var x: CGFloat = 0
        for id in order {
            guard let child = sizes[id] else { continue }
            let y = anchor - (guides[id] ?? 0)
            frames[id] = CGRect(x: x.rounded(), y: y.rounded(), width: (x + child.width).rounded() - x.rounded(), height: (y + child.height).rounded() - y.rounded())
            x += child.width + rowSpacing
        }
        return (size, frames)
    }

    private func layoutHorizontalRows(_ alignment: VerticalAlignment) {
        guard let geometry = horizontalGeometry(ProposedViewSize(width: view.bounds.width, height: view.bounds.height), alignment: alignment) else { return }
        let offset = (view.bounds.width - geometry.size.width) / 2
        for (id, var frame) in geometry.frames {
            guard let child = entries[id]?.mount.controller.view else { continue }
            frame.origin.x += offset.rounded()
            child.frame = frame
            if let identity = objc_getAssociatedObject(child, &nativeViewIdentityKey) as? NativeViewIdentity {
                identity.logicalParent = view
                identity.logicalFrame = frame
            }
        }
        if view.frame.height != geometry.size.height { view.setFrameSize(CGSize(width: view.frame.width, height: geometry.size.height)) }
    }

    private func layoutRows() {
        guard !isLayingOut else { return }
        isLayingOut = true
        defer { isLayingOut = false }
        if let alignment = horizontalAlignment { layoutHorizontalRows(alignment); return }
        if let columns = gridColumns { layoutGridRows(columns); return }
        if distributesHeight { layoutVerticalStackRows(); return }
        var frames: [AnyHashable: CGRect] = [:]
        var leadingGuides: [AnyHashable: CGFloat] = [:]
        if rowAlignment == .leading {
            for id in order {
                guard let entry = entries[id] else { continue }
                let measured = childSize(entry, proposal: ProposedViewSize(width: view.bounds.width, height: nil)) ?? entry.size
                let width = min(measured.width, view.bounds.width)
                if let storage = objc_getAssociatedObject(entry.mount.controller.view, &nativeAlignmentGuideKey) as? NativeAlignmentStorage {
                    storage.evaluate(CGSize(width: width, height: measured.height))
                    leadingGuides[id] = storage.values[HorizontalAlignment.leading.key] ?? 0
                } else { leadingGuides[id] = 0 }
            }
        }
        let leadingAnchor = leadingGuides.values.max() ?? 0
        var y = view.bounds.minY
        for id in order {
            guard let entry = entries[id] else { continue }
            let measured = childSize(entry, proposal: ProposedViewSize(width: view.bounds.width, height: nil)) ?? entry.size
            let width = rowAlignment == nil ? view.bounds.width : min(measured.width, view.bounds.width)
            var x = view.bounds.minX
            if rowAlignment == .leading { x += leadingAnchor - (leadingGuides[id] ?? 0) }
            else if rowAlignment == .center { x += (view.bounds.width - width) / 2 }
            else if rowAlignment == .trailing { x += view.bounds.width - width }
            entry.mount.controller.view.frame = NSRect(x: x, y: y, width: width, height: measured.height)
            frames[id] = entry.mount.controller.view.frame
            if let identity = objc_getAssociatedObject(entry.mount.controller.view, &nativeViewIdentityKey) as? NativeViewIdentity {
                identity.logicalParent = view
                identity.logicalFrame = frames[id]
            }
            y += measured.height + rowSpacing
        }
        pinSections(frames: frames)
    }
}

extension ZStack: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [_tree.content] }
}

extension ForEach: HostingContent where Content: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        [NativeCollectionContent(rows: data.map { (AnyHashable(identifier($0)), content($0)) })]
    }
}

extension HStack: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeHorizontalStackContent(content: _tree.content, alignment: _tree.root.alignment, spacing: _tree.root.spacing)] }
}

extension VStack: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeVerticalStackContent(content: _tree.content, alignment: _tree.root.alignment, spacing: _tree.root.spacing, distributesHeight: true)] }
}

// The Layout-conforming stacks place subviews the way the view stacks do; inside a hosted view tree they mount the
// same native stack content, and called directly as layouts they measure and place through LayoutSubviews.
internal protocol NativeStackLayout {
    func nativeStackContent<Content: View>(_ content: Content) -> any View
}

private func stackSize(_ subviews: LayoutSubviews, along axis: Axis, spacing: CGFloat?, proposal: ProposedViewSize) -> (CGSize, [CGSize]) {
    let gaps = zip(subviews, subviews.dropFirst()).map { spacing ?? $0.spacing.distance(to: $1.spacing, along: axis) }
    let major = axis == .horizontal ? proposal.width : proposal.height
    let minor = axis == .horizontal ? proposal.height : proposal.width
    func propose(_ length: CGFloat?) -> ProposedViewSize {
        axis == .horizontal ? ProposedViewSize(width: length, height: minor) : ProposedViewSize(width: minor, height: length)
    }
    func length(_ size: CGSize) -> CGFloat { axis == .horizontal ? size.width : size.height }

    var sizes = Array(repeating: CGSize.zero, count: subviews.count)
    if let major {
        // The least flexible subviews are sized first, each offered an even share of what remains.
        let flexibility = subviews.map { length($0.sizeThatFits(propose(.infinity))) - length($0.sizeThatFits(propose(0))) }
        var remaining = max(0, major - gaps.reduce(0, +))
        for (rank, index) in subviews.indices.sorted(by: { flexibility[$0 - subviews.startIndex] < flexibility[$1 - subviews.startIndex] }).enumerated() {
            let size = subviews[index].sizeThatFits(propose(remaining / CGFloat(subviews.count - rank)))
            sizes[index - subviews.startIndex] = size
            remaining = max(0, remaining - length(size))
        }
    } else {
        sizes = subviews.map { $0.sizeThatFits(propose(nil)) }
    }

    let total = sizes.map(length).reduce(0, +) + gaps.reduce(0, +)
    let across = sizes.map { axis == .horizontal ? $0.height : $0.width }.max() ?? 0
    return (axis == .horizontal ? CGSize(width: total, height: across) : CGSize(width: across, height: total), sizes)
}

private func placeStack(_ subviews: LayoutSubviews, along axis: Axis, spacing: CGFloat?, in bounds: CGRect, proposal: ProposedViewSize,
                        offset: (CGSize, CGFloat) -> CGFloat) {
    let (_, sizes) = stackSize(subviews, along: axis, spacing: spacing, proposal: ProposedViewSize(bounds.size))
    var position = axis == .horizontal ? bounds.minX : bounds.minY
    for (index, subview) in zip(subviews.indices, subviews) {
        let size = sizes[index - subviews.startIndex]
        if axis == .horizontal {
            subview.place(at: CGPoint(x: position, y: bounds.minY + offset(size, bounds.height)), proposal: ProposedViewSize(size))
        } else {
            subview.place(at: CGPoint(x: bounds.minX + offset(size, bounds.width), y: position), proposal: ProposedViewSize(size))
        }
        position += axis == .horizontal ? size.width : size.height
        if index + 1 < subviews.endIndex {
            position += spacing ?? subview.spacing.distance(to: subviews[index + 1].spacing, along: axis)
        }
    }
}

private func alignedOffset(_ fraction: CGFloat, _ length: CGFloat, in available: CGFloat) -> CGFloat { (available - length) * fraction }

private extension HorizontalAlignment {
    var fraction: CGFloat { self == .leading ? 0 : self == .trailing ? 1 : 0.5 }
}

private extension VerticalAlignment {
    var fraction: CGFloat { self == .top ? 0 : self == .bottom ? 1 : 0.5 }
}

@frozen public struct HStackLayout: Layout, NativeStackLayout {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?
    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = Void

    public static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .horizontal
        return properties
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        stackSize(subviews, along: .horizontal, spacing: spacing, proposal: proposal).0
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let fraction = alignment.fraction
        placeStack(subviews, along: .horizontal, spacing: spacing, in: bounds, proposal: proposal) { alignedOffset(fraction, $0.height, in: $1) }
    }

    internal func nativeStackContent<Content: View>(_ content: Content) -> any View {
        NativeHorizontalStackContent(content: content, alignment: alignment, spacing: spacing)
    }
}

@frozen public struct VStackLayout: Layout, NativeStackLayout {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = Void

    public static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .vertical
        return properties
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        stackSize(subviews, along: .vertical, spacing: spacing, proposal: proposal).0
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let fraction = alignment.fraction
        placeStack(subviews, along: .vertical, spacing: spacing, in: bounds, proposal: proposal) { alignedOffset(fraction, $0.width, in: $1) }
    }

    internal func nativeStackContent<Content: View>(_ content: Content) -> any View {
        NativeVerticalStackContent(content: content, alignment: alignment, spacing: spacing, distributesHeight: true)
    }
}

@frozen public struct ZStackLayout: Layout, NativeStackLayout {
    public var alignment: Alignment
    @inlinable public init(alignment: Alignment = .center) { self.alignment = alignment }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Cache = Void

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        subviews.map { $0.sizeThatFits(proposal) }.reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(bounds.size))
            subview.place(at: CGPoint(x: bounds.minX + alignedOffset(alignment.horizontal.fraction, size.width, in: bounds.width),
                                      y: bounds.minY + alignedOffset(alignment.vertical.fraction, size.height, in: bounds.height)),
                          proposal: ProposedViewSize(size))
        }
    }

    internal func nativeStackContent<Content: View>(_ content: Content) -> any View { ZStack(alignment: alignment) { content } }
}
