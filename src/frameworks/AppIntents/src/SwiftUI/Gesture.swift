// SwiftUI compatibility runtime: Gesture.
import AppKit

@frozen @propertyWrapper public struct GestureState<Value>: DynamicProperty {
    @usableFromInline internal var state: State<Value>
    @usableFromInline internal let reset: (Binding<Value>) -> Void

    public init(wrappedValue: Value) {
        self.init(wrappedValue: wrappedValue, resetTransaction: Transaction())
    }

    public init(wrappedValue: Value, resetTransaction: Transaction) {
        state = State(wrappedValue: wrappedValue)
        reset = { binding in
            var binding = binding
            binding.transaction = resetTransaction
            binding.wrappedValue = wrappedValue
        }
    }

    public init(wrappedValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        state = State(wrappedValue: wrappedValue)
        self.reset = { binding in
            var binding = binding
            reset(binding.wrappedValue, &binding.transaction)
            binding.wrappedValue = wrappedValue
        }
    }

    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }
    public init(initialValue: Value, resetTransaction: Transaction) {
        self.init(wrappedValue: initialValue, resetTransaction: resetTransaction)
    }
    public init(initialValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        self.init(wrappedValue: initialValue, reset: reset)
    }

    public var wrappedValue: Value { state.wrappedValue }
    public var projectedValue: Self { self }
}

extension GestureState: @unchecked Sendable where Value: Sendable {}

extension GestureState where Value: ExpressibleByNilLiteral {
    public init(resetTransaction: Transaction = Transaction()) {
        self.init(wrappedValue: nil, resetTransaction: resetTransaction)
    }
    public init(reset: @escaping (Value, inout Transaction) -> Void) {
        self.init(wrappedValue: nil, reset: reset)
    }
}

public struct _GestureInputs {}

public struct _GestureOutputs<Value> {}

@preconcurrency @MainActor public protocol Gesture<Value> {
    associatedtype Value
    nonisolated static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value>
    associatedtype Body: Gesture
    var body: Body { get }
}

public extension Gesture where Value == Body.Value {
    nonisolated static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
}

extension Never: Gesture {
    public typealias Value = Never
}

public enum CoordinateSpace: Hashable {
    case global
    case local
    case named(AnyHashable)

    public var isGlobal: Bool { if case .global = self { return true }; return false }
    public var isLocal: Bool { if case .local = self { return true }; return false }
}

public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

public struct LocalCoordinateSpace: CoordinateSpaceProtocol {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .local }
}

public struct GlobalCoordinateSpace: CoordinateSpaceProtocol {
    public init() {}
    public var coordinateSpace: CoordinateSpace { .global }
}

public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable {
    private let name: AnyHashable
    fileprivate init(name: AnyHashable) { self.name = name }
    public var coordinateSpace: CoordinateSpace { .named(name) }
}

public extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace {
    static var local: LocalCoordinateSpace { LocalCoordinateSpace() }
}

public extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace {
    static var global: GlobalCoordinateSpace { GlobalCoordinateSpace() }
}

public extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    static func named(_ name: some Hashable) -> NamedCoordinateSpace { NamedCoordinateSpace(name: AnyHashable(name)) }
}

@frozen public struct GestureMask: OptionSet {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let none: Self = []
    public static let gesture = Self(rawValue: 1)
    public static let subviews = Self(rawValue: 2)
    public static let all = Self(rawValue: 3)
}

public struct DragGesture: Gesture {
    public var minimumDistance: CGFloat
    public var coordinateSpace: CoordinateSpace

    @_disfavoredOverload public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) {
        self.minimumDistance = minimumDistance
        self.coordinateSpace = coordinateSpace
    }

    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = .local) {
        self.minimumDistance = minimumDistance
        self.coordinateSpace = coordinateSpace.coordinateSpace
    }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
    public var body: Never { fatalError() }

    public struct Value: Equatable, Sendable {
        public var time: Date
        public var location: CGPoint
        public var startLocation: CGPoint
        private let predictedLocation: CGPoint

        // Only an event dispatcher with actual prediction data may create a value.
        fileprivate init(time: Date, location: CGPoint, startLocation: CGPoint, predictedEndLocation: CGPoint) {
            self.time = time
            self.location = location
            self.startLocation = startLocation
            predictedLocation = predictedEndLocation
        }

        public var translation: CGSize {
            CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y)
        }
        public var predictedEndLocation: CGPoint { predictedLocation }
        public var predictedEndTranslation: CGSize {
            CGSize(width: predictedLocation.x - startLocation.x, height: predictedLocation.y - startLocation.y)
        }
    }
}

public struct _EndedGesture<Content: Gesture> {
    public typealias Value = Content.Value
    private let base: Content
    private let action: (Content.Value) -> Void

    fileprivate init(base: Content, action: @escaping (Content.Value) -> Void) {
        self.base = base
        self.action = action
    }
}

extension _EndedGesture: Gesture {
    public var body: Never { fatalError() }
    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
}

public extension Gesture {
    nonisolated func onEnded(_ action: @escaping (Value) -> Void) -> _EndedGesture<Self> {
        _EndedGesture(base: self, action: action)
    }
}

public struct _ChangedGesture<Content: Gesture> where Content.Value: Equatable {
    public typealias Value = Content.Value
    private let base: Content
    private let action: (Content.Value) -> Void

    fileprivate init(base: Content, action: @escaping (Content.Value) -> Void) {
        self.base = base
        self.action = action
    }
}

extension _ChangedGesture: Gesture {
    public var body: Never { fatalError() }
    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
}

public extension Gesture where Value: Equatable {
    nonisolated func onChanged(_ action: @escaping (Value) -> Void) -> _ChangedGesture<Self> {
        _ChangedGesture(base: self, action: action)
    }
}

@frozen public struct GestureStateGesture<Base: Gesture, State>: Gesture {
    public typealias Value = Base.Value
    public var base: Base
    public var state: GestureState<State>
    public var body: (Value, inout State, inout Transaction) -> Void

    public init(base: Base, state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) {
        self.base = base
        self.state = state
        self.body = body
    }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
    public typealias Body = Never
    @_implements(Gesture, body) public var _gestureBody: Never { fatalError() }
}

public extension Gesture {
    func updating<State>(_ state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) -> GestureStateGesture<Self, State> {
        GestureStateGesture(base: self, state: state, body: body)
    }
}

private struct NativeTapModifier: ViewModifier, HostedViewModifier {
    let count: Int
    let action: () -> Void
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeTapContent(content: content, count: count, action: action)
    }
}

private struct NativeTapContent<Content: View>: NativeTransparentContent {
    let content: Content
    let count: Int
    let action: () -> Void
    func makeNSViewController(context: Context) -> NativeTapController { NativeTapController() }
    func updateNSViewController(_ controller: NativeTapController, context: Context) {
        controller.updateTap(content, count: count, action: action)
    }
    static func dismantleNSViewController(_ controller: NativeTapController, coordinator: Void) { controller.removeTap() }
}

@MainActor private final class NativeTapTarget: NSObject, NSGestureRecognizerDelegate {
    var action: (() -> Void)?
    @objc func performTap(_ recognizer: NSClickGestureRecognizer) {
        if recognizer.state == .ended { action?() }
    }
    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldAttemptToRecognizeWith event: NSEvent) -> Bool {
        guard let view = gestureRecognizer.view else { return false }
        let point = view.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        guard let hit = view.hitTest(point) else { return false }
        if let text = hit as? NSTextField { return !text.isEditable && !text.isSelectable }
        if let image = hit as? NSImageView { return !image.isEditable }
        return !(hit is NSControl)
    }
}

@MainActor private final class NativeTapController: NativeSingleContentController {
    private let target = NativeTapTarget()
    private var recognizer: NSClickGestureRecognizer?
    private weak var attachedView: NSView?
    private var cleanup: (() -> Void)?

    deinit {
        let cleanup = cleanup
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }

    func updateTap<Content: View>(_ content: Content, count: Int, action: @escaping () -> Void) {
        update(content)
        if attachedView !== view {
            cleanup?()
            let click = NSClickGestureRecognizer(target: target, action: #selector(NativeTapTarget.performTap(_:)))
            click.delegate = target
            view.addGestureRecognizer(click)
            recognizer = click
            attachedView = view
            cleanup = { [weak view, click, target] in
                view?.removeGestureRecognizer(click)
                click.delegate = nil
                click.target = nil
                target.action = nil
            }
        }
        recognizer?.numberOfClicksRequired = count
        recognizer?.isEnabled = count > 0
        target.action = action
    }

    func removeTap() {
        cleanup?()
        cleanup = nil
        recognizer = nil
        attachedView = nil
        target.action = nil
        dismantle()
    }
}

private struct NativeHelpModifier: ViewModifier, HostedViewModifier {
    let text: Text
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View { NativeHelpContent(content: content, text: text) }
}

private struct NativeHelpContent<Content: View>: NativeTransparentContent {
    let content: Content
    let text: Text
    func makeNSViewController(context: Context) -> NativeHelpController { NativeHelpController() }
    func updateNSViewController(_ controller: NativeHelpController, context: Context) { controller.updateHelp(content, text: text) }
    static func dismantleNSViewController(_ controller: NativeHelpController, coordinator: Void) { controller.removeHelp() }
}

@MainActor private final class NativeHelpController: NativeSingleContentController {
    private weak var helpedView: NSView?
    private var previousTip: String?
    private var cleanup: (() -> Void)?

    deinit {
        let cleanup = cleanup
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }

    func updateHelp<Content: View>(_ content: Content, text: Text) {
        update(content)
        if helpedView !== view {
            cleanup?()
            helpedView = view
            previousTip = view.toolTip
            let previous = previousTip
            cleanup = { [weak view] in view?.toolTip = previous }
        }
        view.toolTip = text.content
    }

    func removeHelp() {
        cleanup?()
        cleanup = nil
        helpedView = nil
        previousTip = nil
        dismantle()
    }
}

// Applications inline `onHover` and build this modifier themselves, so its layout is a single frozen callback.
@frozen public struct _HoverRegionModifier: ViewModifier, HostedViewModifier {
    public let callback: (Bool) -> Void

    @inlinable public init(_ callback: @escaping (Bool) -> Void) {
        self.callback = callback
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View { NativeHoverContent(content: content, callback: callback) }
}

private struct NativeHoverContent<Content: View>: NativeTransparentContent {
    let content: Content
    let callback: (Bool) -> Void
    func makeNSViewController(context: Context) -> NativeHoverController { NativeHoverController() }
    func updateNSViewController(_ controller: NativeHoverController, context: Context) { controller.updateHover(content, callback: callback) }
    static func dismantleNSViewController(_ controller: NativeHoverController, coordinator: Void) { controller.removeHover() }
}

@MainActor private final class NativeHoverController: NativeSingleContentController {
    private var callback: ((Bool) -> Void)?
    private var area: NSTrackingArea?
    private var hovering = false

    func updateHover<Content: View>(_ content: Content, callback: @escaping (Bool) -> Void) {
        update(content)
        self.callback = callback
        guard area == nil else { return }

        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self, userInfo: nil)
        view.addTrackingArea(area)
        self.area = area
    }

    override func mouseEntered(with event: NSEvent) { setHovering(true) }
    override func mouseExited(with event: NSEvent) { setHovering(false) }

    private func setHovering(_ value: Bool) {
        guard hovering != value else { return }
        hovering = value
        callback?(value)
    }

    func removeHover() {
        if let area { view.removeTrackingArea(area) }
        area = nil
        callback = nil
        hovering = false
        dismantle()
    }
}

@frozen public enum HoverPhase: Equatable {
    case active(CGPoint)
    case ended
}

private struct NativeContinuousHoverModifier: ViewModifier, HostedViewModifier {
    let isGlobal: Bool
    let action: (HoverPhase) -> Void

    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeContinuousHoverContent(content: content, isGlobal: isGlobal, action: action)
    }
}

private struct NativeContinuousHoverContent<Content: View>: NativeTransparentContent {
    let content: Content
    let isGlobal: Bool
    let action: (HoverPhase) -> Void

    func makeNSViewController(context: Context) -> NativeContinuousHoverController { NativeContinuousHoverController() }

    func updateNSViewController(_ controller: NativeContinuousHoverController, context: Context) {
        controller.updateHover(content, isGlobal: isGlobal, action: action)
    }

    static func dismantleNSViewController(_ controller: NativeContinuousHoverController, coordinator: Void) { controller.removeHover() }
}

@MainActor private final class NativeContinuousHoverController: NativeSingleContentController {
    private var action: ((HoverPhase) -> Void)?
    private var isGlobal = false
    private var area: NSTrackingArea?
    private var hovering = false

    func updateHover<Content: View>(_ content: Content, isGlobal: Bool, action: @escaping (HoverPhase) -> Void) {
        update(content)
        self.isGlobal = isGlobal
        self.action = action
        guard area == nil else { return }

        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect]
        let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
        view.addTrackingArea(area)
        self.area = area
    }

    override func mouseEntered(with event: NSEvent) { report(event) }
    override func mouseMoved(with event: NSEvent) { report(event) }

    override func mouseExited(with event: NSEvent) {
        guard hovering else { return }
        hovering = false
        action?(.ended)
    }

    // Points have a top-left origin, in the view or, for the global space, in the window's content.
    private func report(_ event: NSEvent) {
        let target = isGlobal ? view.window?.contentView ?? view : view
        var point = target.convert(event.locationInWindow, from: nil)
        if !target.isFlipped { point.y = target.bounds.height - point.y }
        hovering = true
        action?(.active(point))
    }

    func removeHover() {
        if let area { view.removeTrackingArea(area) }
        area = nil
        action = nil
        hovering = false
        dismantle()
    }
}

public extension View {
    // Named coordinate spaces are not tracked, so they report local points.
    nonisolated func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol = .local,
                                       perform action: @escaping (HoverPhase) -> Void) -> some View {
        modifier(NativeContinuousHoverModifier(isGlobal: coordinateSpace.coordinateSpace.isGlobal, action: action))
    }
}

public extension View {
    nonisolated func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View {
        modifier(NativeTapModifier(count: count, action: action))
    }
    @inlinable nonisolated func onHover(perform action: @escaping (Bool) -> Void) -> some View {
        modifier(_HoverRegionModifier(action))
    }
    nonisolated func help(_ textKey: LocalizedStringKey) -> some View { modifier(NativeHelpModifier(text: Text(textKey))) }
    nonisolated func help(_ text: Text) -> some View { modifier(NativeHelpModifier(text: text)) }
    @_disfavoredOverload nonisolated func help<S: StringProtocol>(_ text: S) -> some View {
        modifier(NativeHelpModifier(text: Text(verbatim: String(text))))
    }
}

private struct NativeGestureInteraction<G: Gesture> {
    let gesture: G
    let mask: GestureMask
    let simultaneous: Bool
}

private struct NativeLongPressInteraction {
    let minimumDuration: Double
    let maximumDistance: CGFloat
    let pressing: ((Bool) -> Void)?
    let perform: () -> Void
}

// Keep interaction values alive alongside the displayed child. Native gesture
// event dispatch is pending; mounting or updating never fabricates gesture events.
private struct NativeInteractionModifier<Interaction>: ViewModifier, HostedViewModifier {
    let interaction: Interaction
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeInteractionContent(content: content, interaction: interaction)
    }
}

private struct NativeInteractionContent<Content: View, Interaction>: NativeTransparentContent {
    let content: Content
    let interaction: Interaction

    func makeNSViewController(context: Context) -> NativeInteractionController<Interaction> {
        NativeInteractionController<Interaction>(nibName: nil, bundle: nil)
    }
    func updateNSViewController(_ controller: NativeInteractionController<Interaction>, context: Context) {
        controller.interaction = interaction
        controller.update(content)
    }
    static func dismantleNSViewController(_ controller: NativeInteractionController<Interaction>, coordinator: Void) {
        controller.interaction = nil
        controller.dismantle()
    }
}

@MainActor private final class NativeInteractionController<Interaction>: NativeSingleContentController {
    var interaction: Interaction?
}

public extension View {
    func gesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View {
        modifier(NativeInteractionModifier(interaction: NativeGestureInteraction(gesture: gesture, mask: mask, simultaneous: false)))
    }
    func simultaneousGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View {
        modifier(NativeInteractionModifier(interaction: NativeGestureInteraction(gesture: gesture, mask: mask, simultaneous: true)))
    }
    @_disfavoredOverload func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, pressing: ((Bool) -> Void)? = nil, perform action: @escaping () -> Void) -> some View {
        modifier(NativeInteractionModifier(interaction: NativeLongPressInteraction(minimumDuration: minimumDuration, maximumDistance: maximumDistance, pressing: pressing, perform: action)))
    }
}
