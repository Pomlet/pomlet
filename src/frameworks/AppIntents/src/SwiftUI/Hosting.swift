// SwiftUI compatibility runtime: Hosting.
import AppKit

@MainActor internal protocol NativePrimaryMeasuringController: AnyObject {
    func measurePrimary(_ proposal: ProposedViewSize) -> CGSize?
}

// Opt in only when the wrapper preserves its primary child's layout size.
// Controller inheritance alone does not establish that contract.
internal protocol NativeTransparentContent: NSViewControllerRepresentable
    where NSViewControllerType: NativePrimaryMeasuringController {}

@MainActor internal extension NativeTransparentContent {
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NSViewControllerType, context: Context) -> CGSize? {
        controller.measurePrimary(proposal)
    }
}

@MainActor internal class NativeSingleContentController: NSViewController, NativePrimaryMeasuringController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    override func loadView() { view = NSView(frame: .zero) }
    deinit {
        let cleanup = mount?.dismantle
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }
    func dismantle() {
        mount?.dismantle()
        mount?.controller.removeFromParent()
        mount = nil
        contentType = nil
    }
    func update<Content: View>(_ content: Content) {
        NativeEnvironmentScope.withController(self) { updateScoped(content) }
    }
    func measurePrimary(_ proposal: ProposedViewSize) -> CGSize? { mount?.measure(proposal) }

    private func updateScoped<Content: View>(_ content: Content) {
        guard let native = nativeControllerContent(content, bounds: view.bounds) else {
            dismantle()
            view = NSView(frame: .zero)
            return
        }
        let type = ObjectIdentifier(Swift.type(of: native))
        if type != contentType {
            dismantle()
            let mount = HostedControllerMount(native)
            self.mount = mount
            contentType = type
            addChild(mount.controller)
            view = mount.controller.view
        } else { mount?.update(native) }
    }
}

// Hosts content in a container view of its own that the content fills, for modifiers that act through that view.
@MainActor internal class NativeWrappingController: NSViewController, NativePrimaryMeasuringController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?

    func makeContainer() -> LayerContainer { LayerContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }

    override func loadView() {
        let container = makeContainer()
        view = container
        container.resized = { [weak self] in self?.layoutContent() }
    }
    deinit {
        let cleanup = mount?.dismantle
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }
    func dismantle() {
        mount?.dismantle()
        mount?.controller.view.removeFromSuperview()
        mount?.controller.removeFromParent()
        mount = nil
        contentType = nil
    }
    func update<Content: View>(_ content: Content) {
        guard let native = nativeControllerContent(content, bounds: CGRect(origin: .zero, size: view.bounds.size)) else { dismantle(); return }
        let type = ObjectIdentifier(Swift.type(of: native))
        if type != contentType {
            dismantle()
            let created = HostedControllerMount(native)
            mount = created
            contentType = type
            addChild(created.controller)
            view.addSubview(created.controller.view)
        } else { mount?.update(native) }
        layoutContent()
    }
    func measurePrimary(_ proposal: ProposedViewSize) -> CGSize? { mount?.measure(proposal) }

    private func layoutContent() {
        guard let child = mount?.controller.view else { return }
        child.frame = view.bounds
    }
}

internal protocol HostedViewModifier {
    func hostingContent<Content: View>(_ content: Content) -> any View
}

public struct _PlatformViewRepresentableLayoutOptions: OptionSet {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
}

public enum _IdentifiedViewTree { case empty }

@MainActor public protocol NSViewControllerRepresentable: View where Body == Never {
    associatedtype NSViewControllerType: NSViewController
    func makeNSViewController(context: Context) -> NSViewControllerType
    func updateNSViewController(_ nsViewController: NSViewControllerType, context: Context)
    static func dismantleNSViewController(_ nsViewController: NSViewControllerType, coordinator: Coordinator)
    associatedtype Coordinator = Void
    func makeCoordinator() -> Coordinator
    func _identifiedViewTree(in nsViewController: NSViewControllerType) -> _IdentifiedViewTree
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewControllerType, context: Context) -> CGSize?
    static var _invalidatesSizeOnConstraintChanges: Bool { get }
    static func _layoutOptions(_ provider: NSViewControllerType) -> _PlatformViewRepresentableLayoutOptions
    typealias Context = NSViewControllerRepresentableContext<Self>
    typealias LayoutOptions = _PlatformViewRepresentableLayoutOptions
}

@MainActor public struct NSViewControllerRepresentableContext<Content: NSViewControllerRepresentable> {
    public let coordinator: Content.Coordinator
    public let transaction: Transaction
    public let environment: EnvironmentValues
    fileprivate init(coordinator: Content.Coordinator, environment: EnvironmentValues? = nil) {
        self.coordinator = coordinator
        self.transaction = Transaction()
        self.environment = environment ?? NativeEnvironmentScope.current
    }
}

public extension NSViewControllerRepresentable where Coordinator == Void {
    func makeCoordinator() {}
}

public extension NSViewControllerRepresentable {
    static func dismantleNSViewController(_ nsViewController: NSViewControllerType, coordinator: Coordinator) {}
    func _identifiedViewTree(in nsViewController: NSViewControllerType) -> _IdentifiedViewTree { .empty }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewControllerType, context: Context) -> CGSize? { nil }
    static var _invalidatesSizeOnConstraintChanges: Bool { false }
    static func _layoutOptions(_ provider: NSViewControllerType) -> LayoutOptions { [] }
    nonisolated static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    nonisolated static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
    nonisolated var body: Never { fatalError("Native controller views are mounted by the host") }
}

// SDK compatibility storage used by the legacy representable sizing hooks.
public struct _ProposedSize: Hashable, Sendable {
    fileprivate var width: CGFloat?
    fileprivate var height: CGFloat?
}

public struct _LayoutTraits: Equatable {
    private struct Dimension: Equatable {
        var min: CGFloat
        var ideal: CGFloat
        var max: CGFloat
    }
    private var width: Dimension
    private var height: Dimension
}

@MainActor public protocol NSViewRepresentable: View where Body == Never {
    associatedtype NSViewType: NSView
    func makeNSView(context: Context) -> NSViewType
    func updateNSView(_ nsView: NSViewType, context: Context)
    static func dismantleNSView(_ nsView: NSViewType, coordinator: Coordinator)
    associatedtype Coordinator = Void
    func makeCoordinator() -> Coordinator
    func _identifiedViewTree(in nsView: NSViewType) -> _IdentifiedViewTree
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSViewType, context: Context) -> CGSize?
    func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, nsView: NSViewType)
    func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for nsView: NSViewType)
    static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs)
    static var _invalidatesSizeOnConstraintChanges: Bool { get }
    static func _layoutOptions(_ provider: NSViewType) -> _PlatformViewRepresentableLayoutOptions
    typealias Context = NSViewRepresentableContext<Self>
    typealias LayoutOptions = _PlatformViewRepresentableLayoutOptions
}

@MainActor public struct NSViewRepresentableContext<Content: NSViewRepresentable> {
    public let coordinator: Content.Coordinator
    public let transaction: Transaction
    public let environment: EnvironmentValues

    fileprivate init(coordinator: Content.Coordinator, transaction: Transaction, environment: EnvironmentValues) {
        self.coordinator = coordinator
        self.transaction = transaction
        self.environment = environment
    }
}

public extension NSViewRepresentable where Coordinator == Void {
    func makeCoordinator() {}
}

public extension NSViewRepresentable {
    static func dismantleNSView(_ nsView: NSViewType, coordinator: Coordinator) {}
    func _identifiedViewTree(in nsView: NSViewType) -> _IdentifiedViewTree { .empty }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSViewType, context: Context) -> CGSize? { nil }
    func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, nsView: NSViewType) {}
    func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for nsView: NSViewType) {}
    static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs) {}
    static var _invalidatesSizeOnConstraintChanges: Bool { false }
    static func _layoutOptions(_ provider: NSViewType) -> LayoutOptions { [] }
    func _resetNSView(_ nsView: NSViewType, coordinator: Coordinator, destroy: () -> Void) { destroy() }
    nonisolated static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    nonisolated static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
    nonisolated var body: Never { fatalError("Native views are mounted by the host") }

    fileprivate func nativeControllerContent() -> any NSViewControllerRepresentable {
        NativeViewRepresentableContent(content: self)
    }
}

private struct NativeViewRepresentableContent<Content: NSViewRepresentable>: NSViewControllerRepresentable {
    let content: Content

    func makeCoordinator() -> Content.Coordinator { content.makeCoordinator() }

    private func viewContext(_ context: Context) -> Content.Context {
        Content.Context(coordinator: context.coordinator, transaction: context.transaction, environment: context.environment)
    }

    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = content.makeNSView(context: viewContext(context))
        return controller
    }

    func updateNSViewController(_ controller: NSViewController, context: Context) {
        content.updateNSView(controller.view as! Content.NSViewType, context: viewContext(context))
    }

    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Content.Coordinator) {
        Content.dismantleNSView(controller.view as! Content.NSViewType, coordinator: coordinator)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        content.sizeThatFits(proposal, nsView: nsViewController.view as! Content.NSViewType, context: viewContext(context))
    }
}

// Owned measurements are memoized only within one synchronous traversal.
// Public representable callbacks remain uncached, and updates invalidate the pass.
@MainActor internal enum NativeMeasurementScope {
    private struct Key: Hashable {
        let controller: ObjectIdentifier
        let width: UInt64?
        let height: UInt64?

        init(_ controller: NSViewController, _ proposal: ProposedViewSize) {
            self.controller = ObjectIdentifier(controller)
            width = proposal.width.map { Double($0).bitPattern }
            height = proposal.height.map { Double($0).bitPattern }
        }
    }

    private struct Result {
        let size: CGSize?
    }

    private final class Pass {
        var results: [Key: Result] = [:]
        var revision: UInt64 = 0

        func invalidate() {
            revision &+= 1
            results.removeAll(keepingCapacity: true)
        }
    }

    private static var current: Pass?

    static func withPass<Value>(_ body: () -> Value) -> Value {
        if current != nil { return body() }

        current = Pass()
        defer { current = nil }
        return body()
    }

    static func invalidate() { current?.invalidate() }

    static func measure(
        _ controller: NSViewController, _ proposal: ProposedViewSize, _ body: () -> CGSize?
    ) -> CGSize? {
        withPass {
            let pass = current!
            let key = Key(controller, proposal)
            if let cached = pass.results[key] { return cached.size }

            let revision = pass.revision
            let size = body()
            // Reentrant updates must not repopulate a pass with stale results.
            if pass.revision == revision && pass.results.count < 16_384 {
                pass.results[key] = Result(size: size)
            }
            return size
        }
    }
}

internal final class HostedControllerMount {
    let controller: NSViewController
    let update: (Any) -> Void
    let dismantle: () -> Void
    let measure: (ProposedViewSize) -> CGSize?
    @MainActor init<Content: NSViewControllerRepresentable>(_ content: Content) {
        var current = content
        let coordinator = content.makeCoordinator()
        let snapshot = NativeEnvironmentSnapshot(NativeEnvironmentScope.current)
        let context = Content.Context(coordinator: coordinator, environment: snapshot.value)
        let controller = content.makeNSViewController(context: context)
        self.controller = controller
        NativeEnvironmentScope.bind(snapshot, to: controller)
        self.update = { value in
            if let content = value as? Content {
                NativeMeasurementScope.invalidate()
                current = content
                if NativeEnvironmentScope.isActive { snapshot.value = NativeEnvironmentScope.current }
                NativeEnvironmentScope.withValue(snapshot.value) {
                    let context = Content.Context(coordinator: coordinator, environment: snapshot.value)
                    content.updateNSViewController(controller, context: context)
                }
            }
        }
        self.measure = { proposal in
            NativeMeasurementScope.withPass {
                NativeEnvironmentScope.withValue(snapshot.value) {
                    current.sizeThatFits(proposal, nsViewController: controller, context: Content.Context(coordinator: coordinator, environment: snapshot.value))
                }
            }
        }
        self.dismantle = {
            NativeMeasurementScope.invalidate()
            Content.dismantleNSViewController(controller, coordinator: coordinator)
        }
        NativeMeasurementScope.invalidate()
        NativeEnvironmentScope.withValue(snapshot.value) {
            content.updateNSViewController(controller, context: context)
        }
    }
}

internal protocol HostingContent {
    func hostingContents(in bounds: CGRect) -> [any View]
}

extension AnyView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [storage.value as! any View] }
}

extension ModifiedContent: HostingContent where Content: View, Modifier: ViewModifier {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        if let modifier = modifier as? any HostedViewModifier { return [modifier.hostingContent(content)] }
        guard Modifier.Body.self != Never.self else { return [content] }
        let body = modifier.body(content: _ViewModifier_Content<Modifier>())
        return [body.environment(\EnvironmentValues[modifierContent: NativeModifierContentIndex<Modifier>()], content as any View)]
    }
}

extension _ViewModifier_Content: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        let content = MainActor.assumeIsolated { NativeEnvironmentScope.current[modifierContent: NativeModifierContentIndex<Modifier>()] }
        return content.map { [$0] } ?? []
    }
}

extension Group: HostingContent where Content: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

extension Optional: HostingContent where Wrapped: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        switch self {
        case .some(let content): return [content]
        case .none: return []
        }
    }
}

extension TupleView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        Mirror(reflecting: value).children.compactMap { $0.value as? any View }
    }
}

extension _ConditionalContent: HostingContent where TrueContent: View, FalseContent: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        switch storage {
        case .trueContent(let content): return [content]
        case .falseContent(let content): return [content]
        }
    }
}

@MainActor internal func nativeControllerContent<Value: View>(
    _ value: Value, depth: Int = 0, bounds: CGRect = .zero, useImplicitRootLayout: Bool = false
) -> (any NSViewControllerRepresentable)? {
    precondition(depth < 256, "View body nesting exceeds the hosting limit")
    if let enabled = getenv("POMLET_SWIFTUI_TRACE_HOSTS"), String(cString: enabled) == "1" {
        print("SwiftUI hosting depth=\(depth) view=\(Value.self)")
        fflush(nil)
    }
    if let native = value as? any NSViewControllerRepresentable { return native }
    if let native = value as? any NSViewRepresentable { return native.nativeControllerContent() }

    // Hosting roots arrange transparent groups in the native default vertical stack.
    // Other containers keep their own child-layout policy.
    if useImplicitRootLayout, value is any NativeStackChildren {
        var rows = NativeStackRows()
        rows.append(value)
        guard !rows.rows.isEmpty else { return nil }
        return NativeVerticalStackContent(content: value, alignment: .center, spacing: nil, distributesHeight: true)
    }

    if let container = value as? any HostingContent {
        for child in container.hostingContents(in: bounds) {
            if let native = nativeControllerContent(child, depth: depth + 1, bounds: bounds) { return native }
        }
        return nil
    }

    if Value.Body.self != Never.self {
        let fields = nativeBoundFields(Value.self)
        if !fields.isEmpty { return NativeBoundFieldsContent(value: value, fields: fields) }
        return nativeControllerContent(value.body, depth: depth + 1, bounds: bounds,
                                       useImplicitRootLayout: useImplicitRootLayout)
    }

    return nil
}

public struct NSHostingSizingOptions: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let minSize = Self(rawValue: 1)
    public static let intrinsicContentSize = Self(rawValue: 2)
    public static let maxSize = Self(rawValue: 4)
    public static let preferredContentSize = Self(rawValue: 16)
    public static let standardBounds: Self = [.minSize, .intrinsicContentSize, .maxSize]
}

public struct NSHostingSceneBridgingOptions: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
}

// QUIRK: a hosting view resists compression of its intrinsic (ideal) size only at low priority (250) on
// both axes, below the priority at which a window keeps its size (500). Content whose ideal size is larger
// than its window, such as unwrapped text in a scroll view, then does not grow the window. Not documented.
// Evidence: black-box observation on macOS 27.2.1 (26B131, arm64), tier 2: NSHostingView and
// NSHostingController's view report contentCompressionResistancePriority 250/250 and hugging 250/250.
// Test: tests/swiftui/HostingCompressionResistance.swift
@MainActor private func resistHostedCompressionWeakly(_ view: NSView) {
    view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
}

@MainActor private final class NativeHostingContainer: NSView {
    var sizingOptions: NSHostingSizingOptions = .standardBounds
    var idealSize: (() -> CGSize)?
    // The ideal size layout last read as the intrinsic content size, so that an update of the
    // root that keeps it (an animation frame) does not lay the window out again.
    private var reportedSize: NSSize?
    var sizeBounds: (() -> (min: CGSize, max: CGSize)?)?
    private var sizeConstraints: [NSLayoutConstraint] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        resistHostedCompressionWeakly(self)
    }

    required init?(coder: NSCoder) { return nil }

    override var isFlipped: Bool { true }

    override var fittingSize: NSSize {
        guard !sizingOptions.intersection([.intrinsicContentSize, .preferredContentSize]).isEmpty else { return .zero }
        return idealSize?() ?? .zero
    }

    override var intrinsicContentSize: NSSize {
        guard sizingOptions.contains(.intrinsicContentSize) else {
            return NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
        }
        let size = idealSize?() ?? .zero
        reportedSize = size
        return size
    }

    override func invalidateIntrinsicContentSize() {
        reportedSize = nil
        if window?.contentView === self || !sizeConstraints.isEmpty { needsUpdateConstraints = true }
        super.invalidateIntrinsicContentSize()
    }

    // The root view changed: the intrinsic content size is invalid if it is no longer the one layout read.
    func rootDidUpdate() {
        if let reported = reportedSize, (idealSize?() ?? .zero) != reported { invalidateIntrinsicContentSize() }
        else if window?.contentView === self { needsUpdateConstraints = true }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window?.contentView === self || !sizeConstraints.isEmpty { needsUpdateConstraints = true }
    }

    // The minimum and maximum sizes of the content bound the view with constraints, so a window
    // or sheet whose content view this is takes the content's size. Only a window's content view
    // gets them: nested hosting views are sized by their SwiftUI or autoresizing parents.
    override func updateConstraints() {
        let bounds = window?.contentView === self ? sizeBounds?() : nil
        let wanted: [(NSLayoutConstraint.Attribute, NSLayoutConstraint.Relation, CGFloat)] = bounds.map { bounds in
            var wanted: [(NSLayoutConstraint.Attribute, NSLayoutConstraint.Relation, CGFloat)] = []
            if sizingOptions.contains(.minSize) {
                wanted += [(.width, .greaterThanOrEqual, bounds.min.width), (.height, .greaterThanOrEqual, bounds.min.height)]
            }
            if sizingOptions.contains(.maxSize) {
                if bounds.max.width.isFinite { wanted.append((.width, .lessThanOrEqual, bounds.max.width)) }
                if bounds.max.height.isFinite { wanted.append((.height, .lessThanOrEqual, bounds.max.height)) }
            }
            return wanted
        } ?? []
        let current = sizeConstraints.map { ($0.firstAttribute, $0.relation, $0.constant) }
        if !wanted.elementsEqual(current, by: { $0 == $1 }) {
            NSLayoutConstraint.deactivate(sizeConstraints)
            sizeConstraints = wanted.map { attribute, relation, constant in
                NSLayoutConstraint(item: self, attribute: attribute, relatedBy: relation, toItem: nil,
                                   attribute: .notAnAttribute, multiplier: 1, constant: constant)
            }
            NSLayoutConstraint.activate(sizeConstraints)
        }
        super.updateConstraints()
    }
}

@MainActor open class NSHostingController<Content: View>: NSViewController {
    public var rootView: Content {
        didSet {
            if let container = nativeContainer { updateRoot(in: container) }
        }
    }
    private var nativeMount: HostedControllerMount?
    private var nativeType: ObjectIdentifier?
    private var nativeContainer: NSView?
    public var sizingOptions: NSHostingSizingOptions = .standardBounds {
        didSet {
            (nativeContainer as? NativeHostingContainer)?.sizingOptions = sizingOptions
            nativeContainer?.invalidateIntrinsicContentSize()
        }
    }
    public var sceneBridgingOptions: NSHostingSceneBridgingOptions = []

    public init(rootView: Content) {
        self.rootView = rootView
        super.init(nibName: nil, bundle: nil)
    }

    required public init?(coder: NSCoder) { return nil }

    public init?(coder: NSCoder, rootView: Content) {
        self.rootView = rootView
        super.init(coder: coder)
    }

    deinit {
        let cleanup = nativeMount?.dismantle
        if Thread.isMainThread {
            cleanup?()
        } else {
            DispatchQueue.main.async { cleanup?() }
        }
    }

    override open func loadView() {
        let container = NativeHostingContainer(frame: .zero)
        container.sizingOptions = sizingOptions
        container.idealSize = { [weak self] in self?.measureRoot(ProposedViewSize(width: nil, height: nil)) ?? .zero }
        container.sizeBounds = { [weak self] in
            guard let self, let min = measureRoot(.zero) else { return nil }
            return (min, measureRoot(.infinity) ?? CGSize(width: CGFloat.infinity, height: .infinity))
        }
        self.view = container
        nativeContainer = container
        updateRoot(in: container)
    }

    internal final func measureRoot(_ proposal: ProposedViewSize) -> CGSize? {
        _ = view
        if rootView is EmptyView {
            return CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
        }
        guard let nativeMount else { return nil }
        if let measured = nativeMount.measure(proposal) { return measured }
        // An unsupported maximum proposal must not become a cached finite limit.
        if proposal.width?.isFinite == false || proposal.height?.isFinite == false { return nil }

        let intrinsic = nativeMount.controller.view.intrinsicContentSize
        let width = intrinsic.width >= 0
            ? max(intrinsic.width, proposal.width ?? intrinsic.width)
            : proposal.width ?? 10
        let height = intrinsic.height >= 0
            ? max(intrinsic.height, proposal.height ?? intrinsic.height)
            : proposal.height ?? 10
        return CGSize(width: width, height: height)
    }

    public func sizeThatFits(in size: CGSize) -> CGSize {
        if let measured = measureRoot(ProposedViewSize(width: size.width, height: size.height)) { return measured }
        if size.width == .infinity || size.height == .infinity { return size }
        return .zero
    }

    private func removeRoot() {
        nativeMount?.dismantle()
        nativeMount?.controller.view.removeFromSuperview()
        nativeMount?.controller.removeFromParent()
        nativeMount = nil
        nativeType = nil
    }

    private func updateRoot(in container: NSView) {
        defer { (container as? NativeHostingContainer)?.rootDidUpdate() }

        guard let native = nativeControllerContent(rootView, bounds: container.bounds, useImplicitRootLayout: true) else {
            removeRoot()
            return
        }

        let type = ObjectIdentifier(Swift.type(of: native))
        if type == nativeType, let mount = nativeMount {
            mount.update(native)
            mount.controller.view.frame = container.bounds
            return
        }

        removeRoot()
        let mount = HostedControllerMount(native)
        nativeMount = mount
        nativeType = type
        addChild(mount.controller)
        let childView = mount.controller.view
        childView.frame = container.bounds
        childView.autoresizingMask = [.width, .height]
        container.addSubview(childView)
    }
}

// A view that hosts a SwiftUI root: the container of an NSHostingController fills it, so both share
// one measuring and update path.
@MainActor open class NSHostingView<Content: View>: NSView {
    private let controller: NSHostingController<Content>

    public var rootView: Content {
        get { controller.rootView }
        set {
            controller.rootView = newValue
            invalidateIntrinsicContentSize()
        }
    }

    public var sizingOptions: NSHostingSizingOptions {
        get { controller.sizingOptions }
        set {
            controller.sizingOptions = newValue
            invalidateIntrinsicContentSize()
        }
    }

    public var safeAreaRegions: SafeAreaRegions = .all

    required public init(rootView: Content) {
        controller = NSHostingController(rootView: rootView)
        super.init(frame: .zero)
        mountContent()
    }

    public init?(coder: NSCoder, rootView: Content) {
        controller = NSHostingController(rootView: rootView)
        super.init(coder: coder)
        mountContent()
    }

    required public init?(coder: NSCoder) { return nil }

    private func mountContent() {
        resistHostedCompressionWeakly(self)
        let content = controller.view
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }

    override open var isFlipped: Bool { true }

    override open var intrinsicContentSize: NSSize { controller.view.intrinsicContentSize }

    override open var fittingSize: NSSize { controller.view.fittingSize }

    override open func invalidateIntrinsicContentSize() {
        controller.view.invalidateIntrinsicContentSize()
        super.invalidateIntrinsicContentSize()
    }
}

extension NSWindow {
    // A SwiftUI view presented as a sheet of a window; it changes the sheet's root view and ends the sheet.
    @MainActor public final class HostingSheetRepresentation<Content: View> {
        fileprivate let controller: NSHostingController<Content>
        fileprivate let sheet: NSWindow

        fileprivate init(controller: NSHostingController<Content>, sheet: NSWindow) {
            self.controller = controller
            self.sheet = sheet
        }

        public var rootView: Content {
            get { controller.rootView }
            set { controller.rootView = newValue }
        }
    }

    @discardableResult @MainActor
    public func beginSheet<V: View>(content: () -> V, completionHandler: (() -> Void)? = nil) -> HostingSheetRepresentation<V> {
        let controller = NSHostingController(rootView: content())
        let sheet = NSWindow(contentViewController: controller)
        beginSheet(sheet) { _ in completionHandler?() }
        return HostingSheetRepresentation(controller: controller, sheet: sheet)
    }

    @MainActor public func endSheet<V: View>(_ sheet: HostingSheetRepresentation<V>) { endSheet(sheet.sheet) }
}
