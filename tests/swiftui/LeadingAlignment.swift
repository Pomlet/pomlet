@testable import SwiftUI
import AppKit

final class Owner: @unchecked Sendable { var calls = 0 }
final class SizedView: NSView {
    let requested: CGSize
    init(_ requested: CGSize) { self.requested = requested; super.init(frame: NSRect(origin: .zero, size: requested)) }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: CGSize { requested }
}
struct Child: NSViewControllerRepresentable {
    let size: CGSize
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = SizedView(size)
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? { size }
}
@MainActor func frames(_ view: NSView, relativeTo root: NSView) -> [(CGSize, CGRect)] {
    var result: [(CGSize, CGRect)] = []
    if let sized = view as? SizedView { result.append((sized.requested, sized.convert(sized.bounds, to: root))) }
    for child in view.subviews { result.append(contentsOf: frames(child, relativeTo: root)) }
    return result
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let identities = [NSObject(), NSObject(), NSObject()]
        let key = HorizontalAlignment.leading.key
        let storage = NativeAlignmentStorage()
        let size = CGSize(width: 40, height: 20)
        storage.update(ObjectIdentifier(identities[0]), modifier: _AlignmentWritingModifier(key: key) { _ in 10 }, size: size)
        storage.update(ObjectIdentifier(identities[1]), modifier: _AlignmentWritingModifier(key: key) { $0[.leading] * 2 }, size: size)
        storage.update(ObjectIdentifier(identities[2]), modifier: _AlignmentWritingModifier(key: key) { $0[.leading] + 30 }, size: size)
        precondition(storage.values[key] == 50, "nested guides evaluate inner then middle then outer")
        storage.update(ObjectIdentifier(identities[1]), modifier: _AlignmentWritingModifier(key: key) { $0[.leading] * 3 }, size: size)
        precondition(storage.values[key] == 60, "independent middle update preserves precedence")
        storage.update(ObjectIdentifier(identities[2]), modifier: _AlignmentWritingModifier(key: key) { $0[.leading] + 40 }, size: size)
        precondition(storage.values[key] == 70, "independent outer update preserves precedence")
        storage.remove(ObjectIdentifier(identities[1]))
        storage.evaluate(size)
        precondition(storage.values[key] == 50, "removal preserves remaining inner and outer order")
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let first = Child(size: CGSize(width: 40, height: 20)).alignmentGuide(.leading) { [owner] dimensions in
                owner.calls += 1
                return dimensions.width / 2
            }
            let host = NSHostingController(rootView: VStack(alignment: .leading, spacing: 0) {
                TupleView((first, Child(size: CGSize(width: 20, height: 20))))
            })
            host.view.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
            host.view.layoutSubtreeIfNeeded()
            let measured = frames(host.view, relativeTo: host.view)
            let firstFrame = measured.first { $0.0.width == 40 }!.1
            let secondFrame = measured.first { $0.0.width == 20 }!.1
            precondition(firstFrame.width == 40 && firstFrame.height == 20)
            precondition(secondFrame.width == 20 && secondFrame.height == 20)
            precondition(secondFrame.minX - firstFrame.minX == 20, "leading guides share the native measured alignment anchor")
            precondition(abs(Double(secondFrame.minY - firstFrame.minY)) == 20, "vertical stacking remains intact")
            precondition(owner.calls > 0)
        }
        precondition(released == nil, "layout guide callback cleanup")
        fputs("LEADING ALIGNMENT PASS\n", stderr)
    }
}
