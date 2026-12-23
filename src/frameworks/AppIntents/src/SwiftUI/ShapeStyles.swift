// SwiftUI compatibility runtime: ShapeStyles.
import AppKit

@frozen public struct Gradient: Hashable, Sendable {
    @frozen public struct Stop: Hashable, Sendable {
        public var color: Color
        public var location: CGFloat

        public init(color: Color, location: CGFloat) {
            self.color = color
            self.location = location
        }
    }

    public var stops: [Stop]

    public init(stops: [Stop]) { self.stops = stops }
    public init(colors: [Color]) {
        let denominator = CGFloat(max(colors.count - 1, 1))
        stops = colors.enumerated().map { Stop(color: $0.element, location: CGFloat($0.offset) / denominator) }
    }
}

@frozen public struct LinearGradient: ShapeStyle, View, Sendable {
    public var gradient: Gradient
    public var startPoint: UnitPoint
    public var endPoint: UnitPoint

    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = gradient
        self.startPoint = startPoint
        self.endPoint = endPoint
    }
    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }
    public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }
    public typealias Body = _ShapeView<Rectangle, Self>
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Gradients resolve while rendering") }
}

public extension ShapeStyle where Self: View, Self.Body == _ShapeView<Rectangle, Self> {
    var body: _ShapeView<Rectangle, Self> { Rectangle().fill(self) }
}

extension LinearGradient: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

@frozen public struct HierarchicalShapeStyle: ShapeStyle {
    @usableFromInline internal var id: UInt32

    private init(id: UInt32) { self.id = id }
    public static let primary = Self(id: 0)
    public static let secondary = Self(id: 1)
    public static let tertiary = Self(id: 2)
    public static let quaternary = Self(id: 3)
    public static let quinary = Self(id: 4)
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Hierarchical styles resolve while rendering") }

    internal func nativeColor(in environment: EnvironmentValues) -> NSColor {
        if let foreground = environment.foregroundColor {
            let opacity: Double
            switch id {
            case 0: opacity = 1
            case 1: opacity = 0.5
            case 2: opacity = 0.25
            default: opacity = 0.18
            }
            return foreground.opacity(opacity).storage.renderColor
        }
        switch id {
        case 0: return .labelColor
        case 1: return .secondaryLabelColor
        case 2: return .tertiaryLabelColor
        default: return .quaternaryLabelColor
        }
    }
}

public extension ShapeStyle where Self == HierarchicalShapeStyle {
    static var primary: HierarchicalShapeStyle { .primary }
    static var secondary: HierarchicalShapeStyle { .secondary }
    static var tertiary: HierarchicalShapeStyle { .tertiary }
    static var quaternary: HierarchicalShapeStyle { .quaternary }
    static var quinary: HierarchicalShapeStyle { .quinary }
}

@frozen public struct _OverlayStyleModifier<Style: ShapeStyle>: ViewModifier {
    public var style: Style
    public var ignoresSafeAreaEdges: Edge.Set

    public init(style: Style, ignoresSafeAreaEdges: Edge.Set) {
        self.style = style
        self.ignoresSafeAreaEdges = ignoresSafeAreaEdges
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _OverlayStyleModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: Rectangle().fill(style), isOverlay: true, alignment: .center)
    }
}

public extension View {
    nonisolated func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        ModifiedContent(content: self, modifier: _OverlayStyleModifier(style: style, ignoresSafeAreaEdges: edges))
    }
}

internal enum NativeShapePaint {
    case solid(NSColor)
    case systemSolid(NSColor)
    case linear(Gradient, UnitPoint, UnitPoint)

    var sourceColors: [NSColor] {
        switch self {
        case .solid(let color), .systemSolid(let color): return [color]
        case .linear(let gradient, _, _): return gradient.stops.map { $0.color.storage.renderColor }
        }
    }

    var solidColor: NSColor? {
        switch self {
        case .solid(let color), .systemSolid(let color): return color
        case .linear: return nil
        }
    }

    var isSystemSolid: Bool {
        if case .systemSolid = self { return true }
        return false
    }

    func fill(path: CGPath, in bounds: CGRect, style: FillStyle, context: CGContext, solidColorOverride: CGColor? = nil) {
        context.saveGState()
        defer { context.restoreGState() }

        context.setShouldAntialias(style.isAntialiased)
        context.addPath(path)
        switch self {
        case .solid(let color), .systemSolid(let color):
            context.setFillColor(solidColorOverride ?? color.cgColor)
            context.drawPath(using: style.isEOFilled ? .eoFill : .fill)
        case .linear(let gradient, let start, let end):
            context.clip(using: style.isEOFilled ? .evenOdd : .winding)
            guard !gradient.stops.isEmpty else { return }
            let colors = gradient.stops.map { $0.color.storage.renderColor.cgColor }
            let locations = gradient.stops.map { $0.location }
            guard let cgGradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations) else { return }
            let startPoint = CGPoint(x: bounds.minX + start.x * bounds.width, y: bounds.minY + start.y * bounds.height)
            let endPoint = CGPoint(x: bounds.minX + end.x * bounds.width, y: bounds.minY + end.y * bounds.height)
            context.drawLinearGradient(cgGradient, start: startPoint, end: endPoint, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }
}

public struct _ShapeStyle_Shape {}

public struct _ShapeStyle_ShapeType {}

public protocol ShapeStyle: Sendable {
    static func _makeView<S>(view: _GraphValue<_ShapeView<S, Self>>, inputs: _ViewInputs) -> _ViewOutputs where S: Shape
    func _apply(to shape: inout _ShapeStyle_Shape)
    static func _apply(to type: inout _ShapeStyle_ShapeType)
    associatedtype Resolved: ShapeStyle
    func resolve(in environment: EnvironmentValues) -> Resolved
}

extension Color: @unchecked Sendable, ShapeStyle {}

public struct AnyShapeStyle: ShapeStyle {
    internal let base: any ShapeStyle

    public init<S: ShapeStyle>(_ style: S) { base = style }

    public func resolve(in environment: EnvironmentValues) -> AnyShapeStyle { self }
}

extension Never: ShapeStyle {
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { switch self {} }
}

extension Color.Resolved: ShapeStyle {
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Resolved colors are terminal shape styles") }
}

public extension ShapeStyle {
    static func _makeView<S>(view: _GraphValue<_ShapeView<S, Self>>, inputs: _ViewInputs) -> _ViewOutputs where S: Shape { _ViewOutputs() }
    func _apply(to shape: inout _ShapeStyle_Shape) {}
    static func _apply(to type: inout _ShapeStyle_ShapeType) {}
}

@frozen public struct _ForegroundStyleModifier<Style: ShapeStyle>: ViewModifier {
    public var style: Style

    public init(style: Style) { self.style = style }

    public static func _makeViewInputs(modifier: _GraphValue<Self>, inputs: inout _ViewInputs) {}
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _BackgroundStyleModifier<Style: ShapeStyle>: ViewModifier {
    public var style: Style
    public var ignoresSafeAreaEdges: Edge.Set

    public init(style: Style, ignoresSafeAreaEdges: Edge.Set) {
        self.style = style
        self.ignoresSafeAreaEdges = ignoresSafeAreaEdges
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _BackgroundStyleModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: Rectangle().fill(style), isOverlay: false, alignment: .center)
    }
}

@frozen public struct BackgroundStyle: ShapeStyle {
    public init() {}
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Background style resolves while rendering") }
}

public extension ShapeStyle where Self == BackgroundStyle {
    static var background: BackgroundStyle { BackgroundStyle() }
}

public struct SeparatorShapeStyle: ShapeStyle {
    public init() {}
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Separator style resolves while rendering") }
}

public extension ShapeStyle where Self == SeparatorShapeStyle {
    static var separator: SeparatorShapeStyle { SeparatorShapeStyle() }
}

public struct WindowBackgroundShapeStyle: ShapeStyle {
    public init() {}
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Window background style resolves while rendering") }
}

public extension ShapeStyle where Self == WindowBackgroundShapeStyle {
    static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() }
}

@frozen public struct _BackgroundShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier {
    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle
    public init(style: Style, shape: Bounds, fillStyle: FillStyle) { self.style = style; self.shape = shape; self.fillStyle = fillStyle }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _InsettableBackgroundShapeModifier<Style: ShapeStyle, Bounds: InsettableShape>: ViewModifier {
    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle
    public init(style: Style, shape: Bounds, fillStyle: FillStyle) { self.style = style; self.shape = shape; self.fillStyle = fillStyle }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func background<S: Shape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        modifier(_BackgroundShapeModifier(style: BackgroundStyle(), shape: shape, fillStyle: fillStyle))
    }
    func background<Style: ShapeStyle, S: Shape>(_ style: Style, in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        modifier(_BackgroundShapeModifier(style: style, shape: shape, fillStyle: fillStyle))
    }
    func background<S: InsettableShape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        modifier(_InsettableBackgroundShapeModifier(style: BackgroundStyle(), shape: shape, fillStyle: fillStyle))
    }
    func background<Style: ShapeStyle, S: InsettableShape>(_ style: Style, in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        modifier(_InsettableBackgroundShapeModifier(style: style, shape: shape, fillStyle: fillStyle))
    }
}

extension _BackgroundShapeModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: shape.fill(style, style: fillStyle), isOverlay: false, alignment: .center)
    }
}

extension _InsettableBackgroundShapeModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeLayersContent(primary: content, secondary: shape.fill(style, style: fillStyle), isOverlay: false, alignment: .center)
    }
}

// Recheck mutable native sources after hierarchical opacity resolves their paint.
internal func nativePaintSources<S: ShapeStyle>(_ style: S, in environment: EnvironmentValues) -> [NSColor] {
    if let color = style as? Color { return [color.storage.renderColor] }
    if let gradient = style as? LinearGradient { return gradient.gradient.stops.map { $0.color.storage.renderColor } }
    if style is ForegroundStyle || style is HierarchicalShapeStyle {
        if let foreground = environment.nativeForegroundPaints { return foreground.sourceColors }
        if let color = environment.foregroundColor { return [color.storage.renderColor] }
    }
    return []
}

internal func nativePaint<S: ShapeStyle>(_ style: S, in environment: EnvironmentValues) -> NativeShapePaint {
    if let gradient = style as? LinearGradient { return .linear(gradient.gradient, gradient.startPoint, gradient.endPoint) }
    if style is ForegroundStyle, let foreground = environment.nativeForegroundPaints { return foreground.primary }
    if let hierarchy = style as? HierarchicalShapeStyle {
        if let foreground = environment.nativeForegroundPaints { return foreground.at(hierarchy.id) }
        let color = hierarchy.nativeColor(in: environment)
        return environment.foregroundColor == nil ? .systemSolid(color) : .solid(color)
    }
    if style is BackgroundStyle || style is WindowBackgroundShapeStyle { return .systemSolid(.windowBackgroundColor) }
    if style is SeparatorShapeStyle { return .systemSolid(.separatorColor) }
    if let material = style as? Material { return .systemSolid(.windowBackgroundColor.withAlphaComponent(material.opacity)) }
    if style is ForegroundStyle, environment.foregroundColor == nil { return .systemSolid(.labelColor) }
    if let color = style as? Color { return .solid(color.storage.renderColor) }
    if S.Resolved.self == Color.Resolved.self, let color = style.resolve(in: environment) as? Color.Resolved { return .solid(Color(color).storage.renderColor) }
    return .solid(environment.foregroundColor?.storage.renderColor ?? .labelColor)
}

@frozen public struct _ForegroundStyleModifier2<S1: ShapeStyle, S2: ShapeStyle>: ViewModifier {
    public var primary: S1
    public var secondary: S2
    public init(primary: S1, secondary: S2) { self.primary = primary; self.secondary = secondary }
    public static func _makeViewInputs(modifier: _GraphValue<Self>, inputs: inout _ViewInputs) {}
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View {
        modifier(_ForegroundStyleModifier2(primary: primary, secondary: secondary))
    }
}

extension _ForegroundStyleModifier2: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeForegroundContent(content: content, primary: primary, secondary: secondary)
    }
}

private struct NativeForegroundContent<Content: View, S1: ShapeStyle, S2: ShapeStyle>: NativeTransparentContent {
    let content: Content
    let primary: S1
    let secondary: S2
    func makeNSViewController(context: Context) -> NativeSingleContentController { NativeSingleContentController() }
    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        var environment = context.environment
        // Resolve against the parent before installing the new levels, avoiding recursive foreground lookup.
        let sources = nativePaintSources(primary, in: environment) + nativePaintSources(secondary, in: environment)
        let first = nativePaint(primary, in: environment)
        let second = nativePaint(secondary, in: environment)
        environment.nativeForegroundPaints = NativeForegroundPaints(primary: first, secondary: second, sourceColors: sources)
        NativeEnvironmentScope.withValue(environment) { controller.update(content) }
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) { controller.dismantle() }
}

internal extension NativeShapePaint {
    func attenuated(by amount: Double) -> Self {
        switch self {
        case .solid(let color): return .solid(color.withAlphaComponent(color.alphaComponent * amount))
        case .systemSolid(let color): return .systemSolid(color.withAlphaComponent(color.alphaComponent * amount))
        case .linear(let gradient, let start, let end):
            return .linear(Gradient(stops: gradient.stops.map { .init(color: $0.color.opacity(amount), location: $0.location) }), start, end)
        }
    }
}

public extension View {
    func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View { modifier(_ForegroundStyleModifier(style: style)) }
}

extension _ForegroundStyleModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View { NativeSingleForegroundContent(content: content, style: style) }
}

private struct NativeSingleForegroundContent<Content: View, S: ShapeStyle>: NativeTransparentContent {
    let content: Content
    let style: S
    func makeNSViewController(context: Context) -> NativeSingleContentController { NativeSingleContentController() }
    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        var environment = context.environment
        if let hierarchy = style as? HierarchicalShapeStyle, let inherited = environment.nativeForegroundPaints {
            environment.nativeForegroundPaints = NativeForegroundPaints(levels: (0..<4).map { inherited.at(hierarchy.id + UInt32($0)) }, sourceColors: inherited.sourceColors)
        } else if style is ForegroundStyle, let inherited = environment.nativeForegroundPaints {
            environment.nativeForegroundPaints = inherited
        } else {
            let sources = nativePaintSources(style, in: environment)
            environment.nativeForegroundPaints = NativeForegroundPaints(single: nativePaint(style, in: environment), sourceColors: sources)
        }
        NativeEnvironmentScope.withValue(environment) { controller.update(content) }
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) { controller.dismantle() }
}

// Without background blur, a material is the window background at an opacity that grows with its thickness.
public struct Material: Sendable {
    internal let opacity: CGFloat

    public static let ultraThin = Material(opacity: 0.55)
    public static let thin = Material(opacity: 0.7)
    public static let regular = Material(opacity: 0.8)
    public static let thick = Material(opacity: 0.9)
    public static let ultraThick = Material(opacity: 0.95)
    public static let bar = Material(opacity: 0.85)
}

extension Material: ShapeStyle {
    public typealias Resolved = Never
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("Materials resolve while rendering") }
}

public extension ShapeStyle where Self == Material {
    @_alwaysEmitIntoClient static var ultraThinMaterial: Material { .ultraThin }
    @_alwaysEmitIntoClient static var thinMaterial: Material { .thin }
    @_alwaysEmitIntoClient static var regularMaterial: Material { .regular }
    @_alwaysEmitIntoClient static var thickMaterial: Material { .thick }
    @_alwaysEmitIntoClient static var ultraThickMaterial: Material { .ultraThick }
}
