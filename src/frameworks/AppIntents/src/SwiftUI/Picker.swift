// SwiftUI compatibility runtime: Picker and view tags.
import AppKit

public struct TagValueTraitKey<V: Hashable>: _ViewTraitKey {
    @frozen public enum Value {
        case untagged
        case tagged(V)
    }

    @inlinable public static var defaultValue: Value { .untagged }
}

@frozen public struct _TagTraitWritingModifier<TagValue: Hashable>: ViewModifier {
    public let tag: TagValue
    public let includeOptional: Bool

    @_alwaysEmitIntoClient public init(tag: TagValue, includeOptional: Bool) {
        self.tag = tag
        self.includeOptional = includeOptional
    }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    @_alwaysEmitIntoClient func tag<V: Hashable>(_ tag: V, includeOptional: Bool = true) -> some View {
        modifier(_TagTraitWritingModifier(tag: tag, includeOptional: includeOptional))
    }
}

// Tags of a row, outermost first, in the selection type they convert to.
private protocol NativeTagged {
    func nativeTags() -> [Any]
}

extension ModifiedContent: NativeTagged where Content: View, Modifier: ViewModifier {
    fileprivate func nativeTags() -> [Any] {
        var tags: [Any] = []
        if let tagged = modifier as? any NativeTagWriter { tags.append(contentsOf: tagged.nativeTags()) }
        if let inner = content as? any NativeTagged { tags.append(contentsOf: inner.nativeTags()) }
        return tags
    }
}

private protocol NativeTagWriter {
    func nativeTags() -> [Any]
}

extension _TagTraitWritingModifier: NativeTagWriter {
    fileprivate func nativeTags() -> [Any] { includeOptional ? [tag, Optional(tag) as Any] : [tag] }
}

extension _TraitWritingModifier: NativeTagWriter {
    fileprivate func nativeTags() -> [Any] {
        guard let value = value as? any NativeTagValue else { return [] }
        return value.nativeTag.map { [$0] } ?? []
    }
}

private protocol NativeTagValue {
    var nativeTag: Any? { get }
}

extension TagValueTraitKey.Value: NativeTagValue {
    fileprivate var nativeTag: Any? {
        switch self {
        case .untagged: return nil
        case .tagged(let value): return value
        }
    }
}

@MainActor internal func nativeTag<Selection>(of row: any View, implicit: AnyHashable?, as type: Selection.Type) -> Selection? {
    if let tagged = row as? any NativeTagged {
        for tag in tagged.nativeTags() {
            if let value = tag as? Selection { return value }
        }
    }
    if let implicit { return implicit.base as? Selection }
    return nil
}

// The plain text a row shows, for controls that render titles natively.
@MainActor internal func nativeTitle(of view: any View, depth: Int = 0) -> String? {
    guard depth < 32 else { return nil }
    if let text = view as? Text { return text.content }
    if let container = view as? any HostingContent {
        for child in container.hostingContents(in: .zero) {
            if let title = nativeTitle(of: child, depth: depth + 1) { return title }
        }
        return nil
    }
    return nativeBodyTitle(view, depth: depth)
}

@MainActor private func nativeBodyTitle<V: View>(_ view: V, depth: Int) -> String? {
    guard V.Body.self != Never.self else { return nil }
    return nativeTitle(of: view.body, depth: depth + 1)
}

public protocol PickerStyle {}

public struct DefaultPickerStyle: PickerStyle { public init() {} }
public struct MenuPickerStyle: PickerStyle { public init() {} }
public struct SegmentedPickerStyle: PickerStyle { public init() {} }
public struct RadioGroupPickerStyle: PickerStyle { public init() {} }
public struct InlinePickerStyle: PickerStyle { public init() {} }

public extension PickerStyle where Self == DefaultPickerStyle { static var automatic: DefaultPickerStyle { .init() } }
public extension PickerStyle where Self == MenuPickerStyle { static var menu: MenuPickerStyle { .init() } }
public extension PickerStyle where Self == SegmentedPickerStyle { static var segmented: SegmentedPickerStyle { .init() } }
public extension PickerStyle where Self == RadioGroupPickerStyle { static var radioGroup: RadioGroupPickerStyle { .init() } }
public extension PickerStyle where Self == InlinePickerStyle { static var inline: InlinePickerStyle { .init() } }

private enum NativePickerKind { case menu, segmented, radio }

@MainActor private var nativePickerKind: NativePickerKind?
@MainActor private var nativeLabelsHidden = false

private struct NativePickerStyleContent<Content: View>: NativeTransparentContent {
    let content: Content
    let kind: NativePickerKind?
    let labelsHidden: Bool

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        let previous = (nativePickerKind, nativeLabelsHidden)
        if let kind { nativePickerKind = kind }
        if labelsHidden { nativeLabelsHidden = true }
        defer { (nativePickerKind, nativeLabelsHidden) = previous }
        controller.update(content)
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

public extension View {
    func pickerStyle<S: PickerStyle>(_ style: S) -> some View {
        let kind: NativePickerKind
        switch style {
        case is SegmentedPickerStyle: kind = .segmented
        case is RadioGroupPickerStyle, is InlinePickerStyle: kind = .radio
        default: kind = .menu
        }
        return NativePickerStyleContent(content: self, kind: kind, labelsHidden: false)
    }

    func labelsHidden() -> some View {
        NativePickerStyleContent(content: self, kind: nil, labelsHidden: true)
    }
}

public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    fileprivate let selection: Binding<SelectionValue>
    fileprivate let label: Label
    fileprivate let content: Content

    public init(selection: Binding<SelectionValue>, label: Label, content: () -> Content) {
        self.selection = selection
        self.label = label
        self.content = content()
    }

    public init(selection: Binding<SelectionValue>, content: () -> Content, label: () -> Label) {
        self.init(selection: selection, label: label(), content: content)
    }

    public var body: some View { NativePickerContent(selection: selection, label: label, content: content) }
}

public extension Picker where Label == Text {
    init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, content: () -> Content) {
        self.init(selection: selection, label: Text(titleKey), content: content)
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, content: () -> Content) {
        self.init(selection: selection, label: Text(title), content: content)
    }
}

extension Picker: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

private struct NativePickerContent<Label: View, SelectionValue: Hashable, Content: View>: NativeTransparentContent {
    let selection: Binding<SelectionValue>
    let label: Label
    let content: Content

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        var rows = NativeStackRows()
        rows.append(content)
        var options: [NativePickerOption<SelectionValue>] = []
        for (id, row) in rows.rows {
            let tag = nativeTag(of: row, implicit: rows.scrollIDs[id], as: SelectionValue.self)
            options.append(NativePickerOption(title: nativeTitle(of: row) ?? "", tag: tag))
        }
        let control = NativePickerControl(kind: nativePickerKind ?? .menu, options: options, selection: selection)
        if nativeLabelsHidden || Label.self == EmptyView.self {
            controller.update(control)
        } else {
            controller.update(HStack(spacing: 8) { TupleView((label, control)) })
        }
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

private struct NativePickerOption<SelectionValue> {
    let title: String
    let tag: SelectionValue?
}

private struct NativePickerControl<SelectionValue: Hashable>: NSViewRepresentable {
    let kind: NativePickerKind
    let options: [NativePickerOption<SelectionValue>]
    let selection: Binding<SelectionValue>

    func makeCoordinator() -> NativePickerTarget<SelectionValue> { NativePickerTarget() }

    func makeNSView(context: Context) -> NSView {
        switch kind {
        case .menu:
            let popUp = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 120, height: 22), pullsDown: false)
            popUp.target = context.coordinator
            popUp.action = #selector(NativePickerTarget<SelectionValue>.popUpChanged(_:))
            return popUp
        case .segmented:
            let segments = NSSegmentedControl(frame: NSRect(x: 0, y: 0, width: 120, height: 22))
            segments.target = context.coordinator
            segments.action = #selector(NativePickerTarget<SelectionValue>.segmentChanged(_:))
            return segments
        case .radio:
            return NativeRadioGroupView(frame: NSRect(x: 0, y: 0, width: 120, height: 18))
        }
    }

    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        coordinator.options = options
        coordinator.selection = selection
        let selected = options.firstIndex { $0.tag == selection.wrappedValue }
        (view as? NSControl)?.applyEnabled(of: context.environment)
        if let popUp = view as? NSPopUpButton {
            if popUp.itemTitles() != options.map(\.title) {
                popUp.removeAllItems()
                popUp.addItems(withTitles: options.map(\.title))
            }
            if let selected, popUp.indexOfSelectedItem() != selected { popUp.selectItem(at: selected) }
        } else if let segments = view as? NSSegmentedControl {
            if segments.segmentCount != options.count { segments.segmentCount = options.count }
            for (index, option) in options.enumerated() where segments.label(forSegment: index) != option.title {
                segments.setLabel(option.title, forSegment: index)
                segments.setWidth(0, forSegment: index)
            }
            segments.selectedSegment = selected ?? -1
        } else if let radios = view as? NativeRadioGroupView {
            radios.update(titles: options.map(\.title), selected: selected, target: coordinator)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: NSView, context: Context) -> CGSize? {
        if let radios = view as? NativeRadioGroupView { return radios.fittingSize }
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize())
        let titles = options.map { NSAttributedString(string: $0.title, attributes: [.font: font]).size().width }
        switch kind {
        case .menu:
            let width = (titles.max() ?? 0) + 36
            return CGSize(width: proposal.width.map { min(max(width, 60), max($0, 60)) } ?? width, height: 22)
        case .segmented:
            return CGSize(width: titles.reduce(0) { $0 + $1 + 20 }, height: 22)
        case .radio:
            return nil
        }
    }
}

@MainActor private final class NativeRadioGroupView: NSView {
    override var isFlipped: Bool { true }

    override var fittingSize: NSSize {
        let widths = subviews.map { $0.fittingSize.width }
        return NSSize(width: widths.max() ?? 0, height: CGFloat(subviews.count) * 20)
    }

    func update<SelectionValue>(titles: [String], selected: Int?, target: NativePickerTarget<SelectionValue>) {
        while subviews.count > titles.count { subviews.last?.removeFromSuperview() }
        while subviews.count < titles.count {
            let button = NSButton(frame: .zero)
            button.setButtonType(.radio)
            button.target = target
            button.action = #selector(NativePickerTarget<SelectionValue>.radioChanged(_:))
            addSubview(button)
        }
        for (index, view) in subviews.enumerated() {
            guard let button = view as? NSButton else { continue }
            button.tag = index
            if button.title != titles[index] { button.title = titles[index] }
            button.state = index == selected ? .on : .off
            button.frame = NSRect(x: 0, y: CGFloat(index) * 20, width: button.fittingSize.width, height: 18)
        }
    }
}

@MainActor private final class NativePickerTarget<SelectionValue: Hashable>: NSObject {
    var options: [NativePickerOption<SelectionValue>] = []
    var selection: Binding<SelectionValue>?

    private func select(_ index: Int) {
        guard options.indices.contains(index), let tag = options[index].tag else { return }
        selection?.wrappedValue = tag
    }

    @objc func popUpChanged(_ sender: NSPopUpButton) { select(sender.indexOfSelectedItem()) }
    @objc func segmentChanged(_ sender: NSSegmentedControl) { select(sender.selectedSegment) }
    @objc func radioChanged(_ sender: NSButton) { select(sender.tag) }
}
