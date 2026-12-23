// SwiftUI compatibility runtime: move commands, presentation sizing and tab items.
import AppKit

public enum MoveCommandDirection: Hashable, Sendable {
    case up
    case down
    case left
    case right
}

public extension View {
    // Pomlet does not yet route key events to these handlers; the view shows unchanged.
    nonisolated func onMoveCommand(perform action: ((MoveCommandDirection) -> Void)?) -> some View { self }
}

public struct PresentationSizingRoot {
    fileprivate let fit: (ProposedViewSize) -> CGSize

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { fit(proposal) }
}

public struct PresentationSizingContext {}

public protocol PresentationSizing: Sendable {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize
}

// The size a sheet's content asks for, which is how sheets size themselves here.
public struct AutomaticPresentationSizing: PresentationSizing {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(root.sizeThatFits(.unspecified))
    }
}

public extension PresentationSizing where Self == AutomaticPresentationSizing {
    static var automatic: AutomaticPresentationSizing { AutomaticPresentationSizing() }
}

public extension View {
    // Sheets size to their content here, which is the automatic sizing.
    nonisolated func presentationSizing(_ sizing: some PresentationSizing) -> some View { self }
}

public struct TabItemTraitKey: _ViewTraitKey {
    public static var defaultValue: AnyView? { nil }
}

public extension View {
    // The label is kept as a trait for a containing tab view.
    nonisolated func tabItem<V: View>(_ label: () -> V) -> some View {
        modifier(_TraitWritingModifier<TabItemTraitKey>(value: AnyView(label())))
    }
}
