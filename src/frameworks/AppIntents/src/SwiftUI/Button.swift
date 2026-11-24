// SwiftUI compatibility runtime: Button.
import AppKit

@MainActor public protocol PrimitiveButtonStyle {
    associatedtype Body: View
    typealias Configuration = PrimitiveButtonStyleConfiguration
    func makeBody(configuration: Configuration) -> Body
}

public struct ButtonRole: Equatable, Sendable {
    private let value: UInt8
    public static let destructive = ButtonRole(value: 0)
    public static let cancel = ButtonRole(value: 1)
    public static let confirm = ButtonRole(value: 2)
    public static let close = ButtonRole(value: 3)
}

public struct PrimitiveButtonStyleConfiguration {
    public struct Label: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Primitive button labels render their stored content") }
    }

    public let role: ButtonRole?
    public let label: Label
    private let action: () -> Void

    fileprivate init<Content: View>(label: Content, action: @escaping () -> Void, role: ButtonRole? = nil) {
        self.role = role
        self.label = Label(content: AnyView(label))
        self.action = action
    }

    public func trigger() { action() }
}

extension PrimitiveButtonStyleConfiguration.Label: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

public struct PlainButtonStyle: PrimitiveButtonStyle {
    public init() {}

    @MainActor public func makeBody(configuration: Configuration) -> some View {
        NativePrimitiveButtonContent(action: configuration.trigger, label: configuration.label, isBordered: false)
    }
}

@MainActor private struct NativePrimitiveButtonStyle {
    let makeBody: (PrimitiveButtonStyleConfiguration) -> AnyView

    init<Style: PrimitiveButtonStyle>(_ style: Style) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

@MainActor private var nativePrimitiveButtonStyle: NativePrimitiveButtonStyle?

private struct NativePrimitiveButtonStyleContent<Content: View, Style: PrimitiveButtonStyle>: NativeTransparentContent {
    let content: Content
    let style: Style

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativePrimitiveButtonStyle
        nativePrimitiveButtonStyle = NativePrimitiveButtonStyle(style)
        defer { nativePrimitiveButtonStyle = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func buttonStyle<Style: PrimitiveButtonStyle>(_ style: Style) -> some View {
        NativePrimitiveButtonStyleContent(content: self, style: style)
    }
}

public struct Button<Label: View>: View {
    public let action: () -> Void
    public let label: Label
    fileprivate let role: ButtonRole?

    public init(action: @escaping () -> Void, label: () -> Label) {
        self.init(role: nil, action: action, label: label)
    }

    public init(role: ButtonRole?, action: @escaping () -> Void, label: () -> Label) {
        self.action = action
        self.label = label()
        self.role = role
    }

    public var body: some View { NativeButtonContent(action: action, label: label, role: role) }
}

public extension Button where Label == Text {
    @preconcurrency nonisolated init(_ titleKey: LocalizedStringKey, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { Text(titleKey) }
    }

    @_disfavoredOverload init<Title: StringProtocol>(_ title: Title, action: @escaping () -> Void) {
        self.init(action: action) { Text(title) }
    }

    @_disfavoredOverload init<Title: StringProtocol>(_ title: Title, role: ButtonRole?, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}

private struct NativeButtonContent<Label: View>: NativeTransparentContent {
    let action: () -> Void
    let label: Label
    let role: ButtonRole?

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let configuration = PrimitiveButtonStyleConfiguration(label: label, action: action, role: role)
        let content = nativePrimitiveButtonStyle?.makeBody(configuration)
            ?? AnyView(NativePrimitiveButtonContent(action: action, label: configuration.label, isBordered: true))
        let previous = nativePrimitiveButtonStyle
        nativePrimitiveButtonStyle = nil
        defer { nativePrimitiveButtonStyle = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

private struct NativePrimitiveButtonContent<Label: View>: NSViewControllerRepresentable {
    let action: () -> Void
    let label: Label
    let isBordered: Bool

    func makeNSViewController(context: Context) -> NativeButtonController<Label> {
        NativeButtonController(action: action, label: label, isBordered: isBordered)
    }

    func updateNSViewController(_ controller: NativeButtonController<Label>, context: Context) {
        controller.action = action
        controller.labelController.rootView = label
        if let button = controller.view as? NSButton, button.isBordered != isBordered {
            button.isBordered = isBordered
        }
        controller.layoutLabel()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeButtonController<Label>, context: Context) -> CGSize? {
        controller.measure(proposal)
    }
}

@MainActor private final class NativeButtonView: NSButton {
    var resized: (() -> Void)?

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        resized?()
    }
}

@MainActor private final class ButtonLabelContainer: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor private final class NativeButtonController<Label: View>: NSViewController {
    var action: () -> Void
    let labelController: NSHostingController<Label>
    let isBordered: Bool
    private var labelContainer: ButtonLabelContainer?
    private var isLayingOut = false

    init(action: @escaping () -> Void, label: Label, isBordered: Bool) {
        self.action = action
        self.labelController = NSHostingController(rootView: label)
        self.isBordered = isBordered
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }
    override func loadView() {
        let button = NativeButtonView(frame: NSRect(x: 0, y: 0, width: 120, height: 32))
        button.title = ""
        button.isBordered = isBordered
        button.target = self
        button.action = #selector(pressed(_:))
        view = button
        addChild(labelController)
        let labelContainer = ButtonLabelContainer(frame: button.bounds)
        self.labelContainer = labelContainer
        let labelView = labelController.view
        labelView.frame = labelContainer.bounds
        labelView.autoresizingMask = [.width, .height]
        labelContainer.addSubview(labelView)
        button.addSubview(labelContainer)
        button.resized = { [weak self] in self?.layoutLabel() }
        layoutLabel()
    }

    private func padding(_ proposal: ProposedViewSize) -> CGSize? {
        guard (view as! NSButton).isBordered else { return .zero }
        let height = proposal.height.map { max(0, $0 - 8) }
        guard let minimum = labelController.measureRoot(ProposedViewSize(width: 0, height: height)) else { return nil }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            .map { min(24, max(10, $0 - minimum.width)) } ?? 24
        return CGSize(width: width, height: 8)
    }

    func measure(_ proposal: ProposedViewSize) -> CGSize? {
        guard let padding = padding(proposal) else { return nil }
        let inner = ProposedViewSize(width: proposal.width.map { max(0, $0 - padding.width) },
                                     height: proposal.height.map { max(0, $0 - padding.height) })
        guard let label = labelController.measureRoot(inner) else { return nil }
        return CGSize(width: label.width + padding.width, height: label.height + padding.height)
    }

    func layoutLabel() {
        guard !isLayingOut, let container = labelContainer else { return }
        isLayingOut = true
        defer { isLayingOut = false }

        let bounds = view.bounds
        let proposal = ProposedViewSize(width: bounds.width, height: bounds.height)
        guard let padding = padding(proposal) else { return }
        let available = ProposedViewSize(width: max(0, bounds.width - padding.width),
                                         height: max(0, bounds.height - padding.height))
        guard let size = labelController.measureRoot(available), size.width.isFinite, size.height.isFinite else { return }
        let frame = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                           width: size.width, height: size.height)
        let labelView = labelController.view
        let changed = container.frame != frame || labelView.frame != container.bounds
        if container.frame != frame { container.frame = frame }
        if labelView.frame != container.bounds { labelView.frame = container.bounds }
        if changed { container.needsDisplay = true }
    }

    @objc private func pressed(_ sender: NSButton) { action() }
}

public struct AlertModifier<Actions: View, Message: View>: ViewModifier {
    public let title: String
    public let isPresented: Binding<Bool>
    public let actions: Actions
    public let message: Message
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public struct SheetModifier<Content: View>: ViewModifier {
    public var isPresented: Binding<Bool>
    public var onDismiss: (() -> Void)?
    public var content: () -> Content
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func scrollIndicators(_ visibility: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View {
        ModifiedContent(content: self, modifier: ScrollIndicatorModifier(visibility: visibility, axes: axes))
    }
    func alert<Title: StringProtocol, Actions: View>(_ title: Title, isPresented: Binding<Bool>, actions: () -> Actions) -> some View {
        ModifiedContent(content: self, modifier: AlertModifier(title: String(title), isPresented: isPresented, actions: actions(), message: EmptyView()))
    }
    func alert<Title: StringProtocol, Actions: View, Message: View>(_ title: Title, isPresented: Binding<Bool>, actions: () -> Actions, message: () -> Message) -> some View {
        ModifiedContent(content: self, modifier: AlertModifier(title: String(title), isPresented: isPresented, actions: actions(), message: message()))
    }
    func sheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, content: @escaping () -> Content) -> some View {
        ModifiedContent(content: self, modifier: SheetModifier(isPresented: isPresented, onDismiss: onDismiss, content: content))
    }
}

extension Button: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}
