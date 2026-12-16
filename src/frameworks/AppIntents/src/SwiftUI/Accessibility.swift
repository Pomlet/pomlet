// SwiftUI compatibility runtime: Accessibility.
import AppKit

public struct AccessibilityTechnologies: SetAlgebra, Sendable {
    private var technologySet: UInt16
    private init(_ technologySet: UInt16) { self.technologySet = technologySet }
    public init() { technologySet = 0 }
    public static let voiceOver = Self(1)
    public static let switchControl = Self(2)
    public typealias Element = Self
    public typealias ArrayLiteralElement = Self

    public func union(_ other: Self) -> Self { Self(technologySet | other.technologySet) }
    public mutating func formUnion(_ other: Self) { technologySet |= other.technologySet }
    public func intersection(_ other: Self) -> Self { Self(technologySet & other.technologySet) }
    public mutating func formIntersection(_ other: Self) { technologySet &= other.technologySet }
    public func symmetricDifference(_ other: Self) -> Self { Self(technologySet ^ other.technologySet) }
    public mutating func formSymmetricDifference(_ other: Self) { technologySet ^= other.technologySet }
    public func contains(_ member: Self) -> Bool { technologySet & member.technologySet == member.technologySet }
    public mutating func insert(_ newMember: Self) -> (inserted: Bool, memberAfterInsert: Self) {
        let inserted = !contains(newMember)
        formUnion(newMember)
        return (inserted, self)
    }
    public mutating func remove(_ member: Self) -> Self? {
        technologySet &= ~member.technologySet
        return self
    }
    public mutating func update(with newMember: Self) -> Self? {
        formIntersection(newMember)
        return technologySet == 0 ? nil : self
    }
    public static func == (a: Self, b: Self) -> Bool { a.technologySet == b.technologySet }
}

@frozen @propertyWrapper public struct AccessibilityFocusState<Value: Hashable>: DynamicProperty {
    @frozen @propertyWrapper public struct Binding {
        private var _binding: SwiftUI.Binding<Value>
        fileprivate init(_ binding: SwiftUI.Binding<Value>) { _binding = binding }
        public var wrappedValue: Value {
            get { _binding.wrappedValue }
            nonmutating set { _binding.wrappedValue = newValue }
        }
        public var projectedValue: Self { self }
    }

    private var technologies: AccessibilityTechnologies? = nil
    private var value: Value
    private var location: AnyLocation<Value>?
    private var resetValue: Value

    public init() where Value == Bool {
        value = false
        location = nil
        resetValue = false
    }
    public init(for technologies: AccessibilityTechnologies) where Value == Bool {
        self.init()
        self.technologies = technologies
    }
    public init<T>() where Value == T?, T: Hashable {
        value = nil
        location = nil
        resetValue = nil
    }
    public init<T>(for technologies: AccessibilityTechnologies) where Value == T?, T: Hashable {
        self.init()
        self.technologies = technologies
    }
    public var wrappedValue: Value {
        get { location?.value ?? value }
        nonmutating set { location?.value = newValue }
    }
    public var projectedValue: Binding {
        if let location {
            return Binding(SwiftUI.Binding(get: { location.value }, set: { location.value = $0 }))
        }
        return Binding(.constant(value))
    }
}

extension AccessibilityFocusState: @unchecked Sendable where Value: Sendable {}

public struct AccessibilityChildBehavior: Hashable {
    private let value: UInt8
    public static let ignore = Self(value: 0)
    public static let contain = Self(value: 1)
    public static let combine = Self(value: 2)
}

public enum AccessibilityAdjustmentDirection: Hashable, Sendable {
    case increment
    case decrement
}

private struct NamedAccessibilityAction {
    let name: Text
    let handler: () -> Void
}

private final class NamedAccessibilityActionStorage {
    var actions: [NamedAccessibilityAction] = []
}

// Named actions are registered by the native host; other attachment effects remain pending.
public struct AccessibilityAttachmentModifier: ViewModifier {
    private let children: AccessibilityChildBehavior?
    fileprivate let namedActionStorage = NamedAccessibilityActionStorage()
    private var hidden: Bool?
    private var respondsToUserInteraction: Bool?
    private var hint: Text?
    private var label: Text?
    private var value: Text?
    private var identifier: String?
    private var scrollAction: ((Edge) -> Void)?
    private var adjustableAction: ((AccessibilityAdjustmentDirection) -> Void)?
    private var focusBinding: AccessibilityFocusState<Bool>.Binding?
    private var addedTraits = AccessibilityTraits()
    private var removedTraits = AccessibilityTraits()
    internal init(children: AccessibilityChildBehavior? = nil) { self.children = children }
    fileprivate func addingNamedAction(_ name: Text, handler: @escaping () -> Void) -> Self {
        namedActionStorage.actions.insert(NamedAccessibilityAction(name: name, handler: handler), at: 0)
        return self
    }
    fileprivate func adding(_ traits: AccessibilityTraits) -> Self {
        var result = self
        result.addedTraits.formUnion(traits)
        result.removedTraits = result.removedTraits.subtracting(traits)
        return result
    }
    fileprivate func removing(_ traits: AccessibilityTraits) -> Self {
        var result = self
        result.removedTraits.formUnion(traits)
        result.addedTraits = result.addedTraits.subtracting(traits)
        return result
    }
    fileprivate func hinting(_ hint: Text) -> Self {
        var result = self
        result.hint = hint
        return result
    }
    fileprivate func labeling(_ label: Text) -> Self {
        var result = self
        result.label = label
        return result
    }
    fileprivate func valuing(_ value: Text) -> Self {
        var result = self
        result.value = value
        return result
    }
    fileprivate func identifying(_ identifier: String) -> Self {
        var result = self
        result.identifier = identifier
        return result
    }
    fileprivate func focusing(_ binding: AccessibilityFocusState<Bool>.Binding) -> Self {
        var result = self
        result.focusBinding = binding
        return result
    }
    fileprivate func adjusting(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> Self {
        var result = self
        result.adjustableAction = handler
        return result
    }
    fileprivate func scrolling(_ handler: @escaping (Edge) -> Void) -> Self {
        var result = self
        result.scrollAction = handler
        return result
    }
    fileprivate func hiding(_ hidden: Bool) -> Self {
        var result = self
        result.hidden = hidden
        return result
    }
    fileprivate func respondingToUserInteraction(_ responds: Bool) -> Self {
        var result = self
        result.respondsToUserInteraction = responds
        return result
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public struct AccessibilityTraits: SetAlgebra, Sendable {
    public typealias Element = Self
    private var bits: UInt64
    private init(bits: UInt64) { self.bits = bits }
    public init() { bits = 0 }
    public static let isButton = Self(bits: 1 << 0)
    public static let isHeader = Self(bits: 1 << 1)
    public static let isSelected = Self(bits: 1 << 2)
    public static let isLink = Self(bits: 1 << 3)
    public static let isSearchField = Self(bits: 1 << 4)
    public static let isImage = Self(bits: 1 << 5)
    public static let playsSound = Self(bits: 1 << 6)
    public static let isKeyboardKey = Self(bits: 1 << 7)
    public static let isStaticText = Self(bits: 1 << 8)
    public static let isSummaryElement = Self(bits: 1 << 9)
    public static let updatesFrequently = Self(bits: 1 << 10)
    public static let startsMediaSession = Self(bits: 1 << 11)
    public static let allowsDirectInteraction = Self(bits: 1 << 12)
    public static let causesPageTurn = Self(bits: 1 << 13)
    public static let isModal = Self(bits: 1 << 14)
    public static let isToggle = Self(bits: 1 << 15)
    public static let isTabBar = Self(bits: 1 << 16)

    public func union(_ other: Self) -> Self { Self(bits: bits | other.bits) }
    public mutating func formUnion(_ other: Self) { bits |= other.bits }
    public func intersection(_ other: Self) -> Self { Self(bits: bits & other.bits) }
    public mutating func formIntersection(_ other: Self) { bits &= other.bits }
    public func symmetricDifference(_ other: Self) -> Self { Self(bits: bits ^ other.bits) }
    public mutating func formSymmetricDifference(_ other: Self) { bits ^= other.bits }
    public func contains(_ member: Self) -> Bool { bits & member.bits == member.bits }
    public mutating func insert(_ newMember: Self) -> (inserted: Bool, memberAfterInsert: Self) {
        let inserted = !contains(newMember)
        formUnion(newMember)
        return (inserted, newMember)
    }
    public mutating func remove(_ member: Self) -> Self? {
        guard bits & member.bits != 0 else { return nil }
        bits &= ~member.bits
        return self
    }
    public mutating func update(with newMember: Self) -> Self? {
        if bits & newMember.bits != 0 { return self }
        formUnion(newMember)
        return nil
    }
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.bits == rhs.bits }
}

public extension View {
    func accessibilityAddTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().adding(traits))
    }
    func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().removing(traits))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    func accessibilityAddTraits(_ traits: AccessibilityTraits) -> Self {
        Self(content: content, modifier: modifier.adding(traits))
    }
    func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> Self {
        Self(content: content, modifier: modifier.removing(traits))
    }
}

public extension View {
    nonisolated func accessibilityFocused(_ condition: AccessibilityFocusState<Bool>.Binding) -> some View {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().focusing(condition))
    }

    // The element has focus while the binding holds value; focusing it stores value.
    nonisolated func accessibilityFocused<Value: Hashable>(_ binding: AccessibilityFocusState<Value>.Binding, equals value: Value) -> some View {
        let condition = AccessibilityFocusState<Bool>.Binding(SwiftUI.Binding(get: { binding.wrappedValue == value },
                                                                              set: { if $0 { binding.wrappedValue = value } }))
        return ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().focusing(condition))
    }
}

public extension View {
    nonisolated func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().adjusting(handler))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> Self {
        Self(content: content, modifier: modifier.adjusting(handler))
    }
}

public extension View {
    nonisolated func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().scrolling(handler))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> Self {
        Self(content: content, modifier: modifier.scrolling(handler))
    }
}

public extension View {
    nonisolated func accessibility(hidden: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().hiding(hidden))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated func accessibility(hidden: Bool) -> Self {
        Self(content: content, modifier: modifier.hiding(hidden))
    }
}

private protocol NativeAccessibilityActionSource {
    func nativeAccessibilityActions() -> [NSAccessibilityCustomAction]
}

extension Button: NativeAccessibilityActionSource where Label == Text {
    fileprivate func nativeAccessibilityActions() -> [NSAccessibilityCustomAction] {
        [NSAccessibilityCustomAction(name: label.content) { action(); return true }]
    }
}

extension ModifiedContent: NativeAccessibilityActionSource where Content: View, Modifier == AccessibilityAttachmentModifier {
    fileprivate func nativeAccessibilityActions() -> [NSAccessibilityCustomAction] {
        modifier.namedActionStorage.actions.map { entry in
            NSAccessibilityCustomAction(name: entry.name.content) { entry.handler(); return true }
        }
    }
}

extension AccessibilityAttachmentModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        guard !namedActionStorage.actions.isEmpty else { return content }
        return NativeAccessibilityActionsContent(content: content, actions: ModifiedContent(content: EmptyView(), modifier: self))
    }
}

public extension View {
    nonisolated func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().addingNamedAction(name, handler: handler))
    }
    nonisolated func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityAction(named: Text(nameKey), handler)
    }
    @_disfavoredOverload nonisolated func accessibilityAction<S: StringProtocol>(named name: S, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityAction(named: Text(verbatim: String(name)), handler)
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> Self {
        Self(content: content, modifier: modifier.addingNamedAction(name, handler: handler))
    }
    nonisolated func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> Self {
        accessibilityAction(named: Text(nameKey), handler)
    }
    @_disfavoredOverload nonisolated func accessibilityAction<S: StringProtocol>(named name: S, _ handler: @escaping () -> Void) -> Self {
        accessibilityAction(named: Text(verbatim: String(name)), handler)
    }
}

private struct NativeAccessibilityActionsModifier<Actions: View>: ViewModifier, HostedViewModifier {
    let actions: Actions
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
    func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeAccessibilityActionsContent(content: content, actions: actions)
    }
}

private struct NativeAccessibilityActionsContent<Content: View, Actions: View>: NSViewControllerRepresentable {
    let content: Content
    let actions: Actions
    func makeNSViewController(context: Context) -> NativeAccessibilityActionsController { NativeAccessibilityActionsController() }
    func updateNSViewController(_ controller: NativeAccessibilityActionsController, context: Context) {
        controller.updateActions(content, actions: actions)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NativeAccessibilityActionsController, context: Context) -> CGSize? {
        nsViewController.measurePrimary(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeAccessibilityActionsController, coordinator: Void) { controller.removeActions() }
}

@MainActor private final class NativeAccessibilityActionsController: NativeSingleContentController {
    private weak var attachedView: NSView?
    private var previousActions: [NSAccessibilityCustomAction]?
    private var retainedActions: AnyView?
    private var cleanup: (() -> Void)?

    deinit {
        let cleanup = cleanup
        if Thread.isMainThread { cleanup?() }
        else { DispatchQueue.main.async { cleanup?() } }
    }

    func updateActions<Content: View, Actions: View>(_ content: Content, actions: Actions) {
        update(content)
        if attachedView !== view {
            cleanup?()
            attachedView = view
            previousActions = view.accessibilityCustomActions()
            let previous = previousActions
            cleanup = { [weak view] in view?.setAccessibilityCustomActions(previous) }
        }
        retainedActions = AnyView(actions)
        var rows = NativeStackRows()
        rows.append(actions)
        let generated = rows.rows.flatMap { ($0.1 as? any NativeAccessibilityActionSource)?.nativeAccessibilityActions() ?? [] }
        view.setAccessibilityCustomActions((previousActions ?? []) + generated)
    }

    func removeActions() {
        cleanup?()
        cleanup = nil
        attachedView = nil
        previousActions = nil
        retainedActions = nil
        dismantle()
    }
}

public extension View {
    nonisolated func accessibilityActions<Content: View>(_ content: () -> Content) -> some View {
        modifier(NativeAccessibilityActionsModifier(actions: content()))
    }
}

public extension View {
    nonisolated func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().respondingToUserInteraction(respondsToUserInteraction))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated func accessibilityRespondsToUserInteraction(_ respondsToUserInteraction: Bool = true) -> Self {
        Self(content: content, modifier: modifier.respondingToUserInteraction(respondsToUserInteraction))
    }
}

public extension View {
    func accessibilityHidden(_ hidden: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().hiding(hidden))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    func accessibilityHidden(_ hidden: Bool) -> Self {
        Self(content: content, modifier: modifier.hiding(hidden))
    }
}

public extension View {
    @_disfavoredOverload func accessibilityHint<Hint: StringProtocol>(_ hint: Hint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().hinting(Text(verbatim: String(hint))))
    }
    @_disfavoredOverload func accessibilityLabel<Label: StringProtocol>(_ label: Label) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().labeling(Text(verbatim: String(label))))
    }
    func accessibilityLabel(_ label: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().labeling(Text(label)))
    }
    @_disfavoredOverload func accessibilityValue<Value: StringProtocol>(_ value: Value) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().valuing(Text(verbatim: String(value))))
    }
    func accessibilityIdentifier(_ identifier: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().identifying(identifier))
    }
    func accessibility(label: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().labeling(label))
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    @_disfavoredOverload func accessibilityHint<Hint: StringProtocol>(_ hint: Hint) -> Self {
        Self(content: content, modifier: modifier.hinting(Text(verbatim: String(hint))))
    }
    @_disfavoredOverload func accessibilityLabel<Label: StringProtocol>(_ label: Label) -> Self {
        Self(content: content, modifier: modifier.labeling(Text(verbatim: String(label))))
    }
    @_disfavoredOverload func accessibilityValue<Value: StringProtocol>(_ value: Value) -> Self {
        Self(content: content, modifier: modifier.valuing(Text(verbatim: String(value))))
    }
    func accessibilityIdentifier(_ identifier: String) -> Self {
        Self(content: content, modifier: modifier.identifying(identifier))
    }
}

public struct AccessibilityActionKind: Equatable, Sendable {
    private let name: String

    public static let `default` = Self(name: "default")
    public static let escape = Self(name: "escape")
    public static let magicTap = Self(name: "magicTap")
    public static let delete = Self(name: "delete")
    public static let showMenu = Self(name: "showMenu")

    private init(name: String) { self.name = name }
    public init(named name: Text) { self.name = name.content }
}

@frozen public enum AccessibilityHeadingLevel: UInt, Sendable {
    case unspecified, h1, h2, h3, h4, h5, h6
}

// Action kinds, heading levels, input labels and sort priorities are accepted; the host does not apply them yet.
public extension View {
    func accessibilityHint(_ hint: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().hinting(hint))
    }
    func accessibilityLabel(_ label: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().labeling(label))
    }
    func accessibilityValue(_ value: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier().valuing(value))
    }
    func accessibilityValue(_ value: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(Text(value))
    }
    func accessibility(value: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(value)
    }
    func accessibility(addTraits traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityAddTraits(traits)
    }
    func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier())
    }
    func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S]) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier())
    }
    func accessibilitySortPriority(_ sortPriority: Double) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier())
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    func accessibilityHint(_ hint: Text) -> Self {
        Self(content: content, modifier: modifier.hinting(hint))
    }
    func accessibility(hint: Text) -> Self {
        accessibilityHint(hint)
    }
    func accessibility(value: Text) -> Self {
        Self(content: content, modifier: modifier.valuing(value))
    }
    func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> Self {
        self
    }
    func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> Self {
        self
    }
    func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S]) -> Self {
        self
    }
    func accessibilitySortPriority(_ sortPriority: Double) -> Self {
        self
    }
}

internal final class NativeAccessibilityLabelTextModifier: AnyTextModifier {
    let label: Text
    init(label: Text) {
        self.label = label
        super.init()
    }
}
