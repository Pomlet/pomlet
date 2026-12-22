// SwiftUI compatibility runtime: tab views and their tabs.
// A tab view shows a segmented control of its tab labels above the selected tab's content.
import AppKit

public protocol TabContent<TabValue> {
    associatedtype TabValue: Hashable
    associatedtype Body: TabContent

    var body: Body { get }
}

extension Never: TabContent {
    public typealias TabValue = Never
}

// One tab of a tab view: its selection value, its label and its content.
internal struct NativeTabItem {
    let value: AnyHashable?
    let label: any View
    let content: any View
}

internal protocol NativeTabItems {
    func nativeTabItems() -> [NativeTabItem]
}

public struct Tab<Value, Content, Label> {
    fileprivate let value: Value?
    fileprivate let content: Content
    fileprivate let label: Label
}

public extension Tab where Value: Hashable, Content: View, Label: View {
    init(value: Value, content: () -> Content, label: () -> Label) {
        self.init(value: value, content: content(), label: label())
    }
}

public extension Tab where Value: Hashable, Content: View, Label == Text {
    init(_ titleKey: LocalizedStringKey, value: Value, content: () -> Content) {
        self.init(value: value, content: content(), label: Text(titleKey))
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, value: Value, content: () -> Content) {
        self.init(value: value, content: content(), label: Text(title))
    }
}

extension Tab: TabContent where Value: Hashable, Content: View, Label: View {
    public typealias TabValue = Value
    public var body: Never { fatalError("Tabs render through their tab view") }
}

extension Tab: NativeTabItems where Value: Hashable, Content: View, Label: View {
    internal func nativeTabItems() -> [NativeTabItem] {
        [NativeTabItem(value: value.map { AnyHashable($0) }, label: label, content: content)]
    }
}

// Primitive tab content, such as a ForEach of tabs, renders through its tab view and has no body.
public extension TabContent where Body == Never {
    var body: Never { fatalError("Tabs render through their tab view") }
}

extension ForEach: TabContent where Content: TabContent {
    public typealias TabValue = Content.TabValue
}

extension ForEach: NativeTabItems where Content: TabContent {
    internal func nativeTabItems() -> [NativeTabItem] {
        data.flatMap { nativeTabList(of: content($0)) }
    }
}

public struct TupleTabContent<TabValue: Hashable, T>: TabContent {
    fileprivate let value: T

    public init(_ value: T) { self.value = value }

    public var body: Never { fatalError("Tabs render through their tab view") }
}

extension TupleTabContent: NativeTabItems {
    internal func nativeTabItems() -> [NativeTabItem] {
        Mirror(reflecting: value).children.flatMap { child in
            (child.value as? any TabContent).map { nativeTabList(of: $0) } ?? []
        }
    }
}

private func nativeTabList(of content: any TabContent) -> [NativeTabItem] {
    (content as? any NativeTabItems)?.nativeTabItems() ?? []
}

@resultBuilder public struct TabContentBuilder<TabValue: Hashable> {
    // The tabs of a tab view built from tab content.
    public struct Content<C: TabContent>: View {
        fileprivate let content: C

        public var body: Never { fatalError("Tab content renders through its tab view") }
    }

    @_alwaysEmitIntoClient public static func buildExpression<C: TabContent>(_ content: C) -> C where C.TabValue == TabValue { content }

    @_alwaysEmitIntoClient public static func buildBlock<C: TabContent>(_ content: C) -> C where C.TabValue == TabValue { content }

    @_alwaysEmitIntoClient public static func buildBlock<C0: TabContent, C1: TabContent>(_ c0: C0, _ c1: C1)
        -> TupleTabContent<TabValue, (C0, C1)> where C0.TabValue == TabValue, C1.TabValue == TabValue {
        TupleTabContent((c0, c1))
    }

    @_alwaysEmitIntoClient public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent>(_ c0: C0, _ c1: C1, _ c2: C2)
        -> TupleTabContent<TabValue, (C0, C1, C2)> where C0.TabValue == TabValue, C1.TabValue == TabValue, C2.TabValue == TabValue {
        TupleTabContent((c0, c1, c2))
    }

    @_alwaysEmitIntoClient public static func buildBlock<C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent>(
        _ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleTabContent<TabValue, (C0, C1, C2, C3)>
        where C0.TabValue == TabValue, C1.TabValue == TabValue, C2.TabValue == TabValue, C3.TabValue == TabValue {
        TupleTabContent((c0, c1, c2, c3))
    }
}

public struct TabView<SelectionValue: Hashable, Content: View>: View {
    fileprivate let selection: Binding<SelectionValue>?
    fileprivate let content: Content

    public init(selection: Binding<SelectionValue>?, content: () -> Content) {
        self.selection = selection
        self.content = content()
    }

    public init<C: TabContent>(selection: Binding<SelectionValue>, @TabContentBuilder<SelectionValue> content: () -> C)
        where Content == TabContentBuilder<SelectionValue>.Content<C> {
        self.selection = selection
        self.content = TabContentBuilder<SelectionValue>.Content(content: content())
    }

    public var body: some View { NativeTabViewContent(tabView: self) }
}

public extension TabView where SelectionValue == Int {
    init(content: () -> Content) {
        self.init(selection: nil, content: content)
    }
}

extension TabView: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

// Tabs of a tab view built from views: each row is a tab, labelled by its tab item and selected by its tag.
@MainActor private func nativeViewTabItems<Content: View>(_ content: Content) -> [NativeTabItem] {
    var rows = NativeStackRows()
    rows.append(content)
    return rows.rows.map { _, row in
        NativeTabItem(value: nativeTag(of: row, implicit: nil, as: AnyHashable.self),
                      label: nativeTabItemLabel(of: row) ?? AnyView(EmptyView()), content: row)
    }
}

private protocol NativeTabItemLabelled {
    var nativeTabItemLabel: AnyView? { get }
}

extension ModifiedContent: NativeTabItemLabelled where Content: View, Modifier: ViewModifier {
    fileprivate var nativeTabItemLabel: AnyView? {
        if let trait = modifier as? _TraitWritingModifier<TabItemTraitKey>, let label = trait.value { return label }
        return (content as? any NativeTabItemLabelled)?.nativeTabItemLabel
    }
}

private func nativeTabErased<V: View>(_ view: V) -> AnyView { AnyView(view) }

private func nativeTabSegment(_ label: AnyView, at position: Int) -> ModifiedContent<AnyView, _TagTraitWritingModifier<Int>> {
    label.modifier(_TagTraitWritingModifier(tag: position, includeOptional: true))
}

private func nativeTabItemLabel(of row: any View) -> AnyView? {
    (row as? any NativeTabItemLabelled)?.nativeTabItemLabel
}

// Without a binding the tab view keeps the selected tab in its controller.
private struct NativeTabViewContent<SelectionValue: Hashable, Content: View>: NativeTransparentContent {
    let tabView: TabView<SelectionValue, Content>

    func makeNSViewController(context: Context) -> NativeTabViewController {
        NativeTabViewController(nibName: nil, bundle: nil)
    }

    func updateNSViewController(_ controller: NativeTabViewController, context: Context) {
        let items: [NativeTabItem]
        if let built = tabView.content as? any NativeTabBuilderContent {
            items = built.nativeTabItems()
        } else {
            items = nativeViewTabItems(tabView.content)
        }
        let selection = tabView.selection
        controller.render = { [weak controller] in
            guard let controller, !items.isEmpty else { return }
            let selected = selection.flatMap { binding in
                items.firstIndex { $0.value == AnyHashable(binding.wrappedValue) }
            } ?? min(controller.selectedIndex, items.count - 1)
            let index = Binding(get: { selected }, set: { newIndex in
                controller.selectedIndex = newIndex
                if let value = items[newIndex].value?.base as? SelectionValue { selection?.wrappedValue = value }
                DispatchQueue.main.async { controller.render?() }
            })
            let labels = items.map { nativeTabErased($0.label) }
            let segments = ForEach(labels.indices, id: \.self) { nativeTabSegment(labels[$0], at: $0) }
            let picker = Picker(selection: index, label: EmptyView()) { segments }
            let selectedContent = nativeTabErased(items[selected].content)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            controller.update(VStack(spacing: 8) { TupleView((picker.pickerStyle(.segmented).labelsHidden(), selectedContent)) })
        }
        controller.render?()
    }

    static func dismantleNSViewController(_ controller: NativeTabViewController, coordinator: Void) {
        controller.render = nil
        controller.dismantle()
    }
}

private protocol NativeTabBuilderContent {
    func nativeTabItems() -> [NativeTabItem]
}

extension TabContentBuilder.Content: NativeTabBuilderContent {
    fileprivate func nativeTabItems() -> [NativeTabItem] { nativeTabList(of: content) }
}

@MainActor private final class NativeTabViewController: NativeSingleContentController {
    var selectedIndex = 0
    var render: (() -> Void)?
}
