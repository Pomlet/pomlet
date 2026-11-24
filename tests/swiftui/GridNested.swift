@testable import SwiftUI
import AppKit

final class WeakController {
    weak var value: NSViewController?
    init(_ value: NSViewController) { self.value = value }
}
final class Owner {
    var all: [WeakController] = []
    var creations: [Int: Int] = [:]
}
struct Cell: NSViewControllerRepresentable {
    let id: Int
    let width: CGFloat
    let height: CGFloat
    let owner: Owner

    func makeNSViewController(context: Context) -> NSViewController {
        owner.creations[id, default: 0] += 1
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: width, height: height))
        controller.view.identifier = NSUserInterfaceItemIdentifier("cell\(id)")
        owner.all.append(WeakController(controller))
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: width, height: height)
    }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: Void) {}
}
@MainActor func cell(_ id: Int, _ width: CGFloat, _ height: CGFloat, _ owner: Owner) -> Cell {
    Cell(id: id, width: width, height: height, owner: owner)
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
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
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
        let nestedOwner = Owner()
        autoreleasepool {
            let owner = nestedOwner
            @MainActor func content(_ height: CGFloat) -> some View {
                HStack(alignment: .top, spacing: 7) {
                    TupleView((LazyVGrid(columns: [GridItem(.fixed(40)), GridItem(.fixed(60))], alignment: .leading, spacing: 7) {
                        TupleView((cell(0, 40, 12, owner), cell(1, 60, height, owner), cell(2, 40, 15, owner)))
                    }, cell(3, 30, 10, owner)))
                }
            }
            let controller = host(content(20))
            let actual = frames(controller.view)
            precondition(actual.count == 4)
            precondition(actual[1]!.minX - actual[0]!.minX == 48, "nested grid track spacing")
            precondition(actual[3]!.minX - actual[0]!.minX == 115, "HStack uses measured grid width")
            precondition(actual[2]!.minY - actual[1]!.minY == 27, "nested grid row heights")
            controller.rootView = content(30)
            flush(controller)
            let changed = frames(controller.view)
            precondition(owner.creations.values.allSatisfy { $0 == 1 }, "updates reuse nested mounts")
            precondition(changed[1]!.height == 30)
            precondition(changed[2]!.minY - changed[1]!.minY == 37, "nested grid measures latest typed content")
        }
        precondition(nestedOwner.all.allSatisfy { $0.value == nil }, "nested grid and HStack release all controllers")
        print("PASS nested grids and horizontal stacks, constraints, updates, ARC")
    }
}
