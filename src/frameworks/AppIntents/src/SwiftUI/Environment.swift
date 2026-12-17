// SwiftUI compatibility runtime: Environment.
import AppKit

public enum ColorScheme: UInt8 {
    case light, dark

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue == rhs.rawValue }
}

@propertyWrapper public struct Environment<Value> {
    public enum Content {
        case keyPath(KeyPath<EnvironmentValues, Value>)
        case value(Value)
    }
    private var content: Content
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) { content = .keyPath(keyPath) }
    public init(wrappedValue: Value) { content = .value(wrappedValue) }
    public var wrappedValue: Value {
        get {
            switch content {
            // A view's body runs inside its host's environment scope.
            case .keyPath(let keyPath):
                let values = Thread.isMainThread ? MainActor.assumeIsolated { NativeEnvironmentScope.current } : EnvironmentValues()
                return values[keyPath: keyPath]
            case .value(let value): return value
            }
        }
        set { content = .value(newValue) }
    }
}

public enum LayoutDirection: Hashable, Sendable { case leftToRight, rightToLeft }

public enum LayoutDirectionBehavior: Hashable, Sendable {
    case fixed
    case mirrors(in: LayoutDirection)
    public static var mirrors: Self { .mirrors(in: .rightToLeft) }
}

private final class NativeEnvironmentStorage {
    let font: Font?
    let foreground: NativeForegroundPaints?
    let openURL: OpenURLAction?
    init(font: Font?, foreground: NativeForegroundPaints? = nil, openURL: OpenURLAction? = nil) {
        self.font = font
        self.foreground = foreground
        self.openURL = openURL
    }
}

// A key for a custom environment value, read as `EnvironmentValues[Key.self]`.
public protocol EnvironmentKey {
    associatedtype Value
    static var defaultValue: Value { get }
    static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool
}

extension EnvironmentKey {
    public static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { false }
}

extension EnvironmentKey where Value: Equatable {
    public static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { lhs == rhs }
}

public struct EnvironmentValues {
    public var foregroundColor: Color? = nil
    public var isEnabled: Bool = true
    public var lineLimit: Int? = nil

    public var multilineTextAlignment: TextAlignment = .leading

    public var sizeCategory: ContentSizeCategory = .large

    public var horizontalSizeClass: UserInterfaceSizeClass? = .regular
    public var verticalSizeClass: UserInterfaceSizeClass? = .regular

    public var _buttonBorderShape: ButtonBorderShape = .automatic

    // Pomlet does not feed window key state into the environment, so views see the key state unless a
    // modifier sets another.
    public var controlActiveState: ControlActiveState = .key

    public var layoutDirection: LayoutDirection = .leftToRight

    private var storage: AnyObject? = nil
    private var seed: UInt64 = 0
    private var keyed: [ObjectIdentifier: Any] = [:]
    public init() {}

    public subscript<Key: EnvironmentKey>(key: Key.Type) -> Key.Value {
        get { keyed[ObjectIdentifier(key)].map { $0 as! Key.Value } ?? Key.defaultValue }
        set { keyed[ObjectIdentifier(key)] = newValue }
    }
    public var font: Font? {
        get { (storage as? NativeEnvironmentStorage)?.font }
        set { storage = NativeEnvironmentStorage(font: newValue, foreground: nativeForegroundPaints, openURL: (storage as? NativeEnvironmentStorage)?.openURL) }
    }
    // Without an explicit scheme, views see the application's appearance.
    private var explicitColorScheme: ColorScheme? = nil
    public var colorScheme: ColorScheme {
        get { explicitColorScheme ?? ((NSApp as NSApplication?)?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light) }
        set { explicitColorScheme = newValue }
    }
    internal var nativeAppearance: NSAppearance? {
        explicitColorScheme.flatMap { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua) }
    }
    public var accessibilityReduceMotion: Bool {
        get { false }
        set {}
    }

    public var imageScale: Image.Scale = .medium
    public var controlSize: ControlSize = .regular
    public var truncationMode: Text.TruncationMode = .tail
    public var textCase: Text.Case? = nil
    public var lineSpacing: CGFloat = 0
    public var minimumScaleFactor: CGFloat = 1
    public var contentTransition: ContentTransition = .identity

    public var accentColor: Color? = nil
    public var tint: AnyShapeStyle? = nil
    public var tintColor: Color? = nil

    public var displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 1
    public var scenePhase: ScenePhase = .active
    public var appearsActive: Bool = true
    public var colorSchemeContrast: ColorSchemeContrast { .standard }

    // Pomlet has no tab views, sheets or window scenes to dismiss, so these report no placement and
    // their actions do nothing.
    public var tabBarPlacement: TabBarPlacement? { nil }
    public var dismiss: DismissAction { DismissAction() }
    public var dismissWindow: DismissWindowAction { DismissWindowAction() }
}

public enum ControlSize: Hashable, CaseIterable, Sendable {
    case mini, small, regular, large, extraLarge
}

public enum ScenePhase: Comparable, Hashable, Sendable {
    case background, inactive, active
}

public enum ColorSchemeContrast: Hashable, CaseIterable, Sendable {
    case standard, increased
}

public struct DismissAction: Sendable {
    @MainActor public func callAsFunction() {}
}

public struct DismissWindowAction: Sendable {
    @MainActor public func callAsFunction() {}
}

// Whether the window holding a control is key, active but not key, or inactive.
public enum ControlActiveState: Equatable, CaseIterable, Sendable {
    case key, active, inactive
}

public enum UserInterfaceSizeClass: Hashable, Sendable {
    case compact, regular

    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.compact, .compact), (.regular, .regular): return true
        default: return false
        }
    }
}

public protocol _GraphInputsModifier {
    static func _makeInputs(modifier: _GraphValue<Self>, inputs: inout _GraphInputs)
}

// These graph hooks provide SDK-compatible witnesses. The native renderer unwraps
// these modifiers; graph input changes and their visual effects remain pending.
@frozen public struct _EnvironmentKeyWritingModifier<Value>: ViewModifier, _GraphInputsModifier {
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var value: Value

    public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, value: Value) {
        self.keyPath = keyPath
        self.value = value
    }

    public static func _makeInputs(modifier: _GraphValue<Self>, inputs: inout _GraphInputs) {}
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func font(_ font: Font?) -> some View { environment(\.font, font) }

    nonisolated func environment<Value>(_ keyPath: WritableKeyPath<EnvironmentValues, Value>, _ value: Value) -> some View {
        modifier(_EnvironmentKeyWritingModifier(keyPath: keyPath, value: value))
    }

    nonisolated func transformEnvironment<Value>(_ keyPath: WritableKeyPath<EnvironmentValues, Value>,
                                                 transform: @escaping (inout Value) -> Void) -> some View {
        modifier(_EnvironmentKeyTransformModifier(keyPath: keyPath, transform: transform))
    }

    // An enclosing disabled(true) wins over a nested disabled(false), so the flag only ever clears isEnabled.
    nonisolated func disabled(_ disabled: Bool) -> some View {
        modifier(_EnvironmentKeyTransformModifier(keyPath: \.isEnabled) { $0 = $0 && !disabled })
    }
}

extension NSControl {
    // Native controls follow the environment's isEnabled, which disabled(_:) clears.
    func applyEnabled(of environment: EnvironmentValues) {
        if isEnabled != environment.isEnabled { isEnabled = environment.isEnabled }
    }
}

extension _EnvironmentKeyWritingModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        nativeEnvironmentContent(content, writes: keyPath) { [keyPath, value] in $0[keyPath: keyPath] = value }
    }
}

extension _EnvironmentKeyTransformModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        nativeEnvironmentContent(content, writes: keyPath) { [keyPath, transform] in transform(&$0[keyPath: keyPath]) }
    }
}

private func nativeEnvironmentContent<Content: View>(_ content: Content, writes keyPath: AnyKeyPath,
                                                      _ write: @escaping (inout EnvironmentValues) -> Void) -> any View {
    keyPath == \EnvironmentValues.colorScheme
        ? NativeColorSchemeContent(content: content, write: write)
        : NativeEnvironmentWritingContent(content: content, write: write)
}

private struct NativeEnvironmentWritingContent<Content: View>: NativeTransparentContent {
    let content: Content
    let write: (inout EnvironmentValues) -> Void

    func makeNSViewController(context: Context) -> NativeSingleContentController { NativeSingleContentController() }

    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        var environment = context.environment
        write(&environment)
        NativeEnvironmentScope.withValue(environment) { controller.update(content) }
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: Void) {
        controller.dismantle()
    }
}

// Native views draw in their view's appearance, so a written color scheme
// becomes the appearance of a container around the content, which resolves AppKit's dynamic colors.
private struct NativeColorSchemeContent<Content: View>: NativeTransparentContent {
    let content: Content
    let write: (inout EnvironmentValues) -> Void

    func makeNSViewController(context: Context) -> NativeLayersController { NativeLayersController() }

    func updateNSViewController(_ controller: NativeLayersController, context: Context) {
        var environment = context.environment
        write(&environment)
        let appearance = environment.nativeAppearance
        if controller.view.appearance != appearance { controller.view.appearance = appearance }
        NativeEnvironmentScope.withValue(environment) {
            controller.update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        }
    }

    static func dismantleNSViewController(_ controller: NativeLayersController, coordinator: Void) { controller.removeLayers() }
}

@frozen public struct _EnvironmentKeyTransformModifier<Value>: ViewModifier, _GraphInputsModifier {
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var transform: (inout Value) -> Void

    public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, transform: @escaping (inout Value) -> Void) {
        self.keyPath = keyPath
        self.transform = transform
    }

    public static func _makeInputs(modifier: _GraphValue<Self>, inputs: inout _GraphInputs) {}
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public enum DynamicTypeSize: Hashable, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge
    case accessibility1, accessibility2, accessibility3, accessibility4, accessibility5

    private var ordinal: Int { Self.allCases.firstIndex(of: self)! }
    public var isAccessibilitySize: Bool { ordinal >= 7 }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.ordinal < rhs.ordinal }
}

public extension EnvironmentValues {
    var dynamicTypeSize: DynamicTypeSize {
        get {
            switch sizeCategory {
            case .extraSmall: return .xSmall
            case .small: return .small
            case .medium: return .medium
            case .large: return .large
            case .extraLarge: return .xLarge
            case .extraExtraLarge: return .xxLarge
            case .extraExtraExtraLarge: return .xxxLarge
            case .accessibilityMedium: return .accessibility1
            case .accessibilityLarge: return .accessibility2
            case .accessibilityExtraLarge: return .accessibility3
            case .accessibilityExtraExtraLarge: return .accessibility4
            case .accessibilityExtraExtraExtraLarge: return .accessibility5
            }
        }
        set {
            switch newValue {
            case .xSmall: sizeCategory = .extraSmall
            case .small: sizeCategory = .small
            case .medium: sizeCategory = .medium
            case .large: sizeCategory = .large
            case .xLarge: sizeCategory = .extraLarge
            case .xxLarge: sizeCategory = .extraExtraLarge
            case .xxxLarge: sizeCategory = .extraExtraExtraLarge
            case .accessibility1: sizeCategory = .accessibilityMedium
            case .accessibility2: sizeCategory = .accessibilityLarge
            case .accessibility3: sizeCategory = .accessibilityExtraLarge
            case .accessibility4: sizeCategory = .accessibilityExtraExtraLarge
            case .accessibility5: sizeCategory = .accessibilityExtraExtraExtraLarge
            }
        }
    }
}

public extension View {
    nonisolated func dynamicTypeSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == DynamicTypeSize {
        let included = DynamicTypeSize.allCases.filter { range.contains($0) }
        let lower = included.first ?? .xSmall
        let upper = included.last ?? .xSmall
        return modifier(_EnvironmentKeyTransformModifier(keyPath: \.dynamicTypeSize) { value in
            value = min(max(value, lower), upper)
        })
    }
}

public enum ContentSizeCategory: Hashable, CaseIterable, Sendable {
    case extraSmall
    case small
    case medium
    case large
    case extraLarge
    case extraExtraLarge
    case extraExtraExtraLarge
    case accessibilityMedium
    case accessibilityLarge
    case accessibilityExtraLarge
    case accessibilityExtraExtraLarge
    case accessibilityExtraExtraExtraLarge

    private var ordinal: Int {
        switch self {
        case .extraSmall: return 0
        case .small: return 1
        case .medium: return 2
        case .large: return 3
        case .extraLarge: return 4
        case .extraExtraLarge: return 5
        case .extraExtraExtraLarge: return 6
        case .accessibilityMedium: return 7
        case .accessibilityLarge: return 8
        case .accessibilityExtraLarge: return 9
        case .accessibilityExtraExtraLarge: return 10
        case .accessibilityExtraExtraExtraLarge: return 11
        }
    }

    public var isAccessibilityCategory: Bool { ordinal >= 7 }
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.ordinal == rhs.ordinal }
    public func hash(into hasher: inout Hasher) { hasher.combine(ordinal) }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.ordinal < rhs.ordinal }
    public static func <= (lhs: Self, rhs: Self) -> Bool { !(rhs < lhs) }
    public static func > (lhs: Self, rhs: Self) -> Bool { rhs < lhs }
    public static func >= (lhs: Self, rhs: Self) -> Bool { !(lhs < rhs) }
}

@MainActor public struct OpenURLAction {
    public struct Result: Sendable {
        fileprivate enum Disposition: Sendable {
            case handled
            case discarded
            case system(URL?)
        }
        fileprivate let disposition: Disposition

        public static let handled = Self(disposition: .handled)
        public static let discarded = Self(disposition: .discarded)
        public static let systemAction = Self(disposition: .system(nil))
        public static func systemAction(_ url: URL) -> Self { Self(disposition: .system(url)) }
    }

    private let handler: (URL) -> Result

    public init(handler: @escaping (URL) -> Result) { self.handler = handler }

    public func callAsFunction(_ url: URL) {
        callAsFunction(url, completion: { _ in })
    }

    public func callAsFunction(_ url: URL, completion: @escaping (Bool) -> Void) {
        switch handler(url).disposition {
        case .handled: completion(true)
        case .discarded: completion(false)
        case .system(let replacement): completion(NSWorkspace.shared.open(replacement ?? url))
        }
    }
}

public extension EnvironmentValues {
    @MainActor var openURL: OpenURLAction {
        get {
            (storage as? NativeEnvironmentStorage)?.openURL
                ?? OpenURLAction(handler: { _ in .systemAction })
        }
        set { storage = NativeEnvironmentStorage(font: font, foreground: nativeForegroundPaints, openURL: newValue) }
    }
}

@MainActor internal final class NativeEnvironmentSnapshot {
    var value: EnvironmentValues
    init(_ value: EnvironmentValues) { self.value = value }
}

private var nativeEnvironmentSnapshotKey: UInt8 = 0

@MainActor internal enum NativeEnvironmentScope {
    private(set) static var current = EnvironmentValues()
    private static var depth = 0
    static var isActive: Bool { depth > 0 }

    static func withValue<T>(_ environment: EnvironmentValues, _ body: () throws -> T) rethrows -> T {
        let previous = current
        current = environment
        depth += 1
        defer { depth -= 1; current = previous }
        return try body()
    }
    static func bind(_ snapshot: NativeEnvironmentSnapshot, to controller: NSViewController) {
        objc_setAssociatedObject(controller, &nativeEnvironmentSnapshotKey, snapshot, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
    static func withController<T>(_ controller: NSViewController, _ body: () throws -> T) rethrows -> T {
        let snapshot = objc_getAssociatedObject(controller, &nativeEnvironmentSnapshotKey) as? NativeEnvironmentSnapshot
        let value = isActive ? current : snapshot?.value ?? current
        return try withValue(value, body)
    }
}

internal final class NativeForegroundPaints {
    let levels: [NativeShapePaint]
    let palette: [NativeShapePaint]
    let sourceColors: [NSColor]

    var primary: NativeShapePaint { levels[0] }
    init(primary: NativeShapePaint, secondary: NativeShapePaint) {
        levels = [primary, secondary]
        palette = levels
        sourceColors = primary.sourceColors + secondary.sourceColors
    }
    init(primary: NativeShapePaint, secondary: NativeShapePaint, sourceColors: [NSColor]) {
        levels = [primary, secondary]
        palette = levels
        self.sourceColors = sourceColors + primary.sourceColors + secondary.sourceColors
    }
    init(single: NativeShapePaint) {
        sourceColors = single.sourceColors
        levels = [single, single.attenuated(by: 0.5), single.attenuated(by: 0.25), single.attenuated(by: 0.18)]
        palette = [single]
    }
    init(single: NativeShapePaint, sourceColors: [NSColor]) {
        self.sourceColors = sourceColors + single.sourceColors
        levels = [single, single.attenuated(by: 0.5), single.attenuated(by: 0.25), single.attenuated(by: 0.18)]
        palette = [single]
    }
    init(levels: [NativeShapePaint]) {
        self.levels = levels
        palette = Array(levels.prefix(1))
        sourceColors = levels.flatMap { $0.sourceColors }
    }
    init(levels: [NativeShapePaint], sourceColors: [NSColor]) {
        self.levels = levels
        palette = Array(levels.prefix(1))
        self.sourceColors = sourceColors
    }
    func at(_ level: UInt32) -> NativeShapePaint { levels[min(Int(level), levels.count - 1)] }
}

internal extension EnvironmentValues {
    var nativeForegroundPaints: NativeForegroundPaints? {
        get { (storage as? NativeEnvironmentStorage)?.foreground }
        set { storage = NativeEnvironmentStorage(font: font, foreground: newValue, openURL: (storage as? NativeEnvironmentStorage)?.openURL) }
    }
}
