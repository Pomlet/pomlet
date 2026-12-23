// SwiftUI compatibility runtime: Layout.
import AppKit

@frozen public struct HorizontalAlignment: Equatable {
    public let key: AlignmentKey
    private init(_ key: UInt) { self.key = AlignmentKey(bits: key) }
    public static let leading = Self(2)
    public static let center = Self(4)
    public static let trailing = Self(6)
}

@frozen public struct VerticalAlignment: Equatable {
    public let key: AlignmentKey
    private init(_ key: UInt) { self.key = AlignmentKey(bits: key) }
    public static let top = Self(9)
    public static let center = Self(11)
    public static let bottom = Self(13)
    public static let firstTextBaseline = Self(15)
    public static let lastTextBaseline = Self(17)
}

@frozen public struct Alignment: Equatable {
    public var horizontal: HorizontalAlignment
    public var vertical: VerticalAlignment
    public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {
        self.horizontal = horizontal
        self.vertical = vertical
    }
    public static let center = Self(horizontal: .center, vertical: .center)
    public static let leading = Self(horizontal: .leading, vertical: .center)
    public static let trailing = Self(horizontal: .trailing, vertical: .center)
    public static let top = Self(horizontal: .center, vertical: .top)
    public static let bottom = Self(horizontal: .center, vertical: .bottom)
    public static let bottomLeading = Self(horizontal: .leading, vertical: .bottom)
    public static let topLeading = Self(horizontal: .leading, vertical: .top)
    public static let topTrailing = Self(horizontal: .trailing, vertical: .top)
    public static let bottomTrailing = Self(horizontal: .trailing, vertical: .bottom)
}

@frozen public struct EdgeInsets: Equatable {
    public var top: CGFloat
    public var leading: CGFloat
    public var bottom: CGFloat
    public var trailing: CGFloat
    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }
    public init(_all value: CGFloat) {
        self.init(top: value, leading: value, bottom: value, trailing: value)
    }
}

@frozen public enum Edge: Int8 {
    case top, leading, bottom, trailing
    @frozen public struct Set: OptionSet {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let top = Self(rawValue: 1)
        public static let leading = Self(rawValue: 2)
        public static let bottom = Self(rawValue: 4)
        public static let trailing = Self(rawValue: 8)
        public static let all: Self = [.top, .leading, .bottom, .trailing]
        public static let horizontal: Self = [.leading, .trailing]
        public static let vertical: Self = [.top, .bottom]

        public init(_ edge: Edge) { self.init(rawValue: 1 << edge.rawValue) }
    }
}

@frozen public enum VerticalEdge: Int8, CaseIterable, Sendable {
    case top, bottom

    @frozen public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let top = Self(rawValue: 1)
        public static let bottom = Self(rawValue: 2)
        public static let all: Self = [.top, .bottom]

        public init(_ edge: VerticalEdge) { self.init(rawValue: 1 << edge.rawValue) }
    }
}

@frozen public struct _SafeAreaIgnoringLayout: ViewModifier, Animatable, Sendable {
    public var edges: Edge.Set
    public init(edges: Edge.Set = .all) { self.edges = edges }
    public typealias AnimatableData = EmptyAnimatableData
    public typealias Body = Never
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

// The hosting view reports no safe area insets, so there is nothing to extend into.
@frozen public struct _SafeAreaRegionsIgnoringLayout: ViewModifier {
    public var regions: SafeAreaRegions
    public var edges: Edge.Set
    @inlinable public init(regions: SafeAreaRegions, edges: Edge.Set) {
        self.regions = regions
        self.edges = edges
    }
    public typealias Body = Never
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func edgesIgnoringSafeArea(_ edges: Edge.Set) -> some View {
        modifier(_SafeAreaIgnoringLayout(edges: edges))
    }
    @inlinable nonisolated func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View {
        modifier(_SafeAreaRegionsIgnoringLayout(regions: regions, edges: edges))
    }
}

@frozen public struct _PaddingLayout: ViewModifier {
    public var edges: Edge.Set
    public var insets: EdgeInsets?
    public init(edges: Edge.Set = .all, insets: EdgeInsets?) {
        self.edges = edges
        self.insets = insets
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    @inlinable nonisolated func padding(_ insets: EdgeInsets) -> some View {
        modifier(_PaddingLayout(insets: insets))
    }
    @inlinable nonisolated func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
        let insets = length.map { EdgeInsets(_all: $0) }
        return modifier(_PaddingLayout(edges: edges, insets: insets))
    }
    @inlinable nonisolated func padding(_ length: CGFloat) -> some View {
        padding(.all, length)
    }
}

@frozen public struct _FrameLayout: ViewModifier {
    public let width: CGFloat?
    public let height: CGFloat?
    public let alignment: Alignment
    public init(width: CGFloat?, height: CGFloat?, alignment: Alignment) {
        self.width = width
        self.height = height
        self.alignment = alignment
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(_FrameLayout(width: width, height: height, alignment: alignment))
    }
}

extension _FrameLayout: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeFrameContent(content: content, layout: self)
    }
}

private struct NativeFrameContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let layout: _FrameLayout

    func makeNSViewController(context: Context) -> NativeFrameController { NativeFrameController() }
    func updateNSViewController(_ controller: NativeFrameController, context: Context) {
        controller.update(content, layout: layout)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeFrameController, context: Context) -> CGSize? {
        controller.measure(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeFrameController, coordinator: Void) { controller.dismantle() }
}

extension _PaddingLayout: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativePaddingContent(content: content, layout: self)
    }
}

private struct NativePaddingContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let layout: _PaddingLayout

    func makeNSViewController(context: Context) -> NativeFrameController { NativeFrameController() }
    func updateNSViewController(_ controller: NativeFrameController, context: Context) {
        controller.update(content, policy: .padding(layout))
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeFrameController, context: Context) -> CGSize? {
        controller.measure(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeFrameController, coordinator: Void) { controller.dismantle() }
}

@MainActor private final class NativeFrameController: NSViewController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private var policy = NativeFramePolicy.fixed(_FrameLayout(width: nil, height: nil, alignment: .center))

    override func loadView() {
        let container = LayerContainer(frame: .zero)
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

    func update<Content: View>(_ content: Content, layout: _FrameLayout) {
        update(content, policy: .fixed(layout))
    }

    func update<Content: View>(_ content: Content, policy: NativeFramePolicy) {
        NativeEnvironmentScope.withController(self) {
            self.policy = policy
            guard let native = nativeControllerContent(content, bounds: view.bounds) else {
                dismantle()
                return
            }

            let type = ObjectIdentifier(Swift.type(of: native))
            if type == contentType { mount?.update(native) }
            else {
                dismantle()
                let created = HostedControllerMount(native)
                mount = created
                contentType = type
                addChild(created.controller)
                view.addSubview(created.controller.view)
            }
            layoutContent()
        }
    }

    private func childSize(_ proposal: ProposedViewSize) -> CGSize? {
        guard let mount else { return .zero }
        let childProposal = policy.childProposal(proposal)
        if let result = mount.measure(childProposal) { return result }
        if childProposal.width?.isFinite == false || childProposal.height?.isFinite == false { return nil }

        let intrinsic = mount.controller.view.intrinsicContentSize
        // AppKit's no-intrinsic-metric sentinel must not become a negative frame.
        return CGSize(width: intrinsic.width >= 0 ? intrinsic.width : childProposal.width ?? 10,
                      height: intrinsic.height >= 0 ? intrinsic.height : childProposal.height ?? 10)
    }

    func measure(_ proposal: ProposedViewSize) -> CGSize? {
        if let child = childSize(proposal) { return policy.reportedSize(child, proposal: proposal) }
        // Explicit frame bounds remain meaningful when its child cannot answer
        // an infinite proposal. Unknown axes must remain unbounded.
        let unbounded = CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
        let bounded = policy.reportedSize(unbounded, proposal: proposal)
        return bounded.width.isFinite || bounded.height.isFinite ? bounded : nil
    }

    private func layoutContent() {
        guard let child = mount?.controller.view else { return }
        let bounds = view.bounds
        let proposal = ProposedViewSize(width: bounds.width, height: bounds.height)
        guard let size = childSize(proposal) else { return }
        let frameSize = policy.reportedSize(size, proposal: proposal)
        guard frameSize.width.isFinite && frameSize.height.isFinite else {
            let size = CGSize(width: frameSize.width.isFinite ? size.width : 0,
                              height: frameSize.height.isFinite ? size.height : 0)
            setGeometry(of: child,
                        frame: CGRect(x: bounds.minX, y: view.isFlipped ? bounds.minY : bounds.maxY - size.height,
                                      width: size.width, height: size.height),
                        bounds: CGRect(origin: .zero, size: size))
            return
        }
        let alignment = policy.alignment
        let frame = CGRect(x: bounds.midX - frameSize.width / 2, y: bounds.midY - frameSize.height / 2,
                           width: frameSize.width, height: frameSize.height)
        let x = alignment.horizontal == .leading ? frame.minX : alignment.horizontal == .trailing ? frame.maxX - size.width : frame.midX - size.width / 2
        let top = alignment.vertical == .top
        let bottom = alignment.vertical == .bottom
        let y: CGFloat
        if top { y = view.isFlipped ? frame.minY : frame.maxY - size.height }
        else if bottom { y = view.isFlipped ? frame.maxY - size.height : frame.minY }
        else { y = frame.midY - size.height / 2 }
        let insets = policy.paddingInsets
        setGeometry(of: child,
                    frame: CGRect(x: x + insets.leading, y: y + (view.isFlipped ? insets.top : -insets.top),
                                  width: size.width, height: size.height),
                    bounds: CGRect(origin: .zero, size: size))
    }

    private func setGeometry(of child: NSView, frame: CGRect, bounds: CGRect) {
        let changed = child.frame != frame || child.bounds != bounds
        child.frame = frame
        child.bounds = bounds
        if changed { child.needsDisplay = true }
    }
}

private enum NativeFramePolicy {
    case fixed(_FrameLayout)
    case flexible(_FlexFrameLayout)
    case padding(_PaddingLayout)

    var alignment: Alignment {
        switch self {
        case .fixed(let layout): return layout.alignment
        case .flexible(let layout): return layout.alignment
        case .padding: return .topLeading
        }
    }

    var paddingInsets: EdgeInsets {
        guard case .padding(let layout) = self else { return EdgeInsets(_all: 0) }
        let insets = layout.insets ?? EdgeInsets(_all: 16)
        return EdgeInsets(top: layout.edges.contains(.top) ? insets.top : 0,
                          leading: layout.edges.contains(.leading) ? insets.leading : 0,
                          bottom: layout.edges.contains(.bottom) ? insets.bottom : 0,
                          trailing: layout.edges.contains(.trailing) ? insets.trailing : 0)
    }

    private func fixedDimension(_ value: CGFloat?) -> CGFloat? {
        value.flatMap { $0.isFinite ? max(0, $0) : nil }
    }

    func childProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        switch self {
        case .fixed(let layout):
            return ProposedViewSize(width: fixedDimension(layout.width) ?? proposal.width,
                                    height: fixedDimension(layout.height) ?? proposal.height)
        case .flexible(let layout):
            return ProposedViewSize(width: NativeFlexFrameAxis(minimum: layout.minWidth, ideal: layout.idealWidth, maximum: layout.maxWidth).propose(proposal.width),
                                    height: NativeFlexFrameAxis(minimum: layout.minHeight, ideal: layout.idealHeight, maximum: layout.maxHeight).propose(proposal.height))
        case .padding:
            let insets = paddingInsets
            return ProposedViewSize(width: proposal.width.map { max(0, $0 - insets.leading - insets.trailing) },
                                    height: proposal.height.map { max(0, $0 - insets.top - insets.bottom) })
        }
    }

    func reportedSize(_ child: CGSize, proposal: ProposedViewSize) -> CGSize {
        switch self {
        case .fixed(let layout):
            return CGSize(width: fixedDimension(layout.width) ?? child.width,
                          height: fixedDimension(layout.height) ?? child.height)
        case .flexible(let layout):
            return CGSize(width: NativeFlexFrameAxis(minimum: layout.minWidth, ideal: layout.idealWidth, maximum: layout.maxWidth).report(child.width, offered: proposal.width),
                          height: NativeFlexFrameAxis(minimum: layout.minHeight, ideal: layout.idealHeight, maximum: layout.maxHeight).report(child.height, offered: proposal.height))
        case .padding:
            let insets = paddingInsets
            return CGSize(width: max(0, child.width + insets.leading + insets.trailing),
                          height: max(0, child.height + insets.top + insets.bottom))
        }
    }
}

private struct NativeFlexFrameAxis {
    let minimum: CGFloat?
    let ideal: CGFloat?
    let maximum: CGFloat?

    private static func lower(_ lhs: CGFloat, _ rhs: CGFloat) -> CGFloat {
        lhs.isNaN || rhs.isNaN ? .nan : min(lhs, rhs)
    }
    private static func upper(_ lhs: CGFloat, _ rhs: CGFloat) -> CGFloat {
        lhs.isNaN || rhs.isNaN ? .nan : max(lhs, rhs)
    }

    init(minimum: CGFloat?, ideal: CGFloat?, maximum: CGFloat?) {
        let minimum = minimum.map { Self.upper(0, $0) }
        let ideal = ideal.map { Self.upper(Self.upper(0, $0), minimum ?? 0) }
        self.minimum = minimum
        self.ideal = ideal
        self.maximum = maximum.map { Self.upper(Self.upper(0, $0), ideal ?? 0) }
    }

    func propose(_ offered: CGFloat?) -> CGFloat? {
        guard var result = offered ?? ideal else { return nil }
        if let minimum { result = Self.upper(result, minimum) }
        if let maximum { result = Self.lower(result, maximum) }
        return result
    }

    func report(_ child: CGFloat, offered: CGFloat?) -> CGFloat {
        let natural = offered == nil ? ideal ?? child : child
        switch (minimum, maximum) {
        case (nil, nil): return natural
        case (let minimum?, nil):
            return Self.upper(Self.lower(natural, offered ?? natural), minimum)
        case (nil, let maximum?):
            return Self.lower(Self.upper(natural, offered ?? natural), maximum)
        case (let minimum?, let maximum?):
            if offered == nil && ideal == nil && minimum > maximum {
                return Self.upper(child, minimum)
            }
            return Self.upper(Self.lower(offered ?? ideal ?? child, maximum), minimum)
        }
    }
}

public extension View {
    nonisolated func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                           minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
                           alignment: Alignment = .center) -> some View {
        modifier(_FlexFrameLayout(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth,
                                  minHeight: minHeight, idealHeight: idealHeight, maxHeight: maxHeight,
                                  alignment: alignment))
    }
}

extension _FlexFrameLayout: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeFlexFrameContent(content: content, layout: self)
    }
}

private struct NativeFlexFrameContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let layout: _FlexFrameLayout

    func makeNSViewController(context: Context) -> NativeFrameController { NativeFrameController() }
    func updateNSViewController(_ controller: NativeFrameController, context: Context) {
        controller.update(content, policy: .flexible(layout))
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeFrameController, context: Context) -> CGSize? {
        controller.measure(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeFrameController, coordinator: Void) { controller.dismantle() }
}

@frozen public enum ContentMode: Hashable, CaseIterable {
    case fit
    case fill
}

@frozen public struct _AspectRatioLayout: ViewModifier, Animatable {
    public var aspectRatio: CGFloat?
    public var contentMode: ContentMode

    public init(aspectRatio: CGFloat? = nil, contentMode: ContentMode) {
        self.aspectRatio = aspectRatio
        self.contentMode = contentMode
    }

    public typealias AnimatableData = EmptyAnimatableData
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func aspectRatio(_ aspectRatio: CGFloat? = nil, contentMode: ContentMode) -> some View {
        modifier(_AspectRatioLayout(aspectRatio: aspectRatio, contentMode: contentMode))
    }

    nonisolated func aspectRatio(_ aspectRatio: CGSize, contentMode: ContentMode) -> some View {
        self.aspectRatio(aspectRatio.width / aspectRatio.height, contentMode: contentMode)
    }

    nonisolated func scaledToFit() -> some View { aspectRatio(contentMode: .fit) }
    nonisolated func scaledToFill() -> some View { aspectRatio(contentMode: .fill) }
}

extension _AspectRatioLayout: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeAspectRatioContent(content: content, layout: self)
    }
}

private struct NativeAspectRatioContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let layout: _AspectRatioLayout

    func makeNSViewController(context: Context) -> NativeAspectRatioController { NativeAspectRatioController() }
    func updateNSViewController(_ controller: NativeAspectRatioController, context: Context) {
        controller.update(content, layout: layout)
    }
    static func dismantleNSViewController(_ controller: NativeAspectRatioController, coordinator: Void) {
        controller.dismantle()
    }
}

@MainActor private final class NativeAspectRatioController: NSViewController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private var layout = _AspectRatioLayout(contentMode: .fit)
    private var idealSize = CGSize.zero

    override func loadView() {
        let container = LayerContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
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
        idealSize = .zero
    }

    func update<Content: View>(_ content: Content, layout: _AspectRatioLayout) {
        guard let native = nativeControllerContent(content, bounds: view.bounds) else {
            dismantle()
            return
        }

        let type = ObjectIdentifier(Swift.type(of: native))
        if type == contentType { mount?.update(native) }
        else {
            dismantle()
            let created = HostedControllerMount(native)
            mount = created
            contentType = type
            addChild(created.controller)
            view.addSubview(created.controller.view)
        }

        if let child = mount?.controller.view {
            let intrinsic = child.intrinsicContentSize
            if intrinsic.width > 0 && intrinsic.height > 0,
               intrinsic.width.isFinite && intrinsic.height.isFinite {
                idealSize = intrinsic
            } else if idealSize == .zero {
                // Cocotron's fitting size follows the assigned frame. Capture it
                // only before this layout resizes a child without intrinsic size.
                let fitting = child.fittingSize
                if fitting.width > 0 && fitting.height > 0,
                   fitting.width.isFinite && fitting.height.isFinite { idealSize = fitting }
                else { idealSize = child.frame.size }
            }
        }
        self.layout = layout
        layoutContent()
    }

    private func layoutContent() {
        guard let child = mount?.controller.view else { return }
        let bounds = view.bounds
        let inferred = idealSize.height > 0 ? idealSize.width / idealSize.height : nil
        guard let ratio = layout.aspectRatio ?? inferred, ratio > 0, ratio.isFinite,
              bounds.width.isFinite, bounds.height.isFinite else {
            child.frame = bounds
            return
        }

        let widthFromHeight = bounds.height * ratio
        let width = layout.contentMode == .fit ? min(bounds.width, widthFromHeight) : max(bounds.width, widthFromHeight)
        let size = CGSize(width: width, height: width / ratio)
        child.frame = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                             width: size.width, height: size.height)
        child.bounds = CGRect(origin: .zero, size: size)
        child.needsDisplay = true
    }
}

@frozen public struct _FixedSizeLayout: ViewModifier {
    public var horizontal: Bool
    public var vertical: Bool
    public init(horizontal: Bool = true, vertical: Bool = true) {
        self.horizontal = horizontal
        self.vertical = vertical
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _FlexFrameLayout {
    public let minWidth: CGFloat?
    public let idealWidth: CGFloat?
    public let maxWidth: CGFloat?
    public let minHeight: CGFloat?
    public let idealHeight: CGFloat?
    public let maxHeight: CGFloat?
    public let alignment: Alignment
    public init(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
                alignment: Alignment = .center) {
        self.minWidth = minWidth
        self.idealWidth = idealWidth
        self.maxWidth = maxWidth
        self.minHeight = minHeight
        self.idealHeight = idealHeight
        self.maxHeight = maxHeight
        self.alignment = alignment
    }
}

public struct GeometryProxy {
    private let bounds: CGRect
    private weak var view: NSView?
    public var size: CGSize { bounds.size }
    public var safeAreaInsets: EdgeInsets { EdgeInsets(_all: 0) }

    // Anchors only reach views through preference values, which do not flow yet (see Preferences.swift), so no anchor
    // can be passed here.
    public subscript<T>(anchor: Anchor<T>) -> T { fatalError("Anchor preferences are not resolved") }

    init(bounds: CGRect, view: NSView? = nil) {
        self.bounds = bounds
        self.view = view
    }

    // Pomlet has no coordinateSpace(name:) modifier, so a name resolves to the global space, as an unknown name does
    // in SwiftUI. The global space is the window's content view with a top-left origin.
    public func frame(in coordinateSpace: CoordinateSpace) -> CGRect {
        let local = CGRect(origin: .zero, size: bounds.size)
        if coordinateSpace.isLocal { return local }
        guard let view, let root = view.window?.contentView else { return local }

        var frame = root.convert(bounds, from: view)
        if !root.isFlipped { frame.origin.y = root.bounds.height - frame.maxY }
        return frame
    }

    public func frame(in coordinateSpace: some CoordinateSpaceProtocol) -> CGRect {
        frame(in: coordinateSpace.coordinateSpace)
    }
}

@frozen public struct GeometryReader<Content: View>: View {
    public var content: (GeometryProxy) -> Content
    public init(content: @escaping (GeometryProxy) -> Content) { self.content = content }
    public var body: Never { fatalError() }
}

@frozen public enum Axis: Int8 {
    case horizontal, vertical
    @frozen public struct Set: OptionSet {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let horizontal = Self(rawValue: 1)
        public static let vertical = Self(rawValue: 2)
    }
}

@frozen public struct UnitPoint: Hashable {
    public var x: CGFloat
    public var y: CGFloat
    public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }
    public static let zero = Self(x: 0, y: 0)
    public static let center = Self(x: 0.5, y: 0.5)
    public static let top = Self(x: 0.5, y: 0)
    public static let bottom = Self(x: 0.5, y: 1)
    public static let leading = Self(x: 0, y: 0.5)
    public static let trailing = Self(x: 1, y: 0.5)
    public static let topLeading = Self(x: 0, y: 0)
    public static let topTrailing = Self(x: 1, y: 0)
    public static let bottomLeading = Self(x: 0, y: 1)
    public static let bottomTrailing = Self(x: 1, y: 1)
}

extension _FlexFrameLayout: ViewModifier {
    public typealias Body = Never
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct ProposedViewSize: Equatable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?

    public static let zero = ProposedViewSize(width: 0, height: 0)
    public static let unspecified = ProposedViewSize(width: nil, height: nil)
    public static let infinity = ProposedViewSize(width: .infinity, height: .infinity)

    @inlinable public init(width: CGFloat?, height: CGFloat?) {
        (self.width, self.height) = (width, height)
    }

    @inlinable public init(_ size: CGSize) {
        self.init(width: size.width, height: size.height)
    }

    @inlinable public func replacingUnspecifiedDimensions(by size: CGSize = CGSize(width: 10, height: 10)) -> CGSize {
        CGSize(width: width ?? size.width, height: height ?? size.height)
    }

    public static func == (a: ProposedViewSize, b: ProposedViewSize) -> Bool {
        a.width == b.width && a.height == b.height
    }
}

extension GeometryReader: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        [NativeGeometryContent(content: content)]
    }
}

private struct NativeGeometryContent<Content: View>: NSViewControllerRepresentable {
    let content: (GeometryProxy) -> Content

    func makeNSViewController(context: Context) -> NativeGeometryController<Content> {
        NativeGeometryController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeGeometryController<Content>, context: Context) {
        controller.update(content)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NativeGeometryController<Content>, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
    }

    static func dismantleNSViewController(_ controller: NativeGeometryController<Content>, coordinator: Void) {
        controller.dismantle()
    }
}

@MainActor private final class NativeGeometryContainer: LayerContainer {
    override var isFlipped: Bool { true }
}

@MainActor private final class NativeGeometryController<Content: View>: NSViewController {
    private var content: ((GeometryProxy) -> Content)?
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private var renderedBounds: CGRect?
    private var isRendering = false
    private var renderPending = false
    private var renderScheduled = false
    private var generation: UInt64 = 0

    override func loadView() {
        let container = NativeGeometryContainer(frame: .zero)
        view = container
        container.resized = { [weak self] in self?.render(force: false) }
    }

    deinit {
        let cleanup = mount?.dismantle
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }

    private func removeContent() {
        let removed = mount
        mount = nil
        contentType = nil
        removed?.dismantle()
        removed?.controller.view.removeFromSuperview()
        removed?.controller.removeFromParent()
    }

    func dismantle() {
        generation &+= 1
        content = nil
        renderedBounds = nil
        renderPending = false
        removeContent()
    }

    func update(_ content: @escaping (GeometryProxy) -> Content) {
        generation &+= 1
        self.content = content
        render(force: true)
    }

    private func render(force: Bool) {
        guard let content else { return }
        if isRendering { renderPending = true; return }
        let bounds = view.bounds
        guard force || renderedBounds != bounds else { return }
        let version = generation
        isRendering = true
        renderPending = false
        defer {
            isRendering = false
            if self.content != nil && (renderPending || view.bounds != renderedBounds) { scheduleRender() }
        }

        NativeEnvironmentScope.withController(self) {
            let value = content(GeometryProxy(bounds: bounds, view: view))
            guard generation == version, view.bounds == bounds else { renderPending = true; return }
            guard let native = nativeControllerContent(value, bounds: bounds) else {
                removeContent()
                renderedBounds = bounds
                return
            }
            let type = ObjectIdentifier(Swift.type(of: native))
            if type == contentType { mount?.update(native) }
            else {
                removeContent()
                guard generation == version, view.bounds == bounds else { renderPending = true; return }
                let created = HostedControllerMount(native)
                // Construction can synchronously update the reader's content.
                // Retain that mount so the deferred refresh updates it once.
                guard self.content != nil else { created.dismantle(); return }
                mount = created
                contentType = type
                addChild(created.controller)
                view.addSubview(created.controller.view)
            }
            guard generation == version, view.bounds == bounds else { renderPending = true; return }
            let proposal = ProposedViewSize(width: bounds.width, height: bounds.height)
            let size = mount?.measure(proposal) ?? bounds.size
            mount?.controller.view.frame = CGRect(origin: bounds.origin, size: size)
            renderedBounds = bounds
        }
    }

    private func scheduleRender() {
        guard !renderScheduled else { return }
        renderScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.renderScheduled = false
            self.render(force: true)
        }
    }
}

@frozen public struct SafeAreaRegions: OptionSet {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let container = Self(rawValue: 1)
    public static let keyboard = Self(rawValue: 2)
    public static let all = Self(rawValue: UInt.max)
}

@frozen public struct AlignmentKey: Hashable, Comparable {
    @usableFromInline internal let bits: UInt
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.bits > rhs.bits }
}

private final class NativeAlignmentGuideValues {
    let values: [AlignmentKey: CGFloat]
    init(_ values: [AlignmentKey: CGFloat]) { self.values = values }
}

public struct ViewDimensions: Equatable {
    private let guideComputer: NativeAlignmentGuideValues?
    private let seed: Int
    private let size: CGSize
    private let proposal: CGSize

    internal init(size: CGSize, proposal: CGSize, explicit: [AlignmentKey: CGFloat] = [:]) {
        guideComputer = explicit.isEmpty ? nil : NativeAlignmentGuideValues(explicit)
        seed = 0
        self.size = size
        self.proposal = proposal
    }
    public var width: CGFloat { size.width }
    public var height: CGFloat { size.height }
    public subscript(guide: HorizontalAlignment) -> CGFloat {
        if let explicit = self[explicit: guide] { return explicit }
        return guide == .center ? width / 2 : guide == .trailing ? width : 0
    }
    public subscript(guide: VerticalAlignment) -> CGFloat {
        if let explicit = self[explicit: guide] { return explicit }
        return guide == .center ? height / 2 : guide == .bottom ? height : 0
    }
    public subscript(explicit guide: HorizontalAlignment) -> CGFloat? { guideComputer?.values[guide.key] }
    public subscript(explicit guide: VerticalAlignment) -> CGFloat? { guideComputer?.values[guide.key] }
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.guideComputer === rhs.guideComputer && lhs.seed == rhs.seed && lhs.size == rhs.size && lhs.proposal == rhs.proposal
    }
}

@frozen public struct _AlignmentWritingModifier: ViewModifier {
    public let key: AlignmentKey
    @usableFromInline internal let computeValue: @Sendable (ViewDimensions) -> CGFloat
    @usableFromInline internal init(key: AlignmentKey, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) {
        self.key = key
        self.computeValue = computeValue
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    @preconcurrency nonisolated func alignmentGuide(_ guide: HorizontalAlignment, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) -> some View {
        modifier(_AlignmentWritingModifier(key: guide.key, computeValue: computeValue))
    }
    @preconcurrency nonisolated func alignmentGuide(_ guide: VerticalAlignment, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) -> some View {
        modifier(_AlignmentWritingModifier(key: guide.key, computeValue: computeValue))
    }
}

extension _AlignmentWritingModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeAlignmentContent(content: content, modifier: self)
    }
}

private struct NativeAlignmentContent<Content: View>: NativeTransparentContent {
    let content: Content
    let modifier: _AlignmentWritingModifier
    func makeNSViewController(context: Context) -> NativeAlignmentController { NativeAlignmentController() }
    func updateNSViewController(_ controller: NativeAlignmentController, context: Context) {
        controller.update(content)
        controller.record(modifier)
    }
    static func dismantleNSViewController(_ controller: NativeAlignmentController, coordinator: Void) { controller.clearGuides() }
}

internal var nativeAlignmentGuideKey: UInt8 = 0

@MainActor internal final class NativeAlignmentStorage: NSObject {
    private struct Entry {
        let identifier: ObjectIdentifier
        let modifier: _AlignmentWritingModifier
    }
    private var entries: [Entry] = []
    var values: [AlignmentKey: CGFloat] = [:]

    func update(_ identifier: ObjectIdentifier, modifier: _AlignmentWritingModifier, size: CGSize) {
        let replacement = Entry(identifier: identifier, modifier: modifier)
        if let index = entries.firstIndex(where: { $0.identifier == identifier }) {
            entries[index] = replacement
        } else {
            entries.append(replacement)
        }
        evaluate(size)
    }
    func remove(_ identifier: ObjectIdentifier) {
        entries.removeAll { $0.identifier == identifier }
        values = [:]
    }
    var isEmpty: Bool { entries.isEmpty }
    func evaluate(_ size: CGSize) {
        var result: [AlignmentKey: CGFloat] = [:]
        for entry in entries {
            let dimensions = ViewDimensions(size: size, proposal: size, explicit: result)
            result[entry.modifier.key] = entry.modifier.computeValue(dimensions)
        }
        values = result
    }
}

@MainActor private final class NativeAlignmentController: NativeSingleContentController {
    func record(_ modifier: _AlignmentWritingModifier) {
        let storage = (objc_getAssociatedObject(view, &nativeAlignmentGuideKey) as? NativeAlignmentStorage) ?? NativeAlignmentStorage()
        storage.update(ObjectIdentifier(self), modifier: modifier, size: view.frame.size)
        objc_setAssociatedObject(view, &nativeAlignmentGuideKey, storage, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
    func clearGuides() {
        if let storage = objc_getAssociatedObject(view, &nativeAlignmentGuideKey) as? NativeAlignmentStorage {
            storage.remove(ObjectIdentifier(self))
            if storage.isEmpty { objc_setAssociatedObject(view, &nativeAlignmentGuideKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
        }
        dismantle()
    }
}

@frozen public struct _InsetViewModifier<Content: View>: ViewModifier {
    public var content: Content
    public var properties: (regions: SafeAreaRegions, spacing: CGFloat?, edge: Edge, alignmentKey: AlignmentKey)
    public init(content: Content, edge: Edge, regions: SafeAreaRegions, spacing: CGFloat?, alignmentKey: AlignmentKey) {
        self.content = content
        properties = (regions, spacing, edge, alignmentKey)
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}
