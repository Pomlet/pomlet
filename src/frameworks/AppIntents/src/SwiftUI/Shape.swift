// SwiftUI compatibility runtime: Shape.
import AppKit

public enum ShapeRole: Hashable, Sendable { case fill, stroke, separator }

public protocol Shape: Sendable, Animatable, View, _RemoveGlobalActorIsolation {
    func path(in rect: CGRect) -> Path
    static var role: ShapeRole { get }
    var layoutDirectionBehavior: LayoutDirectionBehavior { get }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}

public extension Shape {
    static var role: ShapeRole { .fill }
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10) }
}

@frozen public struct FillStyle: Equatable {
    public var isEOFilled: Bool
    public var isAntialiased: Bool
    public init(eoFill: Bool = false, antialiased: Bool = true) { isEOFilled = eoFill; isAntialiased = antialiased }
}

public struct FixedRoundedRect { let path: CGPath }

public struct StrokedPath { let path: CGPath }

public struct TrimmedPath { let path: CGPath }

@_silgen_name("CGPathEqualToPath") private func nativePathsEqual(_ lhs: CGPath, _ rhs: CGPath) -> Bool
@_silgen_name("CGColorEqualToColor") private func nativeShapeColorsEqual(_ lhs: CGColor, _ rhs: CGColor) -> Bool

@frozen public struct Path: Equatable, @unchecked Sendable {
    @_objcRuntimeName(PomletSwiftUIPathBox) public final class PathBox {
        let path: CGPath
        init(_ path: CGPath) { self.path = path }
    }
    @frozen public enum Storage {
        case empty
        case rect(CGRect)
        case ellipse(CGRect)
        indirect case roundedRect(FixedRoundedRect)
        indirect case stroked(StrokedPath)
        indirect case trimmed(TrimmedPath)
        case path(PathBox)
    }
    public var storage: Storage
    public init() { storage = .empty }
    public init(_ rect: CGRect) { storage = .rect(rect) }
    public init(ellipseIn rect: CGRect) { storage = .ellipse(rect) }
    public init(_ path: CGPath) { storage = .path(PathBox(path.copy() ?? path)) }
    public init(_ path: CGMutablePath) { self.init(path as CGPath) }
    public var cgPath: CGPath {
        switch storage {
        case .empty: return CGMutablePath()
        case .rect(let rect): return CGPath(rect: rect, transform: nil)
        case .ellipse(let rect): return CGPath(ellipseIn: rect, transform: nil)
        case .roundedRect(let value): return value.path
        case .stroked(let value): return value.path
        case .trimmed(let value): return value.path
        case .path(let box): return box.path
        }
    }
    public var isEmpty: Bool { cgPath.isEmpty }
    public var boundingRect: CGRect { cgPath.boundingBoxOfPath }
    public static func == (lhs: Path, rhs: Path) -> Bool { nativePathsEqual(lhs.cgPath, rhs.cgPath) }
}

// Building a path element by element: each edit applies to a copy of the current path, keeping earlier values
// of the struct unchanged.
extension Path {
    private mutating func edit(_ body: (CGMutablePath) -> Void) {
        let path = cgPath.mutableCopy() ?? CGMutablePath()
        body(path)
        storage = .path(PathBox(path))
    }

    public mutating func move(to end: CGPoint) { edit { $0.move(to: end) } }

    public mutating func addLine(to end: CGPoint) { edit { $0.addLine(to: end) } }

    public mutating func addCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint) {
        edit { $0.addCurve(to: end, control1: control1, control2: control2) }
    }

    public mutating func closeSubpath() { edit { $0.closeSubpath() } }

    public mutating func addPath(_ path: Path, transform: CGAffineTransform = .identity) {
        edit { $0.addPath(path.cgPath, transform: transform) }
    }

    public init(_ callback: (inout Path) -> ()) {
        self.init()
        callback(&self)
    }

    // Continuous corners draw as circular arcs.
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        let radius = min(cornerRadius, min(rect.width, rect.height) / 2)
        self.init()
        addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius), style: style)
    }

    public mutating func addLines(_ lines: [CGPoint]) { edit { $0.addLines(between: lines) } }

    public mutating func addRect(_ rect: CGRect, transform: CGAffineTransform = .identity) {
        edit { $0.addRect(rect, transform: transform) }
    }

    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous,
                                        transform: CGAffineTransform = .identity) {
        let width = min(max(cornerSize.width, 0), rect.width / 2)
        let height = min(max(cornerSize.height, 0), rect.height / 2)
        edit { $0.addRoundedRect(in: rect, cornerWidth: width, cornerHeight: height, transform: transform) }
    }

    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool,
                                transform: CGAffineTransform = .identity) {
        edit {
            $0.addArc(center: center, radius: radius, startAngle: CGFloat(startAngle.radians), endAngle: CGFloat(endAngle.radians),
                      clockwise: clockwise, transform: transform)
        }
    }

    public mutating func addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat, transform: CGAffineTransform = .identity) {
        edit { $0.addArc(tangent1End: tangent1End, tangent2End: tangent2End, radius: radius, transform: transform) }
    }
}

@frozen public struct ForegroundStyle: ShapeStyle {
    public init() {}
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Foreground style resolves while rendering") }
}

public extension ShapeStyle where Self == ForegroundStyle {
    @_alwaysEmitIntoClient static var foreground: ForegroundStyle { .init() }
}

@frozen public struct _ShapeView<Content: Shape, Style: ShapeStyle>: View {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) { self.shape = shape; self.style = style; self.fillStyle = fillStyle }
    public var body: Never { fatalError() }
}

@frozen public struct Rectangle: Shape {
    public init() {}
    public typealias AnimatableData = EmptyAnimatableData
    public func path(in rect: CGRect) -> Path { Path(rect) }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
}

public enum RoundedCornerStyle: Hashable, Sendable {
    case circular
    case continuous
}

@frozen public struct RoundedRectangle: Shape {
    public var cornerSize: CGSize
    public var style: RoundedCornerStyle

    public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = cornerSize
        self.style = style
    }
    public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        self.init(cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style)
    }
    public typealias AnimatableData = AnimatablePair<CGFloat, CGFloat>
    public var animatableData: AnimatableData {
        get { .init(cornerSize.width, cornerSize.height) }
        set { cornerSize = CGSize(width: newValue.first, height: newValue.second) }
    }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    public func path(in rect: CGRect) -> Path {
        let limit = min(rect.width, rect.height) / 2
        let rx = min(cornerSize.width, limit)
        let ry = min(cornerSize.height, limit)
        guard rx > 0 && ry > 0 else { return Path(rect) }

        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.maxX, y: rect.midY))
        if style == .circular {
            let kappa: CGFloat = 0.5522847498307936
            func corner(_ x: CGFloat, _ y: CGFloat, _ sx: CGFloat, _ sy: CGFloat, vertical: Bool) {
                func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                    CGPoint(x: x + sx * u * rx, y: y + sy * v * ry)
                }
                path.addLine(to: point(vertical ? 0 : 1, vertical ? 1 : 0))
                path.addCurve(to: point(vertical ? 1 : 0, vertical ? 0 : 1), control1: point(vertical ? 0 : 1 - kappa, vertical ? 1 - kappa : 0), control2: point(vertical ? 1 - kappa : 0, vertical ? 0 : 1 - kappa))
            }
            corner(rect.maxX, rect.maxY, -1, -1, vertical: true)
            corner(rect.minX, rect.maxY, 1, -1, vertical: false)
            corner(rect.minX, rect.minY, 1, 1, vertical: true)
            corner(rect.maxX, rect.minY, -1, 1, vertical: false)
        } else {
            // Native continuous corners use three cubics and Float coefficients.
            // Limited edge spans interpolate the adjacent controls independently.
            func coefficients(_ radius: CGFloat, _ halfExtent: CGFloat) -> (span: CGFloat, firstControl: CGFloat, secondControl: CGFloat) {
                let extent: Float = min(1.528665, Float(halfExtent / radius))
                let fraction = (extent - 1) / (Float(1.528665) - 1)
                return (CGFloat(extent), CGFloat(Float(0.96) + fraction * (Float(1.08849) - Float(0.96))), CGFloat(Float(0.82) + fraction * (Float(0.868407) - Float(0.82))))
            }
            let x = coefficients(rx, rect.width / 2)
            let y = coefficients(ry, rect.height / 2)
            let endNear = CGFloat(Float(0.0749114))
            let endFar = CGFloat(Float(0.631494))
            let controlNear = CGFloat(Float(0.16906))
            let controlFar = CGFloat(Float(0.372824))
            func corner(_ cx: CGFloat, _ cy: CGFloat, _ sx: CGFloat, _ sy: CGFloat, vertical: Bool) {
                func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                    CGPoint(x: cx + sx * u * rx, y: cy + sy * v * ry)
                }
                if vertical {
                    path.addLine(to: point(0, y.span))
                    path.addCurve(to: point(endNear, endFar), control1: point(0, y.firstControl), control2: point(0, y.secondControl))
                    path.addCurve(to: point(endFar, endNear), control1: point(controlNear, controlFar), control2: point(controlFar, controlNear))
                    path.addCurve(to: point(x.span, 0), control1: point(x.secondControl, 0), control2: point(x.firstControl, 0))
                } else {
                    path.addLine(to: point(x.span, 0))
                    path.addCurve(to: point(endFar, endNear), control1: point(x.firstControl, 0), control2: point(x.secondControl, 0))
                    path.addCurve(to: point(endNear, endFar), control1: point(controlFar, controlNear), control2: point(controlNear, controlFar))
                    path.addCurve(to: point(0, y.span), control1: point(0, y.secondControl), control2: point(0, y.firstControl))
                }
            }
            corner(rect.maxX, rect.maxY, -1, -1, vertical: true)
            corner(rect.minX, rect.maxY, 1, -1, vertical: false)
            corner(rect.minX, rect.minY, 1, 1, vertical: true)
            corner(rect.maxX, rect.minY, -1, 1, vertical: false)
        }
        path.closeSubpath()
        return Path(path)
    }
}

extension RoundedRectangle: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

public extension Shape {
    func fill<Style: ShapeStyle>(_ content: Style, style: FillStyle = FillStyle()) -> _ShapeView<Self, Style> { _ShapeView(shape: self, style: content, fillStyle: style) }
    func fill(style: FillStyle = FillStyle()) -> _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle(), fillStyle: style) }
}

private struct NativeShapeContent<S: Shape, Style: ShapeStyle>: NSViewControllerRepresentable {
    let shape: S
    let style: Style
    let fillStyle: FillStyle
    func makeNSViewController(context: Context) -> NativeShapeController { NativeShapeController() }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NativeShapeController, context: Context) -> CGSize? {
        shape.sizeThatFits(proposal)
    }

    func updateNSViewController(_ controller: NativeShapeController, context: Context) {
        let view = controller.view as! NativeShapeView
        let previousDisplayState = view.appliedDisplayRevision == view.rasterRevision
            ? view.appliedDisplayState : nil
        let sourceColors = nativePaintSources(style, in: context.environment)
        let reusableSources = sourceColors.allSatisfy {
            let color = $0.cgColor
            return color.colorSpace?.model != .pattern && color.pattern == nil
        }
        view.path = { shape.path(in: $0) }
        view.paint = nativePaint(style, in: context.environment)
        view.fillStyle = fillStyle
        let ownedShape = S.self == Rectangle.self || S.self == RoundedRectangle.self
            || S.self == Capsule.self || S.self == UnevenRoundedRectangle.self
        let ownedPaint: Bool
        if let color = style as? Color {
            ownedPaint = color.storage.nativeColor == nil
        } else if let gradient = style as? LinearGradient {
            ownedPaint = gradient.gradient.stops.allSatisfy { $0.color.storage.nativeColor == nil }
        } else {
            ownedPaint = false
        }
        view.reusableMask = ownedShape && (ownedPaint || view.paint.isSystemSolid)
        view.maskReuseKind = "\(S.self)/\(Style.self)"

        // A shape keeps its pixels while its geometry and solid colour are as last drawn;
        // a timeline updates its whole content every frame. Owned shapes compare paths. An app's shape may
        // draw a different path on each call, so it is compared by value, like SwiftUI compares plain views,
        // and only when its bytes are its whole value.
        let geometry: NativeShapeGeometry?
        if ownedShape {
            geometry = .path(shape.path(in: view.bounds))
        } else if _isPOD(S.self) {
            geometry = .value(ObjectIdentifier(S.self), withUnsafeBytes(of: shape) { Array($0) })
        } else {
            geometry = nil
        }
        let displayState: NativeShapeDisplayState?
        if let geometry, reusableSources, let color = view.paint.solidColor?.cgColor,
           color.colorSpace?.model != .pattern, color.pattern == nil {
            displayState = NativeShapeDisplayState(geometry: geometry, bounds: view.bounds,
                                                   color: color, fillStyle: fillStyle)
        } else {
            displayState = nil
        }
        let changed = displayState == nil || previousDisplayState != displayState
        view.appliedDisplayState = displayState
        view.appliedDisplayRevision = view.rasterRevision
        if changed { view.needsDisplay = true }
    }
}

@MainActor private final class NativeShapeController: NSViewController {
    override func loadView() { view = NativeShapeView(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }
}

private enum NativeShapeGeometry: Equatable {
    case path(Path)
    case value(ObjectIdentifier, [UInt8])
}

private struct NativeShapeDisplayState: Equatable {
    let geometry: NativeShapeGeometry
    let bounds: CGRect
    let color: CGColor
    let fillStyle: FillStyle

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.geometry == rhs.geometry && lhs.bounds == rhs.bounds && lhs.fillStyle == rhs.fillStyle
            && nativeShapeColorsEqual(lhs.color, rhs.color)
    }
}

@MainActor internal final class NativeShapeView: NSView {
    override var isFlipped: Bool { true }
    var rasterRevision: UInt64 = 0
    var reusableMask = false
    var maskReuseKind = "unconfigured"
    var maskSolidColorOverride: CGColor?
    fileprivate var appliedDisplayState: NativeShapeDisplayState?
    var appliedDisplayRevision: UInt64?

    var path: ((CGRect) -> Path)? { didSet { rasterRevision &+= 1 } }
    var paint = NativeShapePaint.solid(.labelColor) { didSet { rasterRevision &+= 1 } }
    var fillStyle = FillStyle() { didSet { rasterRevision &+= 1 } }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: CGRect) {
        guard let path, let context = NSGraphicsContext.current?.cgContext else { return }
        paint.fill(path: path(bounds).cgPath, in: bounds, style: fillStyle,
                   context: context, solidColorOverride: maskSolidColorOverride)
    }
}

extension _ShapeView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeShapeContent(shape: shape, style: style, fillStyle: fillStyle)] }
}

extension Rectangle: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

public protocol InsettableShape: Shape {
    associatedtype InsetShape: InsettableShape
    func inset(by amount: CGFloat) -> InsetShape
}

public protocol ShapeView<Content>: View, _RemoveGlobalActorIsolation {
    associatedtype Content: Shape
    var shape: Content { get }
}

extension _ShapeView: ShapeView {}

@frozen public struct Capsule: Shape, InsettableShape {
    public var style: RoundedCornerStyle
    public init(style: RoundedCornerStyle = .continuous) { self.style = style }
    public typealias AnimatableData = EmptyAnimatableData
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    public func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: min(rect.width, rect.height) / 2, style: style).path(in: rect)
    }
    public func inset(by amount: CGFloat) -> some InsettableShape {
        _Inset(amount: _Inset._makeInset(amount, style: style))
    }

    @usableFromInline @frozen internal struct _Inset: InsettableShape {
        @usableFromInline internal var amount: CGFloat
        @usableFromInline internal init(amount: CGFloat) { self.amount = amount }
        @usableFromInline internal static func _makeInset(_ amount: CGFloat, style: RoundedCornerStyle) -> CGFloat {
            let bits = unsafeBitCast(amount, to: UInt.self)
            return unsafeBitCast((bits & ~1) | (style == .circular ? 0 : 1), to: CGFloat.self)
        }
        @usableFromInline internal static func _extractInset(_ amount: CGFloat) -> (CGFloat, RoundedCornerStyle) {
            let bits = unsafeBitCast(amount, to: UInt.self)
            return (unsafeBitCast(bits & ~1, to: CGFloat.self), bits & 1 == 0 ? .circular : .continuous)
        }
        @usableFromInline internal typealias AnimatableData = CGFloat
        @usableFromInline internal var animatableData: CGFloat {
            get { Self._extractInset(amount).0 }
            set { amount = Self._makeInset(newValue, style: Self._extractInset(amount).1) }
        }
        @usableFromInline internal func inset(by amount: CGFloat) -> Self {
            let (current, style) = Self._extractInset(self.amount)
            return Self(amount: Self._makeInset(current + amount, style: style))
        }
        @usableFromInline internal func path(in rect: CGRect) -> Path {
            let (amount, style) = Self._extractInset(self.amount)
            return Capsule(style: style).path(in: rect.insetBy(dx: amount, dy: amount))
        }
        @usableFromInline internal var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    }
}

extension Capsule: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

extension Capsule._Inset: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

@frozen public struct StrokeStyle: Equatable, Animatable {
    public var lineWidth: CGFloat
    public var lineCap: CGLineCap
    public var lineJoin: CGLineJoin
    public var miterLimit: CGFloat
    public var dash: [CGFloat]
    public var dashPhase: CGFloat
    public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.lineJoin = lineJoin
        self.miterLimit = miterLimit
        self.dash = dash
        self.dashPhase = dashPhase
    }
    public typealias AnimatableData = AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>
    public var animatableData: AnimatableData {
        get { .init(lineWidth, .init(miterLimit, dashPhase)) }
        set { lineWidth = newValue.first; miterLimit = newValue.second.first; dashPhase = newValue.second.second }
    }
}

public extension Path {
    func strokedPath(_ style: StrokeStyle) -> Path {
        let centerline = style.dash.isEmpty ? cgPath : cgPath.copy(dashingWithPhase: style.dashPhase, lengths: style.dash)
        return Path(centerline.copy(strokingWithWidth: style.lineWidth, lineCap: style.lineCap, lineJoin: style.lineJoin, miterLimit: style.miterLimit))
    }
}

@frozen public struct _StrokedShape<S: Shape>: Shape {
    public var shape: S
    public var style: StrokeStyle
    public init(shape: S, style: StrokeStyle) { self.shape = shape; self.style = style }
    public static var role: ShapeRole { .stroke }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { shape.layoutDirectionBehavior }
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
    public func path(in rect: CGRect) -> Path { shape.path(in: rect).strokedPath(style) }
    public typealias AnimatableData = AnimatablePair<S.AnimatableData, StrokeStyle.AnimatableData>
    public var animatableData: AnimatableData {
        get { .init(shape.animatableData, style.animatableData) }
        set { shape.animatableData = newValue.first; style.animatableData = newValue.second }
    }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
}

extension _StrokedShape: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

@frozen public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Background: View>: ShapeView {
    @usableFromInline internal typealias ViewType = ModifiedContent<_ShapeView<_StrokedShape<Content>, Style>, _BackgroundModifier<Background>>
    @usableFromInline internal var view: ViewType
    public var shape: Content {
        get { view.content.shape.shape }
        set { view.content.shape.shape = newValue }
    }
    public var style: Style {
        get { view.content.style }
        set { view.content.style = newValue }
    }
    public var strokeStyle: StrokeStyle {
        get { view.content.shape.style }
        set { view.content.shape.style = newValue }
    }
    public var isAntialiased: Bool {
        get { view.content.fillStyle.isAntialiased }
        set { view.content.fillStyle.isAntialiased = newValue }
    }
    public var background: Background {
        get { view.modifier.background }
        set { view.modifier.background = newValue }
    }
    public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        view = ModifiedContent(content: _ShapeView(shape: _StrokedShape(shape: shape, style: strokeStyle), style: style, fillStyle: FillStyle(antialiased: isAntialiased)), modifier: _BackgroundModifier(background: background))
    }
    public var body: Never { fatalError() }
}

extension StrokeShapeView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [view] }
}

public extension Shape {
    func stroke(style: StrokeStyle) -> some Shape { _StrokedShape(shape: self, style: style) }
    func stroke(lineWidth: CGFloat = 1) -> some Shape { stroke(style: StrokeStyle(lineWidth: lineWidth)) }
    func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> {
        StrokeShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }
    func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> {
        stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

public extension ShapeView {
    func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Content, S, Self> {
        StrokeShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }
    func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Content, S, Self> {
        stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

public extension InsettableShape {
    @_disfavoredOverload func strokeBorder<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> some View {
        inset(by: style.lineWidth * 0.5).stroke(style: style).fill(content, style: FillStyle(antialiased: antialiased))
    }
    @_disfavoredOverload func strokeBorder<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
    @_alwaysEmitIntoClient func strokeBorder<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Self, S, EmptyView> {
        StrokeBorderShapeView(shape: self, style: content, strokeStyle: style, isAntialiased: antialiased, background: EmptyView())
    }
    @_alwaysEmitIntoClient func strokeBorder<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeBorderShapeView<Self, S, EmptyView> {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

// A shape view's stroke or fill draws over the view it was made from, which stays behind it.
@frozen public struct StrokeBorderShapeView<Content: InsettableShape, Style: ShapeStyle, Background: View>: ShapeView {
    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    public var background: Background

    @inlinable public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
        self.isAntialiased = isAntialiased
        self.background = background
    }

    public var body: Never { fatalError() }
}

extension StrokeBorderShapeView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        let border = _ShapeView(shape: shape.inset(by: strokeStyle.lineWidth * 0.5).stroke(style: strokeStyle),
                                style: style, fillStyle: FillStyle(antialiased: isAntialiased))
        return [border.background(background)]
    }
}

@frozen public struct FillShapeView<Content: Shape, Style: ShapeStyle, Background: View>: ShapeView {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    public var background: Background

    @inlinable public init(shape: Content, style: Style, fillStyle: FillStyle, background: Background) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
        self.background = background
    }

    public var body: Never { fatalError() }
}

extension FillShapeView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        [_ShapeView(shape: shape, style: style, fillStyle: fillStyle).background(background)]
    }
}

public extension ShapeView {
    @_alwaysEmitIntoClient func fill<S: ShapeStyle>(_ content: S = .foreground, style: FillStyle = FillStyle()) -> FillShapeView<Content, S, Self> {
        FillShapeView(shape: shape, style: content, fillStyle: style, background: self)
    }
}

public extension ShapeView where Content: InsettableShape {
    @_alwaysEmitIntoClient func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, style: StrokeStyle, antialiased: Bool = true) -> StrokeBorderShapeView<Content, S, Self> {
        StrokeBorderShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }
    @_alwaysEmitIntoClient func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeBorderShapeView<Content, S, Self> {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

@frozen public struct Circle: Shape {
    @inlinable public init() {}
    public typealias AnimatableData = EmptyAnimatableData
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }

    // The largest circle centred in the rectangle.
    public func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        return Path(ellipseIn: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
    }

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let side = min(proposal.width ?? 10, proposal.height ?? 10)
        return CGSize(width: side, height: side)
    }
}

extension Circle: InsettableShape {
    @inlinable public func inset(by amount: CGFloat) -> some InsettableShape { _Inset(amount: amount) }

    @usableFromInline @frozen internal struct _Inset: InsettableShape {
        @usableFromInline internal var amount: CGFloat
        @inlinable internal init(amount: CGFloat) { self.amount = amount }
        @usableFromInline internal typealias AnimatableData = CGFloat
        @usableFromInline internal var animatableData: CGFloat {
            get { amount }
            set { amount = newValue }
        }
        @usableFromInline internal func path(in rect: CGRect) -> Path { Circle().path(in: rect.insetBy(dx: amount, dy: amount)) }
        @usableFromInline internal func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { Circle().sizeThatFits(proposal) }
        @usableFromInline internal func inset(by amount: CGFloat) -> Self { Self(amount: self.amount + amount) }
        @usableFromInline internal var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    }
}

extension Circle: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

extension Circle._Inset: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

extension Rectangle: InsettableShape {
    @inlinable public func inset(by amount: CGFloat) -> some InsettableShape { _Inset(amount: amount) }

    @usableFromInline @frozen internal struct _Inset: InsettableShape {
        @usableFromInline internal var amount: CGFloat
        @inlinable internal init(amount: CGFloat) { self.amount = amount }
        @usableFromInline internal typealias AnimatableData = CGFloat
        @usableFromInline internal var animatableData: CGFloat {
            get { amount }
            set { amount = newValue }
        }
        @usableFromInline internal func path(in rect: CGRect) -> Path {
            let bounds = rect.insetBy(dx: amount, dy: amount)
            return bounds.width >= 0 && bounds.height >= 0 ? Path(bounds) : Path()
        }
        @usableFromInline internal func inset(by amount: CGFloat) -> Self { Self(amount: self.amount + amount) }
        @usableFromInline internal var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    }
}

extension Rectangle._Inset: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

@frozen public struct RectangleCornerRadii: Equatable, Animatable {
    @usableFromInline internal var topLeft: CGFloat
    @usableFromInline internal var topRight: CGFloat
    @usableFromInline internal var bottomRight: CGFloat
    @usableFromInline internal var bottomLeft: CGFloat

    public var topLeading: CGFloat { get { topLeft } set { topLeft = newValue } }
    public var topTrailing: CGFloat { get { topRight } set { topRight = newValue } }
    public var bottomTrailing: CGFloat { get { bottomRight } set { bottomRight = newValue } }
    public var bottomLeading: CGFloat { get { bottomLeft } set { bottomLeft = newValue } }

    @usableFromInline internal init(topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }
    public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {
        self.init(topLeft: topLeading, topRight: topTrailing, bottomRight: bottomTrailing, bottomLeft: bottomLeading)
    }
    public typealias AnimatableData = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>
    public var animatableData: AnimatableData {
        get { .init(.init(topLeft, topRight), .init(bottomRight, bottomLeft)) }
        set {
            topLeft = newValue.first.first
            topRight = newValue.first.second
            bottomRight = newValue.second.first
            bottomLeft = newValue.second.second
        }
    }
}

@frozen public struct UnevenRoundedRectangle: Shape, InsettableShape {
    public var cornerRadii: RectangleCornerRadii
    public var style: RoundedCornerStyle

    public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        self.cornerRadii = cornerRadii
        self.style = style
    }
    public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {
        self.init(cornerRadii: RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius, bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style)
    }
    public typealias AnimatableData = RectangleCornerRadii.AnimatableData
    public var animatableData: AnimatableData {
        get { cornerRadii.animatableData }
        set { cornerRadii.animatableData = newValue }
    }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    public func inset(by amount: CGFloat) -> some InsettableShape { _Inset(base: self, amount: amount) }

    public func path(in rect: CGRect) -> Path {
        guard !rect.isNull, rect.width > 0, rect.height > 0 else { return Path(rect) }
        let tl = max(0, cornerRadii.topLeading)
        let tr = max(0, cornerRadii.topTrailing)
        let br = max(0, cornerRadii.bottomTrailing)
        let bl = max(0, cornerRadii.bottomLeading)
        // Reserve the neighboring corner’s span, allowing a larger corner when it fits.
        func clamp(_ radius: CGFloat, horizontal: CGFloat, vertical: CGFloat) -> CGFloat {
            min(radius, max(rect.width / 2, rect.width - horizontal), max(rect.height / 2, rect.height - vertical))
        }
        let radii = [clamp(tl, horizontal: tr, vertical: bl), clamp(tr, horizontal: tl, vertical: br), clamp(br, horizontal: bl, vertical: tr), clamp(bl, horizontal: br, vertical: tl)]
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.maxX, y: rect.midY + (radii[1] - radii[2]) / 2))

        func coefficients(_ extent: CGFloat, _ radiusSum: CGFloat) -> (span: CGFloat, first: CGFloat, second: CGFloat) {
            let span: Float = radiusSum == 0 ? 1.528665 : min(1.528665, Float(extent / radiusSum))
            let fraction = (span - 1) / (Float(1.528665) - 1)
            return (CGFloat(span), CGFloat(Float(0.96) + fraction * (Float(1.08849) - Float(0.96))), CGFloat(Float(0.82) + fraction * (Float(0.868407) - Float(0.82))))
        }
        func corner(_ index: Int, _ x: CGFloat, _ y: CGFloat, _ sx: CGFloat, _ sy: CGFloat, vertical: Bool) {
            let radius = radii[index]
            func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: x + sx * u * radius, y: y + sy * v * radius) }
            if style == .circular {
                let kappa: CGFloat = 0.5522847498
                path.addLine(to: point(vertical ? 0 : 1, vertical ? 1 : 0))
                path.addCurve(to: point(vertical ? 1 : 0, vertical ? 0 : 1), control1: point(vertical ? 0 : 1 - kappa, vertical ? 1 - kappa : 0), control2: point(vertical ? 1 - kappa : 0, vertical ? 0 : 1 - kappa))
            } else {
                let horizontalNeighbor = index == 0 ? 1 : index == 1 ? 0 : index == 2 ? 3 : 2
                let verticalNeighbor = index == 0 ? 3 : index == 1 ? 2 : index == 2 ? 1 : 0
                let cx = coefficients(rect.width, radius + radii[horizontalNeighbor])
                let cy = coefficients(rect.height, radius + radii[verticalNeighbor])
                let near = CGFloat(Float(0.0749114)), far = CGFloat(Float(0.631494))
                let controlNear = CGFloat(Float(0.16906)), controlFar = CGFloat(Float(0.372824))
                if vertical {
                    path.addLine(to: point(0, cy.span))
                    path.addCurve(to: point(near, far), control1: point(0, cy.first), control2: point(0, cy.second))
                    path.addCurve(to: point(far, near), control1: point(controlNear, controlFar), control2: point(controlFar, controlNear))
                    path.addCurve(to: point(cx.span, 0), control1: point(cx.second, 0), control2: point(cx.first, 0))
                } else {
                    path.addLine(to: point(cx.span, 0))
                    path.addCurve(to: point(far, near), control1: point(cx.first, 0), control2: point(cx.second, 0))
                    path.addCurve(to: point(near, far), control1: point(controlFar, controlNear), control2: point(controlNear, controlFar))
                    path.addCurve(to: point(0, cy.span), control1: point(0, cy.second), control2: point(0, cy.first))
                }
            }
        }
        corner(2, rect.maxX, rect.maxY, -1, -1, vertical: true)
        corner(3, rect.minX, rect.maxY, 1, -1, vertical: false)
        corner(0, rect.minX, rect.minY, 1, 1, vertical: true)
        corner(1, rect.maxX, rect.minY, -1, 1, vertical: false)
        path.closeSubpath()
        return Path(path)
    }

    @usableFromInline @frozen internal struct _Inset: InsettableShape {
        @usableFromInline internal var base: UnevenRoundedRectangle
        @usableFromInline internal var amount: CGFloat
        @usableFromInline internal init(base: UnevenRoundedRectangle, amount: CGFloat) { self.base = base; self.amount = amount }
        @usableFromInline internal typealias AnimatableData = AnimatablePair<UnevenRoundedRectangle.AnimatableData, CGFloat>
        @usableFromInline internal var animatableData: AnimatableData {
            get { .init(base.animatableData, amount) }
            set { base.animatableData = newValue.first; amount = newValue.second }
        }
        @usableFromInline internal func inset(by amount: CGFloat) -> Self { Self(base: base, amount: self.amount + amount) }
        @usableFromInline internal func path(in rect: CGRect) -> Path {
            var shape = base
            shape.cornerRadii.topLeading -= amount
            shape.cornerRadii.topTrailing -= amount
            shape.cornerRadii.bottomTrailing -= amount
            shape.cornerRadii.bottomLeading -= amount
            let insetRect = rect.insetBy(dx: amount, dy: amount)
            // Cocotron CGRectInset preserves negative extents instead of producing CGRectNull.
            guard insetRect.size.width >= 0 && insetRect.size.height >= 0 else { return Path(CGRect.null) }
            return shape.path(in: insetRect)
        }
        @usableFromInline internal var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }
        @usableFromInline internal var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    }
}

extension UnevenRoundedRectangle: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

extension UnevenRoundedRectangle._Inset: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

extension RoundedRectangle: InsettableShape {
    public func inset(by amount: CGFloat) -> some InsettableShape { _Inset(base: self, amount: amount) }

    @usableFromInline @frozen internal struct _Inset: InsettableShape {
        @usableFromInline internal var base: RoundedRectangle
        @usableFromInline internal var amount: CGFloat
        @usableFromInline internal init(base: RoundedRectangle, amount: CGFloat) { self.base = base; self.amount = amount }
        @usableFromInline internal typealias AnimatableData = AnimatablePair<RoundedRectangle.AnimatableData, CGFloat>
        @usableFromInline internal var animatableData: AnimatableData {
            get { .init(base.animatableData, amount) }
            set { base.animatableData = newValue.first; amount = newValue.second }
        }
        @usableFromInline internal var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
        @usableFromInline internal func inset(by amount: CGFloat) -> Self { Self(base: base, amount: self.amount + amount) }
        @usableFromInline internal func path(in rect: CGRect) -> Path {
            let bounds = rect.insetBy(dx: amount, dy: amount)
            guard bounds.size.width >= 0 && bounds.size.height >= 0 else { return Path(CGRect.null) }
            var shape = base
            shape.cornerSize.width -= amount
            shape.cornerSize.height -= amount
            return shape.path(in: bounds)
        }
        @usableFromInline internal var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    }
}

extension RoundedRectangle._Inset: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}
