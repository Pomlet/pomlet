// SwiftUI compatibility runtime: Form and List.
import AppKit

public struct Form<Content: View>: View {
    fileprivate let content: Content

    public init(content: () -> Content) { self.content = content() }

    public var body: some View { NativeFormContent(content: content) }
}

extension Form: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

@MainActor public protocol FormStyle {
    associatedtype Body: View
    typealias Configuration = FormStyleConfiguration
    func makeBody(configuration: Configuration) -> Body
}

public struct FormStyleConfiguration {
    public struct Content: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Form contents render their stored content") }
    }

    public let content: Content
}

extension FormStyleConfiguration.Content: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

public struct GroupedFormStyle: FormStyle {
    nonisolated public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) { configuration.content }.padding(20)
    }
}

public extension FormStyle where Self == GroupedFormStyle {
    nonisolated static var grouped: GroupedFormStyle { GroupedFormStyle() }
}

@MainActor private struct NativeFormStyle {
    let makeBody: (FormStyleConfiguration) -> AnyView

    init<Style: FormStyle>(_ style: Style) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

@MainActor private var nativeFormStyle: NativeFormStyle?

private struct NativeFormStyleContent<Content: View, Style: FormStyle>: NativeTransparentContent {
    let content: Content
    let style: Style

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativeFormStyle
        nativeFormStyle = NativeFormStyle(style)
        defer { nativeFormStyle = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func formStyle<Style: FormStyle>(_ style: Style) -> some View {
        NativeFormStyleContent(content: self, style: style)
    }
}

// The style applies to forms inside its content, not to forms its own body builds.
private struct NativeFormContent<Content: View>: NativeTransparentContent {
    let content: Content

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let configuration = FormStyleConfiguration(content: FormStyleConfiguration.Content(content: AnyView(content)))
        let body = nativeFormStyle?.makeBody(configuration) ?? AnyView(GroupedFormStyle().makeBody(configuration: configuration))
        let previous = nativeFormStyle
        nativeFormStyle = nil
        defer { nativeFormStyle = previous }
        controller.update(body)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public struct _ListValue<Style: ListStyle, SelectionValue: Hashable> {}

public protocol ListStyle {
    static func _makeView<SelectionValue: Hashable>(value: _GraphValue<_ListValue<Self, SelectionValue>>, inputs: _ViewInputs) -> _ViewOutputs
    static func _makeViewList<SelectionValue: Hashable>(value: _GraphValue<_ListValue<Self, SelectionValue>>, inputs: _ViewListInputs) -> _ViewListOutputs
}

// Pomlet mounts lists natively, so styles carry no graph rules.
public extension ListStyle {
    static func _makeView<SelectionValue: Hashable>(value: _GraphValue<_ListValue<Self, SelectionValue>>, inputs: _ViewInputs) -> _ViewOutputs { _ViewOutputs() }
    static func _makeViewList<SelectionValue: Hashable>(value: _GraphValue<_ListValue<Self, SelectionValue>>, inputs: _ViewListInputs) -> _ViewListOutputs { _ViewListOutputs() }
}

public struct DefaultListStyle: ListStyle { public init() {} }
public struct PlainListStyle: ListStyle { public init() {} }
public struct SidebarListStyle: ListStyle { public init() {} }
public struct InsetListStyle: ListStyle {
    fileprivate let alternatesRowBackgrounds: Bool
    public init() { alternatesRowBackgrounds = false }
    public init(alternatesRowBackgrounds: Bool) { self.alternatesRowBackgrounds = alternatesRowBackgrounds }
}

public struct BorderedListStyle: ListStyle {
    fileprivate let alternatesRowBackgrounds: Bool
    public init() { alternatesRowBackgrounds = false }
    public init(alternatesRowBackgrounds: Bool) { self.alternatesRowBackgrounds = alternatesRowBackgrounds }
}

public extension ListStyle where Self == DefaultListStyle { static var automatic: DefaultListStyle { .init() } }
public extension ListStyle where Self == PlainListStyle { static var plain: PlainListStyle { .init() } }
public extension ListStyle where Self == SidebarListStyle { static var sidebar: SidebarListStyle { .init() } }
public extension ListStyle where Self == InsetListStyle { static var inset: InsetListStyle { .init() } }
public extension ListStyle where Self == BorderedListStyle { static var bordered: BorderedListStyle { .init() } }

private struct NativeListAppearance {
    var bordered = false
    var alternatesRowBackgrounds = false
}

@MainActor private var nativeListAppearance = NativeListAppearance()

private struct NativeListStyleContent<Content: View>: NativeTransparentContent {
    let content: Content
    let appearance: NativeListAppearance

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = nativeListAppearance
        nativeListAppearance = appearance
        defer { nativeListAppearance = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func listStyle<S: ListStyle>(_ style: S) -> some View {
        var appearance = NativeListAppearance()
        if let bordered = style as? BorderedListStyle {
            appearance.bordered = true
            appearance.alternatesRowBackgrounds = bordered.alternatesRowBackgrounds
        } else if let inset = style as? InsetListStyle {
            appearance.alternatesRowBackgrounds = inset.alternatesRowBackgrounds
        }
        return NativeListStyleContent(content: self, appearance: appearance)
    }
}

private enum NativeListSelection<SelectionValue: Hashable> {
    case none
    case single(Binding<SelectionValue?>)
    case multiple(Binding<Set<SelectionValue>>)
    case required(Binding<SelectionValue>)

    func contains(_ value: SelectionValue) -> Bool {
        switch self {
        case .none: return false
        case .single(let binding): return binding.wrappedValue == value
        case .multiple(let binding): return binding.wrappedValue.contains(value)
        case .required(let binding): return binding.wrappedValue == value
        }
    }

    func select(_ value: SelectionValue, extending: Bool) {
        switch self {
        case .none: break
        case .single(let binding): binding.wrappedValue = value
        case .required(let binding): binding.wrappedValue = value
        case .multiple(let binding):
            if !extending { binding.wrappedValue = [value] }
            else if binding.wrappedValue.contains(value) { binding.wrappedValue.remove(value) }
            else { binding.wrappedValue.insert(value) }
        }
    }
}

public struct List<SelectionValue: Hashable, Content: View>: View {
    fileprivate let selection: NativeListSelection<SelectionValue>
    fileprivate let content: Content

    public init(selection: Binding<Set<SelectionValue>>?, content: () -> Content) {
        self.selection = selection.map { .multiple($0) } ?? .none
        self.content = content()
    }

    public init(selection: Binding<SelectionValue?>?, content: () -> Content) {
        self.selection = selection.map { .single($0) } ?? .none
        self.content = content()
    }

    @_disfavoredOverload public init(selection: Binding<SelectionValue>, content: () -> Content) {
        self.selection = .required(selection)
        self.content = content()
    }

    public var body: some View { NativeListContent(selection: selection, content: content) }
}

public extension List where SelectionValue == Never {
    init(content: () -> Content) {
        self.selection = .none
        self.content = content()
    }
}

extension List: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

private struct NativeListContent<SelectionValue: Hashable, Content: View>: NativeTransparentContent {
    let selection: NativeListSelection<SelectionValue>
    let content: Content

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        var collected = NativeStackRows()
        collected.append(content)
        let appearance = nativeListAppearance
        let rows = collected.rows.enumerated().map { index, entry in
            NativeListRow(content: AnyView(entry.1.frame(maxWidth: .infinity, alignment: .leading)),
                          tag: nativeTag(of: entry.1, implicit: collected.scrollIDs[entry.0], as: SelectionValue.self),
                          selection: selection,
                          alternate: appearance.alternatesRowBackgrounds && index % 2 == 1)
        }
        let identified = zip(collected.rows.map(\.0), rows).map { NativeIdentifiedRow(id: $0, row: $1) }
        // A list scrolls its rows instead of growing to them: its ideal height is none, and apps give it
        // a height with a frame. Evidence: dialogs that fix their size around a list with a minimum height.
        controller.update(ScrollView { VStack(alignment: .leading, spacing: 0) { ForEach(identified) { $0.row } } }.frame(idealHeight: 0))
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

private struct NativeIdentifiedRow<SelectionValue: Hashable>: Identifiable {
    let id: AnyHashable
    let row: NativeListRow<SelectionValue>
}

private struct NativeListRow<SelectionValue: Hashable>: NSViewControllerRepresentable {
    let content: AnyView
    let tag: SelectionValue?
    let selection: NativeListSelection<SelectionValue>
    let alternate: Bool

    func makeNSViewController(context: Context) -> NativeListRowController {
        NativeListRowController(content: content)
    }

    func updateNSViewController(_ controller: NativeListRowController, context: Context) {
        controller.contentController.rootView = content
        controller.select = tag.map { tag in { extending in selection.select(tag, extending: extending) } }
        controller.rowView.isSelected = tag.map(selection.contains) ?? false
        controller.rowView.isAlternate = alternate
        controller.layoutContent()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeListRowController, context: Context) -> CGSize? {
        controller.measure(proposal)
    }
}

@MainActor private final class NativeListRowView: NSView {
    var isSelected = false { didSet { if isSelected != oldValue { needsDisplay = true } } }
    var isAlternate = false { didSet { if isAlternate != oldValue { needsDisplay = true } } }
    var clicked: ((Bool) -> Void)?
    var resized: (() -> Void)?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        if isSelected { NSColor.selectedContentBackgroundColor.setFill() }
        else if isAlternate { NSColor.controlAlternatingRowBackgroundColors.last?.setFill() }
        else { return }
        bounds.fill()
    }

    override func mouseDown(with event: NSEvent) {
        clicked?(!event.modifierFlags.intersection([.command, .shift]).isEmpty)
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        resized?()
    }
}

@MainActor private final class NativeListRowContainer: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSControl || hit?.superview is NSControl ? hit : nil
    }
}

@MainActor private final class NativeListRowController: NSViewController {
    private static let inset = CGSize(width: 8, height: 3)

    let contentController: NSHostingController<AnyView>
    var select: ((Bool) -> Void)?
    private let container = NativeListRowContainer(frame: .zero)

    var rowView: NativeListRowView { view as! NativeListRowView }

    init(content: AnyView) {
        contentController = NSHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let row = NativeListRowView(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        row.clicked = { [weak self] extending in self?.select?(extending) }
        row.resized = { [weak self] in self?.layoutContent() }
        view = row
        addChild(contentController)
        let content = contentController.view
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
        row.addSubview(container)
        layoutContent()
    }

    func measure(_ proposal: ProposedViewSize) -> CGSize? {
        let inner = ProposedViewSize(width: proposal.width.map { max(0, $0 - 2 * Self.inset.width) }, height: nil)
        guard let size = contentController.measureRoot(inner) else { return nil }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? size.width + 2 * Self.inset.width
        return CGSize(width: width, height: max(24, size.height + 2 * Self.inset.height))
    }

    func layoutContent() {
        let frame = view.bounds.insetBy(dx: Self.inset.width, dy: Self.inset.height)
        if container.frame != frame { container.frame = frame }
    }
}
