// SwiftUI compatibility runtime: Toggle.
import AppKit

@MainActor public protocol ToggleStyle {
    associatedtype Body: View
    typealias Configuration = ToggleStyleConfiguration
    func makeBody(configuration: Configuration) -> Body
}

public struct ToggleStyleConfiguration {
    public struct Label: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Toggle labels render their stored content") }
    }

    public let label: Label
    @Binding public var isOn: Bool

    fileprivate init<Content: View>(label: Content, isOn: Binding<Bool>) {
        self.label = Label(content: AnyView(label))
        _isOn = isOn
    }
}

extension ToggleStyleConfiguration.Label: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

public struct CheckboxToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { TupleView((NativeToggleControl(isOn: configuration.$isOn), configuration.label)) }
    }
}

public struct SwitchToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) { TupleView((configuration.label, NativeToggleControl(isOn: configuration.$isOn))) }
    }
}

public struct ButtonToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.$isOn
        return NativePrimitiveButtonContent(action: { isOn.wrappedValue.toggle() }, label: configuration.label, isBordered: true)
    }
}

@MainActor private struct NativeToggleStyle {
    let makeBody: (ToggleStyleConfiguration) -> AnyView

    init<Style: ToggleStyle>(_ style: Style) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

@MainActor private var nativeToggleStyle: NativeToggleStyle?

private struct NativeToggleStyleContent<Content: View, Style: ToggleStyle>: NativeTransparentContent {
    let content: Content
    let style: Style

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativeToggleStyle
        nativeToggleStyle = NativeToggleStyle(style)
        defer { nativeToggleStyle = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func toggleStyle<Style: ToggleStyle>(_ style: Style) -> some View {
        NativeToggleStyleContent(content: self, style: style)
    }
}

public struct Toggle<Label: View>: View {
    fileprivate let isOn: Binding<Bool>
    fileprivate let label: Label

    public init(isOn: Binding<Bool>, label: () -> Label) {
        self.isOn = isOn
        self.label = label()
    }

    // The toggle is on when every source is on; turning it on or off sets all sources.
    public init<C: RandomAccessCollection>(sources: C, isOn: KeyPath<C.Element, Binding<Bool>>, label: () -> Label) {
        let bindings = sources.map { $0[keyPath: isOn] }
        self.isOn = Binding(get: { !bindings.isEmpty && bindings.allSatisfy(\.wrappedValue) },
                            set: { value in for binding in bindings { binding.wrappedValue = value } })
        self.label = label()
    }

    public var body: some View { NativeToggleContent(isOn: isOn, label: label) }
}

public extension Toggle where Label == Text {
    init(_ titleKey: LocalizedStringKey, isOn: Binding<Bool>) {
        self.init(isOn: isOn) { Text(titleKey) }
    }

    @_disfavoredOverload init<Title: StringProtocol>(_ title: Title, isOn: Binding<Bool>) {
        self.init(isOn: isOn) { Text(title) }
    }

    init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, isOn: KeyPath<C.Element, Binding<Bool>>) {
        self.init(sources: sources, isOn: isOn) { Text(titleKey) }
    }

    @_disfavoredOverload init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, sources: C,
                                                                            isOn: KeyPath<C.Element, Binding<Bool>>) {
        self.init(sources: sources, isOn: isOn) { Text(title) }
    }
}

extension Toggle: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

// The style applies to toggles inside its content, not to toggles its own body builds.
private struct NativeToggleContent<Label: View>: NativeTransparentContent {
    let isOn: Binding<Bool>
    let label: Label

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let configuration = ToggleStyleConfiguration(label: label, isOn: isOn)
        let content = nativeToggleStyle?.makeBody(configuration) ?? AnyView(CheckboxToggleStyle().makeBody(configuration: configuration))
        let previous = nativeToggleStyle
        nativeToggleStyle = nil
        defer { nativeToggleStyle = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

// Pomlet's NSSwitch neither draws nor tracks the mouse, so switches use the checkbox button too.
private struct NativeToggleControl: NSViewRepresentable {
    let isOn: Binding<Bool>

    func makeCoordinator() -> NativeToggleTarget { NativeToggleTarget() }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        button.setButtonType(.switch)
        button.title = ""
        button.target = context.coordinator
        button.action = #selector(NativeToggleTarget.changed(_:))
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.isOn = isOn
        let state: NSControlStateValue = isOn.wrappedValue ? .on : .off
        if button.state != state { button.state = state }
        button.applyEnabled(of: context.environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView button: NSButton, context: Context) -> CGSize? {
        CGSize(width: 18, height: 18)
    }
}

@MainActor private final class NativeToggleTarget: NSObject {
    var isOn: Binding<Bool>?

    @objc func changed(_ sender: NSButton) { isOn?.wrappedValue = sender.state == .on }
}
