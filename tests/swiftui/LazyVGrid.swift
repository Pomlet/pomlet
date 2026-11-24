@testable import SwiftUI
import AppKit

final class Owner {
    var creations: [Int: Int] = [:]
    var updates: [Int: Int] = [:]
}
final class CellView: NSView {
    let id: Int
    init(id: Int, height: CGFloat) { self.id = id; super.init(frame: CGRect(x: 0, y: 0, width: 10, height: height)) }
    required init?(coder: NSCoder) { nil }
}
struct Cell: NSViewControllerRepresentable {
    let id: Int
    let height: CGFloat
    let owner: Owner
    func makeNSViewController(context: Context) -> NSViewController {
        owner.creations[id, default: 0] += 1
        let controller = NSViewController()
        controller.view = CellView(id: id, height: height)
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {
        owner.updates[id, default: 0] += 1
        controller.view.setFrameSize(CGSize(width: controller.view.frame.width, height: height))
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 10, height: height)
    }
}
@MainActor func cells(_ view: NSView) -> [CellView] {
    var result = (view as? CellView).map { [$0] } ?? []
    for child in view.subviews { result.append(contentsOf: cells(child)) }
    return result
}
@MainActor func frames(_ root: NSView) -> [Int: CGRect] {
    Dictionary(uniqueKeysWithValues: cells(root).map { cell in
        var frame = cell.convert(cell.bounds, to: root)
        if !root.isFlipped { frame.origin.y = root.bounds.maxY - frame.maxY }
        return (cell.id, frame)
    })
}
@MainActor func flush(_ host: NSViewController) {
    host.view.layoutSubtreeIfNeeded()
    host.view.displayIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
}
@MainActor func grid(_ columns: [GridItem], owner: Owner, count: Int = 5, height: CGFloat? = nil) -> some View {
    LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
        ForEach(0..<count, id: \.self) { id in Cell(id: id, height: height ?? (id % 2 == 0 ? 12 : 20), owner: owner) }
    }
}
@MainActor func scenario(_ columns: [GridItem], widths: [CGFloat], x: [CGFloat], firstRow: Int) {
    let owner = Owner()
    let host = NSHostingController(rootView: grid(columns, owner: owner))
    host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
    flush(host)
    let actual = frames(host.view)
    precondition(actual.count == 5)
    let minX = actual.values.map { $0.minX }.min()!
    let minY = actual.values.map { $0.minY }.min()!
    for id in 0..<5 {
        let column = id % firstRow
        let frame = actual[id]!
        precondition(frame.width == widths[column], "measured column width")
        precondition(frame.minX - minX == x[column], "measured column origin")
        let row = id / firstRow
        let height: CGFloat = id % 2 == 0 ? 12 : 20
        precondition(frame.height == height)
        if row == 0 { precondition(frame.minY - minY == (height == 12 ? 4 : 0), "row centers short cells") }
        if id == firstRow {
            let hasTallCell = (firstRow..<min(5, firstRow * 2)).contains { $0 % 2 == 1 }
            let offset: CGFloat = hasTallCell && height == 12 ? 4 : 0
            precondition(frame.minY - minY == 27 + offset, "row max height and spacing")
        }
    }
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<GridItem.Size>.size == 17)
        precondition(MemoryLayout<GridItem>.size == 57)
        precondition(MemoryLayout<GridItem>.stride == 64)
        let defaultItem = GridItem()
        if case .flexible(let minimum, let maximum) = defaultItem.size { precondition(minimum == 10 && maximum == .infinity) }
        else { preconditionFailure("default flexible item") }
        precondition(defaultItem.spacing == nil && defaultItem.alignment == nil)
        scenario([GridItem(.fixed(40)),GridItem(.fixed(60))], widths: [40,60], x: [0,48], firstRow: 2)
        scenario([GridItem(.flexible()),GridItem(.flexible())], widths: [96,96], x: [0,104], firstRow: 2)
        scenario([GridItem(.fixed(40),spacing: 12),GridItem(.flexible())], widths: [40,148], x: [0,52], firstRow: 2)
        scenario([GridItem(.flexible(minimum: 20,maximum: 50)),GridItem(.flexible())], widths: [50,142], x: [0,58], firstRow: 2)
        scenario([GridItem(.flexible()),GridItem(.flexible(minimum: 20,maximum: 50))], widths: [96,50], x: [0,104], firstRow: 2)
        scenario([GridItem(.adaptive(minimum: 45))], widths: [61,62,61], x: [0,69,139], firstRow: 3)
        scenario([GridItem(.fixed(40)),GridItem(.adaptive(minimum: 45))], widths: [40,45,46,45], x: [0,48,101,155], firstRow: 4)
        scenario([GridItem(.adaptive(minimum: 45,maximum: 50))], widths: [50,50,50], x: [0,58,116], firstRow: 3)
        scenario([GridItem(.flexible(minimum: 120)),GridItem(.flexible(minimum: 120))], widths: [120,120], x: [0,128], firstRow: 2)
        autoreleasepool {
            let owner = Owner()
            let columns = [GridItem(.fixed(40), spacing: 12, alignment: .topLeading), GridItem(.fixed(60), alignment: .bottomTrailing)]
            let host = NSHostingController(rootView: grid(columns, owner: owner))
            host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            flush(host)
            let actual = frames(host.view)
            precondition(actual[1]!.minX - actual[0]!.minX == 52)
            precondition(actual[0]!.minY == actual[1]!.minY, "per-column top and bottom alignment")
        }
        autoreleasepool {
            let owner = Owner()
            let columns = [GridItem(.fixed(40)), GridItem(.fixed(60))]
            let content = LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
                Section(header: Cell(id: 100, height: 20, owner: owner), footer: Cell(id: 101, height: 20, owner: owner)) {
                    ForEach(0..<3, id: \.self) { Cell(id: $0, height: 20, owner: owner) }
                }
            }
            let host = NSHostingController(rootView: content)
            host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            flush(host)
            let actual = frames(host.view)
            precondition(actual[100]!.width == 200 && actual[101]!.width == 200, "section header and footer span available width")
            precondition(actual[0]!.minY - actual[100]!.minY == 27)
            precondition(actual[2]!.minY - actual[0]!.minY == 27)
            precondition(actual[101]!.minY - actual[2]!.minY == 27)
        }
        autoreleasepool {
            let owner = Owner()
            let host = NSHostingController(rootView: ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 7, pinnedViews: [.sectionHeaders, .sectionFooters]) {
                    Section(header: Cell(id: 100, height: 20, owner: owner), footer: Cell(id: 101, height: 20, owner: owner)) {
                        ForEach(0..<40, id: \.self) { Cell(id: $0, height: 20, owner: owner) }
                    }
                }
            })
            host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 120)
            flush(host)
            let scroll = host.view.subviews[0] as! NSScrollView
            let document = scroll.documentView!
            let header = cells(document).first { $0.id == 100 }!
            let footer = cells(document).first { $0.id == 101 }!
            precondition(document.frame.height == 587)
            document.scroll(CGPoint(x: 0, y: 100))
            precondition(header.frame.minY == scroll.contentView.bounds.minY, "grid section header follows viewport")
            precondition(footer.frame.maxY == scroll.contentView.bounds.maxY, "grid section footer follows viewport")
            precondition(header.frame.width == document.bounds.width && footer.frame.width == document.bounds.width)
        }
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let columns = [GridItem(.fixed(40)), GridItem(.fixed(60))]
            let content = grid(columns, owner: owner)
            let copies = [content, content]
            let host = NSHostingController(rootView: copies[1])
            host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            flush(host)
            let initial = cells(host.view).first { $0.id == 0 }!
            host.rootView = grid(columns, owner: owner, count: 3, height: 30)
            flush(host)
            precondition(cells(host.view).first { $0.id == 0 } === initial, "stable identity retains mounted cell")
            precondition(cells(host.view).count == 3, "removed identities dismantle cells")
            precondition(frames(host.view)[0]!.height == 30, "measurement uses latest typed content")
            precondition(owner.creations[0] == 1)
        }
        precondition(released == nil, "grid cleanup releases retained cells and content")
        fputs("LAZY V GRID PASS\n", stderr)
    }
}
