// SwiftUI compatibility runtime: custom Layout containers.
import AppKit

public protocol _VariadicView_ViewRoot: _VariadicView_Root {}
public protocol _VariadicView_UnaryViewRoot: _VariadicView_ViewRoot {}

public extension _VariadicView {
    typealias ViewRoot = _VariadicView_ViewRoot
    typealias UnaryViewRoot = _VariadicView_UnaryViewRoot
}

extension _VariadicView.Tree: View where Root: _VariadicView_ViewRoot, Content: View {
    public var body: Never { fatalError("Variadic trees are mounted by the host") }
}

extension _VariadicView.Tree: HostingContent where Root: _VariadicView_ViewRoot, Content: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        if let root = root as? any NativeLayoutRoot { return [root.nativeContent(content)] }
        return [content]
    }
}

public struct LayoutProperties: Sendable {
    public init() {}
    public var stackOrientation: Axis?
}

public struct ViewSpacing: Sendable {
    // Pomlet uses one spacing for every edge pair, the default stack spacing.
    private var edges: Edge.Set

    public static let zero = ViewSpacing(edges: [])

    public init() { edges = .all }
    private init(edges: Edge.Set) { self.edges = edges }

    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) {
        self.edges.formUnion(other.edges.intersection(edges))
    }

    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing {
        var result = self
        result.formUnion(other, edges: edges)
        return result
    }

    public func distance(to next: ViewSpacing, along axis: Axis) -> CGFloat {
        let (trailing, leading): (Edge.Set, Edge.Set) = axis == .horizontal ? (.trailing, .leading) : (.bottom, .top)
        return edges.contains(trailing) || next.edges.contains(leading) ? 8 : 0
    }
}

public protocol LayoutValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public struct _LayoutTrait<K: LayoutValueKey>: _ViewTraitKey {
    public typealias Value = K.Value
    public static var defaultValue: K.Value { K.defaultValue }
}

@MainActor internal final class NativeLayoutProxy {
    let mount: HostedControllerMount
    var placement: CGRect?

    init(mount: HostedControllerMount) { self.mount = mount }

    func measure(_ proposal: ProposedViewSize) -> CGSize {
        let size = mount.measure(proposal) ?? mount.controller.view.frame.size
        return CGSize(width: size.width.isFinite ? max(0, size.width) : 0, height: size.height.isFinite ? max(0, size.height) : 0)
    }
}

public struct LayoutSubview: Equatable, @unchecked Sendable {
    internal let proxy: NativeLayoutProxy

    // Pomlet does not propagate traits into layout proxies, so every key reads its default.
    public func _trait<K: _ViewTraitKey>(key: K.Type) -> K.Value { K.defaultValue }
    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value { K.defaultValue }
    public var priority: Double { 0 }
    public var spacing: ViewSpacing { ViewSpacing() }

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        MainActor.assumeIsolated { proxy.measure(proposal) }
    }

    public func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        ViewDimensions(size: sizeThatFits(proposal), proposal: CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10))
    }

    public func place(at position: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {
        let size = sizeThatFits(proposal)
        MainActor.assumeIsolated {
            proxy.placement = CGRect(x: position.x - anchor.x * size.width, y: position.y - anchor.y * size.height,
                                     width: size.width, height: size.height)
        }
    }

    public static func == (a: LayoutSubview, b: LayoutSubview) -> Bool { a.proxy === b.proxy }
}

public struct LayoutSubviews: Equatable, RandomAccessCollection, Sendable {
    public typealias SubSequence = LayoutSubviews
    public typealias Element = LayoutSubview
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<LayoutSubviews>

    public var layoutDirection: LayoutDirection
    private let storage: [LayoutSubview]
    private let range: Range<Int>

    internal init(_ storage: [LayoutSubview], layoutDirection: LayoutDirection = .leftToRight) {
        self.storage = storage
        self.range = storage.indices
        self.layoutDirection = layoutDirection
    }

    private init(storage: [LayoutSubview], range: Range<Int>, layoutDirection: LayoutDirection) {
        self.storage = storage
        self.range = range
        self.layoutDirection = layoutDirection
    }

    public var startIndex: Int { range.lowerBound }
    public var endIndex: Int { range.upperBound }
    public subscript(index: Int) -> LayoutSubview { storage[index] }
    public subscript(bounds: Range<Int>) -> LayoutSubviews {
        LayoutSubviews(storage: storage, range: bounds, layoutDirection: layoutDirection)
    }
    public subscript<S: Sequence>(indices: S) -> LayoutSubviews where S.Element == Int {
        LayoutSubviews(indices.map { storage[$0] }, layoutDirection: layoutDirection)
    }

    public static func == (lhs: LayoutSubviews, rhs: LayoutSubviews) -> Bool {
        lhs.layoutDirection == rhs.layoutDirection && Array(lhs) == Array(rhs)
    }
}

@preconcurrency public protocol Layout: Sendable, Animatable {
    static var layoutProperties: LayoutProperties { get }
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews
    func makeCache(subviews: Subviews) -> Cache
    func updateCache(_ cache: inout Cache, subviews: Subviews)
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache)
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat?
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat?
    static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs
}

// Pomlet hosts layouts natively rather than through a view graph.
public extension Layout {
    static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs { _ViewOutputs() }
}

public extension Layout {
    static var layoutProperties: LayoutProperties { LayoutProperties() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = makeCache(subviews: subviews) }
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing {
        subviews.reduce(ViewSpacing.zero) { $0.union($1.spacing) }
    }
}

public extension Layout where Cache == () {
    func makeCache(subviews: Subviews) -> Cache { () }
}

public extension Layout {
    @_disfavoredOverload func callAsFunction<V: View>(_ content: () -> V) -> some View {
        _VariadicView.Tree(_LayoutRoot(self)) { content() }
    }
}

@frozen public struct _LayoutRoot<L: Layout>: _VariadicView_UnaryViewRoot {
    @usableFromInline internal var layout: L
    @inlinable public init(_ layout: L) { self.layout = layout }
    public typealias Body = Never
}

internal protocol NativeLayoutRoot {
    func nativeContent<Content: View>(_ content: Content) -> any View
}

extension _LayoutRoot: NativeLayoutRoot {
    internal func nativeContent<Content: View>(_ content: Content) -> any View {
        if let erased = layout as? AnyLayout { return erased.storage.nativeContent(content) }
        if let stack = layout as? any NativeStackLayout { return stack.nativeStackContent(content) }
        return NativeCustomLayoutContent(layout: layout, content: content)
    }
}

private struct NativeCustomLayoutContent<L: Layout, Content: View>: NSViewControllerRepresentable {
    let layout: L
    let content: Content

    func makeNSViewController(context: Context) -> NativeCustomLayoutController<L> { NativeCustomLayoutController(layout: layout) }

    func updateNSViewController(_ controller: NativeCustomLayoutController<L>, context: Context) {
        var rows = NativeStackRows()
        rows.append(content)
        controller.update(layout: layout, rows: rows.rows)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeCustomLayoutController<L>, context: Context) -> CGSize? {
        controller.measure(proposal)
    }

    static func dismantleNSViewController(_ controller: NativeCustomLayoutController<L>, coordinator: Void) { controller.removeRows() }
}

@MainActor private final class NativeCustomLayoutView: NSView {
    var resized: (() -> Void)?
    override var isFlipped: Bool { true }
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        resized?()
    }
}

@MainActor private final class NativeCustomLayoutController<L: Layout>: NSViewController {
    private struct Entry {
        let proxy: NativeLayoutProxy
        let type: ObjectIdentifier
    }

    private var layout: L
    private var entries: [AnyHashable: Entry] = [:]
    private var order: [AnyHashable] = []

    init(layout: L) {
        self.layout = layout
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let container = NativeCustomLayoutView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        container.resized = { [weak self] in self?.placeRows() }
        view = container
    }

    private var subviews: LayoutSubviews {
        LayoutSubviews(order.compactMap { entries[$0].map { LayoutSubview(proxy: $0.proxy) } })
    }

    func update(layout: L, rows: [(AnyHashable, any View)]) {
        self.layout = layout
        var next: [AnyHashable] = []
        for (id, content) in rows where !next.contains(id) {
            guard let native = nativeControllerContent(content, bounds: view.bounds) else { continue }
            let type = ObjectIdentifier(Swift.type(of: native))
            if let entry = entries[id], entry.type == type {
                entry.proxy.mount.update(native)
            } else {
                remove(id)
                let mount = HostedControllerMount(native)
                addChild(mount.controller)
                view.addSubview(mount.controller.view)
                entries[id] = Entry(proxy: NativeLayoutProxy(mount: mount), type: type)
            }
            next.append(id)
        }
        for id in Array(entries.keys) where !next.contains(id) { remove(id) }
        order = next
        placeRows()
    }

    func measure(_ proposal: ProposedViewSize) -> CGSize {
        let subviews = subviews
        var cache = layout.makeCache(subviews: subviews)
        return layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    private func placeRows() {
        let subviews = subviews
        let bounds = view.bounds
        let proposal = ProposedViewSize(width: bounds.width, height: bounds.height)
        var cache = layout.makeCache(subviews: subviews)
        for subview in subviews { subview.proxy.placement = nil }
        layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        for subview in subviews {
            let frame = subview.proxy.placement ?? CGRect(origin: CGPoint(x: bounds.midX, y: bounds.midY), size: .zero)
            let row = subview.proxy.mount.controller.view
            if row.frame != frame { row.frame = frame }
        }
    }

    private func remove(_ id: AnyHashable) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        entry.proxy.mount.dismantle()
        entry.proxy.mount.controller.view.removeFromSuperview()
        entry.proxy.mount.controller.removeFromParent()
    }

    func removeRows() {
        for id in Array(entries.keys) { remove(id) }
        order = []
    }
}

// A layout whose type can change between updates while its subviews keep their identity.
public struct AnyLayout: Layout {
    fileprivate let storage: AnyLayoutStorage

    public init<L: Layout>(_ layout: L) {
        storage = (layout as? AnyLayout)?.storage ?? TypedLayoutStorage(layout)
    }

    public struct Cache {
        fileprivate var value: Any
    }

    public typealias AnimatableData = EmptyAnimatableData

    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }

    public func makeCache(subviews: Subviews) -> Cache { Cache(value: storage.makeCache(subviews: subviews)) }

    public func updateCache(_ cache: inout Cache, subviews: Subviews) { storage.updateCache(&cache.value, subviews: subviews) }

    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { storage.spacing(subviews: subviews, cache: &cache.value) }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        storage.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache.value)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        storage.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache.value)
    }
}

// Sendable because the wrapped layout is Sendable and the storage is immutable.
internal class AnyLayoutStorage: @unchecked Sendable {
    func makeCache(subviews: LayoutSubviews) -> Any { fatalError() }
    func updateCache(_ cache: inout Any, subviews: LayoutSubviews) { fatalError() }
    func spacing(subviews: LayoutSubviews, cache: inout Any) -> ViewSpacing { fatalError() }
    func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout Any) -> CGSize { fatalError() }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout Any) { fatalError() }
    func nativeContent<Content: View>(_ content: Content) -> any View { fatalError() }
}

private final class TypedLayoutStorage<L: Layout>: AnyLayoutStorage, @unchecked Sendable {
    let layout: L

    init(_ layout: L) { self.layout = layout }

    // A cache made by a layout of another type is replaced.
    private func typed(_ cache: inout Any, subviews: LayoutSubviews, _ body: (inout L.Cache) -> Void) {
        var typed = cache as? L.Cache ?? layout.makeCache(subviews: subviews)
        body(&typed)
        cache = typed
    }

    override func makeCache(subviews: LayoutSubviews) -> Any { layout.makeCache(subviews: subviews) }

    override func updateCache(_ cache: inout Any, subviews: LayoutSubviews) {
        typed(&cache, subviews: subviews) { layout.updateCache(&$0, subviews: subviews) }
    }

    override func spacing(subviews: LayoutSubviews, cache: inout Any) -> ViewSpacing {
        var result = ViewSpacing.zero
        typed(&cache, subviews: subviews) { result = layout.spacing(subviews: subviews, cache: &$0) }
        return result
    }

    override func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout Any) -> CGSize {
        var result = CGSize.zero
        typed(&cache, subviews: subviews) { result = layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &$0) }
        return result
    }

    override func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout Any) {
        typed(&cache, subviews: subviews) { layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &$0) }
    }

    override func nativeContent<Content: View>(_ content: Content) -> any View { _LayoutRoot(layout).nativeContent(content) }
}
