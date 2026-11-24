@testable import SwiftUI
import AppKit

private final class Owner { var events = 0 }

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        fputs("GESTURE WRAPPERS ENTER\n", stderr)
        fflush(stderr)
        weak var weakOwner: Owner?
        autoreleasepool {
            let owner = Owner()
            weakOwner = owner
            @MainActor func content(_ text: String) -> some View {
                let drag = DragGesture(minimumDistance: 5, coordinateSpace: .local)
                    .updating(GestureState(wrappedValue: CGFloat(0))) { [owner] _, _, _ in owner.events += 1 }
                    .onEnded { [owner] _ in owner.events += 1 }
                return Text(verbatim: text)
                    .gesture(drag, including: .all)
                    .simultaneousGesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("nested")).onEnded { [owner] _ in owner.events += 1 }, including: .gesture)
                    .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 10, pressing: { [owner] _ in owner.events += 1 }, perform: { [owner] in owner.events += 1 })
            }
            @MainActor func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
            }
            let original = content("gesture child")
            let copies = [original, original]
            let host = NSHostingController(rootView: copies[1])
            let native = host.view
            native.layoutSubtreeIfNeeded()
            native.displayIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            let field = fields(native).first!
            precondition(field.stringValue == "gesture child")
            precondition(owner.events == 0)
            host.rootView = content("updated gesture child")
            native.layoutSubtreeIfNeeded()
            native.displayIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            precondition(host.view === native && owner.events == 0)
            precondition(fields(native).first === field && field.stringValue == "updated gesture child")
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        precondition(weakOwner == nil)
        fputs("PASS SDK gesture/simultaneous/longpress opaque metadata, callback ownership and native child updates; event dispatch pending\n", stderr)
        fflush(stderr)
    }
}
