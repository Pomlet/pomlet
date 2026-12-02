import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

final class Owner: @unchecked Sendable {
    var dimensions: [ViewDimensions] = []
}
final class SizedView: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 40, height: 20) }
}
struct Child: NSViewControllerRepresentable {
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = SizedView(frame: NSRect(x: 0, y: 0, width: 40, height: 20))
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: 40, height: 20)
    }
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<ViewDimensions>.size == 48)
        precondition(MemoryLayout<ViewDimensions>.stride == 48)
        precondition(MemoryLayout<ViewDimensions>.alignment == 8)
        precondition(MemoryLayout<_AlignmentWritingModifier>.size == 24)
        precondition(MemoryLayout<_AlignmentWritingModifier>.stride == 24)
        precondition(MemoryLayout<_AlignmentWritingModifier>.alignment == 8)
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let content = Child().alignmentGuide(.leading) { [owner] dimensions in
                owner.dimensions.append(dimensions)
                return dimensions.width / 2
            }
            let copies = [content, content]
            let host = NSHostingController(rootView: VStack(alignment: .leading, spacing: 0) { TupleView((copies[1], Child())) })
            host.view.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
            host.view.layoutSubtreeIfNeeded()
            precondition(!owner.dimensions.isEmpty, "layout computes the retained alignment closure")
            let dimensions = owner.dimensions[0]
            precondition(dimensions.width == 40 && dimensions.height == 20)
            precondition(dimensions[.leading] == 0)
            precondition(dimensions[.center as HorizontalAlignment] == 20)
            precondition(dimensions[.trailing] == 40)
            precondition(dimensions[.top] == 0)
            precondition(dimensions[.center as VerticalAlignment] == 10)
            precondition(dimensions[.bottom] == 20)
            precondition(dimensions[explicit: .leading] == nil)
            precondition(dimensions[explicit: .top] == nil)
            precondition(dimensions == dimensions)
        }
        precondition(released == nil, "alignment closure cleanup")
        fputs("ALIGNMENT GUIDE PASS\n", stderr)
    }
}
