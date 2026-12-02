// SwiftUI compatibility runtime: Layers.
import AppKit

@frozen public struct _BackgroundModifier<Background: View>: ViewModifier {
    public var background: Background
    public var alignment: Alignment
    public init(background: Background, alignment: Alignment = .center) {
        self.background = background
        self.alignment = alignment
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _OverlayModifier<Overlay: View>: ViewModifier {
    public var overlay: Overlay
    public var alignment: Alignment
    public init(overlay: Overlay, alignment: Alignment = .center) {
        self.overlay = overlay
        self.alignment = alignment
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _BackgroundModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: background, isOverlay: false, alignment: alignment)
    }
}

extension _OverlayModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: overlay, isOverlay: true, alignment: alignment)
    }
}

public extension View {
    @inlinable nonisolated func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        modifier(_BackgroundStyleModifier(style: style, ignoresSafeAreaEdges: edges))
    }

    @_disfavoredOverload func background<Background: View>(_ background: Background, alignment: Alignment = .center) -> some View {
        ModifiedContent(content: self, modifier: _BackgroundModifier(background: background, alignment: alignment))
    }
    func overlay<Overlay: View>(_ overlay: Overlay, alignment: Alignment = .center) -> some View {
        ModifiedContent(content: self, modifier: _OverlayModifier(overlay: overlay, alignment: alignment))
    }
}

internal struct NativeLayersContent<Primary: View, Secondary: View>: NativeTransparentContent {
    let primary: Primary
    let secondary: Secondary
    let isOverlay: Bool
    let alignment: Alignment
    func makeNSViewController(context: Context) -> NativeLayersController { NativeLayersController() }
    func updateNSViewController(_ controller: NativeLayersController, context: Context) {
        controller.update(primary: primary, secondary: secondary, isOverlay: isOverlay, alignment: alignment)
    }
    static func dismantleNSViewController(_ controller: NativeLayersController, coordinator: Void) { controller.removeLayers() }
}

@frozen public struct _MaskEffect<Mask: View>: ViewModifier {
    public var mask: Mask

    @inlinable public init(mask: Mask) { self.mask = mask }
    public typealias Body = Never
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _MaskAlignmentEffect<Mask: View>: ViewModifier {
    public var alignment: Alignment
    public var mask: Mask

    @inlinable public init(alignment: Alignment, mask: Mask) {
        self.alignment = alignment
        self.mask = mask
    }
    public typealias Body = Never
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    @inlinable nonisolated func mask<Mask: View>(_ mask: Mask) -> some View {
        modifier(_MaskEffect(mask: mask))
    }

    @inlinable nonisolated func mask<Mask: View>(alignment: Alignment = .center, _ mask: () -> Mask) -> some View {
        modifier(_MaskAlignmentEffect(alignment: alignment, mask: mask()))
    }
}

extension _MaskEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeMaskContent(content: content, mask: mask, alignment: .center)
    }
}

extension _MaskAlignmentEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeMaskContent(content: content, mask: mask, alignment: alignment)
    }
}

private struct NativeMaskContent<Content: View, Mask: View>: NSViewControllerRepresentable {
    let content: Content
    let mask: Mask
    let alignment: Alignment

    func makeNSViewController(context: Context) -> NativeMaskController { NativeMaskController() }
    func updateNSViewController(_ controller: NativeMaskController, context: Context) {
        controller.update(content: content, mask: mask, alignment: alignment)
    }
    static func dismantleNSViewController(_ controller: NativeMaskController, coordinator: Void) {
        controller.dismantle()
    }
}

@MainActor private final class NativeMaskController: NSViewController {
    private var contentMount: HostedControllerMount?
    private var maskMount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private var maskType: ObjectIdentifier?
    private var maskSize = CGSize.zero
    private var alignment = Alignment.center

    override func loadView() {
        let container = NativeMaskContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
        view = container
        container.resized = { [weak self] in self?.layoutMask() }
    }

    deinit {
        let content = contentMount?.dismantle, mask = maskMount?.dismantle
        if Thread.isMainThread { content?(); mask?() }
        else { DispatchQueue.main.async { content?(); mask?() } }
    }

    private func remove(_ mount: inout HostedControllerMount?, type: inout ObjectIdentifier?) {
        mount?.dismantle()
        mount?.controller.view.removeFromSuperview()
        mount?.controller.removeFromParent()
        mount = nil
        type = nil
    }

    private func updateMount<Value: View>(_ value: Value, mount: inout HostedControllerMount?, type: inout ObjectIdentifier?) -> Bool {
        guard let native = nativeControllerContent(value, bounds: view.bounds) else {
            remove(&mount, type: &type)
            return true
        }
        let newType = ObjectIdentifier(Swift.type(of: native))
        if type == newType { mount?.update(native); return false }
        remove(&mount, type: &type)
        let created = HostedControllerMount(native)
        mount = created
        type = newType
        addChild(created.controller)
        return true
    }

    func update<Content: View, Mask: View>(content: Content, mask: Mask, alignment: Alignment) {
        _ = updateMount(content, mount: &contentMount, type: &contentType)
        _ = updateMount(mask, mount: &maskMount, type: &maskType)
        maskSize = maskMount?.controller.view.frame.size ?? .zero
        self.alignment = alignment
        if let child = contentMount?.controller.view, child.superview !== view {
            view.addSubview(child)
        }
        (view as! NativeMaskContainer).maskView = maskMount?.controller.view
        layoutMask()
    }

    private func layoutMask() {
        contentMount?.controller.view.frame = view.bounds
        if let mask = maskMount?.controller.view {
            if mask is NativeColorView || mask is NativeShapeView { mask.frame = view.bounds }
            else {
                let x = alignment.horizontal == .leading ? view.bounds.minX : alignment.horizontal == .trailing ? view.bounds.maxX - maskSize.width : view.bounds.midX - maskSize.width / 2
                let y = alignment.vertical == .bottom ? view.bounds.minY : alignment.vertical == .top ? view.bounds.maxY - maskSize.height : view.bounds.midY - maskSize.height / 2
                mask.frame = NSRect(origin: NSPoint(x: x, y: y), size: maskSize)
            }
        }
        view.needsDisplay = true
    }

    func dismantle() {
        (view as! NativeMaskContainer).maskView = nil
        remove(&contentMount, type: &contentType)
        remove(&maskMount, type: &maskType)
    }
}

private var nativeMaskPassBudgetKey: UInt8 = 0

@MainActor private var nativeMaskReuseTraceCount = 0

@MainActor private final class NativeMaskPassBudget: NSObject {
    private var bytes = 0
    private var results = 0

    func reserve(_ amount: Int) -> Bool {
        guard amount > 0, results < 64, amount <= 32 * 1024 * 1024 - bytes else { return false }
        bytes += amount
        results += 1
        return true
    }
}

@_silgen_name("CGColorEqualToColor") private func nativeMaskColorsEqual(_ lhs: CGColor, _ rhs: CGColor) -> Bool

private struct NativeMaskResolvedColor: Equatable {
    let color: CGColor

    static func == (lhs: Self, rhs: Self) -> Bool {
        nativeMaskColorsEqual(lhs.color, rhs.color)
    }
}

@MainActor private struct NativeMaskRasterKey: Equatable {
    let systemColor: NativeMaskResolvedColor?
    let revision: UInt64
    let containerBounds: CGRect
    let maskFrame: CGRect
    let maskBounds: CGRect
    let hidden: Bool
    let flipped: Bool
    let frameRotation: CGFloat
    let boundsRotation: CGFloat
    let clipsToBounds: Bool
    let alpha: CGFloat
    let scale: CGFloat
}

@MainActor private final class NativeMaskContainer: LayerContainer {
    var maskView: NSView? { didSet { clearMaskReuse() } }
    private var image: CGImage?
    private var rendering = false
    private weak var cachedPass: NSObject?
    private var cachedKey: NativeMaskRasterKey?

    private func clearMaskReuse() {
        cachedPass = nil
        cachedKey = nil
        image = nil
    }

    private func traceMaskReuse(_ outcome: String, pass: NSObject, shape: NativeShapeView?) {
        guard window != nil, nativeMaskReuseTraceCount < 128,
              let enabled = getenv("POMLET_SWIFTUI_TRACE_MASKS"), String(cString: enabled) == "1" else { return }
        nativeMaskReuseTraceCount += 1
        let provider = Unmanaged.passUnretained(self).toOpaque()
        let token = Unmanaged.passUnretained(pass).toOpaque()
        fputs("POMLET MASK reuse=\(outcome) provider=\(provider) pass=\(token) kind=\(shape?.maskReuseKind ?? "other-view") eligible=\(shape?.reusableMask ?? false) bounds=\(bounds) revision=\(shape?.rasterRevision ?? 0)\n", stderr)
    }

    @objc(_darlingAlphaMaskImageForDisplayPass:) func maskImage(in pass: NSObject) -> CGImage? {
        guard !rendering, let mask = maskView as? NativeShapeView,
              mask.reusableMask, mask.subviews.isEmpty, mask.layer == nil else {
            traceMaskReuse("uncached", pass: pass, shape: maskView as? NativeShapeView)
            return maskImage()
        }
        let systemContext: CGContext?
        let systemColor: CGColor?
        if case .systemSolid(let color) = mask.paint {
            guard let context = makeMaskContext() else { return nil }
            systemContext = context
            systemColor = resolveSystemColor(color, in: context)
        } else {
            systemContext = nil
            systemColor = nil
        }
        let key = NativeMaskRasterKey(systemColor: systemColor.map { NativeMaskResolvedColor(color: $0) },
                                      revision: mask.rasterRevision, containerBounds: bounds,
                                      maskFrame: mask.frame, maskBounds: mask.bounds,
                                      hidden: mask.isHidden, flipped: mask.isFlipped,
                                      frameRotation: mask.frameRotation, boundsRotation: mask.boundsRotation,
                                      clipsToBounds: mask.clipsToBounds, alpha: mask.alphaValue, scale: window?.backingScaleFactor ?? 1)
        if cachedPass === pass, cachedKey == key {
            traceMaskReuse("hit", pass: pass, shape: mask)
            return image
        }

        cachedPass = nil
        cachedKey = nil
        guard let context = systemContext ?? makeMaskContext(),
              let rendered = drawMask(in: context, solidColorOverride: systemColor) else { return nil }
        let (bytes, overflow) = rendered.bytesPerRow.multipliedReportingOverflow(by: rendered.height)
        guard !overflow else { return rendered }
        let budget: NativeMaskPassBudget
        if let existing = objc_getAssociatedObject(pass, &nativeMaskPassBudgetKey) as? NativeMaskPassBudget {
            budget = existing
        } else {
            budget = NativeMaskPassBudget()
            objc_setAssociatedObject(pass, &nativeMaskPassBudgetKey, budget, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if budget.reserve(bytes) {
            cachedPass = pass
            cachedKey = key
            traceMaskReuse("miss", pass: pass, shape: mask)
        } else {
            traceMaskReuse("budget", pass: pass, shape: mask)
        }
        return rendered
    }

    @objc(_darlingAlphaMaskBounds) func maskBounds() -> CGRect { bounds }

    @objc(_darlingAlphaMaskImage) func maskImage() -> CGImage? {
        guard !rendering else { return nil }
        cachedPass = nil
        cachedKey = nil
        guard let context = makeMaskContext() else { return nil }
        return drawMask(in: context)
    }

    private func makeMaskContext() -> CGContext? {
        guard !rendering, bounds.width > 0, bounds.height > 0,
              bounds.width.isFinite, bounds.height.isFinite,
              bounds.width < CGFloat(Int.max), bounds.height < CGFloat(Int.max) else { return nil }
        return CGContext(data: nil, width: Int(ceil(bounds.width)), height: Int(ceil(bounds.height)),
                         bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private func resolveSystemColor(_ color: NSColor, in context: CGContext) -> CGColor {
        let previous = NSGraphicsContext.current
        rendering = true
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer {
            NSGraphicsContext.current = previous
            rendering = false
        }
        return color.cgColor
    }

    private func drawMask(in context: CGContext, solidColorOverride: CGColor? = nil) -> CGImage? {
        guard !rendering else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        if let mask = maskView {
            rendering = true
            let shape = mask as? NativeShapeView
            let previousColor = shape?.maskSolidColorOverride
            shape?.maskSolidColorOverride = solidColorOverride
            defer {
                shape?.maskSolidColorOverride = previousColor
                rendering = false
            }
            context.translateBy(x: mask.frame.minX - bounds.minX - mask.bounds.minX,
                                y: mask.frame.minY - bounds.minY - mask.bounds.minY)
            mask.displayIgnoringOpacity(mask.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
        }
        image = context.makeImage()
        return image
    }
}

@frozen public struct _ClipEffect<ClipShape: Shape>: ViewModifier, Animatable {
    public var shape: ClipShape
    public var style: FillStyle
    public init(shape: ClipShape, style: FillStyle = FillStyle()) { self.shape = shape; self.style = style }
    public var animatableData: ClipShape.AnimatableData { get { shape.animatableData } set { shape.animatableData = newValue } }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func modifier<Modifier>(_ modifier: Modifier) -> ModifiedContent<Self, Modifier> { ModifiedContent(content: self, modifier: modifier) }
    func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some View { modifier(_ClipEffect(shape: shape, style: style)) }
    func clipped(antialiased: Bool = false) -> some View { clipShape(Rectangle(), style: FillStyle(antialiased: antialiased)) }
}

extension _ClipEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View { NativeClipContent(content: content, shape: shape, style: style) }
}

private struct NativeClipContent<Content: View, S: Shape>: NativeTransparentContent {
    let content: Content
    let shape: S
    let style: FillStyle
    func makeNSViewController(context: Context) -> NativeClipController { NativeClipController() }
    func updateNSViewController(_ controller: NativeClipController, context: Context) {
        controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        let container = controller.view as! NativeClipContainer
        container.updateClip(shape: shape, style: style)
    }
    static func dismantleNSViewController(_ controller: NativeClipController, coordinator: Void) { controller.removeLayers() }
}

@MainActor private final class NativeClipController: NativeLayersController {
    override func makeContainer() -> LayerContainer { NativeClipContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }
}

@MainActor private final class NativeClipContainer: LayerContainer {
    var path: ((CGRect) -> Path)?
    var style = FillStyle()
    private var appliedPath: Path?
    private var appliedBounds: CGRect?

    func updateClip<S: Shape>(shape: S, style: FillStyle) {
        let ownedShape = S.self == Rectangle.self || S.self == RoundedRectangle.self
            || S.self == Capsule.self || S.self == UnevenRoundedRectangle.self
        let resolvedPath = ownedShape ? shape.path(in: bounds) : nil
        let changed = resolvedPath == nil || resolvedPath != appliedPath
            || appliedBounds != bounds || self.style != style

        // Equal geometry here can differ after a resize. Retain the latest shape.
        path = { shape.path(in: $0) }
        self.style = style
        appliedPath = resolvedPath
        appliedBounds = bounds

        if changed { needsDisplay = true }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsDisplay = true
    }

    @objc(_darlingClippingPath) func clippingPath() -> CGPath? { path?(bounds).cgPath }
    @objc(_darlingClippingEvenOdd) func clippingEvenOdd() -> Bool { style.isEOFilled }
}

@MainActor internal class LayerContainer: NSView {
    var resized: (() -> Void)?
    var windowChanged: ((Bool) -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowChanged?(window != nil)
    }
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        resized?()
    }
}

@MainActor internal class NativeLayersController: NSViewController, NativePrimaryMeasuringController {
    private var primaryMount: HostedControllerMount?
    private var secondaryMount: HostedControllerMount?
    private var primaryType: ObjectIdentifier?
    private var secondaryType: ObjectIdentifier?
    private var secondarySize: CGSize = .zero
    private var alignment = Alignment.center
    var windowChanged: ((Bool) -> Void)?
    func makeContainer() -> LayerContainer { LayerContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }
    override func loadView() {
        let container = makeContainer()
        view = container
        container.resized = { [weak self] in self?.layoutLayers() }
        container.windowChanged = { [weak self] visible in self?.windowChanged?(visible) }
    }
    deinit {
        let primary = primaryMount?.dismantle, secondary = secondaryMount?.dismantle
        if Thread.isMainThread { primary?(); secondary?() }
        else { DispatchQueue.main.async { primary?(); secondary?() } }
    }
    private func remove(_ mount: inout HostedControllerMount?, type: inout ObjectIdentifier?) {
        mount?.dismantle()
        mount?.controller.view.removeFromSuperview()
        mount?.controller.removeFromParent()
        mount = nil
        type = nil
    }
    func measurePrimary(_ proposal: ProposedViewSize) -> CGSize? { primaryMount?.measure(proposal) }
    func removeLayers() {
        remove(&primaryMount, type: &primaryType)
        remove(&secondaryMount, type: &secondaryType)
    }
    private func updateMount<Content: View>(_ content: Content, mount: inout HostedControllerMount?, type: inout ObjectIdentifier?) -> Bool {
        guard let native = nativeControllerContent(content, bounds: view.bounds) else { remove(&mount, type: &type); return true }
        let newType = ObjectIdentifier(Swift.type(of: native))
        if type == newType { mount?.update(native); return false }
        remove(&mount, type: &type)
        let created = HostedControllerMount(native)
        mount = created
        type = newType
        addChild(created.controller)
        return true
    }
    func update<Primary: View, Secondary: View>(primary: Primary, secondary: Secondary, isOverlay: Bool, alignment: Alignment) {
        NativeEnvironmentScope.withController(self) {
            updateScoped(primary: primary, secondary: secondary, isOverlay: isOverlay, alignment: alignment)
        }
    }
    private func updateScoped<Primary: View, Secondary: View>(primary: Primary, secondary: Secondary, isOverlay: Bool, alignment: Alignment) {
        _ = updateMount(primary, mount: &primaryMount, type: &primaryType)
        let changed = updateMount(secondary, mount: &secondaryMount, type: &secondaryType)
        if changed { secondarySize = secondaryMount?.controller.view.frame.size ?? .zero }
        self.alignment = alignment
        let layers = (isOverlay ? [primaryMount, secondaryMount] : [secondaryMount, primaryMount]).compactMap { $0?.controller.view }
        let current = view.subviews
        if current.count != layers.count || !zip(current, layers).allSatisfy({ $0 === $1 }) {
            for layer in layers { layer.removeFromSuperview(); view.addSubview(layer) }
        }
        layoutLayers()
    }
    private func layoutLayers() {
        primaryMount?.controller.view.frame = view.bounds
        guard let secondary = secondaryMount?.controller.view else { return }
        if secondary is NativeColorView || secondary is NativeShapeView { secondary.frame = view.bounds; return }
        // Backgrounds and overlays receive the primary's resolved size, including
        // when a transparent modifier wraps their native view.
        let proposal = ProposedViewSize(width: view.bounds.width, height: view.bounds.height)
        let measured = secondaryMount?.measure(proposal)
        let size: CGSize
        if let measured, measured.width.isFinite, measured.height.isFinite,
           measured.width >= 0, measured.height >= 0 {
            size = measured
        } else {
            size = secondarySize
        }

        let x = alignment.horizontal == .leading ? view.bounds.minX : alignment.horizontal == .trailing ? view.bounds.maxX - size.width : view.bounds.midX - size.width / 2
        let y = alignment.vertical == .bottom ? view.bounds.minY : alignment.vertical == .top ? view.bounds.maxY - size.height : view.bounds.midY - size.height / 2
        secondary.frame = NSRect(origin: NSPoint(x: x, y: y), size: size)
    }
}

public struct ContentShapeKinds: OptionSet, Sendable {
    public var rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let interaction = Self(rawValue: 1)
    public static let dragPreview = Self(rawValue: 2)
    @available(macOS, unavailable)
    public static let contextMenuPreview = Self(rawValue: 4)
    @available(macOS, unavailable)
    public static let hoverEffect = Self(rawValue: 8)
    public static let focusEffect = Self(rawValue: 16)
    public static let accessibility = Self(rawValue: 64)
}

@frozen public struct _ContentShapeModifier<ContentShape: Shape>: ViewModifier {
    public var shape: ContentShape
    public var eoFill: Bool
    public init(shape: ContentShape, eoFill: Bool = false) { self.shape = shape; self.eoFill = eoFill }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _ContentShapeKindModifier<ContentShape: Shape>: ViewModifier {
    public var shape: ContentShape
    public var eoFill: Bool
    public var kind: ContentShapeKinds
    public init(shape: ContentShape, eoFill: Bool = false, kind: ContentShapeKinds) {
        self.shape = shape
        self.eoFill = eoFill
        self.kind = kind
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View {
        modifier(_ContentShapeModifier(shape: shape, eoFill: eoFill))
    }
    func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View {
        modifier(_ContentShapeKindModifier(shape: shape, eoFill: eoFill, kind: kind))
    }
}

extension _ContentShapeModifier: NativeStackDistributingModifier {}

extension _ContentShapeKindModifier: NativeStackDistributingModifier {}

extension _ContentShapeModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeContentShapeContent(content: content, shape: shape, eoFill: eoFill, kind: .interaction)
    }
}

extension _ContentShapeKindModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeContentShapeContent(content: content, shape: shape, eoFill: eoFill, kind: kind)
    }
}

private struct NativeContentShapeContent<Content: View, S: Shape>: NativeTransparentContent {
    let content: Content
    let shape: S
    let eoFill: Bool
    let kind: ContentShapeKinds
    func makeNSViewController(context: Context) -> NativeContentShapeController { NativeContentShapeController() }
    func updateNSViewController(_ controller: NativeContentShapeController, context: Context) {
        controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        let container = controller.view as! NativeContentShapeContainer
        container.path = { shape.path(in: $0) }
        container.eoFill = eoFill
        container.kind = kind
    }
    static func dismantleNSViewController(_ controller: NativeContentShapeController, coordinator: Void) {
        controller.removeLayers()
        (controller.view as? NativeContentShapeContainer)?.path = nil
    }
}

@MainActor private final class NativeContentShapeController: NativeLayersController {
    override func makeContainer() -> LayerContainer { NativeContentShapeContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }
}

@MainActor private final class NativeContentShapeContainer: LayerContainer {
    var path: ((CGRect) -> Path)?
    var eoFill = false
    var kind = ContentShapeKinds.interaction

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden else { return nil }
        if kind.contains(.interaction), let path {
            let local = convert(point, from: superview)
            guard path(bounds).cgPath.contains(local, using: eoFill ? .evenOdd : .winding) else { return nil }
        }
        return super.hitTest(point)
    }
}
