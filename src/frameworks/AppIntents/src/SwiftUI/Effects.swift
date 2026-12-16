// SwiftUI compatibility runtime: Angle, opacity, rotation, compositing groups and layout priority.
import AppKit

extension Double: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= rhs }
    public var magnitudeSquared: Double { self * self }
}

@frozen public struct Angle: Hashable, Comparable, Sendable {
    public var radians: Double
    @inlinable public var degrees: Double {
        get { radians * (180 / .pi) }
        set { radians = newValue * (.pi / 180) }
    }

    @inlinable public init() { radians = 0 }
    @inlinable public init(radians: Double) { self.radians = radians }
    @inlinable public init(degrees: Double) { radians = degrees * (.pi / 180) }

    @inlinable public static func radians(_ radians: Double) -> Angle { Angle(radians: radians) }
    @inlinable public static func degrees(_ degrees: Double) -> Angle { Angle(degrees: degrees) }
    @inlinable public static var zero: Angle { Angle() }

    @inlinable public static func < (lhs: Angle, rhs: Angle) -> Bool { lhs.radians < rhs.radians }
}

extension Angle: Animatable {
    public typealias AnimatableData = Double
    @inlinable public var animatableData: Double {
        get { radians }
        set { radians = newValue }
    }
}

@frozen public struct _OpacityEffect: Equatable {
    public var opacity: Double
    @inlinable public init(opacity: Double) { self.opacity = opacity }
}

extension _OpacityEffect: ViewModifier, Animatable {
    public typealias AnimatableData = Double
    public var animatableData: Double {
        get { opacity }
        set { opacity = newValue }
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func opacity(_ opacity: Double) -> some View { modifier(_OpacityEffect(opacity: opacity)) }
}

extension _OpacityEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeOpacityContent(content: content, opacity: opacity)
    }
}

// The content and its subviews draw into one transparency layer, blended at the given opacity.
private struct NativeOpacityContent<Content: View>: NativeTransparentContent {
    let content: Content
    let opacity: Double
    func makeNSViewController(context: Context) -> NativeWrappingController { NativeWrappingController() }
    func updateNSViewController(_ controller: NativeWrappingController, context: Context) {
        let alpha = CGFloat(min(max(opacity, 0), 1))
        if controller.view.alphaValue != alpha {
            controller.view.alphaValue = alpha
            controller.view.needsDisplay = true
        }
        controller.update(content)
    }
    static func dismantleNSViewController(_ controller: NativeWrappingController, coordinator: Void) { controller.dismantle() }
}

@frozen public struct _RotationEffect: GeometryEffect, Equatable {
    public var angle: Angle
    public var anchor: UnitPoint
    @inlinable public init(angle: Angle, anchor: UnitPoint = .center) { self.angle = angle; self.anchor = anchor }

    public typealias AnimatableData = AnimatablePair<Double, AnimatablePair<CGFloat, CGFloat>>
    public var animatableData: AnimatableData {
        get { AnimatableData(angle.radians, anchor.animatableData) }
        set { angle.radians = newValue.first; anchor.animatableData = newValue.second }
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let x = size.width * anchor.x, y = size.height * anchor.y
        let rotation = CGAffineTransform(translationX: -x, y: -y)
            .concatenating(CGAffineTransform(rotationAngle: CGFloat(angle.radians)))
            .concatenating(CGAffineTransform(translationX: x, y: y))
        return ProjectionTransform(rotation)
    }
}

public extension View {
    @inlinable nonisolated func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View {
        modifier(_RotationEffect(angle: angle, anchor: anchor))
    }
}

// AppKit views here draw unrotated, so only half turns, a mirror in both axes, render; other angles leave the
// content upright.
extension _RotationEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        let turns = angle.radians / .pi
        guard turns.isFinite, abs(turns - turns.rounded()) < 1e-9, Int(turns.rounded()) % 2 != 0 else { return content }
        return content.modifier(_ScaleEffect(scale: CGSize(width: -1, height: -1), anchor: anchor))
    }
}

// The content already draws as one unit, so grouping changes nothing here.
@frozen public struct _CompositingGroupEffect: ViewModifier, Animatable {
    @inlinable public init() {}
    public typealias AnimatableData = EmptyAnimatableData
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    @inlinable nonisolated func compositingGroup() -> some View { modifier(_CompositingGroupEffect()) }
}

public struct LayoutPriorityTraitKey: _ViewTraitKey {
    public static var defaultValue: Double { 0 }
}

public extension View {
    nonisolated func layoutPriority(_ value: Double) -> some View {
        modifier(_TraitWritingModifier<LayoutPriorityTraitKey>(value: value))
    }
}
