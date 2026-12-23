import SwiftUI
import AppKit

// Tab views show a segmented control of their tab labels above the selected tab, select by binding or by
// clicking a segment, and accept both tabs and views labelled by tab items.
@MainActor private func views<Kind: NSView>(_ type: Kind.Type, in view: NSView) -> [Kind] {
    view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? views(type, in: $0) }
}

@MainActor private var hosts: [NSViewController] = []

@MainActor private func mount<Content: View>(_ content: Content) -> NSView {
    let host = NSHostingController(rootView: content)
    hosts.append(host)
    host.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    host.view.layoutSubtreeIfNeeded()
    return host.view
}

@MainActor private func texts(_ view: NSView) -> [String] { views(NSTextField.self, in: view).map(\.stringValue) }

@MainActor private func settle(_ view: NSView) {
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    view.layoutSubtreeIfNeeded()
}

@main private struct ProbeMain {
    @MainActor static func main() {
        _ = NSApplication.shared

        var selected = "second"
        let tabs = mount(TabView(selection: Binding(get: { selected }, set: { selected = $0 })) {
            ForEach(["first", "second"], id: \.self) { name in
                Tab(value: name) { Text("content \(name)") } label: { Text("label \(name)") }
            }
        })
        let segments = views(NSSegmentedControl.self, in: tabs)
        precondition(segments.count == 1 && segments[0].segmentCount == 2, "a tab view shows one segment per tab")
        precondition(segments[0].label(forSegment: 0) == "label first" && segments[0].selectedSegment == 1)
        precondition(texts(tabs).contains("content second") && !texts(tabs).contains("content first"), "the bound tab shows")
        segments[0].selectedSegment = 0
        _ = segments[0].sendAction(segments[0].action, to: segments[0].target)
        settle(tabs)
        precondition(selected == "first", "clicking a segment writes the selection")
        precondition(texts(tabs).contains("content first") && !texts(tabs).contains("content second"), "the clicked tab shows")

        let items = mount(TabView {
            TupleView((Text("alpha").tabItem { Text("A") }, Text("beta").tabItem { Text("B") }))
        })
        let itemSegments = views(NSSegmentedControl.self, in: items)
        precondition(itemSegments.count == 1 && itemSegments[0].label(forSegment: 1) == "B", "tab items label the tabs")
        precondition(texts(items).contains("alpha") && !texts(items).contains("beta"), "the first tab shows without a selection")
        print("PASS")
    }
}
