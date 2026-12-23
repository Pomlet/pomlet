// SwiftUI compatibility runtime: ScrollView.
import AppKit

public struct ScrollIndicatorVisibility: Equatable {
    private let value: UInt8
    public static let automatic = Self(value: 0)
    public static let visible = Self(value: 1)
    public static let hidden = Self(value: 2)
    public static let never = Self(value: 3)
}

public struct ScrollIndicatorModifier: ViewModifier {
    public var visibility: ScrollIndicatorVisibility
    public var axes: Axis.Set
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@MainActor private final class ScrollReaderScope {
    weak var root: NSView?
    private var pending: (AnyHashable, UnitPoint?)?
    func bind(_ root: NSView) {
        self.root = root
        if let pending { self.pending = nil; scrollTo(pending.0, anchor: pending.1) }
    }
    func scrollTo(_ id: AnyHashable, anchor: UnitPoint?) {
        guard let root else { pending = (id, anchor); return }
        func find(_ view: NSView) -> NSView? {
            if viewIdentity(view) == id { return view }
            for child in view.subviews { if let found = find(child) { return found } }
            return nil
        }
        guard let target = find(root), let scroll = target.enclosingScrollView, let document = scroll.documentView else { return }
        let identity = objc_getAssociatedObject(target, &nativeViewIdentityKey) as? NativeViewIdentity
        let rectangle: CGRect
        if let parent = identity?.logicalParent, let frame = identity?.logicalFrame { rectangle = parent.convert(frame, to: document) }
        else { rectangle = target.convert(target.bounds, to: document) }
        if let anchor {
            let viewport = scroll.contentView.bounds.size
            let vertical = document.isFlipped ? anchor.y : 1 - anchor.y
            let point = NSPoint(x: rectangle.minX + (rectangle.width - viewport.width) * anchor.x,
                                y: rectangle.minY + (rectangle.height - viewport.height) * vertical)
            scroll.contentView.scroll(to: point)
            scroll.reflectScrolledClipView(scroll.contentView)
        } else { _ = document.scrollToVisible(rectangle) }
    }
}

public struct ScrollViewProxy {
    private let scope: ScrollReaderScope
    fileprivate init(scope: ScrollReaderScope) { self.scope = scope }
    @MainActor public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) { scope.scrollTo(AnyHashable(id), anchor: anchor) }
}

@frozen public struct ScrollViewReader<Content: View>: View {
    public var content: (ScrollViewProxy) -> Content
    public init(content: @escaping (ScrollViewProxy) -> Content) { self.content = content }
    public var body: some View { NativeScrollReaderContent(content: content) }
}

private struct NativeScrollReaderContent<Content: View>: NativeTransparentContent {
    let content: (ScrollViewProxy) -> Content
    func makeNSViewController(context: Context) -> NativeScrollReaderController { NativeScrollReaderController(nibName: nil, bundle: nil) }
    func updateNSViewController(_ controller: NativeScrollReaderController, context: Context) {
        controller.update(content(ScrollViewProxy(scope: controller.scope)))
        controller.scope.bind(controller.view)
    }
    static func dismantleNSViewController(_ controller: NativeScrollReaderController, coordinator: Void) {
        controller.scope.root = nil
        controller.dismantle()
    }
}

@MainActor private final class NativeScrollReaderController: NativeSingleContentController {
    let scope: ScrollReaderScope
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        scope = ScrollReaderScope()
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }
    required init?(coder: NSCoder) { nil }
}

extension ScrollViewReader: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

public struct ScrollView<Content: View>: View {
    public var content: Content
    public var axes: Axis.Set
    public var showsIndicators: Bool
    public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content()
    }
    public var body: some View { NativeScrollContent(content: content, axes: axes, showsIndicators: showsIndicators) }
}

private struct NativeScrollContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let axes: Axis.Set
    let showsIndicators: Bool
    func makeNSViewController(context: Context) -> NativeScrollController { NativeScrollController() }
    func updateNSViewController(_ controller: NativeScrollController, context: Context) {
        controller.update(content: content, axes: axes, showsIndicators: showsIndicators)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeScrollController, context: Context) -> CGSize? {
        controller.measure(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeScrollController, coordinator: Void) { controller.dismantle() }
}

@MainActor private final class NativeScrollView: NSScrollView {
    var resized: (() -> Void)?

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        resized?()
    }
}

@MainActor private final class NativeScrollDocumentView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor internal final class NativeScrollController: NSViewController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private var documentSize: CGSize = .zero
    private let document = NativeScrollDocumentView(frame: .zero)
    private var axes: Axis.Set = .vertical
    private var isFittingDocument = false

    override func loadView() {
        let scroll = NativeScrollView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        view = scroll
        scroll.resized = { [weak self] in self?.fitDocument() }
    }
    deinit {
        let cleanup = mount?.dismantle
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }
    private func removeContent() {
        mount?.dismantle()
        mount?.controller.view.removeFromSuperview()
        mount?.controller.removeFromParent()
        mount = nil
        contentType = nil
        documentSize = .zero
    }
    func dismantle() {
        removeContent()
        (view as! NSScrollView).documentView = nil
    }
    func update<Content: View>(content: Content, axes: Axis.Set, showsIndicators: Bool) {
        self.axes = axes
        let scroll = view as! NSScrollView
        scroll.hasHorizontalScroller = showsIndicators && axes.contains(.horizontal)
        scroll.hasVerticalScroller = showsIndicators && axes.contains(.vertical)
        guard let native = nativeControllerContent(content, bounds: scroll.contentView.bounds) else {
            removeContent()
            scroll.documentView = nil
            return
        }
        let type = ObjectIdentifier(Swift.type(of: native))
        if contentType != type {
            removeContent()
            let mount = HostedControllerMount(native)
            self.mount = mount
            contentType = type
            addChild(mount.controller)
            document.addSubview(mount.controller.view)
            if scroll.documentView !== document { scroll.documentView = document }
            documentSize = mount.controller.view.frame.size
        } else {
            let previousSize = mount?.controller.view.frame.size
            mount?.update(native)
            if let updatedSize = mount?.controller.view.frame.size, let previousSize {
                if updatedSize.width != previousSize.width { documentSize.width = updatedSize.width }
                if updatedSize.height != previousSize.height { documentSize.height = updatedSize.height }
            }
        }
        fitDocument()
        if let root = mount?.controller { bindCollectionViewports(root, to: scroll.contentView) }
    }

    private func measuredDocument(_ proposal: ProposedViewSize) -> CGSize {
        let offered = ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width,
                                       height: axes.contains(.vertical) ? nil : proposal.height)
        if let measured = mount?.measure(offered) { return measured }

        // Representables without a measurement keep their authored dimensions
        // on scrolling axes and follow the viewport on the other axes.
        return CGSize(width: axes.contains(.horizontal) ? documentSize.width : offered.width ?? documentSize.width,
                      height: axes.contains(.vertical) ? documentSize.height : offered.height ?? documentSize.height)
    }

    func measure(_ proposal: ProposedViewSize) -> CGSize {
        let document = measuredDocument(proposal)
        return CGSize(width: axes.contains(.horizontal) ? proposal.width ?? document.width : document.width,
                      height: axes.contains(.vertical) ? proposal.height ?? document.height : document.height)
    }

    private func fitDocument() {
        guard !isFittingDocument, let child = mount?.controller.view else { return }
        isFittingDocument = true
        defer { isFittingDocument = false }

        let scroll = view as! NSScrollView
        let size = measuredDocument(ProposedViewSize(width: scroll.contentSize.width, height: scroll.contentSize.height))
        if document.frame.size != size { document.setFrameSize(size) }
        child.frame = document.bounds
        child.autoresizingMask = []
    }
}

extension ScrollView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

// macOS 26 scroll edge effects blur or fade content under bars. Pomlet's scroll views draw none, so the
// modifier keeps the view as it is.
public struct ScrollEdgeEffectStyle: Hashable, Sendable {
    private enum Kind: Hashable, Sendable { case automatic, hard, soft }

    private let kind: Kind

    public static let automatic = ScrollEdgeEffectStyle(kind: .automatic)
    public static let hard = ScrollEdgeEffectStyle(kind: .hard)
    public static let soft = ScrollEdgeEffectStyle(kind: .soft)
}

// How a search field in a toolbar collapses. Pomlet puts no search fields in toolbars, so the modifier
// keeps the view as it is.
public struct SearchToolbarBehavior: Hashable, Sendable {
    private enum Kind: Hashable, Sendable { case automatic, minimize }

    private let kind: Kind

    public static let automatic = SearchToolbarBehavior(kind: .automatic)
    public static let minimize = SearchToolbarBehavior(kind: .minimize)
}

public extension View {
    func scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View { self }

    func searchToolbarBehavior(_ behavior: SearchToolbarBehavior) -> some View { self }
}

@frozen public enum Visibility: Hashable, CaseIterable, Sendable {
    case automatic
    case visible
    case hidden
}

// Native scroll views draw no separate content background, so the setting has nothing to hide.
private struct NativeScrollContentBackgroundModifier: ViewModifier {
    let visibility: Visibility
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func scrollContentBackground(_ visibility: Visibility) -> some View {
        ModifiedContent(content: self, modifier: NativeScrollContentBackgroundModifier(visibility: visibility))
    }
}

public struct ContentMarginPlacement: Sendable {
    private let kind: Int
    public static var automatic: ContentMarginPlacement { ContentMarginPlacement(kind: 0) }
    public static var scrollContent: ContentMarginPlacement { ContentMarginPlacement(kind: 1) }
    public static var scrollIndicators: ContentMarginPlacement { ContentMarginPlacement(kind: 2) }
}

public extension View {
    nonisolated func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View { self }
    nonisolated func presentationBackground<S: ShapeStyle>(_ style: S) -> some View { self }
}

// A scroll position records the latest request; Pomlet's scroll views neither follow nor report it yet.
public struct ScrollPosition: Sendable, Equatable {
    private enum Target: Sendable {
        case none
        case view(any Hashable & Sendable, UnitPoint?)
        case edge(Edge)
        case point(x: CGFloat?, y: CGFloat?)
    }

    private var target: Target = .none
    public var isPositionedByUser = false

    public init(id: some Hashable & Sendable, anchor: UnitPoint? = nil) { target = .view(id, anchor) }
    public init(idType: (some Hashable & Sendable).Type = Never.self) {}
    public init(idType: (some Hashable & Sendable).Type = Never.self, edge: Edge) { target = .edge(edge) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, point: CGPoint) { target = .point(x: point.x, y: point.y) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat, y: CGFloat) { target = .point(x: x, y: y) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat) { target = .point(x: x, y: nil) }
    public init(idType: (some Hashable & Sendable).Type = Never.self, y: CGFloat) { target = .point(x: nil, y: y) }

    public mutating func scrollTo(id: some Hashable & Sendable, anchor: UnitPoint? = nil) { request(.view(id, anchor)) }
    public mutating func scrollTo(edge: Edge) { request(.edge(edge)) }
    public mutating func scrollTo(point: CGPoint) { request(.point(x: point.x, y: point.y)) }
    public mutating func scrollTo(x: CGFloat, y: CGFloat) { request(.point(x: x, y: y)) }
    public mutating func scrollTo(x: CGFloat) { request(.point(x: x, y: nil)) }
    public mutating func scrollTo(y: CGFloat) { request(.point(x: nil, y: y)) }

    private mutating func request(_ target: Target) {
        self.target = target
        isPositionedByUser = false
    }

    public var edge: Edge? { if case .edge(let edge) = target { return edge }; return nil }

    public var point: CGPoint? {
        if case .point(let x?, let y?) = target { return CGPoint(x: x, y: y) }
        return nil
    }

    public var x: CGFloat? { if case .point(let x, _) = target { return x }; return nil }
    public var y: CGFloat? { if case .point(_, let y) = target { return y }; return nil }

    public var viewID: (any Hashable & Sendable)? { if case .view(let id, _) = target { return id }; return nil }
    public func viewID<T: Hashable & Sendable>(type: T.Type) -> T? { viewID as? T }

    public static func == (lhs: ScrollPosition, rhs: ScrollPosition) -> Bool {
        guard lhs.isPositionedByUser == rhs.isPositionedByUser else { return false }
        switch (lhs.target, rhs.target) {
        case (.none, .none): return true
        case let (.view(a, anchorA), .view(b, anchorB)): return AnyHashable(a) == AnyHashable(b) && anchorA == anchorB
        case let (.edge(a), .edge(b)): return a == b
        case let (.point(xA, yA), .point(xB, yB)): return xA == xB && yA == yB
        default: return false
        }
    }
}

public extension View {
    nonisolated func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View { self }
}
