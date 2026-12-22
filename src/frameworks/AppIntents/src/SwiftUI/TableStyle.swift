// SwiftUI compatibility runtime: table styles.
import AppKit

public struct TableStyleConfiguration {}

@preconcurrency @MainActor public protocol TableStyle {
    associatedtype Body: View
    func makeBody(configuration: Configuration) -> Body
    typealias Configuration = TableStyleConfiguration
}

public struct InsetTableStyle: TableStyle {
    fileprivate let alternatesRowBackgrounds: Bool
    public init() { alternatesRowBackgrounds = false }
    public init(alternatesRowBackgrounds: Bool) { self.alternatesRowBackgrounds = alternatesRowBackgrounds }
    public func makeBody(configuration: Configuration) -> some View { EmptyView() }
}

public extension TableStyle where Self == InsetTableStyle { static var inset: InsetTableStyle { .init() } }

// Pomlet has no tables to style yet, so the content shows unchanged.
public extension View {
    nonisolated func tableStyle<S: TableStyle>(_ style: S) -> some View { self }
}
