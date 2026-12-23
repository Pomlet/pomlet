// SwiftUI compatibility runtime: macOS 26's Liquid Glass and button sizing.
// Pomlet has no glass material, so glass draws as a material of the window background, tinted when asked.
import AppKit

public struct Glass: Equatable, Sendable {
    fileprivate let opacity: CGFloat
    fileprivate var tintColor: Color?
    fileprivate var isInteractive = false

    public static var regular: Glass { Glass(opacity: Material.regular.opacity) }

    public static var clear: Glass { Glass(opacity: Material.ultraThin.opacity) }

    public static var identity: Glass { Glass(opacity: 0) }

    public func tint(_ color: Color?) -> Glass {
        var glass = self
        glass.tintColor = color
        return glass
    }

    public func interactive(_ isEnabled: Bool = true) -> Glass {
        var glass = self
        glass.isInteractive = isEnabled
        return glass
    }
}

public struct DefaultGlassEffectShape: Shape {
    public init() {}

    public typealias AnimatableData = EmptyAnimatableData

    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }

    public func path(in rect: CGRect) -> Path { Capsule().path(in: rect) }
}

extension DefaultGlassEffectShape: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

private struct NativeGlassEffect<S: Shape>: ViewModifier {
    let glass: Glass
    let shape: S

    func body(content: _ViewModifier_Content<Self>) -> some View {
        content
            .background((glass.tintColor ?? .clear).opacity(glass.tintColor == nil ? 0 : 0.35), in: shape)
            .background(Material(opacity: glass.opacity), in: shape)
    }
}

public extension View {
    nonisolated func glassEffect<S: Shape>(_ glass: Glass = .regular, in shape: S = DefaultGlassEffectShape()) -> some View {
        modifier(NativeGlassEffect(glass: glass, shape: shape))
    }

    // Glass shapes do not merge here, so their identities have no effect.
    nonisolated func glassEffectID<ID: Hashable & Sendable>(_ id: ID?, in namespace: Namespace.ID) -> some View { self }
}

// Glass shapes do not merge here, so the container lays out its content unchanged.
public struct GlassEffectContainer<Content: View>: View {
    fileprivate let content: Content

    public init(spacing: CGFloat? = nil, content: () -> Content) { self.content = content() }

    public var body: some View { content }
}

public struct ButtonSizing: Hashable, Sendable {
    fileprivate let value: Int

    public static var automatic: ButtonSizing { ButtonSizing(value: 0) }

    public static var fitted: ButtonSizing { ButtonSizing(value: 1) }

    public static var flexible: ButtonSizing { ButtonSizing(value: 2) }
}

public extension View {
    // AppKit buttons keep their own sizing here, so the view shows unchanged.
    nonisolated func buttonSizing(_ sizing: ButtonSizing) -> some View { self }
}
