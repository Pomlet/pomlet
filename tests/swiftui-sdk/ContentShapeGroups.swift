import AppKit
import SwiftUI

@MainActor final class MarkerView: NSView {
    static var live: [MarkerView] = []
    var rowID = 0
    var preferredWidth: CGFloat = 160
    override var intrinsicContentSize: NSSize { NSSize(width: preferredWidth, height: 20) }
}

struct Marker: NSViewRepresentable {
    let identifier: Int
    let width: CGFloat

    func makeNSView(context: Context) -> MarkerView {
        let view = MarkerView(frame: .zero)
        MarkerView.live.append(view)
        return view
    }
    func updateNSView(_ view: MarkerView, context: Context) {
        view.rowID = identifier
        view.preferredWidth = width
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarkerView, context: Context) -> CGSize? {
        CGSize(width: width, height: 20)
    }
}

struct Sample: View {
    var identifiers: [Int]
    let horizontal: Bool
    let wrapped: Bool
    let typed: Bool

    @ViewBuilder var rows: some View {
        if wrapped {
            if typed {
                Group { Group { ForEach(identifiers, id: \.self) { Marker(identifier: $0, width: horizontal ? 40 : 160) } } }
                    .contentShape(.interaction, Rectangle())
            } else {
                Group { Group { ForEach(identifiers, id: \.self) { Marker(identifier: $0, width: horizontal ? 40 : 160) } } }
                    .contentShape(Rectangle())
            }
        } else {
            ForEach(identifiers, id: \.self) { Marker(identifier: $0, width: horizontal ? 40 : 160) }
        }
    }

    var body: some View {
        Group {
            if horizontal { HStack(spacing: 4) { rows } }
            else { VStack(spacing: 4) { rows } }
        }.frame(width: 195, height: 100)
    }
}

@MainActor func geometry(_ host: NSHostingController<Sample>, label: String) -> [[Double]] {
    host.view.layoutSubtreeIfNeeded()
    fputs("HOST flipped=\(host.view.isFlipped) bounds=\(host.view.bounds)\n", stderr)
    let rows = MarkerView.live.filter { $0.isDescendant(of: host.view) }.map { view -> [Double] in
        let rect = view.convert(view.bounds, to: host.view)
        let top = host.view.isFlipped ? rect.minY : host.view.bounds.maxY - rect.maxY
        return [Double(view.rowID), Double(rect.minX), Double(top), Double(rect.width), Double(rect.height)]
    }.sorted { $0[0] < $1[0] }
    fputs("\(label) \(rows)\n", stderr)
    return rows
}

@MainActor func check(horizontal: Bool, typed: Bool) {
    func make(_ wrapped: Bool) -> NSHostingController<Sample> {
        let host = NSHostingController(rootView: Sample(identifiers: [0, 1, 2], horizontal: horizontal, wrapped: wrapped, typed: typed))
        host.view.frame = NSRect(x: 0, y: 0, width: 195, height: 100)
        return host
    }
    MarkerView.live = []
    let plain = make(false)
    let expected = geometry(plain, label: "PLAIN")
    let shaped = make(true)
    let actual = geometry(shaped, label: "SHAPED")
    precondition(expected.count == 3 && actual.count == 3)
    for index in 0..<3 {
        precondition(abs(expected[index][3] - (horizontal ? 40 : 160)) < 0.01)
        precondition(abs(expected[index][4] - 20) < 0.01)
        for component in 0..<5 { precondition(abs(expected[index][component] - actual[index][component]) < 0.01) }
    }

    let previous = MarkerView.live.filter { $0.isDescendant(of: shaped.view) }
    let survivors = Dictionary(uniqueKeysWithValues: previous.map { ($0.rowID, ObjectIdentifier($0)) })
    shaped.rootView = Sample(identifiers: [2, 0, 3], horizontal: horizontal, wrapped: true, typed: typed)
    let updated = geometry(shaped, label: "UPDATED")
    precondition(updated.map { Int($0[0]) } == [0, 2, 3])
    let current = MarkerView.live.filter { $0.isDescendant(of: shaped.view) }
    for identifier in [0, 2] {
        precondition(current.contains { $0.rowID == identifier && ObjectIdentifier($0) == survivors[identifier] })
    }
    precondition(!previous.first { $0.rowID == 1 }!.isDescendant(of: shaped.view))
    let axis = horizontal ? 1 : 2
    let inOrder = [2, 0, 3].map { id in updated.first { Int($0[0]) == id }![axis] }
    let expectedSpan = horizontal ? 44.0 : 24.0
    for index in 1..<3 { precondition(abs(inOrder[index] - inOrder[index - 1] - expectedSpan) < 0.01) }
    MarkerView.live = []
}

@main struct Run {
    @MainActor static func main() {
        _ = NSApplication.shared
        for horizontal in [false, true] {
            for typed in [false, true] { check(horizontal: horizontal, typed: typed) }
        }
        fputs("FOREACH/GROUP CONTENT SHAPE GEOMETRY/IDS PASS\n", stderr)
    }
}
