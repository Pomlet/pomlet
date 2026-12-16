// SwiftUI compatibility runtime: ViewThatFits.
import AppKit

// Shows the first child whose ideal size along the constrained axes fits the proposal, or the last child
// when none fits.
public struct ViewThatFits<Content: View>: View {
    private let axes: Axis.Set
    private let content: Content

    public init(in axes: Axis.Set = [.horizontal, .vertical], content: () -> Content) {
        self.axes = axes
        self.content = content()
    }

    public var body: some View {
        NativeFittingLayout(axes: axes) { content }
    }
}

// A subview the layout does not place gets an empty frame, which hides the children that are not chosen.
private struct NativeFittingLayout: Layout {
    let axes: Axis.Set

    private func chosen(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Int? {
        guard !subviews.isEmpty else { return nil }
        let ideal = ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width,
                                     height: axes.contains(.vertical) ? nil : proposal.height)
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(ideal)
            let fitsWidth = !axes.contains(.horizontal) || size.width <= (proposal.width ?? .infinity)
            let fitsHeight = !axes.contains(.vertical) || size.height <= (proposal.height ?? .infinity)
            if fitsWidth && fitsHeight { return index }
        }
        return subviews.count - 1
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        chosen(proposal, subviews).map { subviews[$0].sizeThatFits(proposal) } ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let index = chosen(proposal, subviews) else { return }
        subviews[index].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: proposal)
    }
}
