@testable import SwiftUI
import AppKit
#if !OWNED
#endif
struct Cell: NSViewControllerRepresentable {
    var height: CGFloat = 20
    var idealWidth: CGFloat = 30
    func makeNSViewController(context: Context) -> NSViewController {
        let c = NSViewController()
        c.view = NSView(frame: CGRect(x: 0, y: 0, width: 30, height: height))
        return c
    }
    func updateNSViewController(_ c: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? idealWidth, height: height)
    }
}
func check(_ actual: CGSize, _ expected: CGSize) {
    precondition(abs(Double(actual.width - expected.width)) < 0.001 && abs(Double(actual.height - expected.height)) < 0.001, "actual \(actual), expected \(expected)")
}
#if !OWNED
struct Probe: Layout {
    let expected: [CGSize]
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        for (i, width) in ([nil, 0, 200, CGFloat.infinity] as [CGFloat?]).enumerated() {
            check(subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil)), expected[i])
        }
        return CGSize(width: 200, height: 200)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: 200, height: 200))
    }
}
#endif
#if OWNED
@MainActor func frames(_ root: NSView) -> [ObjectIdentifier: CGRect] {
    var result = [ObjectIdentifier(root): root.frame]
    for child in root.subviews { result.merge(frames(child)) { _, frame in frame } }
    return result
}
#endif
@MainActor func run<Content: View>(_ content: Content, columns: [GridItem], expected: [CGSize]) {
#if OWNED
    let grid = NativeGridContent(content: content, columns: columns, alignment: .leading, spacing: 7, pinnedViews: [])
    let context = NativeGridContent<Content>.Context(coordinator: ())
    let controller = grid.makeNSViewController(context: context)
    grid.updateNSViewController(controller, context: context)
    let initial = frames(controller.view)
    for (i, width) in ([nil, 0, 200, CGFloat.infinity] as [CGFloat?]).enumerated() {
        check(grid.sizeThatFits(ProposedViewSize(width: width, height: nil), nsViewController: controller, context: context)!, expected[i])
        precondition(frames(controller.view) == initial, "measurement must not alter container or child frames")
    }
    NativeGridContent<Content>.dismantleNSViewController(controller, coordinator: ())
#else
    let host = NSHostingController(rootView: Probe(expected: expected) { LazyVGrid(columns: columns, spacing: 7) { content } })
    host.view.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
    host.view.layoutSubtreeIfNeeded()
#endif
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let cases: [([GridItem], CGFloat, CGFloat, CGFloat, CGFloat)] = [
            ([GridItem(.fixed(40)),GridItem(.fixed(60))],108,108,200,74),
            ([GridItem(.flexible()),GridItem(.flexible())],68,28,200,74),
            ([GridItem(.flexible(minimum:20,maximum:50)),GridItem(.flexible(minimum:20,maximum:200))],68,48,200,74),
            ([GridItem(.flexible(minimum:120)),GridItem(.flexible(minimum:120))],248,248,248,74),
            ([GridItem(.fixed(100)),GridItem(.flexible())],118,118,200,74),
            ([GridItem(.fixed(40)),GridItem(.flexible())],68,58,200,74),
            ([GridItem(.fixed(40)),GridItem(.adaptive(minimum:45))],68,48,200,47),
            ([GridItem(.adaptive(minimum:45))],30,0,200,47),
            ([GridItem(.adaptive(minimum:45,maximum:50))],30,0,200,47)
        ]
        for (columns, ideal, minimum, offered, offeredHeight) in cases {
            let single = columns.count == 1
            let idealHeight: CGFloat = single ? 128 : 74
            let minimumHeight: CGFloat = minimum == 0 ? 0 : 74
            let rows = ForEach(0..<5,id: \.self) { _ in Cell() }
            run(rows, columns: columns, expected: [CGSize(width:ideal,height:idealHeight),CGSize(width:minimum,height:minimumHeight),CGSize(width:offered,height:offeredHeight),.zero])
            let section = Section(header: Cell(), footer: Cell()) { rows }
            run(section, columns: columns, expected: [CGSize(width:ideal,height:idealHeight+54),CGSize(width:minimum,height:minimumHeight == 0 ? 0 : minimumHeight+54),CGSize(width:offered,height:offeredHeight+54),.zero])
        }
        let heterogeneous = ForEach(0..<5,id: \.self) { id in Cell(idealWidth: id % 2 == 0 ? 10 : 50) }
        run(heterogeneous, columns: [GridItem(.flexible()),GridItem(.flexible())], expected: [CGSize(width:68,height:74),CGSize(width:28,height:74),CGSize(width:200,height:74),.zero])
        run(heterogeneous, columns: [GridItem(.adaptive(minimum:45))], expected: [CGSize(width:10,height:128),.zero,CGSize(width:200,height:47),.zero])
        let incomplete = ForEach(0..<1,id: \.self) { _ in Cell() }
        run(incomplete, columns: [GridItem(.flexible()),GridItem(.flexible())], expected: [CGSize(width:38,height:20),CGSize(width:28,height:20),CGSize(width:200,height:20),.zero])
        let empty = ForEach(0..<0,id: \.self) { _ in Cell() }
        run(empty, columns: [GridItem(.flexible()),GridItem(.flexible())], expected: [CGSize(width:28,height:0),CGSize(width:28,height:0),CGSize(width:200,height:0),.zero])
        run(empty, columns: [GridItem(.adaptive(minimum:45))], expected: [.zero,.zero,CGSize(width:200,height:0),.zero])
        let wideHeader = Section(header: Cell(idealWidth:300), footer: Cell()) { heterogeneous }
        run(wideHeader, columns: [GridItem(.flexible()),GridItem(.flexible())], expected: [CGSize(width:318,height:128),CGSize(width:28,height:128),CGSize(width:200,height:128),.zero])
        run(wideHeader, columns: [GridItem(.adaptive(minimum:45))], expected: [CGSize(width:300,height:74),.zero,CGSize(width:200,height:101),.zero])
        print("PASS grid proposal measurement")
    }
}
