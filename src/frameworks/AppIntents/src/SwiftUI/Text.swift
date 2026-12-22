// SwiftUI compatibility runtime: Text.
import AppKit
import CoreText

@frozen public enum TextAlignment: Hashable, CaseIterable { case leading, center, trailing }

@_objcRuntimeName(PomletSwiftUIFontBox) public final class AnyFontBox {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    let nativeFont: NSFont?
    let weightOverride: Bool
    init(size: CGFloat, weight: Font.Weight, design: Font.Design, nativeFont: NSFont? = nil, weightOverride: Bool = false) {
        self.size = size
        self.weight = weight
        self.design = design
        self.nativeFont = nativeFont
        self.weightOverride = weightOverride
    }
}

@frozen public struct Font: Hashable {
    public var provider: AnyFontBox
    private init(provider: AnyFontBox) { self.provider = provider }
    @frozen public struct Weight: Hashable {
        public var value: CGFloat
        public static let ultraLight = Self(value: -0.8)
        public static let thin = Self(value: -0.6)
        public static let light = Self(value: -0.4)
        public static let regular = Self(value: 0)
        public static let medium = Self(value: 0.23)
        public static let semibold = Self(value: 0.3)
        public static let bold = Self(value: 0.4)
        public static let heavy = Self(value: 0.56)
        public static let black = Self(value: 0.62)
    }
    public enum Design: Hashable { case `default`, serif, rounded, monospaced }
    public enum TextStyle: CaseIterable, Hashable {
        case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2

        // macOS has no Dynamic Type, so each style has one size.
        var size: CGFloat {
            switch self {
            case .largeTitle: 26
            case .title: 22
            case .title2: 17
            case .title3: 15
            case .headline, .body: 13
            case .callout: 12
            case .subheadline: 11
            case .footnote, .caption, .caption2: 10
            }
        }

        var weight: Weight {
            switch self {
            case .headline: .bold
            case .caption2: .medium
            default: .regular
            }
        }
    }
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font {
        Font(provider: AnyFontBox(size: size, weight: weight ?? .regular, design: design ?? .default))
    }
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        .system(size: style.size, weight: weight ?? style.weight, design: design)
    }
    public static func custom(_ name: String, size: CGFloat) -> Font {
        Font(provider: AnyFontBox(size: size, weight: .regular, design: .default, nativeFont: NSFont(name: name, size: size)))
    }
    public static func custom(_ name: String, size: CGFloat, relativeTo textStyle: TextStyle) -> Font {
        .custom(name, size: size)
    }
    public static func custom(_ name: String, fixedSize: CGFloat) -> Font {
        .custom(name, size: fixedSize)
    }
    public static var largeTitle: Font { .system(.largeTitle) }
    public static var title: Font { .system(.title) }
    public static var title2: Font { .system(.title2) }
    public static var title3: Font { .system(.title3) }
    public static var headline: Font { .system(.headline) }
    public static var subheadline: Font { .system(.subheadline) }
    public static var body: Font { .system(.body) }
    public static var callout: Font { .system(.callout) }
    public static var footnote: Font { .system(.footnote) }
    public static var caption: Font { .system(.caption) }
    public static var caption2: Font { .system(.caption2) }
    public init(_ font: CTFont) {
        let nativeFont = unsafeBitCast(font, to: NSFont.self)
        provider = AnyFontBox(size: nativeFont.pointSize, weight: .regular, design: .default, nativeFont: nativeFont)
    }
    public func weight(_ weight: Weight) -> Font {
        Font(provider: AnyFontBox(size: provider.size, weight: weight, design: provider.design, nativeFont: provider.nativeFont, weightOverride: true))
    }
    public func bold() -> Font { weight(.bold) }
    public func italic() -> Font {
        native(NSFontManager.shared.convert(resolvedFont, toHaveTrait: .italicFontMask))
    }
    public func monospaced() -> Font {
        native(provider.nativeFont.map { NSFontManager.shared.convert($0, toHaveTrait: .fixedPitchFontMask) }
            ?? NSFont.monospacedSystemFont(ofSize: provider.size, weight: provider.weight.value))
    }
    public func monospacedDigit() -> Font {
        provider.nativeFont == nil ? native(NSFont.monospacedDigitSystemFont(ofSize: provider.size, weight: provider.weight.value)) : self
    }

    var resolvedFont: NSFont {
        provider.nativeFont ?? NSFont.systemFont(ofSize: provider.size, weight: provider.weight.value)
    }

    private func native(_ font: NSFont) -> Font {
        Font(provider: AnyFontBox(size: font.pointSize, weight: provider.weight, design: provider.design, nativeFont: font, weightOverride: provider.weightOverride))
    }
    public static func == (lhs: Font, rhs: Font) -> Bool {
        lhs.provider.size == rhs.provider.size && lhs.provider.weight == rhs.provider.weight && lhs.provider.design == rhs.provider.design && lhs.provider.nativeFont?.fontName == rhs.provider.nativeFont?.fontName && lhs.provider.weightOverride == rhs.provider.weightOverride
    }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(provider.size)
        hasher.combine(provider.weight)
        hasher.combine(provider.design)
        hasher.combine(provider.nativeFont?.fontName)
        hasher.combine(provider.weightOverride)
    }
}

// macOS has no Dynamic Type, so a scaled metric keeps its base value.
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    public let wrappedValue: Value

    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle) { self.wrappedValue = wrappedValue }
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}

@frozen public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation {
    @usableFromInline internal var key: String
    @usableFromInline internal var hasFormatting: Bool = false
    private var arguments: [FormatArgument]

    @usableFromInline internal struct FormatArgument: Equatable {
        let value: String

        @usableFromInline static func == (lhs: FormatArgument, rhs: FormatArgument) -> Bool {
            lhs.value == rhs.value
        }
    }

    public init(_ value: String) {
        key = value
        arguments = []
    }

    public init(stringLiteral value: String) { self.init(value) }

    public init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        hasFormatting = true
        arguments = stringInterpolation.arguments
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        fileprivate var key: String
        fileprivate var arguments: [FormatArgument]

        public init(literalCapacity: Int, interpolationCount: Int) {
            key = ""
            key.reserveCapacity(literalCapacity)
            arguments = []
            arguments.reserveCapacity(interpolationCount)
        }

        public mutating func appendLiteral(_ literal: String) {
            key += literal.replacingOccurrences(of: "%", with: "%%")
        }

        public mutating func appendInterpolation(_ string: String) {
            key += "%@"
            arguments.append(FormatArgument(value: string))
        }

        public mutating func appendInterpolation(_ substring: Substring) {
            appendInterpolation(String(substring))
        }

        public mutating func appendInterpolation(_ text: Text) {
            appendInterpolation(text.content)
        }
    }

    fileprivate func resolve(tableName: String?, bundle: Bundle?) -> String {
        let localized = (bundle ?? .main).localizedString(forKey: key, value: nil, table: tableName)
        guard hasFormatting else { return localized }
        return String(format: localized, arguments: arguments.map { $0.value as CVarArg })
    }
}

@_objcRuntimeName(PomletSwiftUITextStorage) public class AnyTextStorage {
    public let content: String
    public init(_ content: String) { self.content = content }
}

// Retain the complete value and its runs while the native text renderer displays characters.
private final class AttributedTextStorage: AnyTextStorage {
    let attributedContent: Foundation.AttributedString

    init(_ content: Foundation.AttributedString) {
        attributedContent = content
        super.init(String(content.characters))
    }
}

@_objcRuntimeName(PomletSwiftUITextModifier) public class AnyTextModifier {}

@frozen public struct Text: Equatable, View {
    @frozen public enum Storage {
        case verbatim(String)
        case anyTextStorage(AnyTextStorage)
    }
    @frozen public enum Modifier {
        case color(Color?)
        case font(Font?)
        case italic
        case weight(Font.Weight?)
        case kerning(CGFloat)
        case tracking(CGFloat)
        case baseline(CGFloat)
        case rounded
        case anyTextModifier(AnyTextModifier)
    }
    public var storage: Storage
    public var modifiers: [Modifier] = []
    public init(verbatim content: String) { storage = .verbatim(content) }
    @_disfavoredOverload public init(_ attributedContent: Foundation.AttributedString) {
        storage = .anyTextStorage(AttributedTextStorage(attributedContent))
    }
    @_disfavoredOverload public init<Content: StringProtocol>(_ content: Content) { self.init(verbatim: String(content)) }
    public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {
        self.init(verbatim: key.resolve(tableName: tableName, bundle: bundle))
    }
    public var body: Never { fatalError() }
    public var content: String {
        switch storage {
        case .verbatim(let value): return value
        case .anyTextStorage(let value): return value.content
        }
    }
    public func font(_ font: Font?) -> Text {
        var text = self
        text.modifiers.append(.font(font))
        return text
    }
    public func foregroundColor(_ color: Color?) -> Text {
        var text = self
        text.modifiers.append(.color(color))
        return text
    }
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text {
        var text = self
        text.modifiers.append(.anyTextModifier(NativeTextStyleModifier(style)))
        return text
    }
    public func tracking(_ tracking: CGFloat) -> Text {
        var text = self
        text.modifiers.append(.tracking(tracking))
        return text
    }
    public func fontWeight(_ weight: Font.Weight?) -> Text {
        var text = self
        text.modifiers.append(.weight(weight))
        return text
    }
    public func bold() -> Text { fontWeight(.bold) }

    public func monospacedDigit() -> Text {
        var text = self
        text.modifiers.append(.anyTextModifier(NativeMonospacedDigitModifier()))
        return text
    }
    public static func == (lhs: Text, rhs: Text) -> Bool {
        guard lhs.content == rhs.content, lhs.modifiers.count == rhs.modifiers.count else { return false }
        let leftRich: AttributedTextStorage?
        let rightRich: AttributedTextStorage?
        if case .anyTextStorage(let storage) = lhs.storage { leftRich = storage as? AttributedTextStorage } else { leftRich = nil }
        if case .anyTextStorage(let storage) = rhs.storage { rightRich = storage as? AttributedTextStorage } else { rightRich = nil }
        switch (leftRich, rightRich) {
        case (.some(let left), .some(let right)):
            if left.attributedContent != right.attributedContent { return false }
        case (.none, .none): break
        default: return false
        }
        for (left, right) in zip(lhs.modifiers, rhs.modifiers) {
            switch (left, right) {
            case (.font(let a), .font(let b)): if a != b { return false }
            case (.weight(let a), .weight(let b)): if a != b { return false }
            case (.color(let a), .color(let b)):
                switch (a, b) {
                case (.none, .none): break
                case (.some(let a), .some(let b)):
                    if a.storage.colorSpace != b.storage.colorSpace || a.storage.red != b.storage.red || a.storage.green != b.storage.green || a.storage.blue != b.storage.blue || a.storage.opacity != b.storage.opacity { return false }
                default: return false
                }
            case (.italic, .italic), (.rounded, .rounded): break
            case (.kerning(let a), .kerning(let b)), (.tracking(let a), .tracking(let b)), (.baseline(let a), .baseline(let b)): if a != b { return false }
            case (.anyTextModifier(let a), .anyTextModifier(let b)): if a !== b { return false }
            default: return false
            }
        }
        return true
    }
}

private struct NativeTextContent: NSViewControllerRepresentable {
    let text: Text
    func makeNSViewController(context: Context) -> NativeTextController { NativeTextController() }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeTextController, context: Context) -> CGSize? {
        NativeMeasurementScope.measure(controller, proposal) {
            if proposal.width == 0 && proposal.height == 0 { return .zero }

            let field = controller.view as! NSTextField
            guard let font = field.font else { return nil }

            let value = field.attributedStringValue
            if controller.measuredFont?.isEqual(font) != true || controller.measuredValue?.isEqual(to: value) != true {
                controller.measuredFont = font
                controller.measuredValue = value
                controller.measurements.removeAll(keepingCapacity: true)
            }
            let key = NativeTextController.MeasurementKey(proposal)
            if let size = controller.measurements[key] { return size }
            let size = Self.measure(field, proposal: proposal)
            if controller.measurements.count >= 16 { controller.measurements.removeAll(keepingCapacity: true) }
            controller.measurements[key] = size
            return size
        }
    }

    // The field draws its text inset within its bounds, so the cell measures it: measuring the bare text gave a width
    // the inset made too narrow, and the last word wrapped onto a line the frame had no room for.
    private static func measure(_ field: NSTextField, proposal: ProposedViewSize) -> CGSize {
        guard let cell = field.cell as? NSCell else { return .zero }

        let unbounded: CGFloat = 100_000
        let proposedWidth = proposal.width.flatMap { Double($0).isFinite ? max(0, $0) : nil }
        let size = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: proposedWidth ?? unbounded, height: unbounded))
        if field.attributedStringValue.length == 0 { return CGSize(width: 0, height: ceil(size.height)) }

        return CGSize(width: proposedWidth.map { min($0, ceil(size.width)) } ?? ceil(size.width), height: ceil(size.height))
    }

    func updateNSViewController(_ controller: NativeTextController, context: Context) {
        let field = controller.view as! NSTextField
        var color = context.environment.nativeForegroundPaints?.primary.solidColor
            ?? context.environment.foregroundColor?.storage.renderColor ?? .textColor
        let environmentFont = context.environment.font?.provider
        var size = environmentFont?.size ?? Font.body.provider.size
        var weight = environmentFont?.weight ?? Font.Weight.regular
        var nativeFont = environmentFont?.nativeFont
        var weightOverride = environmentFont?.weightOverride ?? false
        var tracking: CGFloat = 0
        var monospacedDigits = false
        for modifier in text.modifiers {
            switch modifier {
            case .font(let font):
                if let font {
                    size = font.provider.size
                    weight = font.provider.weight
                    nativeFont = font.provider.nativeFont
                    weightOverride = font.provider.weightOverride
                } else {
                    size = Font.body.provider.size
                    weight = .regular
                    nativeFont = nil
                    weightOverride = false
                }
            case .weight(let value): if let value { weight = value; weightOverride = true }
            case .tracking(let value): tracking = value
            case .color(let value):
                color = value?.storage.renderColor ?? .textColor
            case .anyTextModifier(let modifier as NativeTextStyleModifier):
                color = modifier.color(context.environment)
            case .anyTextModifier(is NativeMonospacedDigitModifier): monospacedDigits = true
            default: break
            }
        }
        let font: NSFont
        if let nativeFont {
            if weightOverride {
                font = weight.value >= Font.Weight.semibold.value ? NSFontManager.shared.convert(nativeFont, toHaveTrait: .boldFontMask) : NSFontManager.shared.convert(nativeFont, toNotHaveTrait: .boldFontMask)
            } else { font = nativeFont }
        } else if monospacedDigits {
            font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight.value >= Font.Weight.semibold.value ? 0.4 : 0)
        } else {
            font = weight.value >= Font.Weight.semibold.value ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        }

        if field.font?.isEqual(font) != true { field.font = font }
        if field.textColor?.isEqual(color) != true { field.textColor = color }

        if tracking != 0 && Double(tracking).isFinite {
            let value = NSAttributedString(
                string: text.content,
                attributes: [.font: font, .foregroundColor: color, .kern: Double(tracking)])
            if !field.attributedStringValue.isEqual(to: value) { field.attributedStringValue = value }
        } else if field.stringValue != text.content || field.objectValue is NSAttributedString {
            // A plain assignment also removes attributes from previous tracking.
            field.stringValue = text.content
        }

        if let field = field as? NativeTextField {
            field.links = Self.links(in: text)
            field.openURL = field.links.isEmpty ? nil : context.environment.openURL
        }
    }

    // Link runs of attributed text, as UTF-16 ranges of the characters the field displays.
    private static func links(in text: Text) -> [NativeTextField.Link] {
        guard case .anyTextStorage(let storage as AttributedTextStorage) = text.storage else { return [] }

        let content = storage.attributedContent
        return content.runs.compactMap { run in
            guard let url = run.link else { return nil }

            let start = String(content.characters[content.startIndex..<run.range.lowerBound]).utf16.count
            let length = String(content.characters[run.range]).utf16.count
            return NativeTextField.Link(range: NSRange(location: start, length: length), url: url)
        }
    }
}

// Opens a link of attributed text through the environment's OpenURLAction when a click
// presses and releases on it, as SwiftUI's Text does.
@MainActor private final class NativeTextField: NSTextField {
    struct Link {
        let range: NSRange
        let url: URL
    }

    var links: [Link] = []
    var openURL: OpenURLAction?

    override func mouseDown(with event: NSEvent) {
        guard let openURL, let pressed = link(at: event) else { return super.mouseDown(with: event) }

        guard let release = window?.nextEvent(matchingMask: Int(NSEvent.EventTypeMask.leftMouseUp.rawValue)),
              link(at: release)?.range == pressed.range else { return }
        openURL(pressed.url)
    }

    private func link(at event: NSEvent) -> Link? {
        guard let cell = cell as? NSCell else { return nil }

        // The cell lays its text out from the top of its title rect without line padding.
        let rect = cell.titleRect(forBounds: bounds)
        let point = convert(event.locationInWindow, from: nil)
        let local = NSPoint(x: point.x - rect.minX, y: point.y - rect.minY)

        let storage = NSTextStorage(attributedString: attributedStringValue)
        let layout = NSLayoutManager()
        let container = NSTextContainer(containerSize: NSSize(width: rect.width, height: 100_000))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)

        let glyph = layout.glyphIndex(for: local, in: container)
        guard glyph < layout.numberOfGlyphs(),
              layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(local) else { return nil }

        let index = layout.characterIndexForGlyph(at: glyph)
        return links.first { NSLocationInRange(index, $0.range) }
    }
}

@MainActor private final class NativeTextController: NSViewController {
    struct MeasurementKey: Hashable {
        let width: UInt64?
        let height: UInt64?

        init(_ proposal: ProposedViewSize) {
            width = proposal.width.map { Double($0).bitPattern }
            height = proposal.height.map { Double($0).bitPattern }
        }
    }

    // The sizes of the field's text by proposal, while its text and font stay the same.
    // A timeline renders its content again on every frame, and laying the same text out each time was most
    // of the cost of an animated view.
    var measuredValue: NSAttributedString?
    var measuredFont: NSFont?
    var measurements: [MeasurementKey: CGSize] = [:]

    override func loadView() {
        let field = NativeTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.isEditable = false
        field.isSelectable = false
        field.isBordered = false
        field.drawsBackground = false
        (field.cell as? NSCell)?.wraps = true
        view = field
    }
}

extension Text: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeTextContent(text: self)] }
}

private struct NativeInteractiveDismissModifier: ViewModifier {
    let isDisabled: Bool
    func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View {
        ModifiedContent(content: self, modifier: AccessibilityAttachmentModifier(children: children))
    }

    func interactiveDismissDisabled(_ isDisabled: Bool = true) -> some View {
        ModifiedContent(content: self, modifier: NativeInteractiveDismissModifier(isDisabled: isDisabled))
    }

    func bold(_ isActive: Bool = true) -> some View {
        fontWeight(isActive ? .bold : nil)
    }

    // A nil weight leaves the inherited font unchanged.
    func fontWeight(_ weight: Font.Weight?) -> some View {
        transformEnvironment(\.font) { font in
            if let weight { font = (font ?? .body).weight(weight) }
        }
    }
}

public extension Text {
    @_disfavoredOverload func accessibilityLabel<Label: StringProtocol>(_ label: Label) -> Text {
        var result = self
        result.modifiers.append(.anyTextModifier(NativeAccessibilityLabelTextModifier(label: Text(verbatim: String(label)))))
        return result
    }
}

public extension Text {
    enum Case: Hashable, Sendable {
        case uppercase, lowercase
    }

    enum TruncationMode: Hashable, Sendable {
        case head, tail, middle
    }
}

public extension Text {
    struct LineStyle: Hashable, Sendable {
        public struct Pattern: Sendable {
            fileprivate let value: UInt8
            public static let solid = Self(value: 0)
            public static let dot = Self(value: 1)
            public static let dash = Self(value: 2)
            public static let dashDot = Self(value: 3)
            public static let dashDotDot = Self(value: 4)
        }

        private let pattern: Pattern
        private let color: Color?

        public init(pattern: Pattern = .solid, color: Color? = nil) {
            self.pattern = pattern
            self.color = color
        }

        public static let single = Self()

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.pattern.value == rhs.pattern.value && lhs.color == rhs.color
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(pattern.value)
            hasher.combine(color)
        }
    }

    func underline(_ isActive: Bool = true, color: Color? = nil) -> Text {
        var result = self
        result.modifiers.append(.anyTextModifier(NativeTextLineModifier(underline: true, style: isActive ? LineStyle(color: color) : nil)))
        return result
    }

    func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> Text {
        var result = self
        result.modifiers.append(.anyTextModifier(NativeTextLineModifier(underline: false, style: isActive ? LineStyle(color: color) : nil)))
        return result
    }
}

// Text.foregroundStyle resolves its style in the environment the text renders in.
private final class NativeTextStyleModifier: AnyTextModifier {
    let color: (EnvironmentValues) -> NSColor

    init<S: ShapeStyle>(_ style: S) {
        color = { nativePaint(style, in: $0).solidColor ?? .textColor }
        super.init()
    }
}

private final class NativeMonospacedDigitModifier: AnyTextModifier {}

// Retain requested text decorations while native underline/strike rendering is pending.
private final class NativeTextLineModifier: AnyTextModifier {
    let underline: Bool
    let style: Text.LineStyle?

    init(underline: Bool, style: Text.LineStyle?) {
        self.underline = underline
        self.style = style
        super.init()
    }
}

extension Foundation.AttributeScopes {
    public var swiftUI: SwiftUIAttributes.Type { SwiftUIAttributes.self }

    public struct SwiftUIAttributes: Foundation.AttributeScope {
        public let font: FontAttribute
        public let foregroundColor: ForegroundColorAttribute
        public let backgroundColor: BackgroundColorAttribute
        public let strikethroughStyle: StrikethroughStyleAttribute
        public let underlineStyle: UnderlineStyleAttribute
        public let kern: KerningAttribute
        public let tracking: TrackingAttribute
        public let baselineOffset: BaselineOffsetAttribute
        public let foundation: Foundation.AttributeScopes.FoundationAttributes
    }
}

extension Foundation.AttributeScopes.SwiftUIAttributes {
    @frozen public enum FontAttribute: Foundation.AttributedStringKey {
        public typealias Value = Font
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.Font"
    }

    @frozen public enum ForegroundColorAttribute: Foundation.AttributedStringKey {
        public typealias Value = Color
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.ForegroundColor"
    }

    @frozen public enum BackgroundColorAttribute: Foundation.AttributedStringKey {
        public typealias Value = Color
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.BackgroundColor"
    }

    @frozen public enum StrikethroughStyleAttribute: Foundation.AttributedStringKey {
        public typealias Value = Text.LineStyle
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.StrikethroughStyle"
    }

    @frozen public enum UnderlineStyleAttribute: Foundation.AttributedStringKey {
        public typealias Value = Text.LineStyle
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.UnderlineStyle"
    }

    @frozen public enum KerningAttribute: Foundation.CodableAttributedStringKey {
        public typealias Value = CGFloat
        public static func decode(from decoder: any Decoder) throws -> CGFloat { try CGFloat(from: decoder) }
        public static func encode(_ value: CGFloat, to encoder: any Encoder) throws { try value.encode(to: encoder) }
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.Kern"
    }

    @frozen public enum TrackingAttribute: Foundation.CodableAttributedStringKey {
        public typealias Value = CGFloat
        public static func decode(from decoder: any Decoder) throws -> CGFloat { try CGFloat(from: decoder) }
        public static func encode(_ value: CGFloat, to encoder: any Encoder) throws { try value.encode(to: encoder) }
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.Tracking"
    }

    @frozen public enum BaselineOffsetAttribute: Foundation.CodableAttributedStringKey {
        public typealias Value = CGFloat
        public static func decode(from decoder: any Decoder) throws -> CGFloat { try CGFloat(from: decoder) }
        public static func encode(_ value: CGFloat, to encoder: any Encoder) throws { try value.encode(to: encoder) }
        public static var runBoundaries: Foundation.AttributedString.AttributeRunBoundaries? { nil }
        public static var inheritedByAddedText: Bool { true }
        public static var invalidationConditions: Set<Foundation.AttributedString.AttributeInvalidationCondition>? { nil }
        public static let name = "SwiftUI.BaselineOffset"
    }

}

extension Foundation.AttributeDynamicLookup {
    public subscript<T: Foundation.AttributedStringKey>(dynamicMember keyPath: KeyPath<Foundation.AttributeScopes.SwiftUIAttributes, T>) -> T {
        self[T.self]
    }
}
