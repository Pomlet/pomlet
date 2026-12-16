// SwiftUI compatibility runtime: Label and label styles.
import AppKit

public struct Label<Title: View, Icon: View>: View {
    fileprivate let title: Title
    fileprivate let icon: Icon

    public init(title: () -> Title, icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }

    public typealias Body = Never
    public var body: Never { fatalError("Labels render through their label style") }
}

public extension Label where Title == Text, Icon == Image {
    init(_ titleKey: LocalizedStringKey, systemImage name: String) {
        self.init(title: { Text(titleKey) }, icon: { Image(systemName: name) })
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, systemImage name: String) {
        self.init(title: { Text(title) }, icon: { Image(systemName: name) })
    }

    init(_ titleKey: LocalizedStringKey, image name: String) {
        self.init(title: { Text(titleKey) }, icon: { Image(name) })
    }

    @_disfavoredOverload init<S: StringProtocol>(_ title: S, image name: String) {
        self.init(title: { Text(title) }, icon: { Image(name) })
    }
}

public extension Label where Title == LabelStyleConfiguration.Title, Icon == LabelStyleConfiguration.Icon {
    init(_ configuration: LabelStyleConfiguration) {
        self.init(title: { configuration.title }, icon: { configuration.icon })
    }
}

@MainActor public protocol LabelStyle {
    associatedtype Body: View
    typealias Configuration = LabelStyleConfiguration
    func makeBody(configuration: Configuration) -> Body
}

public struct LabelStyleConfiguration {
    public struct Title: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Label titles render their stored content") }
    }

    public struct Icon: View {
        fileprivate let content: AnyView
        public typealias Body = Never
        public var body: Never { fatalError("Label icons render their stored content") }
    }

    public var title: Title
    public var icon: Icon
}

extension LabelStyleConfiguration.Title: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

extension LabelStyleConfiguration.Icon: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [content] }
}

// On macOS the automatic style shows both the title and the icon.
public struct DefaultLabelStyle: LabelStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        TitleAndIconLabelStyle().makeBody(configuration: configuration)
    }
}

public struct TitleAndIconLabelStyle: LabelStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { TupleView((configuration.icon, configuration.title)) }
    }
}

public struct TitleOnlyLabelStyle: LabelStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { configuration.title }
}

public struct IconOnlyLabelStyle: LabelStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { configuration.icon }
}

public extension LabelStyle where Self == DefaultLabelStyle {
    static var automatic: DefaultLabelStyle { DefaultLabelStyle() }
}

public extension LabelStyle where Self == TitleAndIconLabelStyle {
    static var titleAndIcon: TitleAndIconLabelStyle { TitleAndIconLabelStyle() }
}

public extension LabelStyle where Self == TitleOnlyLabelStyle {
    static var titleOnly: TitleOnlyLabelStyle { TitleOnlyLabelStyle() }
}

public extension LabelStyle where Self == IconOnlyLabelStyle {
    static var iconOnly: IconOnlyLabelStyle { IconOnlyLabelStyle() }
}

private struct NativeLabelStyle {
    let makeBody: @MainActor (LabelStyleConfiguration) -> AnyView

    init<Style: LabelStyle>(_ style: Style) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

private struct NativeLabelStyleKey: EnvironmentKey {
    static var defaultValue: NativeLabelStyle? { nil }
}

extension EnvironmentValues {
    fileprivate var nativeLabelStyle: NativeLabelStyle? {
        get { self[NativeLabelStyleKey.self] }
        set { self[NativeLabelStyleKey.self] = newValue }
    }
}

public extension View {
    nonisolated func labelStyle<S: LabelStyle>(_ style: S) -> some View {
        environment(\.nativeLabelStyle, NativeLabelStyle(style))
    }
}

// The style's body is built without the style in its environment, so a style that wraps Label(configuration)
// gets the default presentation rather than itself.
extension Label: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] {
        MainActor.assumeIsolated {
            let configuration = LabelStyleConfiguration(title: .init(content: AnyView(title)), icon: .init(content: AnyView(icon)))
            guard let style = NativeEnvironmentScope.current.nativeLabelStyle else {
                return [TitleAndIconLabelStyle().makeBody(configuration: configuration)]
            }
            return [style.makeBody(configuration).environment(\.nativeLabelStyle, nil)]
        }
    }
}
