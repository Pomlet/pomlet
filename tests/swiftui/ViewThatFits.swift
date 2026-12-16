import SwiftUI
import AppKit

// ViewThatFits shows the first child whose ideal size fits the offered space along its axes, else the last.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func visible<V: View>(_ root: V, width: CGFloat) -> [String] {
    let host = NSHostingController(rootView: root)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: width, height: 100)
    host.view.layoutSubtreeIfNeeded()
    return views(NSTextField.self, in: host.view).filter { !$0.frame.isEmpty }.map(\.stringValue)
}

@main private struct Probe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let long = "a rather long title that needs room"
        let fits = ViewThatFits(in: .horizontal) { TupleView((Text(verbatim: long), Text(verbatim: "short"))) }

        precondition(visible(fits, width: 1000) == [long], "\(visible(fits, width: 1000))")
        precondition(visible(fits, width: 60) == ["short"], "\(visible(fits, width: 60))")
        precondition(visible(ViewThatFits { TupleView((Text(verbatim: long), Text(verbatim: "x"))) }, width: 5) == ["x"])
        print("ViewThatFits picks the first fitting child: PASS")
    }
}
