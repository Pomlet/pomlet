// SwiftUI compatibility runtime: Modifiers.
import AppKit

@frozen public struct _AppearanceActionModifier: ViewModifier {
    public var appear: (() -> Void)?
    public var disappear: (() -> Void)?
    public init(appear: (() -> Void)? = nil, disappear: (() -> Void)? = nil) {
        self.appear = appear
        self.disappear = disappear
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _AppearanceActionModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View { NativeAppearanceContent(content: content, modifier: self) }
}

private struct NativeAppearanceContent<Content: View>: NativeTransparentContent {
    let content: Content
    let modifier: _AppearanceActionModifier
    func makeNSViewController(context: Context) -> NativeAppearanceController { NativeAppearanceController() }
    func updateNSViewController(_ controller: NativeAppearanceController, context: Context) {
        controller.appear = modifier.appear
        controller.disappear = modifier.disappear
        controller.windowChanged = { [weak controller] visible in controller?.visibilityChanged(visible) }
        controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
    }
    static func dismantleNSViewController(_ controller: NativeAppearanceController, coordinator: Void) {
        controller.visibilityChanged(false)
        controller.removeLayers()
    }
}

@MainActor private final class NativeAppearanceController: NativeLayersController {
    var appear: (() -> Void)?
    var disappear: (() -> Void)?
    private var visible = false
    func visibilityChanged(_ visible: Bool) {
        guard self.visible != visible else { return }
        self.visible = visible
        if visible { appear?() } else { disappear?() }
    }
}

@frozen public struct _ValueActionModifier<Value: Equatable>: ViewModifier {
    public var value: Value
    public var action: (Value) -> Void
    public init(value: Value, action: @escaping (Value) -> Void) {
        self.value = value
        self.action = action
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _ValueActionModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View { NativeValueActionContent(content: content, modifier: self) }
}

private struct NativeValueActionContent<Content: View, Value: Equatable>: NativeTransparentContent {
    let content: Content
    let modifier: _ValueActionModifier<Value>
    func makeNSViewController(context: Context) -> NativeValueActionController<Value> { NativeValueActionController<Value>(nibName: nil, bundle: nil) }
    func updateNSViewController(_ controller: NativeValueActionController<Value>, context: Context) {
        controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        controller.valueChanged(modifier.value, action: modifier.action)
    }
    static func dismantleNSViewController(_ controller: NativeValueActionController<Value>, coordinator: Void) { controller.removeLayers() }
}

private struct NativeTwoValueActionModifier<Value: Equatable>: ViewModifier, HostedViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void

    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeTwoValueActionContent(content: content, modifier: self)
    }
}

private struct NativeTwoValueActionContent<Content: View, Value: Equatable>: NativeTransparentContent {
    let content: Content
    let modifier: NativeTwoValueActionModifier<Value>

    func makeNSViewController(context: Context) -> NativeValueActionController<Value> {
        NativeValueActionController<Value>(nibName: nil, bundle: nil)
    }
    func updateNSViewController(_ controller: NativeValueActionController<Value>, context: Context) {
        controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        controller.valueChanged(modifier.value, initial: modifier.initial, action: modifier.action)
    }
    static func dismantleNSViewController(_ controller: NativeValueActionController<Value>, coordinator: Void) {
        controller.removeLayers()
    }
}

@MainActor private final class NativeValueActionController<Value: Equatable>: NativeLayersController {
    private var previousValue: Value?
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        previousValue = nil
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }
    required init?(coder: NSCoder) { nil }
    func valueChanged(_ value: Value, action: (Value) -> Void) {
        let previous = previousValue
        previousValue = .some(value)
        if let previous, previous != value { action(value) }
    }
    func valueChanged(_ value: Value, initial: Bool, action: (Value, Value) -> Void) {
        let previous = previousValue
        previousValue = .some(value)
        if let previous {
            if previous != value { action(previous, value) }
        } else if initial {
            action(value, value)
        }
    }
}

public extension View {
    func onAppear(perform action: (() -> Void)? = nil) -> some View {
        ModifiedContent(content: self, modifier: _AppearanceActionModifier(appear: action))
    }
    func onDisappear(perform action: (() -> Void)? = nil) -> some View {
        ModifiedContent(content: self, modifier: _AppearanceActionModifier(disappear: action))
    }
    func onChange<Value: Equatable>(of value: Value, perform action: @escaping (Value) -> Void) -> some View {
        ModifiedContent(content: self, modifier: _ValueActionModifier(value: value, action: action))
    }
    nonisolated func onChange<Value: Equatable>(of value: Value, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
        ModifiedContent(content: self, modifier: NativeTwoValueActionModifier(value: value, initial: initial, action: { _, _ in action() }))
    }
    func onChange<Value: Equatable>(of value: Value, initial: Bool = false, _ action: @escaping (Value, Value) -> Void) -> some View {
        ModifiedContent(content: self, modifier: NativeTwoValueActionModifier(value: value, initial: initial, action: action))
    }
}

@frozen public struct _HiddenModifier: ViewModifier {
    public init() {}
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _HiddenModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View { NativeHiddenContent(content: content) }
}

private struct NativeHiddenContent<Content: View>: NativeTransparentContent {
    let content: Content
    func makeNSViewController(context: Context) -> NativeLayersController { NativeLayersController() }
    func updateNSViewController(_ controller: NativeLayersController, context: Context) {
        controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        controller.view.isHidden = true
    }
    static func dismantleNSViewController(_ controller: NativeLayersController, coordinator: Void) { controller.removeLayers() }
}

public extension View {
    func hidden() -> some View { ModifiedContent(content: self, modifier: _HiddenModifier()) }
}
