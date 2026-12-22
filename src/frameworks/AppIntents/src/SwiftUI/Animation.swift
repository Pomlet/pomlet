// SwiftUI compatibility runtime: Animation.
import AppKit

public protocol VectorArithmetic: AdditiveArithmetic {
    mutating func scale(by rhs: Double)
    var magnitudeSquared: Double { get }
}

@frozen public struct EmptyAnimatableData: VectorArithmetic {
    public init() {}
    public static var zero: Self { Self() }
    public static func + (lhs: Self, rhs: Self) -> Self { .zero }
    public static func - (lhs: Self, rhs: Self) -> Self { .zero }
    public mutating func scale(by rhs: Double) {}
    public var magnitudeSquared: Double { 0 }
    public static func == (lhs: Self, rhs: Self) -> Bool { true }
}

public struct _GraphInputs {}

public protocol Animatable {
    associatedtype AnimatableData: VectorArithmetic
    var animatableData: AnimatableData { get set }
    static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs)
}

public extension Animatable {
    static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs) {}
}

public extension Animatable where AnimatableData == EmptyAnimatableData {
    var animatableData: EmptyAnimatableData { get { .zero } set {} }
}

@_marker public protocol _RemoveGlobalActorIsolation {}

@frozen public struct Transaction {
    public var storage: AnyObject? = nil
    public init() {}
}

// Transactions carry no animation here, so the modifier passes its content through.
@frozen public struct _TransactionModifier: ViewModifier {
    public var transform: (inout Transaction) -> Void
    public init(transform: @escaping (inout Transaction) -> Void) { self.transform = transform }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some View {
        modifier(_TransactionModifier(transform: transform))
    }
}

@frozen public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic {
    public var first: First
    public var second: Second
    public init(_ first: First, _ second: Second) { self.first = first; self.second = second }
    public static var zero: Self { Self(First.zero, Second.zero) }
    public static func + (lhs: Self, rhs: Self) -> Self { Self(lhs.first + rhs.first, lhs.second + rhs.second) }
    public static func - (lhs: Self, rhs: Self) -> Self { Self(lhs.first - rhs.first, lhs.second - rhs.second) }
    public mutating func scale(by rhs: Double) { first.scale(by: rhs); second.scale(by: rhs) }
    public var magnitudeSquared: Double { first.magnitudeSquared + second.magnitudeSquared }
}

extension CGFloat: VectorArithmetic {
    public mutating func scale(by rhs: Double) { self *= CGFloat(rhs) }
    public var magnitudeSquared: Double { Double(self * self) }
}

extension UnitPoint: Animatable {
    public typealias AnimatableData = AnimatablePair<CGFloat, CGFloat>
    public var animatableData: AnimatableData {
        get { .init(x, y) }
        set { (x, y) = (newValue.first, newValue.second) }
    }
}

@frozen public struct ProjectionTransform: Equatable {
    public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0
    public var m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0
    public var m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1
    public init() {}
    public init(_ transform: CGAffineTransform) {
        m11 = transform.a; m12 = transform.b
        m21 = transform.c; m22 = transform.d
        m31 = transform.tx; m32 = transform.ty
    }
    public var isIdentity: Bool { self == Self() }
    public var isAffine: Bool { m13 == 0 && m23 == 0 && m33 == 1 }
}

public protocol GeometryEffect: Animatable, ViewModifier, _RemoveGlobalActorIsolation where Body == Never {
    func effectValue(size: CGSize) -> ProjectionTransform
    static var _affectsLayout: Bool { get }
}

public extension GeometryEffect {
    static var _affectsLayout: Bool { false }
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _OffsetEffect: GeometryEffect, Equatable {
    public var offset: CGSize
    public init(offset: CGSize) { self.offset = offset }
    public typealias AnimatableData = AnimatablePair<CGFloat, CGFloat>
    public var animatableData: AnimatableData {
        get { AnimatableData(offset.width, offset.height) }
        set { offset = CGSize(width: newValue.first, height: newValue.second) }
    }
    public func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: offset.width, y: offset.height))
    }
}

public extension View {
    func offset(_ offset: CGSize) -> some View { modifier(_OffsetEffect(offset: offset)) }
    func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { offset(CGSize(width: x, height: y)) }
}

extension _OffsetEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeOffsetContent(content: content, effect: self)
    }
}

private struct NativeOffsetContent<Content: View>: NativeTransparentContent {
    let content: Content
    let effect: _OffsetEffect
    func makeNSViewController(context: Context) -> NativeOffsetController { NativeOffsetController() }
    func updateNSViewController(_ controller: NativeOffsetController, context: Context) { controller.update(content, effect: effect) }
    static func dismantleNSViewController(_ controller: NativeOffsetController, coordinator: Void) { controller.dismantle() }
}

@MainActor private final class NativeOffsetController: NSViewController, NativePrimaryMeasuringController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private var effect = _OffsetEffect(offset: .zero)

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
    }
    func update<Content: View>(_ content: Content, effect: _OffsetEffect) {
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
        self.effect = effect
        layoutContent()
    }
    func measurePrimary(_ proposal: ProposedViewSize) -> CGSize? { mount?.measure(proposal) }

    private func layoutContent() {
        guard let child = mount?.controller.view else { return }
        let frame = view.bounds.offsetBy(dx: effect.offset.width, dy: view.isFlipped ? effect.offset.height : -effect.offset.height)
        let bounds = CGRect(origin: .zero, size: view.bounds.size)
        let geometryChanged = child.frame != frame || child.bounds != bounds

        child.frame = frame
        child.bounds = bounds
        if geometryChanged {
            // Erase the previous position as well as drawing at the new one.
            view.needsDisplay = true
            child.needsDisplay = true
        }
    }
}

@frozen public struct _ScaleEffect: GeometryEffect, Equatable {
    public var scale: CGSize
    public var anchor: UnitPoint
    public init(scale: CGSize, anchor: UnitPoint = .center) { self.scale = scale; self.anchor = anchor }
    public typealias AnimatableData = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>
    public var animatableData: AnimatableData {
        get { .init(.init(scale.width, scale.height), anchor.animatableData) }
        set { (scale.width, scale.height) = (newValue.first.first, newValue.first.second); anchor.animatableData = newValue.second }
    }
    public func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(a: scale.width, b: 0, c: 0, d: scale.height,
            tx: size.width * anchor.x * (1 - scale.width), ty: size.height * anchor.y * (1 - scale.height)))
    }
}

public extension View {
    func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some View { modifier(_ScaleEffect(scale: scale, anchor: anchor)) }
    func scaleEffect(_ scale: CGFloat, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: scale, height: scale), anchor: anchor) }
    func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: x, height: y), anchor: anchor) }
}

extension _ScaleEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View { NativeScaleContent(content: content, effect: self) }
}

private struct NativeScaleContent<Content: View>: NativeTransparentContent {
    let content: Content
    let effect: _ScaleEffect
    func makeNSViewController(context: Context) -> NativeScaleController { NativeScaleController() }
    func updateNSViewController(_ controller: NativeScaleController, context: Context) { controller.update(content, effect: effect) }
    static func dismantleNSViewController(_ controller: NativeScaleController, coordinator: Void) { controller.dismantle() }
}

@MainActor private final class NativeScaleController: NSViewController, NativePrimaryMeasuringController {
    private var mount: HostedControllerMount?
    private var contentType: ObjectIdentifier?
    private let surface = NSView(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
    private var effect = _ScaleEffect(scale: CGSize(width: 1, height: 1))
    private var mirrorX = false
    private var mirrorY = false
    override func loadView() {
        let container = LayerContainer(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
        view = container
        container.addSubview(surface)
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
    func update<Content: View>(_ content: Content, effect: _ScaleEffect) {
        guard let native = nativeControllerContent(content, bounds: CGRect(origin: .zero, size: view.bounds.size)) else { dismantle(); return }
        let type = ObjectIdentifier(Swift.type(of: native))
        if type == contentType { mount?.update(native) }
        else {
            dismantle()
            let created = HostedControllerMount(native)
            mount = created
            contentType = type
            addChild(created.controller)
            surface.addSubview(created.controller.view)
        }
        self.effect = effect
        layoutContent()
    }
    func measurePrimary(_ proposal: ProposedViewSize) -> CGSize? { mount?.measure(proposal) }

    private func layoutContent() {
        let size = view.bounds.size
        let sx = effect.scale.width, sy = effect.scale.height
        let wasHidden = surface.isHidden
        surface.isHidden = sx == 0 || sy == 0 || !sx.isFinite || !sy.isFinite
        guard !surface.isHidden else {
            if !wasHidden { view.needsDisplay = true }
            return
        }

        let flipX = sx < 0, flipY = sy < 0
        let mirrorChanged = flipX != mirrorX || flipY != mirrorY
        if mirrorChanged {
            surface.scaleUnitSquare(to: CGSize(width: flipX == mirrorX ? 1 : -1, height: flipY == mirrorY ? 1 : -1))
            mirrorX = flipX
            mirrorY = flipY
        }
        let anchorY = view.isFlipped ? effect.anchor.y : 1 - effect.anchor.y
        let x = size.width * effect.anchor.x * (1 - sx)
        let y = size.height * anchorY * (1 - sy)
        let frame = CGRect(x: view.bounds.minX + min(x, x + size.width * sx),
                           y: view.bounds.minY + min(y, y + size.height * sy),
                           width: CGFloat(abs(Double(size.width * sx))), height: CGFloat(abs(Double(size.height * sy))))
        let bounds = CGRect(origin: CGPoint(x: flipX ? -size.width : 0, y: flipY ? -size.height : 0), size: size)
        var geometryChanged = wasHidden || mirrorChanged || surface.frame != frame || surface.bounds != bounds

        surface.frame = frame
        surface.setBoundsSize(size)
        surface.setBoundsOrigin(bounds.origin)
        guard let child = mount?.controller.view else { return }
        let childBounds = CGRect(origin: .zero, size: size)
        geometryChanged = geometryChanged || child.frame != surface.bounds || child.bounds != childBounds
        child.frame = surface.bounds
        child.bounds = childBounds
        if geometryChanged {
            view.needsDisplay = true
            surface.needsDisplay = true
            child.needsDisplay = true
        }
    }
}

// Transition and animation values preserve their SDK ownership and modifier
// structure. Scoped matched geometry transactions interpolate native child
// frames; general transition rendering remains pending.
@usableFromInline internal final class PomletAnimationBox: @unchecked Sendable {
    let curve: UInt8
    let duration: Double
    init(curve: UInt8, duration: Double) { self.curve = curve; self.duration = duration }
}

@frozen public struct Animation: Hashable, Sendable {
    @usableFromInline internal var box: PomletAnimationBox
    private init(curve: UInt8, duration: Double) { box = PomletAnimationBox(curve: curve, duration: duration) }
    public static var `default`: Self { easeInOut }
    public static var easeInOut: Self { easeInOut(duration: 0.35) }
    public static func easeInOut(duration: Double) -> Self { Self(curve: 0, duration: duration) }
    public static var easeIn: Self { easeIn(duration: 0.35) }
    public static func easeIn(duration: Double) -> Self { Self(curve: 1, duration: duration) }
    public static var easeOut: Self { easeOut(duration: 0.35) }
    public static func easeOut(duration: Double) -> Self { Self(curve: 2, duration: duration) }
    public static var linear: Self { linear(duration: 0.35) }
    public static func linear(duration: Double) -> Self { Self(curve: 3, duration: duration) }
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.box.curve == rhs.box.curve && lhs.box.duration == rhs.box.duration }
    public func hash(into hasher: inout Hasher) { hasher.combine(box.curve); hasher.combine(box.duration) }
}

@frozen public struct _AnimationModifier<Value: Equatable>: ViewModifier {
    public var animation: Animation?
    public var value: Value
    public init(animation: Animation?, value: Value) { self.animation = animation; self.value = value }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public struct ContentTransition: Equatable, Sendable {
    private enum Kind: Equatable, Sendable { case identity, opacity, interpolate, numeric(Bool), value(Double) }
    private let kind: Kind
    public static var identity: Self { Self(kind: .identity) }
    public static let opacity = Self(kind: .opacity)
    public static let interpolate = Self(kind: .interpolate)
    public static func numericText(countsDown: Bool = false) -> Self { Self(kind: .numeric(countsDown)) }
    public static func numericText(value: Double) -> Self { Self(kind: .value(value)) }
}

@usableFromInline internal final class PomletTransitionBox {
    let kind: UInt8
    init(kind: UInt8) { self.kind = kind }
}

@frozen public struct AnyTransition {
    @usableFromInline internal let box: PomletTransitionBox
    private init(kind: UInt8) { box = PomletTransitionBox(kind: kind) }
    public static var identity: Self { Self(kind: 0) }
    public static var opacity: Self { Self(kind: 1) }
}

public protocol _ViewTraitKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public struct ZIndexTraitKey: _ViewTraitKey {
    public static var defaultValue: Double { 0 }
}

public extension View {
    nonisolated func zIndex(_ value: Double) -> some View {
        modifier(_TraitWritingModifier<ZIndexTraitKey>(value: value))
    }
}

public struct TransitionTraitKey: _ViewTraitKey {
    public static var defaultValue: AnyTransition { .opacity }
}

@frozen public struct _TraitWritingModifier<Trait: _ViewTraitKey>: ViewModifier {
    public let value: Trait.Value
    public init(value: Trait.Value) { self.value = value }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func _trait<K: _ViewTraitKey>(_ key: K.Type, _ value: K.Value) -> some View {
        modifier(_TraitWritingModifier<K>(value: value))
    }

    func animation<Value: Equatable>(_ animation: Animation?, value: Value) -> some View { modifier(_AnimationModifier(animation: animation, value: value)) }
    func transition(_ transition: AnyTransition) -> some View { modifier(_TraitWritingModifier<TransitionTraitKey>(value: transition)) }
}
