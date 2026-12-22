// SwiftUI compatibility runtime: corner styles, rounded rectangular shapes and concentric rectangles.
// Pomlet does not track the shape of a view's container, so a concentric corner uses its minimum radius.
import AppKit

public extension Edge {
    enum Corner: Int8, CaseIterable, Hashable, Sendable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        public struct Style: Hashable, Sendable, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
            fileprivate let fixedRadius: CGFloat?
            fileprivate let minimumRadius: CGFloat

            public static func fixed(_ radius: CGFloat) -> Style { Style(fixedRadius: radius, minimumRadius: radius) }

            public static var concentric: Style { concentric() }

            public static func concentric(minimum: Style? = nil) -> Style {
                Style(fixedRadius: nil, minimumRadius: minimum?.minimumRadius ?? 0)
            }

            public init(integerLiteral value: Int) { self = .fixed(CGFloat(value)) }

            public init(floatLiteral value: Double) { self = .fixed(CGFloat(value)) }

            private init(fixedRadius: CGFloat?, minimumRadius: CGFloat) {
                self.fixedRadius = fixedRadius
                self.minimumRadius = minimumRadius
            }

            fileprivate var radius: CGFloat { fixedRadius ?? minimumRadius }
        }
    }
}

public struct RoundedRectangularShapeCorners: Hashable, Sendable {
    public var topLeading: Edge.Corner.Style
    public var topTrailing: Edge.Corner.Style
    public var bottomLeading: Edge.Corner.Style
    public var bottomTrailing: Edge.Corner.Style

    public init(topLeading: Edge.Corner.Style, topTrailing: Edge.Corner.Style, bottomLeading: Edge.Corner.Style,
                bottomTrailing: Edge.Corner.Style) {
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
    }

    public init(all style: Edge.Corner.Style) {
        self.init(topLeading: style, topTrailing: style, bottomLeading: style, bottomTrailing: style)
    }

    public subscript(corner: Edge.Corner) -> Edge.Corner.Style {
        get {
            switch corner {
            case .topLeading: topLeading
            case .topTrailing: topTrailing
            case .bottomLeading: bottomLeading
            case .bottomTrailing: bottomTrailing
            }
        }
        set {
            switch corner {
            case .topLeading: topLeading = newValue
            case .topTrailing: topTrailing = newValue
            case .bottomLeading: bottomLeading = newValue
            case .bottomTrailing: bottomTrailing = newValue
            }
        }
    }

    public static var concentric: Self { Self(all: .concentric) }

    public static func concentric(minimum: Edge.Corner.Style? = nil) -> Self { Self(all: .concentric(minimum: minimum)) }

    public static func fixed(_ radius: CGFloat) -> Self { Self(all: .fixed(radius)) }

    fileprivate var radii: RectangleCornerRadii {
        RectangleCornerRadii(topLeading: topLeading.radius, bottomLeading: bottomLeading.radius,
                             bottomTrailing: bottomTrailing.radius, topTrailing: topTrailing.radius)
    }
}

public protocol RoundedRectangularShape: InsettableShape {
    typealias Corners = RoundedRectangularShapeCorners

    // The corners at the given size, or the best estimate when the size is not known yet.
    func corners(in size: CGSize?) -> Corners?
}

extension Rectangle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> Corners? { .fixed(0) }
}

extension RoundedRectangle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> Corners? {
        let radius = min(cornerSize.width, cornerSize.height)
        guard let size else { return .fixed(radius) }
        return .fixed(min(radius, min(size.width, size.height) / 2))
    }
}

extension UnevenRoundedRectangle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> Corners? {
        Corners(topLeading: .fixed(cornerRadii.topLeading), topTrailing: .fixed(cornerRadii.topTrailing),
                bottomLeading: .fixed(cornerRadii.bottomLeading), bottomTrailing: .fixed(cornerRadii.bottomTrailing))
    }
}

extension Capsule: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> Corners? { .fixed(size.map { min($0.width, $0.height) / 2 } ?? .infinity) }
}

extension Circle: RoundedRectangularShape {
    public func corners(in size: CGSize?) -> Corners? { .fixed(size.map { min($0.width, $0.height) / 2 } ?? .infinity) }
}

public struct ConcentricRectangle: Shape {
    fileprivate var corners: RoundedRectangularShapeCorners
    fileprivate var isUniform: Bool

    public init() { self.init(corners: .concentric) }

    // Every corner resolves without a container here, so uniform corners already share one radius.
    public init(corners: Edge.Corner.Style, isUniform: Bool = false) {
        self.corners = RoundedRectangularShapeCorners(all: corners)
        self.isUniform = isUniform
    }

    public init(topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        corners = RoundedRectangularShapeCorners(topLeading: topLeadingCorner, topTrailing: topTrailingCorner,
                                                 bottomLeading: bottomLeadingCorner, bottomTrailing: bottomTrailingCorner)
        isUniform = false
    }

    public init(uniformTopCorners: Edge.Corner.Style = .concentric, bottomLeadingCorner: Edge.Corner.Style = .concentric,
                bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformTopCorners, topTrailingCorner: uniformTopCorners,
                  bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }

    public init(uniformBottomCorners: Edge.Corner.Style = .concentric, topLeadingCorner: Edge.Corner.Style = .concentric,
                topTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner,
                  bottomLeadingCorner: uniformBottomCorners, bottomTrailingCorner: uniformBottomCorners)
    }

    public init(uniformTopCorners: Edge.Corner.Style = .concentric, uniformBottomCorners: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformTopCorners, topTrailingCorner: uniformTopCorners,
                  bottomLeadingCorner: uniformBottomCorners, bottomTrailingCorner: uniformBottomCorners)
    }

    public init(uniformLeadingCorners: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformLeadingCorners, topTrailingCorner: topTrailingCorner,
                  bottomLeadingCorner: uniformLeadingCorners, bottomTrailingCorner: bottomTrailingCorner)
    }

    public init(uniformTrailingCorners: Edge.Corner.Style = .concentric, topLeadingCorner: Edge.Corner.Style = .concentric,
                bottomLeadingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: uniformTrailingCorners,
                  bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: uniformTrailingCorners)
    }

    public init(uniformLeadingCorners: Edge.Corner.Style = .concentric, uniformTrailingCorners: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformLeadingCorners, topTrailingCorner: uniformTrailingCorners,
                  bottomLeadingCorner: uniformLeadingCorners, bottomTrailingCorner: uniformTrailingCorners)
    }

    public typealias AnimatableData = EmptyAnimatableData

    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }

    public func path(in rect: CGRect) -> Path {
        let radii = corners.radii
        let isSquare = [radii.topLeading, radii.topTrailing, radii.bottomLeading, radii.bottomTrailing].allSatisfy { $0 == 0 }
        return isSquare ? Rectangle().path(in: rect) : UnevenRoundedRectangle(cornerRadii: radii).path(in: rect)
    }
}

public extension Shape where Self == ConcentricRectangle {
    static func rect(corners: Edge.Corner.Style, isUniform: Bool = false) -> Self { Self(corners: corners, isUniform: isUniform) }

    static func rect(topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                     bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) -> Self {
        Self(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner, bottomLeadingCorner: bottomLeadingCorner,
             bottomTrailingCorner: bottomTrailingCorner)
    }
}

extension ConcentricRectangle: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [body] }
}

// The container shape would resolve the concentric corners of descendants, which Pomlet does not track.
public struct _ContainerRoundedRectangularShapeModifier<S: RoundedRectangularShape>: ViewModifier {
    public var shape: S

    public init(shape: S) { self.shape = shape }

    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

public extension View {
    nonisolated func containerShape<S: RoundedRectangularShape>(_ shape: S) -> some View {
        modifier(_ContainerRoundedRectangularShapeModifier(shape: shape))
    }
}
