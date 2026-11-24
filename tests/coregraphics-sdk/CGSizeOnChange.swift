import AppKit
import SwiftUI

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var events: [(CGSize, CGSize)] = []
        func content(_ value: CGSize, initial: Bool = false) -> some View {
            Text(verbatim: "geometry").onChange(of: value, initial: initial) { old, new in
                events.append((old, new))
            }
        }
        func flush(_ view: NSView) {
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        let first = CGSize(width: 20, height: 40)
        let widthChanged = CGSize(width: 21, height: 40)
        let heightChanged = CGSize(width: 21, height: 41)
        let host = NSHostingController(rootView: content(first))
        flush(host.view)
        precondition(events.isEmpty)
        host.rootView = content(widthChanged)
        flush(host.view)
        precondition(events.count == 1 && events[0].0 == first && events[0].1 == widthChanged)
        host.rootView = content(widthChanged)
        flush(host.view)
        precondition(events.count == 1, "equal geometry does not invoke onChange")
        host.rootView = content(heightChanged)
        flush(host.view)
        precondition(events.count == 2 && events[1].0 == widthChanged && events[1].1 == heightChanged)
        host.rootView = content(CGSize(width: 0, height: -0.0))
        flush(host.view)
        precondition(events.count == 3)
        host.rootView = content(CGSize(width: -0.0, height: 0))
        flush(host.view)
        precondition(events.count == 3, "signed zero geometry remains equal")
        let initialHost = NSHostingController(rootView: content(first, initial: true))
        flush(initialHost.view)
        precondition(events.count == 4 && events[3].0 == first && events[3].1 == first, "initial callback receives identical old and new geometry")
        fputs("CGSIZE ONCHANGE PASS\n", stderr)
    }
}
