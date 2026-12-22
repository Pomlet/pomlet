// SwiftUI compatibility runtime: button and disclosure group styles, menus, text fields, split
// views, asynchronous images and the smaller modifiers that go with them.
import AppKit

// MARK: Button styles

public protocol ButtonStyle {
    associatedtype Body: View
    @MainActor func makeBody(configuration: Configuration) -> Body
    typealias Configuration = ButtonStyleConfiguration
}

public struct ButtonStyleConfiguration {
    public struct Label: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Button style labels render their stored content") }
    }

    public let role: ButtonRole?
    public let label: Label
    public let isPressed: Bool
}

extension ButtonStyleConfiguration.Label: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

// A style draws the label only; the press stays with a borderless native button around it.
private struct NativeButtonStyleBridge<Style: ButtonStyle>: PrimitiveButtonStyle {
    let style: Style

    @MainActor func makeBody(configuration: Configuration) -> some View {
        let styled = ButtonStyleConfiguration(role: configuration.role,
                                              label: .init(content: AnyView(configuration.label)), isPressed: false)
        return NativePrimitiveButtonContent(action: configuration.trigger, label: style.makeBody(configuration: styled),
                                            isBordered: false)
    }
}

public extension View {
    func buttonStyle<Style: ButtonStyle>(_ style: Style) -> some View {
        buttonStyle(NativeButtonStyleBridge(style: style))
    }
}

// MARK: Disclosure groups

public protocol DisclosureGroupStyle {
    associatedtype Body: View
    @MainActor func makeBody(configuration: Configuration) -> Body
    typealias Configuration = DisclosureGroupStyleConfiguration
}

public struct DisclosureGroupStyleConfiguration {
    public struct Label: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Disclosure group labels render their stored content") }
    }

    public struct Content: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Disclosure group content renders its stored content") }
    }

    public let label: Label
    public let content: Content
    @Binding public var isExpanded: Bool

    fileprivate init(label: Label, content: Content, isExpanded: Binding<Bool>) {
        self.label = label
        self.content = content
        _isExpanded = isExpanded
    }
}

extension DisclosureGroupStyleConfiguration.Label: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

extension DisclosureGroupStyleConfiguration.Content: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle {
    public init() {}

    @MainActor public func makeBody(configuration: Configuration) -> some View {
        let binding = configuration.$isExpanded
        let toggle = Button(action: { binding.wrappedValue.toggle() }) {
            Text(verbatim: configuration.isExpanded ? "\u{25BE}" : "\u{25B8}")
        }.buttonStyle(PlainButtonStyle())
        let header = HStack(spacing: 4) { TupleView((toggle, configuration.label)) }
        return VStack(alignment: .leading, spacing: 4) {
            TupleView((header, configuration.isExpanded ? configuration.content.padding(.leading, 16) : nil))
        }
    }
}

public extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle {
    static var automatic: AutomaticDisclosureGroupStyle { .init() }
}

private struct NativeDisclosureGroupStyle {
    let makeBody: @MainActor (DisclosureGroupStyleConfiguration) -> AnyView

    init<Style: DisclosureGroupStyle>(_ style: Style) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

@MainActor private var nativeDisclosureGroupStyle: NativeDisclosureGroupStyle?

private struct NativeDisclosureGroupStyleContent<Content: View>: NativeTransparentContent {
    let content: Content
    let style: NativeDisclosureGroupStyle

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativeDisclosureGroupStyle
        nativeDisclosureGroupStyle = style
        defer { nativeDisclosureGroupStyle = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func disclosureGroupStyle<Style: DisclosureGroupStyle>(_ style: Style) -> some View {
        NativeDisclosureGroupStyleContent(content: self, style: NativeDisclosureGroupStyle(style))
    }
}

public struct DisclosureGroup<Label: View, Content: View>: View {
    fileprivate let isExpanded: Binding<Bool>?
    fileprivate let label: Label
    fileprivate let content: () -> Content

    public init(isExpanded: Binding<Bool>, content: @escaping () -> Content, label: () -> Label) {
        self.isExpanded = isExpanded
        self.content = content
        self.label = label()
    }

    public init(content: @escaping () -> Content, label: () -> Label) {
        isExpanded = nil
        self.content = content
        self.label = label()
    }

    public var body: some View { NativeDisclosureGroupContent(group: self) }
}

public extension DisclosureGroup where Label == Text {
    init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }

    init(_ titleKey: LocalizedStringKey, content: @escaping () -> Content) {
        self.init(content: content) { Text(titleKey) }
    }

    @_disfavoredOverload init<S: StringProtocol>(_ label: S, isExpanded: Binding<Bool>, content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(label) }
    }

    @_disfavoredOverload init<S: StringProtocol>(_ label: S, content: @escaping () -> Content) {
        self.init(content: content) { Text(label) }
    }
}

// Without a binding the group keeps its expansion in its controller. Either way a change shows
// at once: the controller renders the group again with the style it last saw.
private struct NativeDisclosureGroupContent<Label: View, Content: View>: NativeTransparentContent {
    let group: DisclosureGroup<Label, Content>

    func makeNSViewController(context: Context) -> NativeDisclosureController {
        NativeDisclosureController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeDisclosureController, context: Context) {
        let style = nativeDisclosureGroupStyle
        controller.render = { [weak controller] in
            guard let controller else { return }
            let stored = Binding(get: { controller.isExpanded }, set: { controller.isExpanded = $0 })
            let base = group.isExpanded ?? stored
            let isExpanded = Binding(get: { base.wrappedValue }, set: { value in
                base.wrappedValue = value
                DispatchQueue.main.async { controller.render?() }
            })
            let configuration = DisclosureGroupStyleConfiguration(label: .init(content: AnyView(group.label)),
                                                                  content: .init(content: AnyView(group.content())),
                                                                  isExpanded: isExpanded)
            let body = style?.makeBody(configuration) ?? AnyView(AutomaticDisclosureGroupStyle().makeBody(configuration: configuration))
            let previous = nativeDisclosureGroupStyle
            nativeDisclosureGroupStyle = nil
            defer { nativeDisclosureGroupStyle = previous }
            controller.update(body)
        }
        controller.render?()
    }

    static func dismantleNSViewController(_ controller: NativeDisclosureController, coordinator: Void) {
        controller.render = nil
        controller.dismantle()
    }
}

@MainActor private final class NativeDisclosureController: NativeSingleContentController {
    var isExpanded = false
    var render: (() -> Void)?
}

// MARK: Native menus

@MainActor private protocol NativeMenuButton {
    var nativeMenuTitle: String { get }
    var nativeMenuAction: () -> Void { get }
}

extension Button: NativeMenuButton {
    fileprivate var nativeMenuTitle: String { nativeTitle(of: label) ?? "" }
    fileprivate var nativeMenuAction: () -> Void { action }
}

@MainActor private protocol NativeMenuSubmenu {
    var nativeMenuTitle: String { get }
    func nativeMenuItems() -> [NSMenuItem]
}

@MainActor private protocol NativeMenuWrapped {
    var nativeMenuBase: any View { get }
}

extension ModifiedContent: NativeMenuWrapped where Content: View, Modifier: ViewModifier {
    fileprivate var nativeMenuBase: any View { content }
}

@MainActor private final class NativeMenuAction: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run(_ sender: Any?) { action() }
}

// Buttons become items, dividers separators and menus submenus; other rows show nothing.
@MainActor private func nativeMenuItemList<Content: View>(_ content: Content) -> [NSMenuItem] {
    var rows = NativeStackRows()
    rows.append(content)
    return rows.rows.compactMap { nativeMenuItem($0.1, depth: 0) }
}

@MainActor private func nativeMenuItem(_ row: any View, depth: Int) -> NSMenuItem? {
    guard depth < 16 else { return nil }
    if let wrapped = row as? any NativeMenuWrapped { return nativeMenuItem(wrapped.nativeMenuBase, depth: depth + 1) }
    if row is Divider { return .separator() }
    if let button = row as? any NativeMenuButton {
        let target = NativeMenuAction(button.nativeMenuAction)
        let item = NSMenuItem(title: button.nativeMenuTitle, action: #selector(NativeMenuAction.run(_:)), keyEquivalent: "")
        item.target = target
        item.setRepresentedObject(target)
        return item
    }
    if let menu = row as? any NativeMenuSubmenu {
        let item = NSMenuItem(title: menu.nativeMenuTitle, action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: menu.nativeMenuTitle)
        for child in menu.nativeMenuItems() { submenu.addItem(child) }
        item.submenu = submenu
        return item
    }
    return nil
}

// MARK: Menus

public protocol MenuStyle {
    associatedtype Body: View
    @MainActor func makeBody(configuration: Configuration) -> Body
    typealias Configuration = MenuStyleConfiguration
}

public struct MenuStyleConfiguration {
    fileprivate let borderless: Bool
}

public struct DefaultMenuStyle: MenuStyle {
    public init() {}
    @MainActor public func makeBody(configuration: Configuration) -> some View { EmptyView() }
}

public struct BorderlessButtonMenuStyle: MenuStyle {
    public init() {}
    @MainActor public func makeBody(configuration: Configuration) -> some View { EmptyView() }
}

public struct ButtonMenuStyle: MenuStyle {
    public init() {}
    @MainActor public func makeBody(configuration: Configuration) -> some View { EmptyView() }
}

public extension MenuStyle where Self == DefaultMenuStyle { static var automatic: DefaultMenuStyle { .init() } }
public extension MenuStyle where Self == BorderlessButtonMenuStyle { static var borderlessButton: BorderlessButtonMenuStyle { .init() } }
public extension MenuStyle where Self == ButtonMenuStyle { static var button: ButtonMenuStyle { .init() } }

@MainActor private var nativeMenuBorderless = false

private struct NativeMenuStyleContent<Content: View>: NativeTransparentContent {
    let content: Content
    let borderless: Bool

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativeMenuBorderless
        nativeMenuBorderless = borderless
        defer { nativeMenuBorderless = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func menuStyle<Style: MenuStyle>(_ style: Style) -> some View {
        NativeMenuStyleContent(content: self, borderless: style is BorderlessButtonMenuStyle)
    }
}

public struct Menu<Label: View, Content: View>: View {
    fileprivate let label: Label
    fileprivate let content: Content

    public init(content: () -> Content, label: () -> Label) {
        self.content = content()
        self.label = label()
    }

    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, content: () -> Content) where Label == Text {
        self.init(content: content) { Text(title) }
    }

    public var body: some View {
        NativeMenuControl(label: label, items: { nativeMenuItemList(content) })
    }
}

public extension Menu where Label == Text {
    init(_ titleKey: LocalizedStringKey, content: () -> Content) {
        self.init(content: content) { Text(titleKey) }
    }
}

extension Menu: NativeMenuSubmenu {
    fileprivate var nativeMenuTitle: String { nativeTitle(of: label) ?? "" }
    fileprivate func nativeMenuItems() -> [NSMenuItem] { nativeMenuItemList(content) }
}

private struct NativeMenuControl<Label: View>: NSViewRepresentable {
    let label: Label
    let items: @MainActor () -> [NSMenuItem]

    func makeNSView(context: Context) -> NSPopUpButton {
        NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 120, height: 22), pullsDown: true)
    }

    // A pull-down menu shows its first item as the button title.
    func updateNSView(_ popUp: NSPopUpButton, context: Context) {
        let title = nativeTitle(of: label) ?? ""
        let menu = NSMenu(title: title)
        menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        for item in items() { menu.addItem(item) }
        popUp.menu = menu
        popUp.isBordered = !nativeMenuBorderless
    }
}

// MARK: Context menus

private struct NativeContextMenuModifier: ViewModifier, HostedViewModifier {
    let items: @MainActor () -> [NSMenuItem]
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View { NativeContextMenuContent(content: content, items: items) }
}

private struct NativeContextMenuContent<Content: View>: NativeTransparentContent {
    let content: Content
    let items: @MainActor () -> [NSMenuItem]

    func makeNSViewController(context: Context) -> NativeContextMenuController { NativeContextMenuController(nibName: nil, bundle: nil) }

    func updateNSViewController(_ controller: NativeContextMenuController, context: Context) {
        controller.items = items
        controller.update(content)
        controller.view.menu = controller.contextMenu
    }

    static func dismantleNSViewController(_ controller: NativeContextMenuController, coordinator: Void) {
        controller.view.menu = nil
        controller.items = nil
        controller.dismantle()
    }
}

// The items are built when the menu opens, from the content of the latest update.
@MainActor private final class NativeContextMenuController: NativeSingleContentController, NSMenuDelegate {
    var items: (@MainActor () -> [NSMenuItem])?
    lazy var contextMenu: NSMenu = {
        let menu = NSMenu(title: "")
        menu.delegate = self
        return menu
    }()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for item in items?() ?? [] { menu.addItem(item) }
    }
}

public extension View {
    func contextMenu<MenuItems: View>(menuItems: () -> MenuItems) -> some View {
        let content = menuItems()
        return modifier(NativeContextMenuModifier(items: { nativeMenuItemList(content) }))
    }

    // Pomlet's lists do not report the clicked rows to the menu, so it is built for an empty
    // selection, the menu for the area outside the rows.
    func contextMenu<Item: Hashable, MenuItems: View>(forSelectionType itemType: Item.Type = Item.self,
                                                      menu: @escaping (Set<Item>) -> MenuItems,
                                                      primaryAction: ((Set<Item>) -> Void)? = nil) -> some View {
        modifier(NativeContextMenuModifier(items: { nativeMenuItemList(menu([])) }))
    }
}

// MARK: Text fields

public protocol TextFieldStyle {}

public struct DefaultTextFieldStyle: TextFieldStyle { public init() {} }
public struct PlainTextFieldStyle: TextFieldStyle { public init() {} }
public struct RoundedBorderTextFieldStyle: TextFieldStyle { public init() {} }
public struct SquareBorderTextFieldStyle: TextFieldStyle { public init() {} }

public extension TextFieldStyle where Self == DefaultTextFieldStyle { static var automatic: DefaultTextFieldStyle { .init() } }
public extension TextFieldStyle where Self == PlainTextFieldStyle { static var plain: PlainTextFieldStyle { .init() } }
public extension TextFieldStyle where Self == RoundedBorderTextFieldStyle { static var roundedBorder: RoundedBorderTextFieldStyle { .init() } }
public extension TextFieldStyle where Self == SquareBorderTextFieldStyle { static var squareBorder: SquareBorderTextFieldStyle { .init() } }

@MainActor private var nativeTextFieldPlain = false
@MainActor private var nativeSubmitActions: [() -> Void] = []

private struct NativeTextFieldEnvironmentContent<Content: View>: NativeTransparentContent {
    let content: Content
    let plain: Bool?
    let submit: (() -> Void)?

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = (nativeTextFieldPlain, nativeSubmitActions)
        if let plain { nativeTextFieldPlain = plain }
        if let submit { nativeSubmitActions.append(submit) }
        defer { (nativeTextFieldPlain, nativeSubmitActions) = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func textFieldStyle<Style: TextFieldStyle>(_ style: Style) -> some View {
        NativeTextFieldEnvironmentContent(content: self, plain: style is PlainTextFieldStyle, submit: nil)
    }
}

public struct TextField<Label: View>: View {
    fileprivate let text: Binding<String>
    fileprivate let label: Label
    fileprivate let onEditingChanged: (Bool) -> Void
    fileprivate let onCommit: () -> Void

    public var body: some View {
        NativeTextFieldControl(text: text, label: label, onEditingChanged: onEditingChanged, onCommit: onCommit)
    }
}

public extension TextField where Label == Text {
    init(_ titleKey: LocalizedStringKey, text: Binding<String>) {
        self.init(text: text, label: Text(titleKey), onEditingChanged: { _ in }, onCommit: {})
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, text: Binding<String>) {
        self.init(text: text, label: Text(title), onEditingChanged: { _ in }, onCommit: {})
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                                 onCommit: @escaping () -> Void = {}) {
        self.init(text: text, label: Text(title), onEditingChanged: onEditingChanged, onCommit: onCommit)
    }

    // The field edits the formatted value; text that the format cannot parse leaves the value unchanged.
    @_disfavoredOverload init<S: StringProtocol, F: ParseableFormatStyle>(_ title: S, value: Binding<F.FormatInput>, format: F,
                                                                          prompt: Text? = nil) where F.FormatOutput == String {
        let text = Binding(get: { format.format(value.wrappedValue) },
                           set: { if let parsed = try? format.parseStrategy.parse($0) { value.wrappedValue = parsed } })
        self.init(text: text, label: prompt ?? Text(title), onEditingChanged: { _ in }, onCommit: {})
    }

    // The field keeps its own selection and does not write it to the binding; it stays one line for either axis.
    init(_ titleKey: LocalizedStringKey, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil,
         axis: Axis? = nil) {
        self.init(text: text, label: prompt ?? Text(titleKey), onEditingChanged: { _ in }, onCommit: {})
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, text: Binding<String>, selection: Binding<TextSelection?>,
                                                 prompt: Text? = nil, axis: Axis? = nil) {
        self.init(text: text, label: prompt ?? Text(title), onEditingChanged: { _ in }, onCommit: {})
    }
}

public enum TextSelectionAffinity: Hashable {
    case automatic
    case upstream
    case downstream
}

public struct TextSelection: Hashable {
    public enum Indices: Hashable {
        case selection(Range<String.Index>)
        case multiSelection(RangeSet<String.Index>)
    }

    public var indices: Indices
    public var affinity: TextSelectionAffinity { .automatic }

    public init(range: Range<String.Index>) { indices = .selection(range) }
    public init(ranges: RangeSet<String.Index>) { indices = .multiSelection(ranges) }
    public init(insertionPoint: String.Index) { indices = .selection(insertionPoint..<insertionPoint) }

    public var isInsertion: Bool {
        switch indices {
        case .selection(let range): return range.isEmpty
        case .multiSelection(let ranges): return ranges.ranges.allSatisfy(\.isEmpty)
        }
    }
}

// Typed text stays as typed until the field commits or ends editing; then the formatter parses it into the value,
// and text it cannot parse leaves the value unchanged.
private final class NativeFormatterEdit {
    var pending: String?
}

public extension TextField where Label == Text {
    init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter,
            onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void = {}) {
        self.init(label: Text(titleKey), value: value, formatter: formatter, onEditingChanged: onEditingChanged, onCommit: onCommit)
    }

    @_disfavoredOverload init<S: StringProtocol, V>(_ title: S, value: Binding<V>, formatter: Formatter,
                                                    onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                                    onCommit: @escaping () -> Void = {}) {
        self.init(label: Text(title), value: value, formatter: formatter, onEditingChanged: onEditingChanged, onCommit: onCommit)
    }

    private init<V>(label: Text, value: Binding<V>, formatter: Formatter, onEditingChanged: @escaping (Bool) -> Void,
                    onCommit: @escaping () -> Void) {
        let edit = NativeFormatterEdit()
        let text = Binding(get: { edit.pending ?? formatter.string(for: value.wrappedValue) ?? "" }, set: { edit.pending = $0 })
        let commit = {
            guard let pending = edit.pending else { return }
            edit.pending = nil
            var object: AnyObject?
            if formatter.getObjectValue(&object, for: pending, errorDescription: nil), let parsed = object as? V {
                value.wrappedValue = parsed
            }
        }
        self.init(text: text, label: label, onEditingChanged: { editing in
            if !editing { commit() }
            onEditingChanged(editing)
        }, onCommit: {
            commit()
            onCommit()
        })
    }
}

private struct NativeTextFieldControl<Label: View>: NSViewRepresentable {
    let text: Binding<String>
    let label: Label
    let onEditingChanged: (Bool) -> Void
    let onCommit: () -> Void

    func makeCoordinator() -> NativeTextFieldDelegate { NativeTextFieldDelegate() }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 120, height: 22))
        field.setDelegate(context.coordinator)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        let coordinator = context.coordinator
        coordinator.text = text
        coordinator.onEditingChanged = onEditingChanged
        coordinator.onCommit = onCommit
        coordinator.submit = nativeSubmitActions
        if field.stringValue != text.wrappedValue { field.stringValue = text.wrappedValue }
        let placeholder = nativeTitle(of: label) ?? ""
        if field.placeholderString != placeholder { field.placeholderString = placeholder }
        let plain = nativeTextFieldPlain
        field.isBordered = !plain
        field.isBezeled = !plain
        field.drawsBackground = !plain
    }
}

@MainActor private final class NativeTextFieldDelegate: NSObject, NSTextFieldDelegate {
    var text: Binding<String>?
    var onEditingChanged: (Bool) -> Void = { _ in }
    var onCommit: () -> Void = {}
    var submit: [() -> Void] = []

    override func controlTextDidBeginEditing(_ notification: Notification) { onEditingChanged(true) }

    override func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        text?.wrappedValue = field.stringValue
    }

    override func controlTextDidEndEditing(_ notification: Notification) { onEditingChanged(false) }

    @objc(control:textView:doCommandBySelector:) func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        text?.wrappedValue = control.stringValue
        onCommit()
        for action in submit.reversed() { action() }
        return true
    }
}

// MARK: Submission

public struct SubmitTriggers: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let text = SubmitTriggers(rawValue: 1 << 0)
    public static let search = SubmitTriggers(rawValue: 1 << 1)
}

public extension View {
    // Pomlet has no search fields, so only text submissions arrive.
    func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping () -> Void) -> some View {
        NativeTextFieldEnvironmentContent(content: self, plain: nil, submit: triggers.contains(.text) ? action : {})
    }
}

// MARK: Split views

public struct HSplitView<Content: View>: View {
    fileprivate let content: Content

    public init(content: () -> Content) { self.content = content() }

    public var body: some View { NativeSplitContent(content: content, vertical: true) }
}

public struct VSplitView<Content: View>: View {
    fileprivate let content: Content

    public init(content: () -> Content) { self.content = content() }

    public var body: some View { NativeSplitContent(content: content, vertical: false) }
}

private struct NativeSplitContent<Content: View>: NSViewControllerRepresentable {
    let content: Content
    let vertical: Bool

    func makeNSViewController(context: Context) -> NativeSplitController { NativeSplitController(vertical: vertical) }

    func updateNSViewController(_ controller: NativeSplitController, context: Context) {
        var rows = NativeStackRows()
        rows.append(content)
        var panes: [AnyView] = []
        for (_, row) in rows.rows { panes.append(nativeErased(row)) }
        controller.update(panes)
    }
}

private func nativeErased<Row: View>(_ row: Row) -> AnyView { AnyView(row) }

@MainActor private final class NativeSplitController: NSViewController {
    private let vertical: Bool
    private var panes: [NSHostingController<AnyView>] = []

    init(vertical: Bool) {
        self.vertical = vertical
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let split = NSSplitView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        split.isVertical = vertical
        split.dividerStyle = .thin
        view = split
    }

    func update(_ rows: [AnyView]) {
        let split = view as! NSSplitView
        while panes.count > rows.count {
            let pane = panes.removeLast()
            pane.view.removeFromSuperview()
            pane.removeFromParent()
        }
        for (index, row) in rows.enumerated() {
            if index < panes.count {
                panes[index].rootView = row
            } else {
                let pane = NSHostingController(rootView: row)
                addChild(pane)
                split.addSubview(pane.view)
                panes.append(pane)
            }
        }
        split.adjustSubviews()
    }
}

// MARK: Asynchronous images

public enum AsyncImagePhase {
    case empty
    case success(Image)
    case failure(Error)

    public var image: Image? {
        if case .success(let image) = self { return image }
        return nil
    }

    public var error: Error? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

public struct AsyncImage<Content: View>: View {
    fileprivate let url: URL?
    fileprivate let scale: CGFloat
    fileprivate let content: (AsyncImagePhase) -> Content

    public init(url: URL?, scale: CGFloat = 1, transaction: Transaction = Transaction(),
                content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.scale = scale
        self.content = content
    }

    public var body: some View { NativeAsyncImageContent(image: self) }
}

private struct NativeAsyncImageError: Error {}

private struct NativeAsyncImageContent<Content: View>: NativeTransparentContent {
    let image: AsyncImage<Content>

    func makeNSViewController(context: Context) -> NativeAsyncImageController {
        NativeAsyncImageController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeAsyncImageController, context: Context) {
        controller.render = { [weak controller] in
            guard let controller else { return }
            controller.update(image.content(controller.phase))
        }
        controller.load(image.url, scale: image.scale)
        controller.render?()
    }

    static func dismantleNSViewController(_ controller: NativeAsyncImageController, coordinator: Void) {
        controller.load(nil, scale: 1)
        controller.render = nil
        controller.dismantle()
    }
}

// A new URL starts over from the empty phase; the finished load renders the content again.
@MainActor private final class NativeAsyncImageController: NativeSingleContentController {
    var phase = AsyncImagePhase.empty
    var render: (() -> Void)?
    private var url: URL?
    private var task: URLSessionDataTask?

    func load(_ url: URL?, scale: CGFloat) {
        guard url != self.url else { return }
        task?.cancel()
        task = nil
        self.url = url
        phase = .empty
        guard let url else { return }
        let task = URLSession.shared.dataTask(with: url) { data, _, error in
            let image = data.flatMap { NSImage(data: $0) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.url == url else { return }
                if let image {
                    image.size = NSSize(width: image.size.width / max(scale, 1e-3), height: image.size.height / max(scale, 1e-3))
                    self.phase = .success(Image(nsImage: image))
                } else {
                    self.phase = .failure(error ?? NativeAsyncImageError())
                }
                self.task = nil
                self.render?()
            }
        }
        self.task = task
        task.resume()
    }
}

// MARK: Gestures

public struct TapGesture: Gesture {
    public typealias Value = Void
    public var count: Int

    public init(count: Int = 1) { self.count = count }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
    public var body: Never { fatalError() }
}

public struct SpatialTapGesture: Gesture {
    public struct Value: Equatable, @unchecked Sendable {
        public var location: CGPoint
    }

    public var count: Int
    public var coordinateSpace: CoordinateSpace

    @_disfavoredOverload public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) {
        self.count = count
        self.coordinateSpace = coordinateSpace
    }

    public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local) {
        self.count = count
        self.coordinateSpace = coordinateSpace.coordinateSpace
    }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
    public var body: Never { fatalError() }
}

public struct _ModifiersGesture<Content: Gesture>: Gesture {
    public typealias Value = Content.Value
    public var content: Content
    public var modifiers: EventModifiers

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        fatalError("Direct SwiftUI gesture graph construction is not implemented")
    }
    public var body: Never { fatalError() }
}

public extension Gesture {
    nonisolated func modifiers(_ modifiers: EventModifiers) -> _ModifiersGesture<Self> {
        _ModifiersGesture(content: self, modifiers: modifiers)
    }
}

// MARK: Images, colours and symbols

public extension Image {
    enum TemplateRenderingMode: Hashable, Sendable {
        case template
        case original
    }

    // Images keep the rendering their source gives them.
    func renderingMode(_ renderingMode: TemplateRenderingMode?) -> Image { self }
}

public extension Color {
    static var accentColor: Color { Color(nsColor: .controlAccentColor) }
}

public struct SymbolVariants: Hashable, Sendable {
    private let variants: Set<String>
    private init(_ variants: Set<String>) { self.variants = variants }

    public static let none = SymbolVariants([])
    public static let circle = SymbolVariants(["circle"])
    public static let square = SymbolVariants(["square"])
    public static let rectangle = SymbolVariants(["rectangle"])
    public static let fill = SymbolVariants(["fill"])
    public static let slash = SymbolVariants(["slash"])

    public var circle: SymbolVariants { SymbolVariants(variants.union(["circle"])) }
    public var square: SymbolVariants { SymbolVariants(variants.union(["square"])) }
    public var rectangle: SymbolVariants { SymbolVariants(variants.union(["rectangle"])) }
    public var fill: SymbolVariants { SymbolVariants(variants.union(["fill"])) }
    public var slash: SymbolVariants { SymbolVariants(variants.union(["slash"])) }

    public func contains(_ other: SymbolVariants) -> Bool { other.variants.isSubset(of: variants) }
}

@frozen public struct _BrightnessEffect: ViewModifier, Equatable {
    public var amount: Double
    @inlinable public init(amount: Double) { self.amount = amount }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public struct _SaturationEffect: ViewModifier, Equatable {
    public var amount: Double
    @inlinable public init(amount: Double) { self.amount = amount }
    public var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public struct OnMoveTraitKey: _ViewTraitKey {
    public static var defaultValue: ((IndexSet, Int) -> Void)? { nil }
}

// Pomlet draws none of these; the content shows unchanged.
private struct NativeUndrawnModifier: ViewModifier {
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

@frozen public enum HorizontalEdge: Int8, CaseIterable, Sendable {
    case leading
    case trailing

    @frozen public struct Set: OptionSet, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let leading = Set(rawValue: 1 << 0)
        public static let trailing = Set(rawValue: 1 << 1)
        public static let all: Set = [.leading, .trailing]
        public init(_ edge: HorizontalEdge) { self = edge == .leading ? .leading : .trailing }
    }
}

public struct PresentationAdaptation: Sendable {
    private let value: UInt8
    public static let automatic = PresentationAdaptation(value: 0)
    public static let none = PresentationAdaptation(value: 1)
    public static let popover = PresentationAdaptation(value: 2)
    public static let sheet = PresentationAdaptation(value: 3)
    public static let fullScreenCover = PresentationAdaptation(value: 4)
}

public extension View {
    @inlinable func brightness(_ amount: Double) -> some View { modifier(_BrightnessEffect(amount: amount)) }
    @inlinable func saturation(_ amount: Double) -> some View { modifier(_SaturationEffect(amount: amount)) }

    func symbolVariant(_ variant: SymbolVariants) -> some View { modifier(NativeUndrawnModifier()) }

    // macOS has no compact size class, so the adaptation never applies.
    func presentationCompactAdaptation(_ adaptation: PresentationAdaptation) -> some View { modifier(NativeUndrawnModifier()) }

    func swipeActions<Content: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, content: () -> Content) -> some View {
        modifier(NativeUndrawnModifier())
    }

    func onDrag(_ data: @escaping () -> NSItemProvider) -> some View { modifier(NativeUndrawnModifier()) }

    func safeAreaInset<Content: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil,
                                      content: () -> Content) -> some View {
        let inset = content()
        switch edge {
        case .top: return AnyView(VStack(alignment: alignment, spacing: spacing) { TupleView((inset, self)) })
        case .bottom: return AnyView(VStack(alignment: alignment, spacing: spacing) { TupleView((self, inset)) })
        }
    }

    func onExitCommand(perform action: (() -> Void)?) -> some View {
        modifier(NativeExitCommandModifier(action: action))
    }
}

// MARK: Exit command

private struct NativeExitCommandModifier: ViewModifier, HostedViewModifier {
    let action: (() -> Void)?
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View { NativeExitCommandContent(content: content, action: action) }
}

private struct NativeExitCommandContent<Content: View>: NativeTransparentContent {
    let content: Content
    let action: (() -> Void)?

    func makeNSViewController(context: Context) -> NativeExitCommandController { NativeExitCommandController(nibName: nil, bundle: nil) }

    func updateNSViewController(_ controller: NativeExitCommandController, context: Context) {
        controller.update(content)
        controller.setAction(action)
    }

    static func dismantleNSViewController(_ controller: NativeExitCommandController, coordinator: Void) {
        controller.setAction(nil)
        controller.dismantle()
    }
}

// Escape (cancelOperation:) reaches the action while the first responder is inside the content.
@MainActor private final class NativeExitCommandController: NativeSingleContentController {
    private var action: (() -> Void)?
    private var monitor: Any?

    func setAction(_ action: (() -> Void)?) {
        self.action = action
        if action != nil, monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let action = self.action, event.keyCode == 53,
                      let responder = event.window?.firstResponder as? NSView,
                      responder.window === self.view.window, responder.isDescendant(of: self.view) else { return event }
                action()
                return nil
            }
        } else if action == nil, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

// MARK: Keyboard shortcuts and collections

extension KeyboardShortcut: Equatable {
    public static func == (lhs: KeyboardShortcut, rhs: KeyboardShortcut) -> Bool {
        lhs.key == rhs.key && lhs.modifiers == rhs.modifiers
    }
}

public extension MutableCollection {
    // Keeps the moved elements in their order and puts them before the element that was at
    // `destination`.
    mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let elements = Array(self)
        let moving = source.map { elements[$0] }
        var result = elements.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let insertion = destination - source.count(in: 0..<Swift.min(destination, elements.count))
        result.insert(contentsOf: moving, at: Swift.max(0, Swift.min(insertion, result.count)))
        for (index, element) in zip(indices, result) { self[index] = element }
    }
}

// MARK: Formatted interpolation

public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: _Arg { get }
    var _specifier: String { get }
}

extension Int: _FormatSpecifiable {
    public var _arg: Int64 { Int64(self) }
    public var _specifier: String { "%lld" }
}

extension Int32: _FormatSpecifiable {
    public var _arg: Int32 { self }
    public var _specifier: String { "%d" }
}

extension Int64: _FormatSpecifiable {
    public var _arg: Int64 { self }
    public var _specifier: String { "%lld" }
}

extension UInt: _FormatSpecifiable {
    public var _arg: UInt64 { UInt64(self) }
    public var _specifier: String { "%llu" }
}

extension Double: _FormatSpecifiable {
    public var _arg: Double { self }
    public var _specifier: String { "%lf" }
}

extension Float: _FormatSpecifiable {
    public var _arg: Float { self }
    public var _specifier: String { "%f" }
}

public extension LocalizedStringKey.StringInterpolation {
    // The formatted value joins the key as an object argument (%@), so a lookup uses that key
    // rather than one containing the specifier.
    mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) {
        appendInterpolation(String(format: specifier, value._arg))
    }
}
