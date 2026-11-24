@testable import SwiftUI
import AppKit

private final class Owner { var calls = 0 }

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("ONCHANGE TWO VALUE ENTER\n", stderr)
        fflush(stderr)
        var events: [(Int, Int)] = []
        func content(_ value: Int, initial: Bool = false) -> some View {
            Text(verbatim: "value \(value)").onChange(of: value, initial: initial) { old, new in events.append((old, new)) }
        }
        func flush(_ view: NSView) {
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let host = NSHostingController(rootView: content(1))
        let native = host.view
        flush(native)
        let field = fields(native).first!
        precondition(field.stringValue == "value 1")
        precondition(events.isEmpty)
        host.rootView = content(2)
        flush(native)
        precondition(events.count == 1 && events[0].0 == 1 && events[0].1 == 2)
        host.rootView = content(2, initial: true)
        flush(native)
        precondition(events.count == 1)
        host.rootView = content(3)
        flush(native)
        precondition(events.count == 2 && events[1].0 == 2 && events[1].1 == 3)
        events.removeAll()
        let initialHost = NSHostingController(rootView: content(4, initial: true))
        flush(initialHost.view)
        precondition(events.count == 1 && events[0].0 == 4 && events[0].1 == 4)
        initialHost.rootView = content(5, initial: true)
        flush(initialHost.view)
        precondition(events.count == 2 && events[1].0 == 4 && events[1].1 == 5)
        precondition(host.view === native)
        precondition(fields(native).first === field && field.stringValue == "value 3")
        weak var weakOwner: Owner?
        autoreleasepool {
            let owner = Owner()
            weakOwner = owner
            let retained = Text(verbatim: "owned").onChange(of: 0, initial: true) { [owner] old, new in
                precondition(old == new)
                owner.calls += 1
            }
            let copies = [retained, retained]
            let ownedHost = NSHostingController(rootView: copies[1])
            flush(ownedHost.view)
            precondition(owner.calls == 1)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(weakOwner == nil)
        fputs("PASS SDK onChange two-value initial/order/equality, captured ownership and native root updates\n", stderr)
        fflush(stderr)
    }
}
