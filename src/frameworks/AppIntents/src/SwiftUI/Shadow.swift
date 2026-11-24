// SwiftUI compatibility runtime: Shadow.
import AppKit

public protocol EnvironmentalModifier: ViewModifier where Body == Never {
    associatedtype ResolvedModifier: ViewModifier
    func resolve(in environment: EnvironmentValues) -> ResolvedModifier
    static var _requiresMainThread: Bool { get }
    static var _tracksEnvironmentDependencies: Bool { get }
}

public extension EnvironmentalModifier {
    static var _requiresMainThread: Bool { true }
    static var _tracksEnvironmentDependencies: Bool { true }
}

extension Float: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= Float(rhs) }
    public var magnitudeSquared: Double { Double(self) * Double(self) }
}

@frozen public struct _ShadowEffect: EnvironmentalModifier, Equatable {
    public var color: Color
    public var radius: CGFloat
    public var offset: CGSize

    public init(color: Color, radius: CGFloat, offset: CGSize) {
        self.color = color
        self.radius = radius
        self.offset = offset
    }
    public static var _requiresMainThread: Bool { false }
    public func resolve(in environment: EnvironmentValues) -> _Resolved {
        _Resolved(color: color.resolve(in: environment), radius: radius, offset: offset)
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }

    public struct _Resolved: ViewModifier, Animatable {
        public typealias AnimatableData = AnimatablePair<AnimatablePair<Float, AnimatablePair<Float, AnimatablePair<Float, Float>>>, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>>
        fileprivate var color: Color.Resolved
        fileprivate var radius: CGFloat
        fileprivate var offset: CGSize

        public var animatableData: AnimatableData {
            get {
                // Native animation stores premultiplied cube-root LMS components.
                let r = Double(color.linearRed), g = Double(color.linearGreen), b = Double(color.linearBlue)
                let alpha = color.opacity * 128
                let l = Float(cbrt(0.4122214708*r + 0.5363325363*g + 0.0514459929*b)) * alpha
                let m = Float(cbrt(0.2119034982*r + 0.6806995451*g + 0.1073969566*b)) * alpha
                let s = Float(cbrt(0.0883024619*r + 0.2817188376*g + 0.6299787005*b)) * alpha
                return .init(.init(l, .init(m, .init(s, alpha))), .init(radius, .init(offset.width, offset.height)))
            }
            set {
                let vector = newValue.first
                let alpha = vector.second.second.second
                if alpha == 0 {
                    color = .init(linearRed: 0, linearGreen: 0, linearBlue: 0, opacity: 0)
                } else {
                    let l = pow(Double(vector.first / alpha), 3)
                    let m = pow(Double(vector.second.first / alpha), 3)
                    let s = pow(Double(vector.second.second.first / alpha), 3)
                    let red = 4.0767416621*l - 3.3077115913*m + 0.2309699292*s
                    let green = -1.2684380046*l + 2.6097574011*m - 0.3413193965*s
                    let blue = -0.0041960863*l - 0.7034186147*m + 1.7076147010*s
                    color = .init(linearRed: Float(red), linearGreen: Float(green), linearBlue: Float(blue), opacity: alpha / 128)
                }
                radius = newValue.second.first
                offset = CGSize(width: newValue.second.second.first, height: newValue.second.second.second)
            }
        }
        public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    }
}

public extension View {
    func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View {
        modifier(_ShadowEffect(color: color, radius: radius, offset: CGSize(width: x, height: y)))
    }
}

extension _ShadowEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeShadowContent(content: content, effect: self)
    }
}

extension _ShadowEffect._Resolved: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeResolvedShadowContent(content: content, effect: self)
    }
}

private struct NativeShadowContent<Content: View>: NativeTransparentContent {
    let content: Content
    let effect: _ShadowEffect
    func makeNSViewController(context: Context) -> NativeShadowController { NativeShadowController() }
    func updateNSViewController(_ controller: NativeShadowController, context: Context) {
        controller.update(content, effect: effect.resolve(in: context.environment))
    }
    static func dismantleNSViewController(_ controller: NativeShadowController, coordinator: Void) { controller.removeLayers() }
}

private struct NativeResolvedShadowContent<Content: View>: NativeTransparentContent {
    let content: Content
    let effect: _ShadowEffect._Resolved
    func makeNSViewController(context: Context) -> NativeShadowController { NativeShadowController() }
    func updateNSViewController(_ controller: NativeShadowController, context: Context) { controller.update(content, effect: effect) }
    static func dismantleNSViewController(_ controller: NativeShadowController, coordinator: Void) { controller.removeLayers() }
}

@MainActor private final class NativeShadowController: NativeLayersController {
    override func makeContainer() -> LayerContainer { NativeShadowContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480)) }
    func update<Content: View>(_ content: Content, effect: _ShadowEffect._Resolved) {
        let container = view as! NativeShadowContainer
        // Invalidate the old coverage before changing the effect's outsets.
        container.needsDisplay = true
        container.effect = effect
        update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        container.needsDisplay = true
    }
}

@MainActor private final class NativeShadowContainer: LayerContainer {
    var effect = _ShadowEffect(color: .clear, radius: 0, offset: .zero).resolve(in: EnvironmentValues())
    private var image: CGImage?
    private var rendering = false

    @objc(_darlingRenderedSubtreeBounds) func paintBounds() -> CGRect {
        let blur = max(0, effect.radius)
        let padding = ceil(3 * blur) + 1
        // Reserve both source and offset support: blurring a source at a
        // bitmap edge would discard the tail before its final translation.
        let source = bounds.insetBy(dx: -padding, dy: -padding)
        return source.union(source.offsetBy(dx: effect.offset.width, dy: -effect.offset.height))
    }
    @objc(_darlingRenderedSubtreeImage) func renderImage() -> CGImage? {
        let rect = paintBounds()
        guard !rendering, !rect.isEmpty, rect.width.isFinite, rect.height.isFinite,
              rect.width < CGFloat(Int.max), rect.height < CGFloat(Int.max) else { return nil }
        guard let context = CGContext(data: nil, width: Int(ceil(rect.width)), height: Int(ceil(rect.height)),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        rendering = true
        defer { rendering = false }
        context.translateBy(x: -rect.minX, y: -rect.minY)
        context.setShadow(offset: CGSize(width: effect.offset.width, height: -effect.offset.height),
                          blur: 2 * max(0, effect.radius), color: Color(effect.color).storage.renderColor.cgColor)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        if let child = subviews.first {
            context.translateBy(x: child.frame.minX - child.bounds.minX, y: child.frame.minY - child.bounds.minY)
            child.displayIgnoringOpacity(child.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
        }
        context.endTransparencyLayer()
        image = context.makeImage()
        return image
    }
}
