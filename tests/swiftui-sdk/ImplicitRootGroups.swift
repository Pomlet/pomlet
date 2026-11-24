import AppKit
import SwiftUI
import Darwin

private final class RowView: NSView {
    var rowID = -1
}

private struct Row: NSViewRepresentable {
    let id: Int
    func makeNSView(context: Context) -> RowView { RowView(frame: .zero) }
    func updateNSView(_ view: RowView, context: Context) { view.rowID = id }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RowView, context: Context) -> CGSize? {
        CGSize(width: 80, height: 20)
    }
}

private enum Mode { case forEach, nestedGroup, tuple, erased, vertical, horizontal, overlay }

private struct Sample: View {
    let mode: Mode
    var identifiers = [0, 1, 2]

    @ViewBuilder var body: some View {
        switch mode {
        case .forEach:
            ForEach(identifiers, id: \.self) { Row(id: $0) }
        case .nestedGroup:
            Group { Group { ForEach(identifiers, id: \.self) { Row(id: $0) } } }
        case .tuple:
            Group {
                Row(id: 0)
                Row(id: 1)
                Row(id: 2)
            }
        case .erased:
            AnyView(ForEach(identifiers, id: \.self) { Row(id: $0) })
        case .vertical:
            VStack(spacing: 0) { ForEach(identifiers, id: \.self) { Row(id: $0) } }
        case .horizontal:
            HStack(spacing: 4) { ForEach(identifiers, id: \.self) { Row(id: $0) } }
        case .overlay:
            ZStack {
                Row(id: 0).frame(width: 80, height: 20)
                EmptyView()
            }
        }
    }
}

@MainActor
private func rowViews(_ view: NSView) -> [RowView] {
    var result = (view as? RowView).map { [$0] } ?? []
    for child in view.subviews { result += rowViews(child) }
    return result
}

@MainActor
private func check<Content: View>(_ host: NSHostingController<Content>, mode: Mode, ids: [Int]) {
    let horizontal = mode == .horizontal
    let spacing: CGFloat = mode == .vertical ? 0 : horizontal ? 4 : 8
    let expected = mode == .overlay ? CGSize(width: 80, height: 20)
        : horizontal ? CGSize(width: 248, height: 20) : CGSize(width: 80, height: 60 + spacing * 2)
    let ideal = host.view.fittingSize
    let offered = host.sizeThatFits(in: CGSize(width: 300, height: 180))
    fputs("IMPLICIT ROOT \(mode) ideal=\(ideal) offered=\(offered)\n", stderr)
    fflush(stderr)
    precondition(ideal == expected && offered == expected)

    host.view.frame = NSRect(x: 0, y: 0, width: 300, height: 180)
    host.view.layoutSubtreeIfNeeded()
    let rows = rowViews(host.view)
    precondition(rows.count == ids.count)
    for (index, id) in ids.enumerated() {
        let row = rows.first { $0.rowID == id }!
        let actual = row.convert(row.bounds, to: host.view)
        let expectedFrame = horizontal
            ? CGRect(x: 26 + CGFloat(index) * 84, y: 80, width: 80, height: 20)
            : CGRect(x: 110, y: (180 - expected.height) / 2 + CGFloat(index) * (20 + spacing), width: 80, height: 20)
        precondition(actual == expectedFrame, "default spacing, centering and row order")
    }
}

@main
private struct Main {
    @MainActor static func main() {
        fputs("IMPLICIT ROOT GROUPS ENTER\n", stderr)
        fflush(stderr)
        _ = NSApplication.shared
        for mode in [Mode.forEach, .nestedGroup, .tuple, .erased, .vertical, .horizontal, .overlay] {
            weak var releasedHost: NSViewController?
            autoreleasepool {
                let host = NSHostingController(rootView: Sample(mode: mode))
                releasedHost = host
                check(host, mode: mode, ids: mode == .overlay ? [0] : [0, 1, 2])
                if mode != .tuple && mode != .overlay {
                    let oldIdentities = Dictionary(uniqueKeysWithValues: rowViews(host.view).map { ($0.rowID, ObjectIdentifier($0)) })
                    let removed = rowViews(host.view).first { $0.rowID == 1 }!
                    host.rootView = Sample(mode: mode, identifiers: [2, 0, 3])
                    check(host, mode: mode, ids: [2, 0, 3])
                    let updated = rowViews(host.view)
                    for id in [0, 2] {
                        precondition(updated.contains { $0.rowID == id && ObjectIdentifier($0) == oldIdentities[id] })
                    }
                    precondition(!removed.isDescendant(of: host.view))
                }
            }
            precondition(releasedHost == nil, "implicit root must not retain its controller")
        }
        let direct = NSHostingController(rootView: ForEach([0, 1, 2], id: \.self) { Row(id: $0) })
        check(direct, mode: .forEach, ids: [0, 1, 2])
        let tuple = NSHostingController(rootView: TupleView((Row(id: 0), Row(id: 1), Row(id: 2))))
        check(tuple, mode: .tuple, ids: [0, 1, 2])
        let group = NSHostingController(rootView: Group {
            Row(id: 0)
            Row(id: 1)
            Row(id: 2)
        })
        check(group, mode: .tuple, ids: [0, 1, 2])
        fputs("IMPLICIT ROOT GROUPS PASS\n", stderr)
        fflush(stderr)
    }
}
