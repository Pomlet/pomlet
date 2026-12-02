import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

final class Owner {
    var creations: [Int: Int] = [:]
    var removals: [Int: Int] = [:]
    weak var retained: NSViewController?
}
struct Cell: NSViewControllerRepresentable {
    let id: Int
    let width: CGFloat
    let height: CGFloat
    let minimum: CGFloat
    let maximum: CGFloat
    let owner: Owner

    func makeNSViewController(context: Context) -> NSViewController {
        owner.creations[id, default: 0] += 1
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: width, height: height))
        controller.view.identifier = NSUserInterfaceItemIdentifier("cell\(id)")
        owner.retained = controller
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: min(maximum, max(minimum, proposal.width ?? width)), height: height)
    }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Void) {}
}
@MainActor func cell(_ id: Int, _ width: CGFloat, _ height: CGFloat, _ owner: Owner, flexible: Bool = false, cap: CGFloat = .infinity) -> Cell {
    Cell(id: id, width: width, height: height, minimum: flexible ? 10 : width, maximum: flexible ? cap : width, owner: owner)
}
@MainActor func flush(_ host: NSViewController) {
    host.view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
    host.view.layoutSubtreeIfNeeded()
}
@MainActor func frames(_ root: NSView) -> [Int: CGRect] {
    var result: [Int: CGRect] = [:]
    func walk(_ view: NSView) {
        if let name = view.identifier?.rawValue, name.hasPrefix("cell"), let id = Int(name.dropFirst(4)) {
            var frame = view.convert(view.bounds, to: root)
            if !root.isFlipped { frame.origin.y = root.bounds.maxY - frame.maxY }
            result[id] = frame
        }
        view.subviews.forEach(walk)
    }
    walk(root)
    return result
}
@MainActor func host<V: View>(_ view: V) -> NSHostingController<V> {
    let host = NSHostingController(rootView: view)
    host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
    flush(host)
    return host
}
@MainActor func layout(_ alignment: VerticalAlignment, y: CGFloat) {
    let owner = Owner()
    let controller = host(HStack(alignment: alignment, spacing: 7) {
        TupleView((cell(0, 40, 12, owner), cell(1, 60, 20, owner)))
    })
    let actual = frames(controller.view)
    precondition(actual.count == 2, "both tuple children must be mounted")
    precondition(actual[1]!.minX - actual[0]!.minX == 47)
    precondition(actual[0]!.width == 40 && actual[1]!.width == 60)
    precondition(actual[0]!.minY - actual[1]!.minY == y, "vertical alignment")
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<VerticalAlignment>.size == 8)
        precondition(VerticalAlignment.firstTextBaseline != .lastTextBaseline)
        precondition(VerticalAlignment.firstTextBaseline != .top)
        precondition(VerticalAlignment.lastTextBaseline != .bottom)
        layout(.top, y: 0)
        layout(.center, y: 4)
        layout(.bottom, y: 8)
        layout(.firstTextBaseline, y: 0)
        layout(.lastTextBaseline, y: 8)
        autoreleasepool {
            let owner = Owner()
            let controller = host(HStack(spacing: 8) { TupleView((cell(0, 40, 12, owner), cell(1, 10, 20, owner, flexible: true))) })
            let actual = frames(controller.view)
            precondition(actual[0]!.width == 40 && actual[1]!.width == 152)
            precondition(actual[1]!.minX - actual[0]!.minX == 48)
        }
        autoreleasepool {
            let owner = Owner()
            let controller = host(HStack(spacing: 8) { TupleView((cell(0, 10, 12, owner, flexible: true, cap: 50), cell(1, 10, 20, owner, flexible: true))) })
            let actual = frames(controller.view)
            precondition(actual[0]!.width == 50 && actual[1]!.width == 142)
        }
        autoreleasepool {
            let owner = Owner()
            let controller = host(HStack(alignment: .top, spacing: 7) { TupleView((cell(0, 40, 12, owner).alignmentGuide(.top) { _ in 5 }, cell(1, 60, 20, owner).alignmentGuide(.top) { _ in 15 })) })
            let actual = frames(controller.view)
            precondition(actual[0]!.minY - actual[1]!.minY == 10)
        }
        autoreleasepool {
            let owner = Owner()
            @MainActor func content(_ count: Int, height: CGFloat) -> some View {
                HStack(alignment: .bottom, spacing: 7) { ForEach(0..<count, id: \.self) { cell($0, 40, height, owner) } }
            }
            let controller = host(content(3, height: 12))
            let old = frames(controller.view)
            precondition(old.count == 3)
            controller.rootView = content(2, height: 25)
            flush(controller)
            let actual = frames(controller.view)
            precondition(actual.count == 2 && actual[0]!.height == 25)
            precondition(owner.creations == [0: 1, 1: 1, 2: 1], "retained identity")
        }
        autoreleasepool {
            let owner = Owner()
            let controller = host(VStack(alignment: .leading, spacing: 9) {
                TupleView((HStack(spacing: 7) { TupleView((cell(0, 40, 12, owner), cell(1, 60, 20, owner))) }, cell(2, 30, 10, owner)))
            })
            let actual = frames(controller.view)
            precondition(actual.count == 3)
            precondition(actual[1]!.minX - actual[0]!.minX == 47)
            precondition(actual[2]!.minY - min(actual[0]!.minY, actual[1]!.minY) == 29, "nested horizontal measured height")
        }
        autoreleasepool {
            let owner = Owner()
            let controller = host(HStack(alignment: .top, spacing: 7) {
                TupleView((VStack(alignment: .leading, spacing: 9) { TupleView((cell(0, 40, 12, owner), cell(1, 60, 20, owner))) }, cell(2, 30, 10, owner)))
            })
            let actual = frames(controller.view)
            precondition(actual.count == 3)
            precondition(actual[1]!.minY - actual[0]!.minY == 21)
            precondition(actual[2]!.minX - actual[0]!.minX == 67, "nested vertical measured width")
        }
        autoreleasepool {
            let owner = Owner()
            let controller = host(LazyVGrid(columns: [GridItem(.fixed(120)), GridItem(.fixed(60))], spacing: 7) {
                TupleView((HStack(spacing: 7) { TupleView((cell(0, 40, 12, owner), cell(1, 60, 20, owner))) }, cell(2, 60, 10, owner), cell(3, 120, 15, owner)))
            })
            let actual = frames(controller.view)
            precondition(actual.count == 4)
            precondition(actual[1]!.minX - actual[0]!.minX == 47)
            precondition(actual[3]!.minY - min(actual[0]!.minY, actual[1]!.minY) == 27, "grid measures horizontal stack height")
        }
        autoreleasepool {
            let owner = Owner()
            @MainActor func content(_ horizontal: Bool) -> some View {
                VStack(spacing: 7) { AnyView(horizontal
                    ? AnyView(HStack(spacing: 7) { TupleView((cell(0, 40, 12, owner), cell(1, 60, 20, owner))) })
                    : AnyView(VStack(spacing: 7) { TupleView((cell(0, 40, 12, owner), cell(1, 60, 20, owner))) })) }
            }
            let controller = host(content(true))
            let first = frames(controller.view)
            precondition(first[1]!.minX - first[0]!.minX == 47)
            controller.rootView = content(false)
            flush(controller)
            let second = frames(controller.view)
            precondition(second[1]!.minY - second[0]!.minY == 19, "orientation change replaces collection child")
            controller.rootView = content(true)
            flush(controller)
            let third = frames(controller.view)
            precondition(third[1]!.minX - third[0]!.minX == 47)
        }
        let owner = Owner()
        autoreleasepool { _ = host(HStack { cell(0, 40, 12, owner) }) }
        precondition(owner.retained == nil, "mount ARC releases controller")
        print("HStack layout, constraints, guides, nested stacks, updates, ARC: PASS")
    }
}
